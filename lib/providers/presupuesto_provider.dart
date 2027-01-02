import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'datos_version_provider.dart';
import '../core/dao/cuentas_dao.dart';
import '../core/database_service.dart';

/// Gastos que descuentan del sobre `s`: los asignados a mano y, sin asignación
/// (o si su sobre ya no es de este mes), los de la categoría del sobre. Si dos
/// sobres comparten categoría, descuenta solo el primero. `sobre_id = 0` = ninguno.
const _gastosDelSobre = '''
  g.activo = 1 AND g.nombre NOT LIKE 'Cuota TC:%' AND (
    g.sobre_id = s.id OR (
      (g.sobre_id IS NULL OR (g.sobre_id <> 0 AND g.sobre_id NOT IN
        (SELECT x.id FROM presupuesto_sobres x WHERE x.mes_referencia = s.mes_referencia)))
      AND g.categoria_id = s.categoria_id
      AND (g.mes_referencia = s.mes_referencia
        OR (g.es_fijo = 1 AND COALESCE(g.mes_referencia, '') <= s.mes_referencia))
      AND s.id = (SELECT MIN(x.id) FROM presupuesto_sobres x
        WHERE x.mes_referencia = s.mes_referencia AND x.categoria_id = s.categoria_id)))''';

const _sobresConGastado = '''
  SELECT s.*, c.nombre AS categoria_nombre,
    COALESCE((SELECT SUM(monto) FROM presupuesto_sobre_gastos WHERE sobre_id = s.id), 0) +
    COALESCE((SELECT SUM(g.monto) FROM gastos_fijos g WHERE $_gastosDelSobre), 0) AS gastado_calculado,
    COALESCE((SELECT SUM(g.monto) FROM gastos_fijos g WHERE g.es_fijo = 1
      AND substr(COALESCE(g.fecha_ultimo_pago, ''), 1, 7) <> s.mes_referencia AND $_gastosDelSobre), 0) AS por_pagar
  FROM presupuesto_sobres s
  LEFT JOIN categorias_gasto c ON c.id = s.categoria_id
  WHERE s.mes_referencia = ?
  ORDER BY s.id''';

class Sobre {
  final int? id;
  final String nombre;
  final double montoAsignado;
  final double gastado;
  final String color;
  final String icono;
  final String mesReferencia;

  /// Los gastos de esta categoría descuentan solos (null: solo a mano).
  final int? categoriaId;
  final String? categoriaNombre;

  /// Parte de [gastado] que son gastos fijos sin pagar: ese dinero sigue en las cuentas.
  final double porPagar;

  double get disponible => montoAsignado - gastado;

  /// Dinero de las cuentas apartado para este sobre. Lo ya pagado salió de la
  /// cuenta, así que no se descuenta otra vez.
  double get reservado => (montoAsignado - (gastado - porPagar)).clamp(0.0, double.infinity).toDouble();
  double get porcentajeUsado => montoAsignado > 0 ? (gastado / montoAsignado).clamp(0.0, 1.0) : 0.0;

  const Sobre({
    this.id,
    required this.nombre,
    this.montoAsignado = 0,
    this.gastado = 0,
    this.color = '#4F46E5',
    this.icono = 'account_balance_wallet',
    required this.mesReferencia,
    this.categoriaId,
    this.categoriaNombre,
    this.porPagar = 0,
  });

  factory Sobre.fromMap(Map<String, dynamic> m) => Sobre(
    id: m['id'] as int?,
    nombre: m['nombre_sobre'] as String,
    montoAsignado: (m['monto_asignado'] as num?)?.toDouble() ?? 0,
    gastado: (m['gastado_calculado'] as num?)?.toDouble() ?? (m['gastado'] as num?)?.toDouble() ?? 0,
    color: m['color'] as String? ?? '#4F46E5',
    icono: m['icono'] as String? ?? 'account_balance_wallet',
    mesReferencia: m['mes_referencia'] as String,
    categoriaId: m['categoria_id'] as int?,
    categoriaNombre: m['categoria_nombre'] as String?,
    porPagar: (m['por_pagar'] as num?)?.toDouble() ?? 0,
  );

