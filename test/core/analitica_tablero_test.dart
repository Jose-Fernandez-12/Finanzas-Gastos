import 'package:flutter_test/flutter_test.dart';
import 'package:gastos_e_ingresos/core/analitica_tablero.dart';

void main() {
  test('resumen del mes: liquidez y habituales', () {
    const r = ResumenMes(mes: '2026-12', ingresos: 1000, gastos: 300, cuotas: 200, extraordinarios: 100);
    expect(r.liquidez, 500);
    expect(r.habituales, 200);
  });

  test('los meses sin datos del principio no cuentan', () {
    ResumenMes m(String mes, double ingresos) => ResumenMes(mes: mes, ingresos: ingresos, gastos: 0, cuotas: 0);
    expect(desdePrimerDato([m('2026-10', 0), m('2026-11', 5), m('2026-12', 0)]).map((x) => x.mes), ['2026-11', '2026-12']);
    expect(desdePrimerDato([m('2026-10', 0)]), isEmpty);
  });

  test('días de trabajo', () {
    final d = diasTrabajo(ingresos: 3000, gastos: 300, cuotas: 0);
    expect((d.ingresoDiario, d.gastos, d.cuotas, d.libres), (100, 3, 0, 27));
    expect(diasTrabajo(ingresos: 0, gastos: 300, cuotas: 0).libres, 0);
  });

  group('proyección de deuda', () {
    const capital = {'2027-01': 300.0, '2027-02': 200.0, '2027-03': 100.0};

    test('sin abono sigue el calendario de cuotas', () {
      final p = proyectarDeuda(capital, mesActual: '2026-12');
      expect(p.base, [600, 300, 100, 0]);
      expect(p.mesesSinAbono, 3); // marzo de 2027
      expect(p.mesesConAbono, 3);
    });

    test('con abono termina antes y nunca baja de cero', () {
      final p = proyectarDeuda(capital, mesActual: '2026-12', abono: 100);
      expect(p.conAbono, [600, 200, 0]);
      expect(p.mesesConAbono, 2);
    });

    test('sin deuda es un punto en cero', () {
      expect(proyectarDeuda(const {}, mesActual: '2026-12').base, [0]);
    });
  });

  test('agrupa por categoría de mayor a menor', () {
    final c = CategoriaGasto.agrupar([
      {'categoria_nombre': 'A', 'monto': 1},
      {'categoria_nombre': 'B', 'monto': 5},
      {'categoria_nombre': 'A', 'monto': 2},
    ]);
    expect(c.map((x) => (x.nombre, x.valor)), [('B', 5), ('A', 3)]);
  });

  test('porcentaje', () {
    expect(porcentaje(1, 4), 25);
    expect(porcentaje(1, 0), 0);
  });
}
