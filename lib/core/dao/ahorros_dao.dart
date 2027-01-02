import '../../models/bolsillo_ahorro.dart';
import '../database_service.dart';

class AhorrosDao {
  static final AhorrosDao instance = AhorrosDao._();
  AhorrosDao._();

  Future<List<BolsilloAhorro>> getAhorros() async {
    final rows = await DatabaseService.instance.query('SELECT * FROM bolsillos_ahorro WHERE activo = 1 ORDER BY id DESC');
    return rows.map((e) => BolsilloAhorro.fromMap(e)).toList();
  }

  Future<void> createAhorro(BolsilloAhorro ahorro) async {
    await DatabaseService.instance.insert('bolsillos_ahorro', ahorro.toMap());
  }

  Future<void> updateAhorro(int id, BolsilloAhorro ahorro) async {
    final map = ahorro.toMap();
    map['actualizado_en'] = DateTime.now().toIso8601String();
    await DatabaseService.instance.update('bolsillos_ahorro', map, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteAhorro(int id) async {
    await DatabaseService.instance.update('bolsillos_ahorro', {'activo': 0}, where: 'id = ?', whereArgs: [id]);
  }

  /// Total apartado (`SUM(monto_actual)`) en cajitas activas vinculadas a cada
  /// cuenta bancaria/billetera.
  Future<Map<int, double>> apartadoPorCuenta() async {
    final rows = await DatabaseService.instance.query(
      'SELECT cuenta_id, COALESCE(SUM(monto_actual), 0) AS total '
      'FROM bolsillos_ahorro '
      'WHERE activo = 1 AND cuenta_id IS NOT NULL '
      'GROUP BY cuenta_id',
    );
    return {
      for (final r in rows)
        (r['cuenta_id'] as num).toInt(): (r['total'] as num?)?.toDouble() ?? 0.0,
    };
  }

  /// Historial de aportes y retiros de un bolsillo, más recientes primero.
  Future<List<Map<String, dynamic>>> historialAportes(int bolsilloId) {
    return DatabaseService.instance.query(
      'SELECT * FROM aportes_ahorro WHERE bolsillo_id = ? ORDER BY fecha DESC, id DESC',
      [bolsilloId],
    );
  }

  /// Elimina un aporte o retiro junto con su movimiento de cuenta asociado (si
  /// existe) en una sola transacción. El trigger `trg_restar_monto_bolsillo`
  /// restaura `bolsillos_ahorro.monto_actual`.
  Future<void> deleteAporte(int aporteId) async {
    await DatabaseService.instance.transaction((txn) async {
      await txn.delete(
        'movimientos_cuenta',
        where: "ref_tabla = 'aportes_ahorro' AND ref_id = ?",
        whereArgs: [aporteId],
      );
      await txn.delete(
        'aportes_ahorro',
        where: 'id = ?',
        whereArgs: [aporteId],
      );
    });
  }
}