  Map<String, dynamic> toMap() => {
    'nombre_sobre': nombre,
    'monto_asignado': montoAsignado,
    'gastado': gastado,
    'color': color,
    'icono': icono,
    'mes_referencia': mesReferencia,
    'categoria_id': categoriaId,
    'actualizado_en': DateTime.now().toIso8601String(),
  };
}

class PresupuestoState {
  /// Cuentas de débito, billeteras y efectivo con su saldo actual.
  final List<({String nombre, double saldo})> cuentas;
  final List<Sobre> sobres;

  /// Lo que hay hoy en las cuentas: es lo que se reparte.
  double get disponible => cuentas.fold(0, (a, c) => a + c.saldo);
  double get reservado => sobres.fold(0, (a, s) => a + s.reservado);
  double get sinAsignar => disponible - reservado;
  bool get cuadrado => sinAsignar.abs() < 1; // Margen de $1 por redondeo

  const PresupuestoState({
    required this.cuentas,
    required this.sobres,
  });
}

class SobreGasto {
  final int? id;
  final int sobreId;
  final double monto;
  final String concepto;
  final String fecha;
  final String origen; // 'directo' o 'gasto_fijo'

  const SobreGasto({
    this.id,
    required this.sobreId,
    required this.monto,
    required this.concepto,
    required this.fecha,
    this.origen = 'directo',
  });

  factory SobreGasto.fromMap(Map<String, dynamic> m) => SobreGasto(
    id: m['id'] as int?,
    sobreId: m['sobre_id'] as int,
    monto: (m['monto'] as num).toDouble(),
    concepto: m['concepto'] as String? ?? 'Gasto',
    fecha: m['fecha'] as String? ?? '',
    origen: m['origen'] as String? ?? 'directo',
  );
}

final presupuestoProvider = FutureProvider.family<PresupuestoState, String>((ref, mes) async {
  ref.watch(datosVersionProvider);
  final db = DatabaseService.instance;

  // Obtener sobres del mes con total gastado calculado dinámicamente
  final rows = await db.query(_sobresConGastado, [mes]);
  final sobres = rows.map((r) => Sobre.fromMap(r)).toList();
  final cuentas = await CuentasDao.cuentasConSaldo();

  return PresupuestoState(
    cuentas: [for (final c in cuentas) (nombre: '${c['nombre']}', saldo: (c['saldo'] as num).toDouble())],
    sobres: sobres,
  );
});

final contarSobresMesProvider = FutureProvider.family<int, String>((ref, mes) async {
  ref.watch(datosVersionProvider);
  return SobresRepository.contarSobresMes(mes);
});

/// Helper functions para CRUD de sobres
class SobresRepository {
  static final _db = DatabaseService.instance;

  static Future<int> crear(Sobre sobre) async {
    return await _db.insert('presupuesto_sobres', sobre.toMap());
  }

  static Future<void> actualizar(int id, {double? montoAsignado, double? gastado, String? nombre, String? color,
      bool cambiarCategoria = false, int? categoriaId}) async {
    final updates = <String, dynamic>{
      'actualizado_en': DateTime.now().toIso8601String(),
    };
    if (montoAsignado != null) updates['monto_asignado'] = montoAsignado;
    if (gastado != null) updates['gastado'] = gastado;
    if (nombre != null) updates['nombre_sobre'] = nombre;
    if (color != null) updates['color'] = color;
    if (cambiarCategoria) updates['categoria_id'] = categoriaId;

    await _db.update('presupuesto_sobres', updates, where: 'id = ?', whereArgs: [id]);
  }

  static Future<void> eliminar(int id) async {
    await _db.delete('presupuesto_sobres', where: 'id = ?', whereArgs: [id]);
  }

  static Future<void> registrarGastoDirecto(int sobreId, double monto, String concepto) async {
    await _db.insert('presupuesto_sobre_gastos', {
      'sobre_id': sobreId,
      'monto': monto,
      'concepto': concepto,
      'fecha': DateTime.now().toIso8601String(),
    });
  }

