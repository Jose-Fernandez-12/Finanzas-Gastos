import 'package:sqflite/sqflite.dart';

import '../database_service.dart';

/// Cuentas de dinero del usuario (Bancolombia, Nequi, efectivo...) con su saldo.
/// saldo = saldo_inicial + sum(movimientos firmados). Las transferencias entre
/// cuentas propias NO son ingreso ni gasto: solo mueven saldo entre cuentas.
class CuentasDao {
  static const ingreso = 'INGRESO';
  static const gasto = 'GASTO';
  static const transferIn = 'TRANSFER_IN';
  static const transferOut = 'TRANSFER_OUT';
  static const ajuste = 'AJUSTE'; // monto con signo

  static const _packageToKey = {
    'com.nu.production': 'nu',
    'com.nequi.MobileApp': 'nequi',
    'com.nequi.mobilebanking': 'nequi',
    'co.com.bancolombia.personas.superapp': 'bancolombia',
    'com.todo1.mobile': 'bancolombia',
    'com.bancolombia.smv': 'bancolombia',
    'co.com.davivienda.mobileapp': 'davivienda',
    'com.grability.rappi': 'rappi',
  };

  static DatabaseService get _db => DatabaseService.instance;

  /// Cuentas activas con su saldo calculado.
  static Future<List<Map<String, dynamic>>> cuentasConSaldo() async {
    return _db.query('''
      SELECT c.*, c.saldo_inicial + COALESCE((
        SELECT SUM(CASE WHEN m.tipo IN ('INGRESO','TRANSFER_IN','AJUSTE') THEN m.monto ELSE -m.monto END)
        FROM movimientos_cuenta m WHERE m.cuenta_id = c.id), 0) AS saldo
      FROM cuentas c WHERE c.activa = 1 ORDER BY c.id''');
  }

  static Future<int> crearCuenta(String nombre, double saldo, {String? clave, String tipo = 'debito', String color = '#1D4ED8'}) {
    return _db.insert('cuentas', {
      'nombre': nombre,
      'banco_clave': clave ?? nombre.toLowerCase().trim(),
      'tipo': tipo,
      'saldo_inicial': saldo,
      'color': color,
    });
  }

  static Future<void> archivarCuenta(int id) =>
      _db.update('cuentas', {'activa': 0}, where: 'id = ?', whereArgs: [id]);

  /// Cuenta sugerida según la app que generó la notificación.
  static Future<int?> cuentaPorPaquete(String? pkg) async {
    final key = _packageToKey[pkg ?? ''];
    if (key == null) return null;
    final r = await _db.query('SELECT id FROM cuentas WHERE activa = 1 AND banco_clave = ? LIMIT 1', [key]);
    return r.isEmpty ? null : r.first['id'] as int;
  }

  static String _ahora() => DateTime.now().toIso8601String();

  static Future<int> registrarMovimiento({
    required int cuentaId,
    required String tipo,
    required double monto,
    String? descripcion,
    String origen = 'manual',
    String? refTabla,
    int? refId,
  }) {
    return _db.insert('movimientos_cuenta', {
      'cuenta_id': cuentaId, 'tipo': tipo, 'monto': monto, 'descripcion': descripcion,
      'fecha': _ahora(), 'origen': origen, 'ref_tabla': refTabla, 'ref_id': refId,
    });
  }

  /// Cuenta a la que está asociado un ingreso (aunque esté archivada), o null.
  static Future<Map<String, dynamic>?> cuentaDeIngreso(int ingresoId) {
    return _db.getOne('''
      SELECT c.* FROM movimientos_cuenta m JOIN cuentas c ON c.id = m.cuenta_id
      WHERE m.ref_tabla = 'ingresos' AND m.ref_id = ? LIMIT 1''', [ingresoId]);
  }

