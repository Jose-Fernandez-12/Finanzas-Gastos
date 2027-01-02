package com.example.gastos_e_ingresos

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log
import androidx.core.app.NotificationCompat
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.*

class NotificationListener : NotificationListenerService() {

    companion object {
        var instance: NotificationListener? = null
        private const val TAG = "GastosNotifListener"
        private const val PREFS_NAME = "gastos_notif_prefs"
        private const val KEY_LOGGING_ENABLED = "logging_enabled"
        private const val KEY_RAW_LOGS = "raw_logs"
        private const val KEY_RECIENTES = "recent_transactions"
        private const val VENTANA_DUPLICADO_MS = 10 * 60 * 1000L
        // La misma app repite el aviso (con otro id) en segundos; mas alla puede ser otra compra igual
        private const val VENTANA_REPETIDO_MS = 2 * 60 * 1000L
        private const val KEY_PENDING_TRANSACTIONS = "pending_transactions"
        private const val MAX_LOGS = 100
        private const val KEY_PROCESSED = "processed_notification_keys"

        // Packages de apps financieras soportadas
        val SUPPORTED_PACKAGES = mapOf(
            "com.google.android.apps.walletnfcrel" to "Google Pay",
            "com.google.android.gms"              to "Google Pay",
            "com.nu.production"                   to "Nu",
            "com.bancolombia.smv"                 to "Bancolombia",
            "co.com.bancolombia.personas.superapp" to "Bancolombia", // Mi Bancolombia (app actual)
            "com.todo1.mobile"                    to "Bancolombia", // Bancolombia Personas (legacy)
            "com.nequi.MobileApp"                 to "Nequi",       // paquete real (case-sensitive)
            "com.grability.rappi"                 to "Rappi Pay",   // app Rappi (RappiCard)
            "com.rappi.pay"                       to "Rappi Pay",
            "com.nequi.mobilebanking"             to "Nequi",
            "co.com.davivienda.mobileapp"         to "Davivienda"
        )

        // Apps de SMS: los bancos tambien avisan por mensaje de texto
        val SMS_PACKAGES = setOf(
            "com.google.android.apps.messaging",
            "com.android.mms",
            "com.samsung.android.messaging",
            "com.miui.mms"
        )

        // Banco mencionado en el SMS -> paquete de su app (reusa parser y cuenta)
        val SMS_BANCOS = listOf(
            Regex("""bancolombia""", RegexOption.IGNORE_CASE) to "co.com.bancolombia.personas.superapp",
            Regex("""nequi""", RegexOption.IGNORE_CASE)       to "com.nequi.MobileApp",
            Regex("""davivienda""", RegexOption.IGNORE_CASE)  to "co.com.davivienda.mobileapp",
            Regex("""\bnu\b|nubank""", RegexOption.IGNORE_CASE) to "com.nu.production"
        )
        // Un SMS solo cuenta si parece una transaccion real (verbo de movimiento)...
        val SMS_TRANSACCION = Regex("""recibiste|te\s+envi|compraste|pagaste|compra\s+(?:por|en|aprobada)|pago\s+(?:de|por|recibido|exitoso)|transferiste|transferencia|retiro|retiraste|abono|consignaci|avance|debit""", RegexOption.IGNORE_CASE)
        // ...y no es publicidad (promos, recargas, enlaces, TyC)
        val SMS_PROMO = Regex("""aplican|\bTyC\b|t[eé]rminos|gratis|obsequio|promo|oferta|descuento|recarga\s+hoy|desde\s+\$|paquete|bit\.ly|https?://|\bwww\.|\d+\s*%|beneficio|cr[eé]dito\s+preaprobado|aprovecha""", RegexOption.IGNORE_CASE)

        // Pagos que NO se hicieron ("Faltan fondos para pagar en Rappi"): el aviso trae
        // monto y comercio, pero el dinero no salio. Mismas palabras que
        // lib/core/filtro_movimientos.dart; si cambias una lista, cambia la otra.
        val PAGO_RECHAZADO = Regex(
            """faltan\s+fondos|fondos\s+insuficientes|saldo\s+insuficiente|cupo\s+insuficiente|sin\s+fondos""" +
            """|no\s+ten[ií]as?\s+(?:saldo|fondos|cupo)|no\s+tienes\s+(?:saldo|fondos|cupo)""" +
            """|rechazad[ao]|rechaz[oó]|declinad[ao]|denegad[ao]|fallid[ao]|no\s+(?:fue\s+)?exitos[ao]|no\s+aprobad[ao]""" +
            """|no\s+(?:se\s+)?pud(?:o|imos)\s+(?:realizar|procesar|completar|hacer|cobrar|efectuar)""" +
            """|no\s+fue\s+posible|int[eé]ntalo\s+de\s+nuevo|vuelve\s+a\s+intentar""",
            RegexOption.IGNORE_CASE
        )

        // Pago de la tarjeta de credito: sale dinero de la cuenta pero no es una compra.
        // Mismas palabras que lib/core/pago_tarjeta.dart; si cambias una lista, cambia la otra.
        private val PAGO_TARJETA_HECHO = Regex(
            """pagaste\s+(?:tu|la)\s+tarjeta|recibimos\s+(?:tu|el|un)\s+pago.{0,60}tarjeta""",
            setOf(RegexOption.IGNORE_CASE, RegexOption.DOT_MATCHES_ALL)
        )
        // Puede ser el pago o su recordatorio ("Tu pago de tarjeta de credito vence manana")
        private val PAGO_TARJETA_AMBIGUO = Regex(
            """pago\s+(?:de|a)\s+(?:(?:tu|la|su)\s+)?(?:tarjeta\s+de\s+cr[eé]dito|rappicard)""",
            RegexOption.IGNORE_CASE
        )
        private val RECORDATORIO_PAGO = Regex(
            """\bvence|vencimiento|recuerda|fecha\s+l[ií]mite|pr[oó]xim[ao]|pendiente|\bpaga\s""",
            RegexOption.IGNORE_CASE
        )

        fun esPagoTarjeta(texto: String) = PAGO_TARJETA_HECHO.containsMatchIn(texto) ||
            (PAGO_TARJETA_AMBIGUO.containsMatchIn(texto) && !RECORDATORIO_PAGO.containsMatchIn(texto))

        // Paquete real -> paquete cuyo parser se reutiliza
        val PACKAGE_ALIASES = mapOf(
            "co.com.bancolombia.personas.superapp" to "com.bancolombia.smv",
            "com.todo1.mobile"                     to "com.bancolombia.smv",
            "com.nequi.MobileApp"                  to "com.nequi.mobilebanking",
            "com.grability.rappi"                  to "com.rappi.pay"
        )

        // Apps con mucho ruido (pedidos, promos): exigen palabras de transaccion
        val REQUIRE_KEYWORDS = mapOf(
            "com.grability.rappi" to Regex("""compra|rappicard|tarjeta|avance|pago|cuota""", RegexOption.IGNORE_CASE)
        )

        // Patrones regex para extraer monto y comercio por app
        // Formato: list de pares (montoRegex, comercioRegex, tipoTarjeta)
        val PARSERS = mapOf(
            "com.google.android.apps.walletnfcrel" to listOf(
                Triple(
                    Regex("""(?:[\$\$]|COP[\$\s]*)\s*([\d.,]+)""", RegexOption.IGNORE_CASE),
                    Regex("""en\s+(.+?)(?:\s+con|\s*$)""", RegexOption.IGNORE_CASE),
                    "credito"
                )
            ),
            "com.google.android.gms" to listOf(
                Triple(
                    Regex("""(?:[\$\$]|COP[\$\s]*)\s*([\d.,]+)""", RegexOption.IGNORE_CASE),
                    Regex("""en\s+(.+?)(?:\s+con|\s*$)""", RegexOption.IGNORE_CASE),
                    "credito"
                )
            ),
            "com.nu.production" to listOf(
                // "Recibiste 13.000,00 en tu cuenta"
                Triple(
                    Regex("""(?:recibiste|llegó|transferencia|abono|consignación)[:\s]+(?:[\$\$]|COP[\$\s]*)?([\d.,]+)""", RegexOption.IGNORE_CASE),
                    Regex("""(?:dinero|transferencia)\s+de\s+(.+?)(?:\s+con|\s*\.|$)""", RegexOption.IGNORE_CASE),
                    "ingreso"
                ),
                // "Compra de $150.000 en Éxito aprobada" o "Compra aprobada por $41.490... Compra en SUPERTIENDA"
                Triple(
                    Regex("""(?:[\$\$]|COP[\$\s]*)\s*([\d.,]+)""", RegexOption.IGNORE_CASE),
                    Regex("""(?:en\s+|Compra en\s+)(.+?)(?:\s+aprobada|\s+con\s+|\s*\.|\s*$)""", RegexOption.IGNORE_CASE),
                    "credito"
                ),
                // "Avance de efectivo: $150.000"
                Triple(
                    Regex("""(?:[\$\$]|COP[\$\s]*)\s*([\d.,]+)""", RegexOption.IGNORE_CASE),
                    Regex("""avance de efectivo""", RegexOption.IGNORE_CASE),
                    "credito_avance"
                )
            ),
            "com.bancolombia.smv" to listOf(
                // "Pagaste $1,234,567.00 a COMERCIO EJEMPLO desde tu producto 0000"
                Triple(
                    Regex("""pagaste\s+(?:[\$]|COP[\$\s]*)\s*([\d.,]+)""", RegexOption.IGNORE_CASE),
                    Regex("""pagaste\s+\S+\s+a\s+(.+?)\s+desde""", RegexOption.IGNORE_CASE),
                    "debito"
                ),
                // "Compra por $150,000 en EXITO con tu tarjeta"
                Triple(
                    Regex("""compra\b.*?(?:[\$\$]|COP[\$\s]*)\s*([\d.,]+)""", RegexOption.IGNORE_CASE),
                    Regex("""en\s+(.+?)\s+con\s+tu""", RegexOption.IGNORE_CASE),
                    "credito"
                ),
                // "Retiro $150,000 — cajero/ATM"
                Triple(
                    Regex("""(?:retiro|retiraste)\b.*?(?:[\$]|COP[\$\s]*)\s*([\d.,]+)""", RegexOption.IGNORE_CASE),
                    Regex("""Retiro|ATM""", RegexOption.IGNORE_CASE),
                    "retiro_atm"
                ),
                // Fallback de compra con tarjeta sin palabra "compra"
                Triple(
                    Regex("""(?:[\$\$]|COP[\$\s]*)\s*([\d.,]+)""", RegexOption.IGNORE_CASE),
                    Regex("""en\s+(.+?)\s+con\s+tu""", RegexOption.IGNORE_CASE),
                    "credito"
                )
            ),
            "com.rappi.pay" to listOf(
                Triple(
                    Regex("""(?:[\$\$]|COP[\$\s]*)\s*([\d.,]+)""", RegexOption.IGNORE_CASE),
                    Regex("""en\s+(.+?)(?:\s+por|\s*$)""", RegexOption.IGNORE_CASE),
                    "credito"
                )
            ),
            "com.nequi.mobilebanking" to listOf(
                // Ingresos: "EDGARDO LLANOS te envió 9000" / "Te enviaron $640.000"
                Triple(
                    Regex("""(?:te\s+envi[oó]|te\s+enviaron)\s+(?:[\$]\s*)?([\d.,]+)""", RegexOption.IGNORE_CASE),
                    Regex("""([A-ZÁÉÍÓÚÑ][A-ZÁÉÍÓÚÑ ]{2,}?)\s+te\s+envi[oó]\b"""),
                    "ingreso"
                ),
                // "Transferencia de $50.000 a Juan"
                Triple(
                    Regex("""(?:[\$\$]|COP[\$\s]*)\s*([\d.,]+)""", RegexOption.IGNORE_CASE),
                    Regex("""a\s+(.+?)(?:\.|$)""", RegexOption.IGNORE_CASE),
                    "debito"
                )
            ),
            "co.com.davivienda.mobileapp" to listOf(
                Triple(
                    Regex("""(?:[\$\$]|COP[\$\s]*)\s*([\d.,]+)""", RegexOption.IGNORE_CASE),
                    Regex("""en\s+(.+?)(?:\s+con|\s*$)""", RegexOption.IGNORE_CASE),
                    "credito"
                )
            )
        )

        fun parseAmount(raw: String): Double? {
            // El punto que cierra la frase ("\$1.000,50. En") no es del numero: con el, se
            // perdian los decimales y el monto quedaba 100 veces mayor.
            val trimmed = raw.trim().trimEnd('.', ',')
            // Si termina en decimales exactos (.XX o .X, por ejemplo 3,500.00)
            if (trimmed.matches(Regex("""^.*\.\d{1,2}$"""))) {
                val idx = trimmed.lastIndexOf('.')
                val intPart = trimmed.substring(0, idx).replace(".", "").replace(",", "")
                val decPart = trimmed.substring(idx + 1)
                return "$intPart.$decPart".toDoubleOrNull()
            }
            // Si termina en decimales con coma (,XX o ,X, por ejemplo 3.500,00)
            if (trimmed.matches(Regex("""^.*,\d{1,2}$"""))) {
                val idx = trimmed.lastIndexOf(',')
                val intPart = trimmed.substring(0, idx).replace(".", "").replace(",", "")
                val decPart = trimmed.substring(idx + 1)
                return "$intPart.$decPart".toDoubleOrNull()
            }
            // Si no tiene decimales al final (.XX o ,XX), entonces todo punto o coma es separador de miles
            val cleaned = trimmed.replace(".", "").replace(",", "")
            return cleaned.toDoubleOrNull()
        }
    }

