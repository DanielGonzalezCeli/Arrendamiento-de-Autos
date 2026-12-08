import 'json_utils.dart';

/// Extra opcional del checkout (GET /api/extras). El precio final lo calcula el backend en el preview.
class Extra {
  final String codigo;
  final String nombre;
  final String? descripcion;
  final String? tipo; // EQUIPMENT · COVERAGE · SERVICE
  final double? precioPorDia;
  final double? precioMaximo;

  const Extra({required this.codigo, required this.nombre, this.descripcion, this.tipo, this.precioPorDia, this.precioMaximo});

  factory Extra.fromJson(Map<String, dynamic> json) => Extra(
        codigo: firstString(json, const ['code', 'codigo']) ?? '',
        nombre: firstString(json, const ['name', 'nombre']) ?? 'Extra',
        descripcion: firstString(json, const ['description', 'descripcion']),
        tipo: firstString(json, const ['type', 'tipo']),
        precioPorDia: toDouble(json['pricePerDay'] ?? json['price_per_day']),
        precioMaximo: toDouble(json['maxPrice'] ?? json['max_price']),
      );
}
