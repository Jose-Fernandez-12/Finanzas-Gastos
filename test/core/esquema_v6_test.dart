import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:gastos_e_ingresos/core/database_service.dart';
import 'package:gastos_e_ingresos/core/formatters.dart';
import 'package:gastos_e_ingresos/core/local_repository.dart';
import 'package:gastos_e_ingresos/core/resumen_mensual.dart';
import 'package:gastos_e_ingresos/providers/analytics_tablero_provider.dart';
import 'package:gastos_e_ingresos/providers/flujo_caja_provider.dart';
import 'package:gastos_e_ingresos/providers/presupuesto_provider.dart';

/// Base real recién creada: comprueba el SQL nuevo (sobres, flujo, analíticas).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  final db = DatabaseService.instance;
  final mes = mesActual();
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('esquema_v6');
    db.documentsDirectoryProvider = () async => dir;
  });
  tearDown(() async {
    await db.cerrar();
    await dir.delete(recursive: true);
  });

  Future<int> gasto(double monto, int categoria, {int? sobre, int? extra, String nombre = 'g'}) async {
    await LocalRepository.instance.createGastoFijo({
      'nombre': nombre, 'monto': monto, 'categoria_id': categoria, 'es_fijo': 0, 'dia_pago': 1,
      'mes_referencia': mes, 'sobre_id': sobre, 'extraordinario': extra,
    });
    return (await db.query('SELECT MAX(id) AS id FROM gastos_fijos')).first['id'] as int;
  }

  Future<double> gastado(int sobreId) async {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final sub = c.listen(presupuestoProvider(mes), (_, _) {});
    final r = await c.read(presupuestoProvider(mes).future);
    sub.close();
    return r.sobres.firstWhere((s) => s.id == sobreId).gastado;
  }

  test('los gastos descuentan del sobre de su categoría', () async {
    Future<int> sobre(int? cat) => db.insert('presupuesto_sobres', {
          'nombre_sobre': 's', 'icono': 'x', 'color': '#fff', 'monto_asignado': 100, 'mes_referencia': mes, 'categoria_id': cat,
        });
    final a = await sobre(2);
    final repetido = await sobre(2);
    final manual = await sobre(null);
    await gasto(10, 2);
    await gasto(20, 3); // otra categoría
    await gasto(40, 2, sobre: 0); // «ningún sobre»
    await gasto(80, 2, sobre: manual); // asignado a mano: no cuenta dos veces
    await gasto(5, 2, sobre: 999); // sobre que no es de este mes
    expect(await gastado(a), 15);
    expect(await gastado(repetido), 0);
    expect(await gastado(manual), 80);
  });

  test('el presupuesto reparte el saldo de las cuentas, sin restar dos veces lo gastado', () async {
    for (final c in await db.query('SELECT id FROM cuentas')) {
      await db.update('cuentas', {'activa': 0}, where: 'id = ?', whereArgs: [c['id']]);
    }
    await db.insert('cuentas', {'nombre': 'A', 'banco_clave': 'a', 'tipo': 'debito', 'saldo_inicial': 1000, 'color': '#fff'});
    await db.insert('presupuesto_sobres',
        {'nombre_sobre': 's', 'icono': 'x', 'color': '#fff', 'monto_asignado': 300, 'mes_referencia': mes, 'categoria_id': 2});
    await gasto(100, 2); // ya salió de la cuenta: quedan 200 reservados
    Future<PresupuestoState> leer() async {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      return c.read(presupuestoProvider(mes).future);
    }

    var e = await leer();
    expect((e.disponible, e.reservado, e.sinAsignar), (1000, 200, 800));

    // Un fijo sin pagar sigue en la cuenta: no libera dinero.
    final id = await gasto(50, 2);
    await db.update('gastos_fijos', {'es_fijo': 1, 'fecha_ultimo_pago': null}, where: 'id = ?', whereArgs: [id]);
    expect((await leer()).sinAsignar, 800);
    await db.update('gastos_fijos', {'fecha_ultimo_pago': '$mes-15'}, where: 'id = ?', whereArgs: [id]);
    expect((await leer()).reservado, 150);
  });

  test('editar un gasto conserva mes, notas y sobre', () async {
    final id = await gasto(10, 2, sobre: 7);
    await db.update('gastos_fijos', {'mes_referencia': '2026-01', 'notas': 'nota'}, where: 'id = ?', whereArgs: [id]);
    await LocalRepository.instance
        .updateGastoFijo(id, {'nombre': 'n', 'monto': 12.0, 'categoria_id': 2, 'es_fijo': 0, 'dia_pago': 1});
    final g = (await db.query('SELECT * FROM gastos_fijos WHERE id = ?', [id])).first;
    expect((g['monto'], g['mes_referencia'], g['notas'], g['sobre_id']), (12.0, '2026-01', 'nota', 7));
  });

  test('extraordinario cuenta en el total y se informa aparte', () async {
    await gasto(10, 2);
    await gasto(90, 3, extra: 1);
    final c = await ResumenMensual.instance.capacidad(mes);
    expect(c['total_gastos_fijos'], 100);
    expect(c['gastos_extraordinarios'], 90);
  });

  test('analíticas y flujo de caja se calculan con la nómina guardada', () async {
    await gasto(10, 2);
    await IngresosEsperadosDao.guardarNomina(1000, [15, 30]);
    final c = ProviderContainer();
    addTearDown(c.dispose);
    c.listen(flujoCajaProvider, (_, _) {});
    c.listen(analiticaTableroProvider(mes), (_, _) {});
    final f = await c.read(flujoCajaProvider.future);
    expect(f.nomina.map((n) => n.dia), [15, 30]);
    expect(f.eventos.length, inInclusiveRange(3, 5));
    final a = await c.read(analiticaTableroProvider(mes).future);
    expect(a.historia.length, 1);
    expect(a.mes.gastos, 10);
  });
}
