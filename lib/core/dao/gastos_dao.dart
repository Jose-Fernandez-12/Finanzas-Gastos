import 'package:intl/intl.dart';
import '../../models/gasto_fijo.dart';
import '../../models/categoria.dart';
import '../database_service.dart';
import '../reglas_mes.dart';
import 'cuentas_dao.dart';

class GastosDao {
  static final GastosDao instance = GastosDao._();
  GastosDao._();

  Future<List<GastoFijo>> getGastosFijos({String? mes}) async {
    String whereClause = 'g.activo = 1 AND ${ReglasMes.gastosFijosOMes('g.')}';
    List<dynamic> args;

    if (mes == 'all') {
      whereClause = 'g.activo = 1';
      args = [];
    } else if (mes != null && mes.startsWith('year:')) {
      final year = mes.split(':')[1];
      whereClause = 'g.activo = 1 AND ((g.es_fijo = 1 AND COALESCE(g.mes_referencia, \'\') <= ?) OR g.mes_referencia LIKE ?)';
      args = ['$year-12', '$year-%'];
    } else if (mes != null && mes.startsWith('week:')) {
      final dateStr = mes.split(':')[1];
      final date = DateTime.parse(dateStr);
      final monday = date.subtract(Duration(days: date.weekday - 1));
      final sunday = monday.add(const Duration(days: 6));
      final mondayStr = '${monday.year}-${monday.month.toString().padLeft(2, '0')}-${monday.day.toString().padLeft(2, '0')}';
      final sundayStr = '${sunday.year}-${sunday.month.toString().padLeft(2, '0')}-${sunday.day.toString().padLeft(2, '0')}';
      whereClause = 'g.activo = 1 AND (g.es_fijo = 1 OR (g.fecha_ultimo_pago >= ? AND g.fecha_ultimo_pago <= ?))';
      args = [mondayStr, sundayStr];
    } else {
      final queryMes = mes ?? DateFormat('yyyy-MM').format(DateTime.now());
      args = [queryMes, queryMes];
    }

    final rows = await DatabaseService.instance.query(
      '''
      SELECT g.*, c.nombre AS categoria_nombre, c.icono AS categoria_icono, c.color AS categoria_color
      FROM gastos_fijos g
      JOIN categorias_gasto c ON g.categoria_id = c.id
      WHERE $whereClause
      ORDER BY
        CASE
          WHEN g.fecha_ultimo_pago IS NOT NULL AND strftime('%Y-%m', g.fecha_ultimo_pago) = strftime('%Y-%m', 'now') THEN 1
          ELSE 0
        END ASC,
        g.dia_pago ASC
      ''',
      args
    );
    return rows.map((e) => GastoFijo.fromMap(e)).toList();
  }

  Future<void> createGastoFijo(GastoFijo gasto) async {
    final map = gasto.toMap();
    if (map['dia_pago'] == null || map['dia_pago'] < 1 || map['dia_pago'] > 31) {
      map['dia_pago'] = DateTime.now().day;
    }
    // Al registrar un gasto, se marca como pagado hoy (el usuario lo ingresa porque ya lo pagó)
    map['fecha_ultimo_pago'] = DateTime.now().toIso8601String().split('T')[0];
    await DatabaseService.instance.insert('gastos_fijos', map);
  }

  Future<void> updateGastoFijo(int id, GastoFijo gasto) async {
    final map = gasto.toMap();
    if (map['dia_pago'] == null || map['dia_pago'] < 1 || map['dia_pago'] > 31) {
      map['dia_pago'] = DateTime.now().day;
    }
    map['actualizado_en'] = DateTime.now().toIso8601String();
    await DatabaseService.instance.update('gastos_fijos', map, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteGastoFijo(int id) async {
    await DatabaseService.instance.update('gastos_fijos', {'activo': 0}, where: 'id = ?', whereArgs: [id]);
    // El saldo de la cuenta debe volver atrás: borrar también su movimiento.
    await DatabaseService.instance.delete('movimientos_cuenta', where: "ref_tabla = 'gastos_fijos' AND ref_id = ?", whereArgs: [id]);
  }

  Future<void> pagarGastoFijo(int id, {int? cuentaId, double? montoReal}) async {
    if (montoReal != null && montoReal <= 0) {
      throw ArgumentError.value(montoReal, 'montoReal', 'Debe ser mayor que cero');
    }
    final ahora = DateTime.now().toIso8601String();
    final fecha = ahora.split('T')[0];
    await DatabaseService.instance.transaction((txn) async {
      final gasto = (await txn.query('gastos_fijos', where: 'id = ?', whereArgs: [id])).firstOrNull;
      if (gasto == null) return;
      final montoFinal = montoReal ?? (gasto['monto'] as num).toDouble();
      final valores = <String, dynamic>{
        'fecha_ultimo_pago': fecha,
        'actualizado_en': ahora,
        if (montoReal != null) 'monto': montoFinal,
      };
      await txn.update('gastos_fijos', valores, where: 'id = ?', whereArgs: [id]);
      if (cuentaId != null) {
        await CuentasDao.sincronizarGasto(
          txn,
          id,
          cuentaId: cuentaId,
          monto: montoFinal,
          fecha: fecha,
          descripcion: gasto['nombre'] as String?,
          esFijo: (gasto['es_fijo'] ?? 1) == 1,
        );
      }
    });
  }

  Future<List<Categoria>> getCategoriasGasto() async {
    final rows = await DatabaseService.instance.query('SELECT * FROM categorias_gasto WHERE activa = 1');
    return rows.map((e) => Categoria.fromMap(e)).toList();
  }
}
