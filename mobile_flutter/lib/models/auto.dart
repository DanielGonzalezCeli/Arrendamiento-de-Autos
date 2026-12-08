import '../config/api_config.dart';
import 'json_utils.dart';
import 'precio.dart';
import 'ubicacion.dart';

/// Modelo de auto (GET /api/vehicles/{id} y cada oferta de la búsqueda).
class Auto {
  final String id;
  final String nombre;
  final String? categoria;
  final String? transmision;
  final String? combustible;
  final int? asientos;
  final int? puertas;
  final int? maletas;
  final bool? aireAcondicionado;
  final String? imagenUrl;
  final String? proveedor;
  final String? descripcion;

  const Auto({
    required this.id,
    required this.nombre,
    this.categoria,
    this.transmision,
    this.combustible,
    this.asientos,
    this.puertas,
    this.maletas,
    this.aireAcondicionado,
    this.imagenUrl,
    this.proveedor,
    this.descripcion,
  });

  factory Auto.fromJson(Map<String, dynamic> json) {
    final categoria = json['category'] ?? json['categoria'];
    final proveedor = json['supplier'] ?? json['proveedor'];
    final foto = firstString(json, const ['imageUrl', 'image_url', 'imagen_url', 'foto_url']);
    return Auto(
      id: firstString(json, const ['id', 'vehicle_id', 'vehicleId', 'auto_id']) ?? '',
      nombre: firstString(json, const ['displayName', 'display_name', 'nombre', 'name']) ??
          [firstString(json, const ['make']), firstString(json, const ['model'])].whereType<String>().join(' '),
      categoria: categoria is Map ? firstString(mapOf(categoria), const ['name', 'nombre']) : categoria?.toString(),
      transmision: firstString(json, const ['transmission', 'transmision']),
      combustible: firstString(json, const ['fuelType', 'fuel_type', 'combustible']),
      asientos: toInt(json['seats'] ?? json['asientos']),
      puertas: toInt(json['doors'] ?? json['puertas']),
      maletas: toInt(json['bagCapacity'] ?? json['bag_capacity'] ?? json['maletas']),
      aireAcondicionado: toBool(json['airConditioning'] ?? json['air_conditioning']),
      imagenUrl: ApiConfig.absoluta(foto),
      proveedor: proveedor is Map ? firstString(mapOf(proveedor), const ['name', 'nombre']) : proveedor?.toString(),
      descripcion: firstString(json, const ['description', 'descripcion']),
    );
  }

  String get transmisionTexto => switch (transmision) {
        'AUTOMATIC' => 'Automático',
        'MANUAL' => 'Manual',
        final t? => t,
        null => '',
      };
}

/// Una oferta de la búsqueda: el modelo, dónde se retira/devuelve, unidades libres y el precio del periodo.
class Oferta {
  final Auto auto;
  final Agencia? agenciaRetiro;
  final Agencia? agenciaDevolucion;
  final bool soloIda;
  final int? unidadesDisponibles;
  final DesglosePrecio? precio;

  const Oferta({
    required this.auto,
    this.agenciaRetiro,
    this.agenciaDevolucion,
    this.soloIda = false,
    this.unidadesDisponibles,
    this.precio,
  });

  factory Oferta.fromJson(Map<String, dynamic> json) {
    final retiro = mapOf(json['pickupDepot']);
    final devolucion = mapOf(json['dropoffDepot']);
    final precio = mapOf(json['price']);
    return Oferta(
      auto: Auto.fromJson(mapOf(json['vehicle'])),
      agenciaRetiro: retiro.isEmpty ? null : Agencia.fromJson(retiro),
      agenciaDevolucion: devolucion.isEmpty ? null : Agencia.fromJson(devolucion),
      soloIda: toBool(json['oneWay']) ?? false,
      unidadesDisponibles: toInt(json['availableUnits'] ?? json['available_units']),
      precio: precio.isEmpty ? null : DesglosePrecio.fromJson(precio),
    );
  }
}

/// Resultado de POST /api/search: el searchToken (30 min) se usa después para bloquear el auto.
class ResultadoBusqueda {
  final String searchToken;
  final DateTime? expira;
  final List<Oferta> ofertas;

  const ResultadoBusqueda({required this.searchToken, this.expira, this.ofertas = const []});

  factory ResultadoBusqueda.fromJson(Map<String, dynamic> json) => ResultadoBusqueda(
        searchToken: firstString(json, const ['searchToken', 'search_token']) ?? '',
        expira: toDate(json['expiresAt']),
        ofertas: mapearTolerante(extraerLista(json['offers'] ?? json['ofertas']), Oferta.fromJson)
            .where((o) => o.auto.id.isNotEmpty)
            .toList(),
      );
}
