import '../core/flujo_caja.dart' show diaDelMes;

class GastoFijo {
  final int id;
  final int categoriaId;
  final int? sobreId;
  final String nombre;
  final double monto;
  final int diaPago;
  final int esFijo;
  final String mesReferencia;
  final String? notas;
  final int activo;
  final String? fechaUltimoPago;

  /// 1 sí, 0 no, null automático (ver `esGastoExtraordinario`).
  final int? extraordinario;

  /// 1 si el monto es estimado (se confirma el valor real al pagar).
  final int montoEstimado;
  final double? montoMin;
  final double? montoMax;

  // Datos adicionales (JOIN)
  final String? categoriaNombre;
  final String? categoriaIcono;
  final String? categoriaColor;

  GastoFijo({
    required this.id,
    required this.categoriaId,
    this.sobreId,
    required this.nombre,
    required this.monto,
    required this.diaPago,
    required this.esFijo,
    required this.mesReferencia,
    this.notas,
    required this.activo,
    this.fechaUltimoPago,
    this.extraordinario,
    this.montoEstimado = 0,
    this.montoMin,
    this.montoMax,
    this.categoriaNombre,
    this.categoriaIcono,
    this.categoriaColor,
  });

  /// Compra con tarjeta detectada por un aviso (ver `ReglasMes.conTarjeta`).
  bool get conTarjeta => (notas ?? '').startsWith('Auto-detectado · TC ');

  /// ¿Es un gasto fijo que aún no se paga en [mes] ('yyyy-MM')?
  bool pendienteEn(String mes) => esFijo == 1 && !(fechaUltimoPago ?? '').startsWith(mes);

  /// Fecha ('yyyy-MM-dd') con que se muestra en [mes]: si sigue pendiente, su día
  /// de pago de ese mes; [fechaUltimoPago] sería la del mes anterior.
  String fechaEn(String mes) {
    if (!pendienteEn(mes)) return fechaUltimoPago ?? mesReferencia;
    final partes = mes.split('-');
    return diaDelMes(int.parse(partes[0]), int.parse(partes[1]), diaPago).toIso8601String().substring(0, 10);
  }

  /// True si el gasto tiene monto estimado / variable.
  bool get esEstimado => montoEstimado == 1;

  factory GastoFijo.fromMap(Map<String, dynamic> map) {
    return GastoFijo(
      id: map['id'] as int,
      categoriaId: map['categoria_id'] ?? 0,
      sobreId: map['sobre_id'] as int?,
      nombre: map['nombre'] ?? '',
      monto: (map['monto'] as num).toDouble(),
      diaPago: map['dia_pago'] ?? 0,
      esFijo: map['es_fijo'] ?? 1,
      mesReferencia: map['mes_referencia'] ?? '',
      notas: map['notas'],
      activo: map['activo'] ?? 1,
      fechaUltimoPago: map['fecha_ultimo_pago'],
      extraordinario: map['extraordinario'] as int?,
      montoEstimado: (map['monto_estimado'] as num?)?.toInt() ?? 0,
      montoMin: (map['monto_min'] as num?)?.toDouble(),
      montoMax: (map['monto_max'] as num?)?.toDouble(),
      categoriaNombre: map['categoria_nombre'],
      categoriaIcono: map['categoria_icono'],
      categoriaColor: map['categoria_color'],
    );
  }

  Map<String, dynamic> toMap() {
    final map = <String, dynamic>{
      'categoria_id': categoriaId,
      'nombre': nombre,
      'monto': monto,
      'dia_pago': diaPago,
      'es_fijo': esFijo,
      'mes_referencia': mesReferencia,
      'notas': notas,
      'activo': activo,
      'fecha_ultimo_pago': fechaUltimoPago,
      'monto_estimado': montoEstimado,
      'monto_min': montoMin,
      'monto_max': montoMax,
    };
    if (id != 0) map['id'] = id;
    if (sobreId != null) map['sobre_id'] = sobreId;
    if (extraordinario != null) map['extraordinario'] = extraordinario;
    return map;
  }
}
