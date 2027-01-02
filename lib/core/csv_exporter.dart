import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'database_service.dart';

/// Exportador CSV puro (RFC-4180 con BOM UTF-8 para Excel) + compartir vía `share_plus`.
class CsvExporter {
  CsvExporter._();

  /// BOM UTF-8 para que Excel abra acentos y `ñ` correctamente sin asistente.
  static const String utf8Bom = '\uFEFF';

  static const List<String> encabezados = [
    'Tipo',
    'Fecha',
    'Concepto',
    'Categoria/Cuenta',
    'Monto',
    'Detalle',
    'Notas',
  ];

  /// Escapa una celda según RFC-4180.
  static String escaparCelda(Object? valor) {
    if (valor == null) return '';
    final texto = valor.toString();
    final necesitaComillas = texto.contains(',') ||
        texto.contains('"') ||
        texto.contains('\n') ||
        texto.contains('\r');
    if (!necesitaComillas) return texto;
    return '"${texto.replaceAll('"', '""')}"';
  }

  /// Construye un CSV RFC-4180 completo con separador `\r\n`.
  static String construirCsv(
    List<String> cols,
    List<List<Object?>> filas, {
    bool incluirBom = true,
  }) {
    final buffer = StringBuffer();
    if (incluirBom) buffer.write(utf8Bom);
    buffer.write(cols.map(escaparCelda).join(','));
    buffer.write('\r\n');
    for (final fila in filas) {
      buffer.write(fila.map(escaparCelda).join(','));
      buffer.write('\r\n');
    }
    return buffer.toString();
  }

  static String _numeroPlano(Object? v) {
    final d = (v as num?)?.toDouble() ?? double.tryParse('${v ?? ''}') ?? 0.0;
    if (d == d.roundToDouble()) return d.round().toString();
    return d.toStringAsFixed(2);
  }

  /// Unifica Movimientos, Gastos, Ingresos y Compras TC en un solo archivo CSV.
  static String exportarMovimientosCsv({
    required List<Map<String, dynamic>> movimientos,
    required List<Map<String, dynamic>> gastos,
    required List<Map<String, dynamic>> ingresos,
    required List<Map<String, dynamic>> comprasTarjeta,
    bool incluirBom = true,
  }) {
    final filas = <List<Object?>>[];

    for (final m in movimientos) {
      filas.add([
        'Movimiento (${m['tipo'] ?? ''})',
        (m['fecha'] ?? '').toString(),
        (m['descripcion'] ?? '').toString(),
        (m['cuenta_nombre'] ?? '').toString(),
        _numeroPlano(m['monto']),
        (m['origen'] ?? '').toString(),
        (m['ref_tabla'] ?? '').toString(),
      ]);
    }

    for (final g in gastos) {
      final esFijo = (g['es_fijo'] as num?)?.toInt() == 1;
      final dia = g['dia_pago'] ?? '';
      final mesRef = (g['mes_referencia'] ?? '').toString();
      filas.add([
        'Gasto',
        mesRef.isNotEmpty ? '$mesRef-${dia.toString().padLeft(2, '0')}' : '',
        (g['nombre'] ?? '').toString(),
        (g['categoria_nombre'] ?? 'Otros').toString(),
        _numeroPlano(g['monto']),
        esFijo ? 'Fijo' : 'Puntual',
        (g['notas'] ?? '').toString(),
      ]);
    }

    for (final i in ingresos) {
      final esFijo = (i['es_fijo'] as num?)?.toInt() == 1;
      filas.add([
        'Ingreso',
        (i['fecha'] ?? i['mes_referencia'] ?? '').toString(),
        (i['descripcion'] ?? 'Ingreso').toString(),
        (i['categoria_nombre'] ?? 'Otros').toString(),
        _numeroPlano(i['monto']),
        esFijo ? 'Fijo' : 'Variable',
        (i['notas'] ?? '').toString(),
      ]);
    }

    for (final c in comprasTarjeta) {
      final cuotas = (c['num_cuotas'] as num?)?.toInt() ?? 1;
      final tarjeta = (c['nombre_tarjeta'] ?? c['banco'] ?? 'TC').toString();
      final cat = (c['categoria_nombre'] ?? '').toString();
      final label = cat.isNotEmpty ? '$tarjeta · $cat' : tarjeta;
      filas.add([
        'Compra TC',
        (c['fecha_compra'] ?? '').toString(),
        (c['descripcion'] ?? '').toString(),
        label,
        _numeroPlano(c['monto_total']),
        '$cuotas ${cuotas == 1 ? 'cuota' : 'cuotas'}',
        (c['es_avance'] as num?)?.toInt() == 1 ? 'Avance' : '',
      ]);
    }

    return construirCsv(encabezados, filas, incluirBom: incluirBom);
  }

