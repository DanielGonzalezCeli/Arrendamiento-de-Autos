import 'json_utils.dart';

/// Agencia (punto de retiro / devolución).
class Agencia {
  final int id;
  final String nombre;
  final String? direccion;
  final String? codigoAeropuerto;
  final String? proveedor;

  const Agencia({required this.id, required this.nombre, this.direccion, this.codigoAeropuerto, this.proveedor});

  factory Agencia.fromJson(Map<String, dynamic> json) => Agencia(
        id: toInt(json['id'] ?? json['depot_id']) ?? 0,
        nombre: firstString(json, const ['name', 'nombre']) ?? 'Agencia',
        direccion: firstString(json, const ['address', 'direccion']),
        codigoAeropuerto: firstString(json, const ['airportCode', 'airport_code']),
        proveedor: firstString(mapOf(json['supplier']), const ['name', 'nombre']),
      );
}

/// Ciudad con sus aeropuertos y agencias (GET /api/locations).
class Ciudad {
  final int id;
  final String nombre;
  final List<String> aeropuertos;
  final List<Agencia> agencias;

  const Ciudad({required this.id, required this.nombre, this.aeropuertos = const [], this.agencias = const []});

  factory Ciudad.fromJson(Map<String, dynamic> json) => Ciudad(
        id: toInt(json['id']) ?? 0,
        nombre: firstString(json, const ['name', 'nombre']) ?? 'Ciudad',
        aeropuertos: listaTextos(json['airports'] ?? json['aeropuertos']),
        agencias: mapearTolerante(extraerLista(json['depots'] ?? json['agencias']), Agencia.fromJson),
      );
}