  /// Deja el saldo de acuerdo con el ingreso: crea, corrige o quita (si
  /// [cuentaId] es null) su único movimiento. Recibe la transacción que guarda
  /// el ingreso para que nunca quede uno sin el otro.
  static Future<void> sincronizarIngreso(
    DatabaseExecutor txn,
    int ingresoId, {
    required int? cuentaId,
    required double monto,
    required String fecha,
    String? descripcion,
  }) async {
    const filtro = "ref_tabla = 'ingresos' AND ref_id = ?";
    if (cuentaId == null) {
      await txn.delete('movimientos_cuenta', where: filtro, whereArgs: [ingresoId]);
      return;
    }
    final previos = await txn.query('movimientos_cuenta', where: filtro, whereArgs: [ingresoId], limit: 1);
    // `movimientos_cuenta.fecha` lleva hora y el ingreso solo día: se conserva la
    // hora ya guardada y, si el ingreso es de otro día, se usa el mediodía.
    final ahora = _ahora();
    final previa = previos.isEmpty ? ahora : previos.first['fecha'] as String;
    final dia = DateTime.tryParse(fecha);
    final fechaMov = dia == null || previa.startsWith(fecha)
        ? previa
        : ahora.startsWith(fecha)
            ? ahora
            : DateTime(dia.year, dia.month, dia.day, 12).toIso8601String();
    final valores = {'cuenta_id': cuentaId, 'monto': monto, 'descripcion': descripcion, 'fecha': fechaMov};
    if (previos.isEmpty) {
      await txn.insert('movimientos_cuenta',
          {...valores, 'tipo': ingreso, 'origen': 'manual', 'ref_tabla': 'ingresos', 'ref_id': ingresoId});
    } else {
      await txn.update('movimientos_cuenta', valores, where: 'id = ?', whereArgs: [previos.first['id']]);
    }
  }

  static Future<List<Map<String, dynamic>>> movimientos(int cuentaId, {int limite = 100}) {
    return _db.query(
      'SELECT * FROM movimientos_cuenta WHERE cuenta_id = ? ORDER BY fecha DESC, id DESC LIMIT ?',
      [cuentaId, limite]);
  }

  /// Fija el saldo real: registra un AJUSTE por la diferencia.
  static Future<void> corregirSaldo(int cuentaId, double saldoReal) async {
    final c = (await cuentasConSaldo()).firstWhere((e) => e['id'] == cuentaId);
    final diff = saldoReal - (c['saldo'] as num).toDouble();
    if (diff.abs() < 0.005) return;
    await registrarMovimiento(cuentaId: cuentaId, tipo: ajuste, monto: diff, descripcion: 'Corrección de saldo');
  }

  /// Transferencia manual entre dos cuentas propias.
  static Future<void> transferir(int origen, int destino, double monto, {String? nota}) async {
    final out = await registrarMovimiento(cuentaId: origen, tipo: transferOut, monto: monto, descripcion: nota ?? 'Transferencia');
    final inn = await registrarMovimiento(cuentaId: destino, tipo: transferIn, monto: monto, descripcion: nota ?? 'Transferencia');
    await _db.update('movimientos_cuenta', {'par_id': inn}, where: 'id = ?', whereArgs: [out]);
    await _db.update('movimientos_cuenta', {'par_id': out}, where: 'id = ?', whereArgs: [inn]);
  }

  /// Gasto/ingreso auto-detectado con el mismo monto en las últimas horas: probablemente
  /// la misma compra avisada por dos vías (SMS del banco y Google Pay).
  static Future<Map<String, dynamic>?> buscarDuplicadoAuto({
    required bool esIngreso,
    required double monto,
    int ventanaHoras = 3,
  }) async {
    final tabla = esIngreso ? 'ingresos' : 'gastos_fijos';
    final nombre = esIngreso ? 'descripcion' : 'nombre';
    final r = await _db.query('''
      SELECT id, $nombre AS nombre, monto, notas, creado_en FROM $tabla
      WHERE notas LIKE 'Auto-detectado%' AND ABS(monto - ?) < 0.5
        AND creado_en >= datetime('now', ?)
      ORDER BY id DESC LIMIT 1''', [monto, '-$ventanaHoras hours']);
    return r.isEmpty ? null : r.first;
  }

