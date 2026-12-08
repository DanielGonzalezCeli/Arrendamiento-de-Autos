import 'json_utils.dart';

/// Línea del desglose (BASE, extras, recargos, IVA…), tal como la calcula el backend.
class LineaPrecio {
  final String codigo;
  final String descripcion;
  final double? cantidad;
  final double? precioUnitario;
  final double? monto;

  const LineaPrecio({required this.codigo, required this.descripcion, this.cantidad, this.precioUnitario, this.monto});

  factory LineaPrecio.fromJson(Map<String, dynamic> json) => LineaPrecio(
        codigo: firstString(json, const ['code', 'codigo']) ?? '',
        descripcion: firstString(json, const ['description', 'descripcion', 'name', 'nombre']) ?? 'Concepto',
        cantidad: toDouble(json['quantity'] ?? json['cantidad']),
        precioUnitario: toDouble(json['unit_price'] ?? json['unitPrice'] ?? json['precio_unitario']),
        monto: toDouble(json['amount'] ?? json['subtotal'] ?? json['monto']),
      );
}

/// Desglose de precio del backend. La app NO recalcula precios: muestra lo que dice la API.
class DesglosePrecio {
  final String moneda;
  final int? dias;
  final List<LineaPrecio> lineas;
  final double? subtotal;
  final double? tasaIva;
  final double? iva;
  final double? total;

  const DesglosePrecio({
    required this.moneda,
    this.dias,
    this.lineas = const [],
    this.subtotal,
    this.tasaIva,
    this.iva,
    this.total,
  });

  factory DesglosePrecio.fromJson(Map<String, dynamic> json) => DesglosePrecio(
        moneda: firstString(json, const ['currency', 'moneda']) ?? 'USD',
        dias: toInt(json['rental_days'] ?? json['rentalDays'] ?? json['dias']),
        lineas: mapearTolerante(extraerLista(json['lines'] ?? json['lineas']), LineaPrecio.fromJson),
        subtotal: toDouble(json['subtotal']),
        tasaIva: toDouble(json['tax_rate'] ?? json['taxRate']),
        iva: toDouble(json['tax'] ?? json['iva']),
        total: toDouble(json['total']),
      );

  /// Precio por día de la línea BASE, si el backend la informa.
  double? get precioPorDia {
    for (final l in lineas) {
      if (l.codigo == 'BASE' && l.precioUnitario != null) return l.precioUnitario;
    }
    return null;
  }
}
