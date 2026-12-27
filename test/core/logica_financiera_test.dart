import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:gastos_e_ingresos/core/formatters.dart';
import 'package:gastos_e_ingresos/core/health_score_calculator.dart';
import 'package:gastos_e_ingresos/core/nivel_riesgo.dart';
import 'package:gastos_e_ingresos/core/theme.dart';
import 'package:gastos_e_ingresos/core/transaction_classifier.dart';
import 'package:gastos_e_ingresos/models/capacidad_mes.dart';

Map<String, dynamic> _datos({
  double ingresos = 0,
  double gastos = 0,
  double cuotas = 0,
  double subs = 0,
  double ahorros = 0,
  double deudaTarjetas = 0,
}) {
  final egresos = gastos + cuotas + subs;
  return {
    'capacidad_crediticia': {
      'ingresos_mes': ingresos,
      'total_gastos_fijos': gastos,
      'cuotas_tarjetas_mes': cuotas,
      'total_suscripciones': subs,
      'liquidez_disponible': ingresos - egresos,
      'porcentaje_endeudamiento': ingresos > 0 ? egresos / ingresos * 100 : 0.0,
    },
    'totales': {'total_ahorros': ahorros, 'deuda_tarjetas': deudaTarjetas},
  };
}

void main() {
  setUpAll(() => initializeDateFormatting('es', null));

  group('NivelRiesgo', () {
    test('umbrales 30% y 40%', () {
      expect(NivelRiesgo.desdePorcentaje(0), NivelRiesgo.bajo);
      expect(NivelRiesgo.desdePorcentaje(30), NivelRiesgo.bajo);
      expect(NivelRiesgo.desdePorcentaje(30.1), NivelRiesgo.medio);
      expect(NivelRiesgo.desdePorcentaje(40), NivelRiesgo.medio);
      expect(NivelRiesgo.desdePorcentaje(40.1), NivelRiesgo.alto);
    });

    test('entiende los textos históricos', () {
      expect(NivelRiesgo.parse('MEDIO'), NivelRiesgo.medio);
      expect(NivelRiesgo.parse('Moderado'), NivelRiesgo.medio);
      expect(NivelRiesgo.parse('Alto'), NivelRiesgo.alto);
      expect(NivelRiesgo.parse('CRITICO'), NivelRiesgo.alto);
      expect(NivelRiesgo.parse(null), NivelRiesgo.bajo);
    });

    test('el riesgo medio ya no se pinta con el color de riesgo bajo', () {
      expect(AppTheme.colorPorRiesgo('MEDIO'), isNot(AppTheme.colorPorRiesgo('BAJO')));
      expect(AppTheme.colorPorRiesgo('MEDIO'), AppTheme.riesgoModerado);
      expect(AppTheme.colorPorRiesgo('Alto'), AppTheme.riesgoAlto);
    });
  });

  group('calculateHealthScore', () {
    test('sin ingresos el puntaje es 0', () {
      expect(calculateHealthScore(_datos()).score, 0);
    });

    test('sin egresos ni deudas el puntaje es alto', () {
      final s = calculateHealthScore(_datos(ingresos: 5000000, ahorros: 1000000));
      expect(s.deudaScore, 100);
      expect(s.equilibrioScore, 100);
      expect(s.liquidezScore, 100);
      expect(s.score, greaterThanOrEqualTo(95));
      expect(s.label, 'EXCELENTE');
    });

    test('gastar más de lo que entra da puntaje bajo', () {
      final s = calculateHealthScore(
          _datos(ingresos: 2000000, gastos: 1800000, cuotas: 600000, deudaTarjetas: 3000000));
      expect(s.equilibrioScore, 0);
      expect(s.liquidezScore, 0);
      expect(s.label, 'ALERTA');
    });

    test('el factor más débil es el de menor sub-puntaje', () {
      final s = calculateHealthScore(_datos(ingresos: 3000000, gastos: 900000));
      expect(s.weakestFactor, 'Ahorro');
    });
  });

  group('formatters', () {
    test('formatCOP sin decimales', () {
      final txt = formatCOP(1234567.8);
      expect(txt, contains('1.234.568'));
      expect(txt, contains(r'$'));
    });

    test('formatCOPStr acepta texto y basura', () {
      expect(formatCOPStr('2500'), formatCOP(2500));
      expect(formatCOPStr('abc'), formatCOP(0));
    });

    test('sumMonths cruza años', () {
      expect(sumMonths('2026-11', 3), '2027-02');
      expect(sumMonths('2026-01', -1), '2025-12');
      expect(sumMonths('no-es-mes', 1), 'no-es-mes');
    });

    test('formatFecha y formatMes', () {
      expect(formatFecha('2026-03-05'), '05/03/2026');
      expect(formatFecha(null), '-');
      expect(formatMes('2026-03'), 'marzo 2026');
    });

    test('hexToColor con y sin #', () {
      expect(hexToColor('#7C3AED').toARGB32(), 0xFF7C3AED);
      expect(hexToColor('7C3AED').toARGB32(), 0xFF7C3AED);
    });
  });

  group('TransactionClassifier.suggestCategoryId', () {
    // IDs de la semilla de categorias_gasto: 1 Vivienda, 2 Alimentación,
    // 3 Transporte, 4 Educación, 5 Entretenimiento, 6 Salud, 7 Otros.
    test('categorías por comercio', () {
      expect(TransactionClassifier.suggestCategoryId('EXITO CALLE 80'), 2);
      expect(TransactionClassifier.suggestCategoryId('Netflix.com'), 5);
      expect(TransactionClassifier.suggestCategoryId('UBER *TRIP'), 3);
      expect(TransactionClassifier.suggestCategoryId('pasajes'), 3);
      expect(TransactionClassifier.suggestCategoryId('Drogueria Cafam'), 6);
      expect(TransactionClassifier.suggestCategoryId('CORPORACION UNIVERSITARIA EJEMPLO'), 4);
      expect(TransactionClassifier.suggestCategoryId('Internet'), 1);
      expect(TransactionClassifier.suggestCategoryId('Comercio desconocido'), 7);
    });

    test('palabras cortas solo como palabra completa', () {
      // Antes 'ara' encajaba dentro de "Zara" → Alimentación.
      expect(TransactionClassifier.suggestCategoryId('ZARA ANDINO'), 7);
      expect(TransactionClassifier.suggestCategoryId('Tiendas ARA 123'), 2);
      expect(TransactionClassifier.suggestCategoryId('D1 SUBA'), 2);
    });
  });

  group('CapacidadMes', () {
    test('lee el mapa del resumen y calcula egresos', () {
      final mapa = Map<String, dynamic>.from(
          _datos(ingresos: 1000, gastos: 300, cuotas: 200, subs: 50)['capacidad_crediticia'] as Map)
        ..['nivel_riesgo'] = 'MEDIO';
      final c = CapacidadMes.fromMap(mapa);
      expect(c.egresos, 550);
      expect(c.liquidez, 450);
      expect(c.fraccionGastada, closeTo(0.55, 1e-9));
      expect(c.nivelRiesgo, NivelRiesgo.medio);
    });

    test('sin ingresos la fracción gastada es 0', () {
      expect(CapacidadMes.fromMap({}).fraccionGastada, 0);
    });
  });

  group('AppTheme modo oscuro', () {
    tearDown(() => AppTheme.oscuro = false);

    test('los colores de superficie y texto cambian con el modo', () {
      final claro = AppTheme.bgCard;
      AppTheme.oscuro = true;
      expect(AppTheme.bgCard, isNot(claro));
      expect(AppTheme.textPrimary.computeLuminance(), greaterThan(0.8));
    });
  });
}