  /// Transferencia propia ya guardada en esta cuenta por el mismo monto: el aviso
  /// que llega después (el de la otra app) no es un gasto ni un ingreso nuevo.
  static Future<Map<String, dynamic>?> buscarTransferenciaHecha({
    required int? cuentaId,
    required bool entrada,
    required double monto,
    int ventanaHoras = 3,
  }) async {
    final desde = DateTime.now().subtract(Duration(hours: ventanaHoras)).toIso8601String();
    final r = await _db.query('''
      SELECT m.id, m.descripcion AS nombre, m.monto, c.nombre AS notas
      FROM movimientos_cuenta m JOIN cuentas c ON c.id = m.cuenta_id
      WHERE m.cuenta_id = ? AND m.tipo = ? AND ABS(m.monto - ?) < 1 AND m.fecha >= ?
      ORDER BY m.id DESC LIMIT 1''', [cuentaId, entrada ? transferIn : transferOut, monto, desde]);
    return r.isEmpty ? null : r.first;
  }

  /// Busca un movimiento reciente, de otra cuenta y sin emparejar, que podría ser
  /// la otra mitad de una transferencia entre cuentas propias.
  /// [nuevoEsIngreso]: el movimiento nuevo es una entrada, se busca una salida (GASTO) previa.
  static Future<Map<String, dynamic>?> buscarParTransferencia({
    required bool nuevoEsIngreso,
    required double monto,
    int? cuentaNuevaId,
    int ventanaMinutos = 60,
  }) async {
    final tipoBuscado = nuevoEsIngreso ? gasto : ingreso;
    final desde = DateTime.now().subtract(Duration(minutes: ventanaMinutos)).toIso8601String();
    final r = await _db.query('''
      SELECT m.*, c.nombre AS cuenta_nombre FROM movimientos_cuenta m JOIN cuentas c ON c.id = m.cuenta_id
      WHERE m.tipo = ? AND m.origen = 'notificacion' AND m.par_id IS NULL
        AND ABS(m.monto - ?) < 0.5 AND m.fecha >= ? AND (? IS NULL OR m.cuenta_id != ?)
      ORDER BY m.fecha DESC LIMIT 1''', [tipoBuscado, monto, desde, cuentaNuevaId, cuentaNuevaId]);
    return r.isEmpty ? null : r.first;
  }

  /// Convierte un ingreso/gasto ya guardado en transferencia: borra su registro de
  /// ingresos/gastos (no cuenta como ingreso ni gasto real) y empareja ambos lados.
  static Future<void> convertirEnTransferencia({
    required Map<String, dynamic> previo,
    required int cuentaNuevaId,
    required bool nuevoEsIngreso,
    required double monto,
    String? descripcion,
  }) async {
    final refTabla = previo['ref_tabla'] as String?;
    final refId = previo['ref_id'] as int?;
    if (refTabla != null && refId != null && (refTabla == 'ingresos' || refTabla == 'gastos_fijos')) {
      await _db.delete(refTabla, where: 'id = ?', whereArgs: [refId]);
    }
    final nuevo = await registrarMovimiento(
      cuentaId: cuentaNuevaId,
      tipo: nuevoEsIngreso ? transferIn : transferOut,
      monto: monto,
      descripcion: descripcion ?? 'Transferencia entre mis cuentas',
      origen: 'notificacion',
    );
    await _db.update('movimientos_cuenta', {
      'tipo': nuevoEsIngreso ? transferOut : transferIn,
      'ref_tabla': null, 'ref_id': null, 'par_id': nuevo,
    }, where: 'id = ?', whereArgs: [previo['id']]);
    await _db.update('movimientos_cuenta', {'par_id': previo['id']}, where: 'id = ?', whereArgs: [nuevo]);
  }
}
