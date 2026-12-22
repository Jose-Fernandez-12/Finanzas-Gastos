import 'package:flutter_test/flutter_test.dart';
import 'package:gastos_e_ingresos/core/analitica_tablero.dart';

void main() {
  group('resumen del mes', () {
    test('liquidez y endeudamiento', () {
      const r = ResumenMes(mes: '2026-12', ingresos: 1000, gastos: 300, cuotas: 200, abonos: 50);
      expect(r.liquidez, 450);
      expect(r.endeudamiento, 50); // (300 + 200) / 1000 * 100
    });

    test('sin ingresos el endeudamiento es 0', () {
      const r = ResumenMes(mes: '2026-12', ingresos: 0, gastos: 300, cuotas: 200);
      expect(r.endeudamiento, 0);
    });
  });

  group('puntuación de salud', () {
    test('endeudamiento 16 %, sin mora y con liquidez', () {
      expect(puntuacionSalud(endeudamiento: 16, mora: false, liquidez: 100), 91);
    });

    test('mora y liquidez negativa restan y se acota a 0..100', () {
      expect(puntuacionSalud(endeudamiento: 100, mora: true, liquidez: -1), 24); // 100 - 55 - 6 - 15
      expect(puntuacionSalud(endeudamiento: 300, mora: true, liquidez: -1), 0);
      expect(puntuacionSalud(endeudamiento: 0, mora: false, liquidez: 1), 100);
    });

    test('etiquetas por rango', () {
      expect(etiquetaSalud(85), 'Excelente');
      expect(etiquetaSalud(65), 'Buena');
      expect(etiquetaSalud(45), 'Regular');
      expect(etiquetaSalud(10), 'Débil');
    });
  });

  group('factores de salud', () {
    test('cuatro factores con sus niveles', () {
      final f = factoresSalud(
        ingresos: 1000,
        endeudamiento: 16,
        liquidez: 400,
        mora: false,
        deudaTarjetas: 500,
        cupoTotal: 1000,
      );
      expect(f.map((x) => x.nombre), ['Endeudamiento', 'Tasa de ahorro', 'Cartera en mora', 'Cupo usado']);
      expect(f[0].valor, '16%');
      expect(f[0].nivel, 'pos');
      expect(f[1].valor, '40%');
      expect(f[1].puntaje, 100); // 40 * 2.5 acotado a 100
      expect(f[2].valor, 'No');
      expect(f[3].valor, '50%');
      expect(f[3].nivel, 'warn');
    });
  });

  group('días de trabajo', () {
    test('ingreso de 3000 con gastos 300 y sin cuotas', () {
      final d = diasTrabajo(ingresos: 3000, gastos: 300, cuotas: 0, abonos: 0);
      expect(d.ingresoDiario, 100);
      expect(d.gastos, 3);
      expect(d.cuotas, 0);
      expect(d.libres, 27);
    });

    test('sin ingresos no hay días', () {
      final d = diasTrabajo(ingresos: 0, gastos: 300, cuotas: 0, abonos: 0);
      expect(d.libres, 0);
    });
  });

  group('proyección de deuda', () {
    test('sin abono se paga cada cuota; con abono la deuda grande primero', () {
      final p = proyectarDeuda(
        [const CompraAbierta(saldo: 300, cuota: 100)],
        liquidez: 200,
        extraPct: 50, // extra = 100
      );
      expect(p.base, [300, 200, 100, 0]);
      expect(p.mesesSinAbono, 3);
      expect(p.abonoMensual, 100);
      expect(p.conAbono, [300, 100, 0]);
      expect(p.mesesConAbono, 2);
    });

    test('sin compras la serie es un punto en cero', () {
      final p = proyectarDeuda(const [], liquidez: 0, extraPct: 0);
      expect(p.base, [0]);
      expect(p.mesesSinAbono, 0);
    });
  });

  test('porcentaje', () {
    expect(porcentaje(1, 4), 25);
    expect(porcentaje(1, 0), 0);
  });
}
