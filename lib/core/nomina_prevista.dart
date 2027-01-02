import 'database_service.dart';
import 'flujo_caja.dart';
import 'formatters.dart';
import 'reglas_mes.dart';

/// Dinero que se espera en una fecha (positivo: entra o sale según el uso).
typedef PagoPrevisto = ({DateTime fecha, double monto});

/// Nómina configurada (`ingresos_esperados`) cruzada con lo que ya entró.
///
/// Única fuente para el flujo de caja, el endeudamiento, Inicio e Ingresos: una
/// quincena que ya llegó está en los ingresos reales y no se vuelve a sumar.
Future<({double minimo, List<DateTime> pendientes, PagoRecibido? ultimo})> cargarNomina({
  required DateTime hoy,
  required DateTime hasta,
}) async {
  final db = DatabaseService.instance;
  final filas = await db.query('SELECT monto, dia FROM ingresos_esperados ORDER BY dia');
  if (filas.isEmpty) return (minimo: 0.0, pendientes: const <DateTime>[], ultimo: null);
  final ingresos = await db.query(
    "SELECT fecha, monto FROM ingresos WHERE COALESCE(extraordinario, 0) <> 1 "
    "AND (date(fecha) >= date('now', '-100 days') OR es_fijo = 1)",
  );
  // `guardarNomina` pone el mismo monto en todos los días.
  final minimo = (filas.first['monto'] as num).toDouble();
  final cruce = cruzarNomina(
    dias: [for (final f in filas) (f['dia'] as num).toInt()],
    minimo: minimo,
    recibidos: [
      for (final i in ingresos)
        if (DateTime.tryParse('${i['fecha']}') case final f? when !soloDia(f).isAfter(soloDia(hoy)))
          (fecha: f, monto: (i['monto'] as num?)?.toDouble() ?? 0),
    ],
    hoy: hoy,
    hasta: hasta,
  );
  return (minimo: minimo, pendientes: cruce.pendientes, ultimo: cruce.ultimo);
}

/// Quincenas que faltan por llegar hasta fin de [mes] ('yyyy-MM'), incluidas las
/// atrasadas del mes anterior que siguen dentro del margen.
///
/// Vacío si [mes] no es el actual, si no hay nómina configurada o si un salario
/// fijo ya cubre el mes (se contaría dos veces).
Future<List<PagoPrevisto>> nominaPorLlegar(String mes, {DateTime? ahora}) async {
  final hoy = soloDia(ahora ?? DateTime.now());
  if (mes != hoy.toIso8601String().substring(0, 7)) return const [];
  final salarioFijo = await DatabaseService.instance.query(
    'SELECT 1 FROM ingresos WHERE es_fijo = 1 AND categoria_id = 1 AND ${ReglasMes.ingresos()} LIMIT 1',
    [mes, mes],
  );
  if (salarioFijo.isNotEmpty) return const [];
  final n = await cargarNomina(hoy: hoy, hasta: DateTime(hoy.year, hoy.month + 1, 0));
  return [for (final f in n.pendientes) (fecha: f, monto: n.minimo)];
}

/// Nota que acompaña a toda cifra que cuenta con dinero que aún no ha entrado.
String notaNomina(double monto) => 'Contando ${formatCOP(monto)} de nómina por llegar';
