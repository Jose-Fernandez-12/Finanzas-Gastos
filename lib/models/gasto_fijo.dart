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
    this.categoriaNombre,
    this.categoriaIcono,
    this.categoriaColor,
  });

  /// Compra con tarjeta detectada por un aviso (ver `ReglasMes.conTarjeta`).
  bool get conTarjeta => (notas ?? '').startsWith('Auto-detectado · TC ');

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
    };
    if (id != 0) map['id'] = id;
    if (sobreId != null) map['sobre_id'] = sobreId;
    if (extraordinario != null) map['extraordinario'] = extraordinario;
    return map;
  }
}
