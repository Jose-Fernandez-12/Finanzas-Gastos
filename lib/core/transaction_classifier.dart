import 'database_service.dart';
import '../models/tarjeta_credito.dart';
import 'pago_tarjeta.dart';

/// Resultado de clasificar una transaccion detectada desde una notificacion.
enum TransactionRoute {
  /// La tarjeta es de credito y esta registrada en la app → ofrecer compra_tarjeta
  creditCard,
  /// Pago con debito, efectivo u otro → crear gasto_fijo simple
  simpleExpense,
  /// Pago de la cuota o el extracto de una tarjeta: no es un gasto nuevo
  cardPayment,
  /// Ingreso de dinero, consignacion o transferencia recibida
  income,
  /// No se puede determinar el tipo → preguntar al usuario
  unknown,
}

class ClassifiedTransaction {
  final TransactionRoute route;
  final Map<String, dynamic> rawData;

  /// La tarjeta registrada que coincide, en creditCard y (si se reconoce) cardPayment
  final TarjetaCredito? tarjetaMatch;

  const ClassifiedTransaction({
    required this.route,
    required this.rawData,
    this.tarjetaMatch,
  });
}

/// Clasifica una transaccion detectada y determina la ruta de registro correcta.
class TransactionClassifier {
  /// Tipos de tarjeta que identifican credito
  static const _creditTypes = {'credito', 'credito_avance'};
  /// Tipos de tarjeta que identifican debito/efectivo
  static const _debitTypes  = {'debito', 'efectivo', 'transferencia'};
  /// Tipos que identifican ingreso
  static const _incomeTypes = {'ingreso', 'abono', 'consignacion', 'recibiste'};

  /// Mapa de paquete → banco para emparejar con tarjetas registradas
  static const _packageToBanco = {
    'com.nu.production'                   : 'nu',
    'com.bancolombia.smv'                 : 'bancolombia',
    'com.rappi.pay'                       : 'rappi',
    'com.google.android.apps.walletnfcrel': null, // Google Pay puede ser cualquier banco
    'com.nequi.mobilebanking'             : 'nequi',
    'com.nequi.MobileApp'                 : 'nequi',
    'co.com.bancolombia.personas.superapp': 'bancolombia',
    'com.todo1.mobile'                    : 'bancolombia',
    'com.grability.rappi'                 : 'rappi',
    'co.com.davivienda.mobileapp'         : 'davivienda',
  };

  /// Clasifica la transaccion consultando las tarjetas registradas en la app.
  static Future<ClassifiedTransaction> classify(Map<String, dynamic> rawData) async {
    final tipoTarjeta = (rawData['tipo_tarjeta'] as String? ?? '').toLowerCase();
    final titulo = (rawData['titulo'] as String? ?? '').toLowerCase();
    final cuerpo = (rawData['cuerpo'] as String? ?? '').toLowerCase();
    final pkg = rawData['package_name'] as String? ?? '';

    // Antes que nada: «Recibimos tu pago» de la tarjeta no es ingreso ni compra.
    try {
      final tarjetas = await DatabaseService.instance.query('SELECT * FROM tarjetas_credito WHERE activa = 1');
      final pago = PagoTarjeta.detectar(rawData, tarjetas);
      if (pago.esPago && tarjetas.isNotEmpty) {
        return ClassifiedTransaction(
          route: TransactionRoute.cardPayment,
          rawData: rawData,
          tarjetaMatch: pago.tarjeta == null ? null : TarjetaCredito.fromMap(pago.tarjeta!),
        );
      }
    } catch (_) {}

    // 0. Si es ingreso (transferencia recibida, abono, consignacion)
    if (_incomeTypes.contains(tipoTarjeta) || titulo.contains('recibiste') || cuerpo.contains('recibiste') || titulo.contains('llegó dinero') || cuerpo.contains('llegó dinero') || cuerpo.contains('te envió') || cuerpo.contains('te enviaron') || titulo.contains('te enviaron')) {
      return ClassifiedTransaction(route: TransactionRoute.income, rawData: rawData);
    }

    // 1. Si es debito/efectivo por tipo detectado → gasto simple directamente
    if (_debitTypes.contains(tipoTarjeta)) {
      return ClassifiedTransaction(route: TransactionRoute.simpleExpense, rawData: rawData);
    }

    // 2. Si es credito o credito_avance → buscar tarjeta registrada
    if (_creditTypes.contains(tipoTarjeta)) {
      final tarjeta = await _findMatchingCard(pkg);
      if (tarjeta != null) {
        return ClassifiedTransaction(
          route: TransactionRoute.creditCard,
          rawData: rawData,
          tarjetaMatch: tarjeta,
        );
      }
      // Credito pero sin tarjeta registrada → gasto simple
      return ClassifiedTransaction(route: TransactionRoute.simpleExpense, rawData: rawData);
    }

    // 3. Tipo desconocido → preguntar al usuario
    return ClassifiedTransaction(route: TransactionRoute.unknown, rawData: rawData);
  }