  static Future<List<SobreGasto>> obtenerHistorialSobre(int sobreId) async {
    final rowsDirectos = await _db.query('''
      SELECT id, sobre_id, monto, concepto, fecha, 'directo' as origen
      FROM presupuesto_sobre_gastos
      WHERE sobre_id = ?
    ''', [sobreId]);

    final rowsFijos = await _db.query('''
      SELECT g.id, s.id AS sobre_id, g.monto, g.nombre AS concepto,
        COALESCE(g.fecha_ultimo_pago, g.creado_en) AS fecha, 'gasto_fijo' AS origen
      FROM presupuesto_sobres s JOIN gastos_fijos g ON ($_gastosDelSobre)
      WHERE s.id = ?
    ''', [sobreId]);

    final list = <SobreGasto>[];
    for (var r in rowsDirectos) { list.add(SobreGasto.fromMap(r)); }
    for (var r in rowsFijos) { list.add(SobreGasto.fromMap(r)); }
    list.sort((a, b) => b.fecha.compareTo(a.fecha));
    return list;
  }

  static Future<void> eliminarGastoDirecto(int id) async {
    await _db.delete('presupuesto_sobre_gastos', where: 'id = ?', whereArgs: [id]);
  }

  static Future<List<Sobre>> obtenerSobresDelMes(String mes) async {
    final rows = await _db.query(_sobresConGastado, [mes]);
    return rows.map((r) => Sobre.fromMap(r)).toList();
  }

  /// Devuelve el mes anterior en formato `'yyyy-MM'` (p. ej. `'2027-01'` → `'2026-12'`).
  static String mesAnteriorDe(String mes) {
    final partes = mes.split('-');
    final year = int.parse(partes[0]);
    final month = int.parse(partes[1]);
    if (month <= 1) return '${year - 1}-12';
    return '$year-${(month - 1).toString().padLeft(2, '0')}';
  }

  /// Cantidad de sobres registrados en [mes] (`'yyyy-MM'`).
  static Future<int> contarSobresMes(String mes) async {
    final row = await _db.getOne(
      'SELECT COUNT(*) AS total FROM presupuesto_sobres WHERE mes_referencia = ?',
      [mes],
    );
    return (row?['total'] as num?)?.toInt() ?? 0;
  }

  /// Copia los sobres del mes anterior hacia [mesDestino] conservando `categoria_id`,
  /// `color` e `icono`. Si [conRollover] es true, suma el saldo positivo restante
  /// (`disponible > 0`) al `monto_asignado` del nuevo sobre. Nunca sobrescribe
  /// sobres cuyo nombre ya exista en [mesDestino]. Devuelve cuántos sobres se crearon.
  static Future<int> clonarDeMesAnterior(String mesDestino, {bool conRollover = false}) async {
    final mesOrigen = mesAnteriorDe(mesDestino);
    final previos = await obtenerSobresDelMes(mesOrigen);
    if (previos.isEmpty) return 0;

    final ahora = DateTime.now().toIso8601String();
    String norm(String s) => s.trim().toLowerCase();

    return _db.transaction((txn) async {
      final existentesRows = await txn.query(
        'presupuesto_sobres',
        columns: ['nombre_sobre'],
        where: 'mes_referencia = ?',
        whereArgs: [mesDestino],
      );
      final existentes = {
        for (final r in existentesRows) norm('${r['nombre_sobre'] ?? ''}'),
      };

      var copiados = 0;
      for (final s in previos) {
        final clave = norm(s.nombre);
        if (existentes.contains(clave)) continue;
        final rollover = conRollover && s.disponible > 0 ? s.disponible : 0.0;
        await txn.insert('presupuesto_sobres', {
          'nombre_sobre': s.nombre,
          'monto_asignado': s.montoAsignado + rollover,
          'gastado': 0.0,
          'color': s.color,
          'icono': s.icono,
          'mes_referencia': mesDestino,
          'categoria_id': s.categoriaId,
          'actualizado_en': ahora,
        });
        existentes.add(clave);
        copiados++;
      }
      return copiados;
    });
  }
}