  /// Consulta SQLite, genera el `.csv` UTF-8 con BOM y abre la hoja nativa de compartir.
  static Future<void> generarYCompartir(
    BuildContext context, {
    String? mes,
  }) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final db = DatabaseService.instance;
      final movimientos = await db.query('''
        SELECT m.tipo, m.fecha, m.descripcion, m.monto, m.origen, m.ref_tabla,
               COALESCE(c.nombre, '') AS cuenta_nombre
        FROM movimientos_cuenta m
        LEFT JOIN cuentas c ON c.id = m.cuenta_id
        ${mes != null ? "WHERE substr(m.fecha, 1, 7) = ?" : ''}
        ORDER BY m.fecha DESC, m.id DESC
      ''', mes != null ? [mes] : null);

      final gastos = await db.query('''
        SELECT g.nombre, g.monto, g.dia_pago, g.es_fijo, g.mes_referencia, g.notas,
               COALESCE(c.nombre, 'Otros') AS categoria_nombre
        FROM gastos_fijos g
        LEFT JOIN categorias_gasto c ON c.id = g.categoria_id
        WHERE g.activo = 1 ${mes != null ? "AND (g.mes_referencia = ? OR (g.es_fijo = 1 AND COALESCE(g.mes_referencia, '') <= ?))" : ''}
        ORDER BY g.mes_referencia DESC, g.dia_pago ASC
      ''', mes != null ? [mes, mes] : null);

      final ingresos = await db.query('''
        SELECT i.descripcion, i.monto, i.es_fijo, i.fecha, i.mes_referencia, i.notas,
               COALESCE(c.nombre, 'Otros') AS categoria_nombre
        FROM ingresos i
        LEFT JOIN categorias_ingreso c ON c.id = i.categoria_id
        ${mes != null ? "WHERE COALESCE(NULLIF(i.mes_referencia, ''), substr(i.fecha, 1, 7)) = ?" : ''}
        ORDER BY i.fecha DESC, i.id DESC
      ''', mes != null ? [mes] : null);

      final compras = await db.query('''
        SELECT ct.descripcion, ct.monto_total, ct.num_cuotas, ct.fecha_compra, ct.es_avance,
               COALESCE(t.nombre_tarjeta, t.banco, 'TC') AS nombre_tarjeta,
               COALESCE(cg.nombre, '') AS categoria_nombre
        FROM compras_tarjeta ct
        LEFT JOIN tarjetas_credito t ON t.id = ct.tarjeta_id
        LEFT JOIN categorias_gasto cg ON cg.id = ct.categoria_id
        ${mes != null ? "WHERE substr(ct.fecha_compra, 1, 7) = ?" : ''}
        ORDER BY ct.fecha_compra DESC, ct.id DESC
      ''', mes != null ? [mes] : null);

      final csv = exportarMovimientosCsv(
        movimientos: movimientos,
        gastos: gastos,
        ingresos: ingresos,
        comprasTarjeta: compras,
      );

      final dir = await getTemporaryDirectory();
      final sufijo = mes ?? 'completo';
      final file = File('${dir.path}/Finanzas_Movimientos_$sufijo.csv');
      await file.writeAsBytes(utf8.encode(csv), flush: true);

      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'text/csv')],
        text: 'Exportación CSV de Mis Finanzas ($sufijo)',
      );
    } catch (e) {
      messenger?.showSnackBar(
        SnackBar(content: Text('Error al exportar CSV: $e')),
      );
    }
  }
}