    private lateinit var prefs: SharedPreferences
    private val dateFormat = SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.getDefault())

    override fun onCreate() {
        super.onCreate()
        prefs = getSharedPreferences(PREFS_NAME, MODE_PRIVATE)
        Log.d(TAG, "NotificationListenerService creado")
    }

    override fun onListenerConnected() {
        super.onListenerConnected()
        instance = this
        Log.d(TAG, "NotificationListenerService conectado")
    }

    override fun onListenerDisconnected() {
        super.onListenerDisconnected()
        instance = null
        Log.d(TAG, "NotificationListenerService desconectado; solicitando rebind")
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                requestRebind(android.content.ComponentName(this, NotificationListener::class.java))
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error en requestRebind", e)
        }
    }

    fun fetchAndProcessActiveNotifications() {
        Log.d(TAG, "Fetching active notifications...")
        try {
            val activeNotifs = activeNotifications
            if (activeNotifs == null) {
                Log.d(TAG, "activeNotifications is null. Service might not be properly bound.")
                return
            }
            Log.d(TAG, "Encontradas ${activeNotifs.size} notificaciones activas en el sistema.")
            for (sbn in activeNotifs) {
                val pkg = sbn.packageName ?: "unknown"
                Log.d(TAG, "Notificacion activa: $pkg")
                onNotificationPosted(sbn)
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error fetching active notifications", e)
        }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        sbn ?: return
        val rawPkg = sbn.packageName ?: return
        val esSms = rawPkg in SMS_PACKAGES
        if (!esSms && SUPPORTED_PACKAGES[rawPkg] == null) return // Solo apps soportadas

        val notification = sbn.notification ?: return
        val extras = notification.extras ?: return

        val titulo = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""
        val textoCorto = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()
        val textoLargo = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()
        // En SMS el texto corto suele venir cortado: preferir el completo
        val cuerpo = (if (esSms) (textoLargo ?: textoCorto) else (textoCorto ?: textoLargo)) ?: ""

        // SMS: deducir el banco por el contenido; si no es de un banco conocido, ignorar
        var pkg = rawPkg
        if (esSms) {
            val textoSms = "$titulo $cuerpo"
            val banco = SMS_BANCOS.firstOrNull { it.first.containsMatchIn(textoSms) }?.second ?: return
            if (SMS_PROMO.containsMatchIn(textoSms)) return
            if (!SMS_TRANSACCION.containsMatchIn(textoSms)) return
            // El banco debe ser el remitente (titulo o inicio del mensaje), no una mencion al paso
            val inicio = ("$titulo " + cuerpo.take(40))
            if (SMS_BANCOS.none { it.second == banco && it.first.containsMatchIn(inicio) }) return
            pkg = banco
        }
        val appLabel = SUPPORTED_PACKAGES[pkg] ?: return
        val timestamp = dateFormat.format(Date(sbn.postTime))

        // No reprocesar la misma notificacion (fetchActiveNotifications la reenviaba tras confirmar/descartar)
        val processedKey = "${sbn.key}|${sbn.postTime}"
        val processed = prefs.getString(KEY_PROCESSED, "")!!.split("\n").filter { it.isNotBlank() }
        if (processed.contains(processedKey)) return
        prefs.edit().putString(KEY_PROCESSED, (processed + processedKey).takeLast(200).joinToString("\n")).apply()

        val kw = REQUIRE_KEYWORDS[pkg]
        if (kw != null && !kw.containsMatchIn("$titulo $cuerpo")) return

        Log.d(TAG, "Notificacion de $appLabel: titulo=$titulo, cuerpo=$cuerpo")

        val loggingEnabled = prefs.getBoolean(KEY_LOGGING_ENABLED, false)

        // 1. Intentar parsear la notificacion (un pago rechazado no es un movimiento)
        val rechazado = PAGO_RECHAZADO.containsMatchIn("$titulo $cuerpo")
        if (rechazado) Log.d(TAG, "Pago rechazado de $appLabel: no se registra")
        val parsed = if (rechazado) null else tryParse(pkg, titulo, cuerpo)

        // 2. Si logging habilitado, guardar el raw log siempre
        if (loggingEnabled) {
            saveRawLog(
                pkg        = pkg,
                appLabel   = appLabel,
                titulo     = titulo,
                cuerpo     = cuerpo,
                timestamp  = timestamp,
                monto      = parsed?.first,
                comercio   = parsed?.second,
                tipoTarjeta= parsed?.third,
                parseado   = parsed != null
            )
        }

        // 3. Si se parseo exitosamente, guardar como transaccion pendiente
        if (parsed != null) {
            val wasSaved = savePendingTransaction(
                appLabel   = appLabel,
                pkg        = pkg,
                titulo     = titulo,
                cuerpo     = cuerpo,
                monto      = parsed.first,
                comercio   = parsed.second,
                tipoTarjeta= parsed.third,
                timestamp  = timestamp
            )
            if (wasSaved) {
                // Notificar a Flutter si esta corriendo via EventChannel handler en MainActivity
                MainActivity.sendNotificationEvent(this, pkg, parsed.first, parsed.second, parsed.third, timestamp)
                // Mostrar notificación en la barra de estado de Android para que el usuario registre la compra
                showLocalNotification(parsed.first, parsed.second, parsed.third, appLabel)
            }
        }
    }

    /// Avisos de Nequi con forma fija: nombre claro en vez de un pedazo del mensaje.
    private fun parseNequiEspecial(texto: String): Triple<Double, String, String>? {
        // "NOMBRE APELLIDO ya recibió los $10.000 que le enviaste..."
        Regex("""([A-ZÁÉÍÓÚÑ][A-ZÁÉÍÓÚÑ ]{2,}?)\s+ya\s+recibi[oó]\s+(?:los\s+)?\$\s*([\d.,]+)""").find(texto)?.let { m ->
            val monto = parseAmount(m.groupValues[2].trimEnd('.', ',')) ?: return@let
            return Triple(monto, "Envío a ${m.groupValues[1].trim()}", "debito")
        }
        // "Te contamos que el envío de plata por $10.000 fue exitoso"
        Regex("""env[ií]o\s+de\s+plata\s+por\s+\$\s*([\d.,]+)""", RegexOption.IGNORE_CASE).find(texto)?.let { m ->
            val monto = parseAmount(m.groupValues[1].trimEnd('.', ',')) ?: return@let
            return Triple(monto, "Envío de plata Nequi", "debito")
        }
        // "Te enviaron $640.000" (Bre-B u otro banco)
        Regex("""te\s+enviaron\s+(?:plata\s+)?\$\s*([\d.,]+)""", RegexOption.IGNORE_CASE).find(texto)?.let { m ->
            val monto = parseAmount(m.groupValues[1].trimEnd('.', ',')) ?: return@let
            val origen = if (texto.contains("Bre-B", ignoreCase = true)) "Transferencia Bre-B" else "Transferencia recibida"
            return Triple(monto, origen, "ingreso")
        }
        // "Sacaste $60000" (retiro en cajero)
        Regex("""sacaste\s+\$\s*([\d.,]+)""", RegexOption.IGNORE_CASE).find(texto)?.let { m ->
            val monto = parseAmount(m.groupValues[1].trimEnd('.', ',')) ?: return@let
            return Triple(monto, "Retiro en cajero", "retiro_atm")
        }
        return null
    }

    /// Un nombre de comercio que es en realidad un trozo del mensaje (lleva $, es muy largo
    /// o empieza en minúscula) no sirve: se reemplaza por el título o un texto genérico.
    private fun limpiarComercio(comercio: String, titulo: String): String {
        val c = comercio.trim()
        val basura = c.contains('$') || c.length > 40 || (c.isNotEmpty() && c[0].isLowerCase()) ||
            Regex("""te\s+contamos|exitoso|recibi[oó]""", RegexOption.IGNORE_CASE).containsMatchIn(c)
        if (!basura) return c
        val t = titulo.trim()
        return if (t.isNotEmpty() && t.length <= 40 && !t.contains('$') && !t.all { it.isDigit() }) t else ""
    }

    private fun tryParse(pkg: String, titulo: String, cuerpo: String): Triple<Double, String, String>? {
        val texto = "$titulo $cuerpo"
        if ((PACKAGE_ALIASES[pkg] ?: pkg) == "com.nequi.mobilebanking") {
            parseNequiEspecial(texto)?.let { return it }
        }
        
        // 1. Intentar con los parsers específicos del paquete
        val parsers = PARSERS[pkg] ?: PARSERS[PACKAGE_ALIASES[pkg]] ?: emptyList()
        var montoEncontrado: Double? = null
        var comercioEncontrado: String = ""
        var tipoEncontrado: String = "desconocido"

        for ((montoRegex, comercioRegex, tipo) in parsers) {
            val montoMatch = montoRegex.find(texto) ?: continue
            val montoRaw = montoMatch.groupValues.getOrNull(1) ?: continue
            val monto = parseAmount(montoRaw) ?: continue
            if (monto <= 0) continue

            montoEncontrado = monto
            val comercioMatch = comercioRegex.find(texto)
            comercioEncontrado = limpiarComercio(comercioMatch?.groupValues?.getOrNull(1)?.trim() ?: "", titulo)
            tipoEncontrado = tipo
            break
        }

        // 2. Fallback universal si no coincidió el montoRegex específico:
        // Buscar cualquier monto como COP3,500.00 o $150.000 o "Recibiste 13.000,00" en el texto
        if (montoEncontrado == null) {
            val universalMontoRegex = Regex("""(?:[\$\$]|COP[\$\s]*|(?:recibiste|llegó|transferencia|abono|consignación)[:\s]+(?:[\$\$]|COP[\$\s]*)?)\s*([\d.,]+)""", RegexOption.IGNORE_CASE)
            val montoMatch = universalMontoRegex.find(texto)
            if (montoMatch != null) {
                val montoRaw = montoMatch.groupValues.getOrNull(1) ?: ""
                val monto = parseAmount(montoRaw)
                if (monto != null && monto > 0) {
                    montoEncontrado = monto
                }
            }
        }

        if (montoEncontrado == null || montoEncontrado <= 0) {
            return null
        }

        // 3. Si el comercio no se extrajo por regex, deducirlo del título o texto
        if (comercioEncontrado.isBlank()) {
            // Intentar extraer remitente de ingreso ("dinero de NOMBRE APELLIDO...")
            val pagoMatch = Regex("""pago\s+de\s+n[oó]mina\s+de\s+(.+?)\s+por\s""", RegexOption.IGNORE_CASE).find(texto)
                ?: Regex("""(?:pago|transferencia)\s+de\s+(.+?)\s+por\s+[\$]""", RegexOption.IGNORE_CASE).find(texto)
            val remitenteMatch = pagoMatch ?: Regex("""(?:dinero|transferencia)\s+de\s+(.+?)(?:\s+con|\s*\.|$)""", RegexOption.IGNORE_CASE).find(texto)
            if (remitenteMatch != null) {
                comercioEncontrado = remitenteMatch.groupValues[1].trim()
            } else {
                // Para Google Pay u otras donde el título es "GOOGLE *Minecraft" o "Uber"
                val lim = titulo.replace(Regex("""^GOOGLE\s*\*?""", RegexOption.IGNORE_CASE), "").trim()
                if (lim.isNotEmpty() && !lim.equals("Google Pay", ignoreCase = true) && !lim.contains("Compra", ignoreCase = true) && !lim.contains("Notificación", ignoreCase = true) && !lim.contains("Recibiste", ignoreCase = true)) {
                    comercioEncontrado = lim
                } else {
                    // Si no, tomar las primeras palabras del título o cuerpo como referencia
                    comercioEncontrado = if (titulo.isNotBlank() && !titulo.contains("Recibiste", ignoreCase = true)) titulo else "Ingreso / Transferencia"
                }
            }
        }

        // 4. Detectar tipo según keywords en el texto (tanto español como inglés)
        val pagoTarjeta = esPagoTarjeta(texto)
        if (pagoTarjeta) comercioEncontrado = "Pago tarjeta ${SUPPORTED_PACKAGES[pkg] ?: ""}".trim()
        val retiroAtmRegex = Regex(
            """retiro.*(?:cajero|atm|corresponsal)|sacaste\s+(?:cop\s*)?\$|retiraste\s+(?:cop\s*)?\$""",
            setOf(RegexOption.IGNORE_CASE, RegexOption.DOT_MATCHES_ALL)
        )
        val esRetiroAtm = !texto.contains("avance", ignoreCase = true) &&
            (tipoEncontrado == "retiro_atm" || retiroAtmRegex.containsMatchIn(texto))
        if (esRetiroAtm && (comercioEncontrado.isBlank() ||
            comercioEncontrado.equals(SUPPORTED_PACKAGES[pkg], ignoreCase = true) ||
            comercioEncontrado.equals("Ingreso / Transferencia", ignoreCase = true))) {
            comercioEncontrado = "Retiro en cajero"
        }
        val tipoFinal = when {
            pagoTarjeta -> "pago_tarjeta"
            texto.contains("recibiste", ignoreCase = true) ||
            texto.contains("llegó dinero", ignoreCase = true) ||
            texto.contains("llego dinero", ignoreCase = true) ||
            texto.contains("consignación", ignoreCase = true) ||
            texto.contains("consignacion", ignoreCase = true) ||
            texto.contains("transferencia recibida", ignoreCase = true) ||
            texto.contains("abono", ignoreCase = true) ||
            texto.contains("te envió", ignoreCase = true) ||
            texto.contains("te envio ", ignoreCase = true) ||
            texto.contains("te enviaron", ignoreCase = true) ||
            tipoEncontrado == "ingreso" -> "ingreso"
            texto.contains("avance", ignoreCase = true) -> "credito_avance"
            esRetiroAtm -> "retiro_atm"
            texto.contains("débito", ignoreCase = true) ||
            texto.contains("debito", ignoreCase = true) ||
            texto.contains("debit", ignoreCase = true) ||
            Regex("""t\.?\s?deb""", RegexOption.IGNORE_CASE).containsMatchIn(texto) ||
            texto.contains("retiro", ignoreCase = true) ||
            tipoEncontrado == "debito" -> "debito"
            texto.contains("crédito", ignoreCase = true) ||
            texto.contains("credito", ignoreCase = true) ||
            texto.contains("credit", ignoreCase = true) ||
            Regex("""t\.?\s?cred""", RegexOption.IGNORE_CASE).containsMatchIn(texto) ||
            tipoEncontrado == "credito" -> "credito"
            else -> "desconocido"
        }

        return Triple(montoEncontrado, comercioEncontrado, tipoFinal)
    }

    private fun saveRawLog(
        pkg: String, appLabel: String, titulo: String, cuerpo: String,
        timestamp: String, monto: Double?, comercio: String?,
        tipoTarjeta: String?, parseado: Boolean
    ) {
        val logsJson = prefs.getString(KEY_RAW_LOGS, "[]")
        val logs = JSONArray(logsJson)

        val entry = JSONObject().apply {
            put("package_name", pkg)
            put("app_label", appLabel)
            put("titulo", titulo)
            put("cuerpo", cuerpo)
            put("timestamp", timestamp)
            put("monto_detectado", monto ?: JSONObject.NULL)
            put("comercio_detectado", comercio ?: JSONObject.NULL)
            put("tipo_tarjeta", tipoTarjeta ?: JSONObject.NULL)
            put("parseado", parseado)
        }

        // Insertar al inicio (mas recientes primero) y limitar a MAX_LOGS
        val newLogs = JSONArray()
        newLogs.put(entry)
        for (i in 0 until minOf(logs.length(), MAX_LOGS - 1)) {
            newLogs.put(logs.getJSONObject(i))
        }

        prefs.edit().putString(KEY_RAW_LOGS, newLogs.toString()).apply()
    }

    private fun savePendingTransaction(
        appLabel: String, pkg: String, titulo: String, cuerpo: String,
        monto: Double, comercio: String, tipoTarjeta: String, timestamp: String
    ): Boolean {
        val pendingJson = prefs.getString(KEY_PENDING_TRANSACTIONS, "[]")
        val pending = JSONArray(pendingJson)

        // Evitar duplicados cruzados (ej. Nu y Google Pay reportando la misma compra)
        // Mismo monto + misma fecha (hasta el minuto). Ya no requerimos que sea la misma app.
        val timestampMin = timestamp.substring(0, 16) // "yyyy-MM-dd HH:mm"
        for (i in 0 until pending.length()) {
            val p = pending.getJSONObject(i)
            if (p.optString("timestamp").startsWith(timestampMin) &&
                p.optDouble("monto") == monto) {
                Log.d(TAG, "Transaccion duplicada (misma app o cruzada) ignorada: $monto en $comercio")
                return false
            }
        }

        // Duplicado cruzado aunque el pendiente ya se haya confirmado/descartado:
        // la misma compra suele avisarse por SMS del banco y por Google Pay con segundos
        // o minutos de diferencia. Mismo monto, otra app y menos de 10 min = la misma compra.
        val ahora = System.currentTimeMillis()
        val recientes = JSONArray(prefs.getString(KEY_RECIENTES, "[]"))
        val vigentes = JSONArray()
        for (i in 0 until recientes.length()) {
            val r = recientes.getJSONObject(i)
            val t = r.optLong("t")
            if (ahora - t > VENTANA_DUPLICADO_MS) continue
            vigentes.put(r)
            if (Math.abs(r.optDouble("monto") - monto) >= 0.5) continue
            val otraApp = r.optString("app") != appLabel
            val avisoRepetido = !otraApp && ahora - t <= VENTANA_REPETIDO_MS &&
                r.optString("comercio").equals(comercio, ignoreCase = true)
            if (otraApp || avisoRepetido) {
                Log.d(TAG, "Misma compra avisada por ${r.optString("app")} y $appLabel: $monto ignorada")
                return false // KEY_RECIENTES queda como estaba: guardar aqui la lista a medias perdia el resto
            }
        }
        vigentes.put(JSONObject().apply { put("monto", monto); put("app", appLabel); put("comercio", comercio); put("t", ahora) })
        prefs.edit().putString(KEY_RECIENTES, vigentes.toString()).apply()

        val entry = JSONObject().apply {
            put("app_label", appLabel)
            put("package_name", pkg)
            put("titulo", titulo)
            put("cuerpo", cuerpo)
            put("monto", monto)
            put("comercio", comercio)
            put("tipo_tarjeta", tipoTarjeta)
            put("timestamp", timestamp)
        }
        pending.put(entry)
        prefs.edit().putString(KEY_PENDING_TRANSACTIONS, pending.toString()).apply()
        Log.d(TAG, "Transaccion pendiente guardada: $monto en $comercio ($tipoTarjeta)")
        return true
    }

    private fun showLocalNotification(monto: Double, comercio: String, tipoTarjeta: String, appLabel: String) {
        try {
            val notificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val channelId = "transacciones_detectadas_channel"

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val channel = NotificationChannel(
                    channelId,
                    "Transacciones Detectadas",
                    NotificationManager.IMPORTANCE_HIGH
                ).apply {
                    description = "Notificaciones para registrar compras y gastos detectados"
                    enableVibration(true)
                    setShowBadge(true)
                }
                notificationManager.createNotificationChannel(channel)
            }

            val intent = Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra("from_notification", true)
            }

            val pendingIntentFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }

            val pendingIntent = PendingIntent.getActivity(
                this,
                (System.currentTimeMillis() % 100000).toInt(),
                intent,
                pendingIntentFlags
            )

            val tipoTexto = when (tipoTarjeta) {
                "ingreso" -> "Ingreso detectado"
                "pago_tarjeta" -> "Pago de tarjeta detectado"
                "retiro_atm" -> "Retiro en cajero detectado"
                "credito_avance" -> "Avance detectado"
                "credito" -> "Compra detectada"
                "debito" -> "Gasto débito detectado"
                else -> "Transacción detectada"
            }

            val formatter = java.text.DecimalFormat("#,###")
            val montoStr = formatter.format(monto).replace(",", ".")
            val comercioLabel = if (comercio.isNotBlank()) comercio else appLabel

            val builder = NotificationCompat.Builder(this, channelId)
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle("$tipoTexto: $comercioLabel")
                .setContentText("$appLabel: \$$montoStr. Toca para registrarlo en tus finanzas.")
                .setStyle(
                    NotificationCompat.BigTextStyle().bigText(
                        "$appLabel detectó un movimiento por \$$montoStr en $comercioLabel. Toca aquí para clasificarlo y registrarlo."
                    )
                )
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setDefaults(NotificationCompat.DEFAULT_ALL)
                .setAutoCancel(true)
                .setContentIntent(pendingIntent)

            val notificationId = (System.currentTimeMillis() % 100000).toInt()
            notificationManager.notify(notificationId, builder.build())
            Log.d(TAG, "Notificacion del sistema lanzada para: $comercioLabel por $montoStr")
        } catch (e: Exception) {
            Log.e(TAG, "Error mostrando notificacion local de transaccion", e)
        }
    }
}
