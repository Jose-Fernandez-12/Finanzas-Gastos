package com.example.gastos_e_ingresos

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.OpenableColumns
import android.provider.Settings
import android.text.TextUtils
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import java.io.File
import java.io.FileOutputStream
import java.io.InputStream

class MainActivity : FlutterActivity() {

    companion object {
        private const val METHOD_CHANNEL        = "gastos_app/notification_control"
        private const val EVENT_CHANNEL         = "gastos_app/notification_events"
        private const val IMPORT_METHOD_CHANNEL = "gastos_app/importar_bd"
        private const val PREFS_NAME            = "gastos_notif_prefs"
        private const val MAX_IMPORT_BYTES      = 100L * 1024L * 1024L

        private var eventSink: EventChannel.EventSink? = null

        /** Llamado desde NotificationListener cuando se detecta una compra y la app esta abierta */
        fun sendNotificationEvent(
            context: Context,
            pkg: String, monto: Double, comercio: String,
            tipoTarjeta: String, timestamp: String
        ) {
            eventSink?.success(mapOf(
                "package_name" to pkg,
                "monto"        to monto,
                "comercio"     to comercio,
                "tipo_tarjeta" to tipoTarjeta,
                "timestamp"    to timestamp
            ))
        }
    }

    private lateinit var prefs: SharedPreferences
    private var importMethodChannel: MethodChannel? = null
    private var pendingImportPayload: Map<String, String?>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) {
            handleImportIntent(intent)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

        // ---- MethodChannel: control del listener ----
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isPermissionGranted" -> {
                        result.success(isNotificationServiceEnabled())
                    }
                    "openPermissionSettings" -> {
                        startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                        result.success(null)
                    }
                    "isLoggingEnabled" -> {
                        result.success(prefs.getBoolean("logging_enabled", false))
                    }
                    "setLoggingEnabled" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        prefs.edit().putBoolean("logging_enabled", enabled).apply()
                        result.success(null)
                    }
                    "getPendingTransactions" -> {
                        val json = prefs.getString("pending_transactions", "[]") ?: "[]"
                        result.success(json)
                    }
                    "clearPendingTransactions" -> {
                        prefs.edit().putString("pending_transactions", "[]").apply()
                        result.success(null)
                    }
                    "getRawLogs" -> {
                        val json = prefs.getString("raw_logs", "[]") ?: "[]"
                        result.success(json)
                    }
                    "clearRawLogs" -> {
                        prefs.edit().putString("raw_logs", "[]").apply()
                        result.success(null)
                    }
                    "dismissPendingTransaction" -> {
                        val index = call.argument<Int>("index") ?: return@setMethodCallHandler
                        dismissPending(index)
                        result.success(null)
                    }
                    "isIgnoringBatteryOptimizations" -> {
                        val pm = getSystemService(Context.POWER_SERVICE) as android.os.PowerManager
                        result.success(pm.isIgnoringBatteryOptimizations(packageName))
                    }
                    "requestIgnoreBatteryOptimizations" -> {
                        try {
                            startActivity(Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                                android.net.Uri.parse("package:$packageName")))
                        } catch (e: Exception) {
                            startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                        }
                        result.success(null)
                    }
                    "fetchActiveNotifications" -> {
                        NotificationListener.instance?.fetchAndProcessActiveNotifications()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        // ---- EventChannel: stream en tiempo real ----
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, sink: EventChannel.EventSink?) {
                    eventSink = sink
                }
                override fun onCancel(arguments: Any?) {
                    eventSink = null
                }
            })

        // ---- MethodChannel: importacion de base de datos ("Abrir con" / "Compartir") ----
        importMethodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, IMPORT_METHOD_CHANNEL)
        importMethodChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getPendingImportFile" -> {
                    val payload = pendingImportPayload
                    pendingImportPayload = null
                    result.success(payload)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (handleImportIntent(intent)) {
            importMethodChannel?.invokeMethod("onPendingImport", null)
        }
        eventSink?.success(mapOf("type" to "check_pending"))
    }

    private fun handleImportIntent(intent: Intent?): Boolean {
        if (intent == null) return false
        if ((intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0) return false

        val uri: Uri? = when (intent.action) {
            Intent.ACTION_VIEW -> intent.data
            Intent.ACTION_SEND -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(Intent.EXTRA_STREAM)
                }
            }
            else -> null
        }
        if (uri == null) return false

        // Consumir el intent para evitar re-procesarlo en recreaciones o al volver desde Recientes
        setIntent(Intent(Intent.ACTION_MAIN))

        val displayName = resolveDisplayName(uri)
        val importDir = File(cacheDir, "importar_bd").apply { mkdirs() }

        // Borrar cualquier archivo previo pendiente no consumido y temporales antiguos
        pendingImportPayload?.get("path")?.let { File(it).delete() }
        cleanupStaleImportFiles(importDir)

        val safeName = displayName.replace(Regex("[^A-Za-z0-9._-]"), "_")
        val outFile = File(importDir, "import_${System.currentTimeMillis()}_$safeName")

        try {
            val inputStream = openUriInputStream(uri)
                ?: throw IllegalStateException("No se pudo abrir el archivo seleccionado.")
            var totalBytes = 0L
            inputStream.use { input ->
                FileOutputStream(outFile).use { output ->
                    val buffer = ByteArray(16 * 1024)
                    while (true) {
                        val read = input.read(buffer)
                        if (read <= 0) break
                        totalBytes += read
                        if (totalBytes > MAX_IMPORT_BYTES) {
                            throw IllegalStateException("El archivo supera el límite permitido (100 MB).")
                        }
                        output.write(buffer, 0, read)
                    }
                }
            }
            pendingImportPayload = mapOf(
                "path" to outFile.absolutePath,
                "displayName" to displayName,
                "error" to null
            )
        } catch (e: Exception) {
            outFile.delete()
            pendingImportPayload = mapOf(
                "path" to null,
                "displayName" to displayName,
                "error" to "No se pudo leer el archivo seleccionado (${e.localizedMessage ?: e.javaClass.simpleName})."
            )
        }
        return true
    }

    private fun openUriInputStream(uri: Uri): InputStream? {
        return try {
            contentResolver.openInputStream(uri)
        } catch (e: Exception) {
            if (uri.scheme == "file" && !uri.path.isNullOrEmpty()) {
                File(uri.path!!).inputStream()
            } else {
                throw e
            }
        }
    }

    private fun resolveDisplayName(uri: Uri): String {
        if (uri.scheme == "content") {
            try {
                contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        if (idx >= 0) {
                            val name = cursor.getString(idx)
                            if (!name.isNullOrBlank()) return name
                        }
                    }
                }
            } catch (_: Exception) {
                // Fallback a lastPathSegment
            }
        }
        val last = uri.lastPathSegment?.substringAfterLast('/')
        return if (!last.isNullOrBlank()) last else "base_importada.db"
    }

    private fun cleanupStaleImportFiles(importDir: File) {
        val cutoff = System.currentTimeMillis() - 60L * 60L * 1000L
        importDir.listFiles()?.forEach { file ->
            if (file.isFile && file.lastModified() < cutoff) {
                file.delete()
            }
        }
    }

    private fun isNotificationServiceEnabled(): Boolean {
        val pkgName = packageName
        val flat = Settings.Secure.getString(contentResolver, "enabled_notification_listeners") ?: return false
        if (flat.isEmpty()) return false
        val names = flat.split(":")
        for (name in names) {
            val componentName = ComponentName.unflattenFromString(name) ?: continue
            if (pkgName == componentName.packageName) return true
        }
        return false
    }

    private fun dismissPending(index: Int) {
        val json = prefs.getString("pending_transactions", "[]") ?: "[]"
        val arr = JSONArray(json)
        val newArr = JSONArray()
        for (i in 0 until arr.length()) {
            if (i != index) newArr.put(arr.getJSONObject(i))
        }
        prefs.edit().putString("pending_transactions", newArr.toString()).apply()
    }
}
