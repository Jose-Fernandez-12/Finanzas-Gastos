import 'package:flutter_test/flutter_test.dart';
import 'package:gastos_e_ingresos/core/filtro_movimientos.dart';
import 'package:gastos_e_ingresos/core/flujo_caja.dart';
import 'package:gastos_e_ingresos/core/plan_meta.dart';
import 'package:gastos_e_ingresos/core/reglas_mes.dart';

void main() {
  group('gastos extraordinarios', () {
    bool extra({int? marca, bool fijo = false, double monto = 50, int n = 10}) =>
        esGastoExtraordinario(marca: marca, esFijo: fijo, monto: monto, totalMes: 100, cantidadMes: n);

    test('la marca del usuario manda', () {
      expect(extra(marca: 0), isFalse);
      expect(extra(marca: 1, monto: 1, n: 1), isTrue);
    });
    test('automático: puntual y 25 % o más del mes', () {
      expect(extra(monto: 25), isTrue);
      expect(extra(monto: 24), isFalse);
      expect(extra(fijo: true), isFalse);
      expect(extra(n: 4), isFalse);
    });
  });

  group('filtro de movimientos', () {
    test('reconoce pagos rechazados', () {
      for (final t in [
        'Faltan fondos para pagar en Rappi',
        'Tu compra fue rechazada',
        'Saldo insuficiente',
        'No pudimos procesar tu pago',
      ]) {
        expect(FiltroMovimientos.esPagoRechazado(t), isTrue, reason: t);
      }
    });
    test('no toca los pagos correctos', () {
      for (final t in ['Pagaste \$20.000 en Rappi', 'Compra aprobada en D1', 'Tu transferencia fue exitosa']) {
        expect(FiltroMovimientos.esPagoRechazado(t), isFalse, reason: t);
      }
    });
    test('repetidos: mismo comercio y monto en minutos, solo automáticos', () {
      Map<String, dynamic> g(int id, String hora, {String notas = 'Auto-detectado', String nombre = 'D1'}) =>
          {'id': id, 'nombre': nombre, 'monto': 100, 'notas': notas, 'creado_en': '2026-12-01 $hora'};
      List<int> ids(List<Map<String, dynamic>> l, [Set<int> r = const {}]) =>
          [for (final s in FiltroMovimientos.sospechosos(l, revisados: r)) s.id];
      expect(ids([g(1, '10:00:00'), g(2, '10:01:00')]), [2]);
      expect(ids([g(1, '10:00:00'), g(2, '10:01:00')], {2}), isEmpty);
      expect(ids([g(1, '10:00:00'), g(2, '12:00:00')]), isEmpty);
      expect(ids([g(1, '10:00:00'), g(2, '10:01:00', notas: '')]), isEmpty);
    });
  });

  group('plan de una meta', () {
    final hoy = DateTime(2026, 12, 27);
    test('1.100.000 para el 1 de junio por quincenas', () {
      expect(PlanMeta.aportesHasta(DateTime(2027, 6, 1), 'Quincenal', hoy), 11);
      expect(
        PlanMeta.cuotaNecesaria(faltan: 1100000, fechaMeta: DateTime(2027, 6, 1), frecuencia: 'Quincenal', hoy: hoy),
        100000,
      );
    });
    test('los meses tienen en cuenta la frecuencia', () {
      expect(PlanMeta.meses(faltan: 1200000, cuota: 200000, frecuencia: 'Quincenal'), 3);
      expect(PlanMeta.meses(faltan: 1200000, cuota: 200000, frecuencia: 'Mensual'), 6);
      expect(PlanMeta.meses(faltan: 0, cuota: 400000, frecuencia: 'Mensual'), 0);
    });
    test('fecha pasada: falta todo de una vez', () {
      expect(PlanMeta.cuotaNecesaria(faltan: 5000, fechaMeta: DateTime(2026, 1, 1), frecuencia: 'Mensual', hoy: hoy), 5000);
    });
  });

  group('flujo de caja', () {
    final hoy = DateTime(2026, 12, 27);
    EventoFlujo ev(DateTime f, double m) =>
        EventoFlujo(fecha: f, nombre: 'x', monto: m, tipo: m > 0 ? TipoFlujo.ingreso : TipoFlujo.cuota);

    test('dice el primer día en que falta y el mínimo', () {
      final f = calcularFlujo(saldoInicial: 100, hoy: hoy, eventos: [
        ev(DateTime(2027, 1, 1), -150),
        ev(DateTime(2027, 1, 15), 200),
        ev(DateTime(2026, 12, 1), -20), // vencido: se paga hoy
      ]);
      expect(f.dias.length, 61);
      expect(f.dias.first.saldo, 80);
      expect(f.primerFaltante!.fecha, DateTime(2027, 1, 1));
      expect(f.minimo.saldo, -70);
      expect(f.dias.last.saldo, 130);
    });
    test('el gasto diario empieza mañana', () {
      final f = calcularFlujo(saldoInicial: 100, hoy: hoy, eventos: const [], dias: 2, gastoDiario: 10);
      expect(f.dias.map((d) => d.saldo), [100, 90, 80]);
      expect(f.primerFaltante, isNull);
    });
    test('el día 30 cae en 28 en febrero', () {
      expect(fechasMensuales(30, hoy, DateTime(2027, 2, 28)),
          [DateTime(2026, 12, 30), DateTime(2027, 1, 30), DateTime(2027, 2, 28)]);
    });
    group('nómina variable', () {
      ({List<DateTime> pendientes, PagoRecibido? ultimo}) cruce(DateTime hoy, List<PagoRecibido> r,
              {List<int> dias = const [15, 30], DateTime? hasta}) =>
          cruzarNomina(dias: dias, minimo: 1200, recibidos: r, hoy: hoy, hasta: hasta ?? DateTime(2027, 1, 20));
      final previos = [(fecha: DateTime(2026, 12, 15), monto: 3000.0)];

      test('el pago real, mayor que el mínimo, reemplaza al previsto', () {
        final r = cruce(DateTime(2026, 12, 30), [...previos, (fecha: DateTime(2026, 12, 30), monto: 1500.0)]);
        expect(r.pendientes, [DateTime(2027, 1, 15)]);
        expect(r.ultimo!.monto, 1500);
      });
      test('las horas extra pagadas aparte no cuentan como la quincena', () {
        final r = cruce(DateTime(2026, 12, 29), [...previos, (fecha: DateTime(2026, 12, 29), monto: 300.0)]);
        expect(r.pendientes, [DateTime(2026, 12, 30), DateTime(2027, 1, 15)]);
      });
      test('atrasada: se sigue esperando 5 días y luego se empareja', () {
        expect(cruce(DateTime(2027, 1, 2), previos).pendientes, [DateTime(2026, 12, 30), DateTime(2027, 1, 15)]);
        expect(cruce(DateTime(2027, 1, 5), previos).pendientes, [DateTime(2027, 1, 15)]);
        final r = cruce(DateTime(2027, 1, 2), [...previos, (fecha: DateTime(2027, 1, 2), monto: 1300.0)]);
        expect(r.pendientes, [DateTime(2027, 1, 15)]);
      });
      test('un pago no cubre dos días de pago cercanos', () {
        final r = cruce(DateTime(2026, 12, 16), [(fecha: DateTime(2026, 12, 15), monto: 1300.0)],
            dias: [10, 20], hasta: DateTime(2026, 12, 31));
        expect(r.pendientes, [DateTime(2026, 12, 20)]);
      });
    });
  });
}
