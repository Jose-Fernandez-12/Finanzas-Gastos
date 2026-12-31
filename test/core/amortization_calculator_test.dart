import 'package:flutter_test/flutter_test.dart';
import 'package:gastos_e_ingresos/core/amortization_calculator.dart';

double _sum(List<Map<String, dynamic>> tabla, String campo) =>
    tabla.fold(0.0, (s, c) => s + (c[campo] as num).toDouble());

void main() {
  group('calcularCuotaFija', () {
    test('sin interés divide el capital en partes iguales', () {
      expect(AmortizationCalculator.calcularCuotaFija(1200000, 0, 12), 100000);
    });

    test('con interés usa la fórmula francesa', () {
      // 1.000.000 al 2% mensual en 12 cuotas ≈ 94.559,60
      final cuota = AmortizationCalculator.calcularCuotaFija(1000000, 0.02, 12);
      expect(cuota, closeTo(94559.60, 0.01));
    });
  });

  test('eaAMensual convierte tasa efectiva anual a mensual', () {
    // (1 + 0.2682)^(1/12) - 1 ≈ 2%
    expect(AmortizationCalculator.eaAMensual(0.268242), closeTo(0.02, 0.00001));
  });

  group('calcularPrimerPago', () {
    test('compra antes del corte paga en el mes siguiente al corte', () {
      // Corte día 20, pago día 5: compra el 10/03 → corte 20/03 → pago 05/04
      final f = AmortizationCalculator.calcularPrimerPago('2026-03-10', 20, 5);
      expect(f, DateTime(2026, 4, 5));
    });

    test('compra el mismo día del corte pasa al siguiente corte', () {
      final f = AmortizationCalculator.calcularPrimerPago('2026-03-20', 20, 5);
      expect(f, DateTime(2026, 5, 5));
    });

    test('pago posterior al corte en el mismo mes', () {
      // Corte 5, pago 25: compra 01/03 → corte 05/03 → pago 25/03
      final f = AmortizationCalculator.calcularPrimerPago('2026-03-01', 5, 25);
      expect(f, DateTime(2026, 3, 25));
    });
  });

  group('generarTablaAmortizacion', () {
    test('el capital amortizado suma exactamente el monto de la compra', () {
      final tabla = AmortizationCalculator.generarTablaAmortizacion(
          1000000, 0.025, 6, '2026-01-10', 20, 5);
      expect(tabla, hasLength(6));
      expect(_sum(tabla, 'valor_capital'), closeTo(1000000, 0.01));
      expect(tabla.last['saldo_final'], 0);
    });

    test('a una cuota no cobra interés', () {
      final tabla = AmortizationCalculator.generarTablaAmortizacion(
          250000, 0.03, 1, '2026-01-10', 20, 5);
      expect(tabla.single['valor_interes'], 0);
      expect(tabla.single['valor_cuota'], 250000);
    });

    test('las fechas avanzan mes a mes y respetan meses cortos', () {
      final tabla = AmortizationCalculator.generarTablaAmortizacion(
          300000, 0, 3, '2026-01-01', 15, 31);
      expect(tabla.map((c) => c['fecha_vencimiento']), [
        '2026-01-31',
        '2026-02-28',
        '2026-03-31',
      ]);
    });

    test('RappiCard abona capital fijo; la primera cuota sale sin interés (lista invertida)', () {
      final tabla = AmortizationCalculator.generarTablaAmortizacion(
          600000, 0.02, 6, '2026-01-10', 20, 5, 'RappiCard');
      for (final c in tabla) {
        expect(c['valor_capital'], closeTo(100000, 0.01));
      }
      expect(_sum(tabla, 'valor_capital'), closeTo(600000, 0.01));
      // La lista de intereses se invierte: el primero es 0 y el mayor queda al final.
      expect(tabla.first['valor_interes'], 0);
    });
  });

  group('calcularAhorroAnticipo', () {
    final cuotas = [
      {'valor_capital': 100.0, 'valor_interes': 10.0, 'valor_cuota': 110.0},
      {'valor_capital': 100.0, 'valor_interes': 8.0, 'valor_cuota': 108.0},
      {'valor_capital': 100.0, 'valor_interes': 6.0, 'valor_cuota': 106.0},
    ];

    test('paga solo capital y ahorra los intereses', () {
      final r = AmortizationCalculator.calcularAhorroAnticipo(cuotas, 2);
      expect(r['cantidad'], 2);
      expect(r['totalPagar'], 200.0);
      expect(r['interesAhorrado'], 18.0);
      expect(r['totalOriginal'], 218.0);
    });

    test('no pasa del número de cuotas pendientes', () {
      expect(AmortizationCalculator.calcularAhorroAnticipo(cuotas, 10)['cantidad'], 3);
    });

    test('lista vacía o cantidad cero devuelve ceros', () {
      expect(AmortizationCalculator.calcularAhorroAnticipo([], 2)['totalPagar'], 0.0);
      expect(AmortizationCalculator.calcularAhorroAnticipo(cuotas, 0)['cantidad'], 0);
    });
  });

  group('simularAbonoCascadaTarjeta', () {
    final cuotas = [
      {'valor_capital': 100.0, 'valor_interes': 10.0},
      {'valor_capital': 100.0, 'valor_interes': 5.0},
    ];

    test('cubre cuotas completas y deja una parcial', () {
      final r = AmortizationCalculator.simularAbonoCascadaTarjeta(
          cuotasPendientes: cuotas, montoAbono: 150);
      expect((r['cuotasPagadas'] as List), hasLength(1));
      expect((r['cuotaParcial'] as Map)['abonoCapital'], 50.0);
      expect(r['capitalAmortizado'], 150.0);
      expect(r['interesAhorrado'], 10.0);
      expect(r['excedenteCupo'], 0.0);
      expect(r['totalCuotasImpactadas'], 2);
    });

    test('la cuota que vence este mes paga su interés', () {
      final r = AmortizationCalculator.simularAbonoCascadaTarjeta(
        cuotasPendientes: [
          {...cuotas[0], 'fecha_vencimiento': '2026-05-04'},
          {...cuotas[1], 'fecha_vencimiento': '2026-06-04'},
        ],
        montoAbono: 110,
        mesActual: '2026-05',
      );
      expect((r['capitalAmortizado'], r['interesAhorrado'], r['excedenteCupo']), (100.0, 0.0, 0.0));
      expect((r['cuotasPagadas'] as List), hasLength(1));
    });

    test('el sobrante después de pagar todo va a excedente de cupo', () {
      final r = AmortizationCalculator.simularAbonoCascadaTarjeta(
          cuotasPendientes: cuotas, montoAbono: 250);
      expect(r['excedenteCupo'], 50.0);
      expect(r['cuotaParcial'], isNull);
    });
  });
}
