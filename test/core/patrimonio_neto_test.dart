import 'package:flutter_test/flutter_test.dart';

import 'package:gastos_e_ingresos/core/patrimonio_neto.dart';

void main() {
  group('ComponentesPatrimonio', () {
    test('separa líquido neto y total con cartera', () {
      const c = ComponentesPatrimonio(
        cuentas: 2_000_000,
        ahorros: 1_500_000,
        deudaTarjetas: 800_000,
        porCobrar: 600_000,
      );
      expect(c.liquidoNeto, 2_700_000);
      expect(c.totalConCartera, 3_300_000);
      expect(c.activos, 4_100_000);
    });

    test('permite patrimonio líquido neto negativo cuando deuda supera activos', () {
      const c = ComponentesPatrimonio(
        cuentas: 200_000,
        ahorros: 100_000,
        deudaTarjetas: 1_000_000,
        porCobrar: 500_000,
      );
      expect(c.liquidoNeto, -700_000);
      expect(c.totalConCartera, -200_000);
    });
  });

  group('PatrimonioNeto retroceso mensual sin doble conteo', () {
    test('transferencia entre cuentas propias no altera el patrimonio en ningún mes', () {
      // Hoy: cuentas 1.000.000 (después de transferir 300k de cuenta A a B en enero).
      final serie = PatrimonioNeto.serieMensual(
        hoy: const ComponentesPatrimonio(
          cuentas: 1_000_000,
          ahorros: 0,
          deudaTarjetas: 0,
          porCobrar: 0,
        ),
        ahora: DateTime(2027, 1, 15),
        meses: 3,
        cuentas: [
          (fecha: DateTime(2027, 1, 5), delta: deltaMovimientoCuenta('TRANSFER_OUT', 300_000)),
          (fecha: DateTime(2027, 1, 5), delta: deltaMovimientoCuenta('TRANSFER_IN', 300_000)),
        ],
      );

      expect(serie.length, 3);
      for (final p in serie) {
        expect(p.valores.cuentas, 1_000_000);
        expect(p.valores.liquidoNeto, 1_000_000);
      }
      expect(PatrimonioNeto.variacionUltimoMes(serie), 0);
    });

    test('aporte a meta de ahorro mantiene líquido neto intacto (pasa de cuenta a ahorro)', () {
      // Dic 2026: cuenta 1.000.000, ahorro 500.000 → neto 1.500.000.
      // Ene 2027: se aportan 200.000 desde cuenta al bolsillo.
      // Hoy (ene 2027): cuenta 800.000, ahorro 700.000 → neto 1.500.000.
      final serie = PatrimonioNeto.serieMensual(
        hoy: const ComponentesPatrimonio(
          cuentas: 800_000,
          ahorros: 700_000,
          deudaTarjetas: 0,
          porCobrar: 0,
        ),
        ahora: DateTime(2027, 1, 10),
        meses: 2,
        cuentas: [
          (fecha: DateTime(2027, 1, 3), delta: deltaMovimientoCuenta('GASTO', 200_000)),
        ],
        ahorros: [
          (fecha: DateTime(2027, 1, 3), delta: 200_000),
        ],
      );

      expect(serie[0].clave, '2026-12');
      expect(serie[0].valores.cuentas, 1_000_000);
      expect(serie[0].valores.ahorros, 500_000);
      expect(serie[0].valores.liquidoNeto, 1_500_000);

      expect(serie[1].clave, '2027-01');
      expect(serie[1].valores.liquidoNeto, 1_500_000);
    });

    test('cobro a deudor aumenta líquido neto y deja total con cartera intacto', () {
      // Dic 2026: cuenta 500.000, por cobrar 400.000 → líquido 500.000, total 900.000.
      // Ene 2027: deudor abona 400.000 (entra a cuenta y cancela deuda).
      // Hoy (ene 2027): cuenta 900.000, por cobrar 0 → líquido 900.000, total 900.000.
      final serie = PatrimonioNeto.serieMensual(
        hoy: const ComponentesPatrimonio(
          cuentas: 900_000,
          ahorros: 0,
          deudaTarjetas: 0,
          porCobrar: 0,
        ),
        ahora: DateTime(2027, 1, 12),
        meses: 2,
        cuentas: [
          (fecha: DateTime(2027, 1, 8), delta: deltaMovimientoCuenta('INGRESO', 400_000)),
        ],
        porCobrar: [
          (fecha: DateTime(2027, 1, 8), delta: -400_000),
        ],
      );

      expect(serie[0].valores.cuentas, 500_000);
      expect(serie[0].valores.porCobrar, 400_000);
      expect(serie[0].valores.liquidoNeto, 500_000);
      expect(serie[0].valores.totalConCartera, 900_000);

      expect(serie[1].valores.liquidoNeto, 900_000);
      expect(serie[1].valores.totalConCartera, 900_000);
      expect(PatrimonioNeto.variacionUltimoMes(serie), 400_000);
    });

    test('retroceso de deuda de tarjeta resta compras posteriores y suma capital pagado posterior', () {
      // Nov 2026: deuda 600.000.
      // Dic 2026: compra 300.000 → deuda 900.000.
      // Ene 2027: paga capital 200.000 y compra 100.000 → deuda hoy 800.000.
      final serie = PatrimonioNeto.serieMensual(
        hoy: const ComponentesPatrimonio(
          cuentas: 1_000_000,
          ahorros: 0,
          deudaTarjetas: 800_000,
          porCobrar: 0,
        ),
        ahora: DateTime(2027, 1, 20),
        meses: 3,
        deudaTarjetas: [
          (fecha: DateTime(2026, 12, 10), delta: 300_000),
          (fecha: DateTime(2027, 1, 5), delta: -200_000),
          (fecha: DateTime(2027, 1, 15), delta: 100_000),
        ],
      );

      expect(serie[0].clave, '2026-11');
      expect(serie[0].valores.deudaTarjetas, 600_000);
      expect(serie[0].valores.liquidoNeto, 400_000);

      expect(serie[1].clave, '2026-12');
      expect(serie[1].valores.deudaTarjetas, 900_000);
      expect(serie[1].valores.liquidoNeto, 100_000);

      expect(serie[2].clave, '2027-01');
      expect(serie[2].valores.deudaTarjetas, 800_000);
      expect(serie[2].valores.liquidoNeto, 200_000);
    });

    test('préstamo nuevo en enero no aparece en diciembre', () {
      final dic = PatrimonioNeto.alCierre(
        mes: DateTime(2026, 12),
        hoy: const ComponentesPatrimonio(
          cuentas: 500_000,
          ahorros: 0,
          deudaTarjetas: 0,
          porCobrar: 300_000,
        ),
        porCobrar: [
          (fecha: DateTime(2027, 1, 2), delta: 300_000),
        ],
      );
      expect(dic.porCobrar, 0);
    });

    test('clamp de valores históricos de deuda/ahorros/cartera a cero ante desajustes', () {
      final dic = PatrimonioNeto.alCierre(
        mes: DateTime(2026, 12),
        hoy: const ComponentesPatrimonio(
          cuentas: 100_000,
          ahorros: 50_000,
          deudaTarjetas: 100_000,
          porCobrar: 50_000,
        ),
        ahorros: [(fecha: DateTime(2027, 1, 2), delta: 200_000)],
        deudaTarjetas: [(fecha: DateTime(2027, 1, 2), delta: 250_000)],
        porCobrar: [(fecha: DateTime(2027, 1, 2), delta: 200_000)],
      );
      expect(dic.ahorros, 0);
      expect(dic.deudaTarjetas, 0);
      expect(dic.porCobrar, 0);
      expect(dic.cuentas, 100_000);
    });

    test('recortarInicioVacio deja al menos 2 puntos y elimina ceros iniciales', () {
      final serie = [
        PuntoPatrimonio(DateTime(2026, 10), ComponentesPatrimonio.cero),
        PuntoPatrimonio(DateTime(2026, 11), ComponentesPatrimonio.cero),
        PuntoPatrimonio(
          DateTime(2026, 12),
          const ComponentesPatrimonio(cuentas: 500_000, ahorros: 0, deudaTarjetas: 0, porCobrar: 0),
        ),
        PuntoPatrimonio(
          DateTime(2027, 1),
          const ComponentesPatrimonio(cuentas: 800_000, ahorros: 0, deudaTarjetas: 0, porCobrar: 0),
        ),
      ];
      final rec = PatrimonioNeto.recortarInicioVacio(serie);
      expect(rec.length, 2);
      expect(rec.first.clave, '2026-12');
    });

    test('fechaDe soporta formato SQLite con espacio y solo fecha', () {
      expect(fechaDe('2027-01-15 14:30:00'), DateTime(2027, 1, 15, 14, 30));
      expect(fechaDe('2027-01-15'), DateTime(2027, 1, 15));
      expect(fechaDe(null), isNull);
    });
  });
}