  /// Busca en la base de datos una tarjeta cuyo banco coincida con la app que genero la notificacion.
  static Future<TarjetaCredito?> _findMatchingCard(String packageName) async {
    try {
      final bancoKeyword = _packageToBanco[packageName];
      final tarjetas = await DatabaseService.instance.query(
        "SELECT * FROM tarjetas_credito WHERE activa = 1"
      );
      if (tarjetas.isEmpty) return null;

      for (final row in tarjetas) {
        final banco = (row['banco'] as String? ?? '').toLowerCase();
        if (bancoKeyword != null && banco.contains(bancoKeyword)) {
          return TarjetaCredito.fromMap(row);
        }
      }

      // Si no hay keyword especifica (Google Pay) → retornar null para que el usuario elija
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Sugiere una categoria basada en el nombre del comercio.
  /// IDs según el orden de la semilla de `categorias_gasto` en DatabaseService:
  /// 1 Vivienda · 2 Alimentación · 3 Transporte · 4 Educación · 5 Entretenimiento
  /// · 6 Salud · 7 Otros. (Antes los números no coincidían: lo desconocido caía en
  /// Alimentación, el súper en Vivienda y Netflix en Educación.)
  static const catVivienda = 1, catAlimentacion = 2, catTransporte = 3, catEducacion = 4,
      catEntretenimiento = 5, catSalud = 6, catOtros = 7;

  static int suggestCategoryId(String comercio) {
    final c = comercio.toLowerCase();
    if (_matchesAny(c, ['universi', 'corporacion universitaria', 'colegio', 'matricula', 'ibero', 'sena', 'curso', 'academia', 'udemy', 'platzi', 'icetex'])) return catEducacion;
    if (_matchesAny(c, ['supermercado', 'exito', 'carulla', 'jumbo', 'olimpica', 'mercado', 'lider', 'd1', 'ara', 'metro', 'oxxo', 'isimo', 'tienda', 'minimercado', 'fruver'])) return catAlimentacion;
    if (_matchesAny(c, ['restaurante', 'mcdonald', 'burger', 'pizza', 'subway', 'crepes', 'cafe', 'panaderia', 'rappi', 'comida', 'almuerzo'])) return catAlimentacion;
    if (_matchesAny(c, ['netflix', 'spotify', 'youtube', 'amazon', 'disney', 'hbo', 'streaming', 'cine', 'steam', 'playstation'])) return catEntretenimiento;
    if (_matchesAny(c, ['uber', 'cabify', 'didi', 'indriver', 'taxi', 'transporte', 'pasaje', 'bus', 'transmetro', 'sitp', 'gasolina', 'combustible', 'peaje'])) return catTransporte;
    if (_matchesAny(c, ['farmacia', 'drogueria', 'salud', 'clinica', 'medico', 'hospital', 'eps', 'odontolog'])) return catSalud;
    if (_matchesAny(c, ['arriendo', 'arrendamiento', 'internet', 'energia', 'acueducto', 'gases del caribe', 'gas natural', 'claro', 'tigo', 'wom', 'movistar', 'administracion'])) return catVivienda;
    return catOtros;
  }

  /// Las palabras clave cortas (como 'ara' o 'd1') deben coincidir como
  /// palabra completa; si no, 'ara' encajaba dentro de "Zara" y la compra se
  /// clasificaba como Alimentación.
  static bool _matchesAny(String text, List<String> keywords) {
    return keywords.any((k) {
      if (k.length > 3) return text.contains(k);
      return RegExp('(^|[^a-z0-9])${RegExp.escape(k)}(\$|[^a-z0-9])').hasMatch(text);
    });
  }
}
