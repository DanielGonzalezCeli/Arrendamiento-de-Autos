import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../config/api_config.dart';
import '../models/auto.dart';
import '../models/extra.dart';
import '../models/json_utils.dart';
import '../models/precio.dart';
import '../models/reserva_item.dart';
import '../models/ubicacion.dart';
import 'sesion.dart';

/// Error de la API (ProblemDetails RFC 7807: { title, detail, status, code, invalidParams }).
class ApiException implements Exception {
  final int status;
  final String mensaje;
  final String? codigo;

  /// Errores por campo (`invalidParams`), p. ej. {'billing.idNumber': 'Cédula no válida'}.
  final Map<String, String> campos;

  ApiException(this.status, this.mensaje, {this.codigo, this.campos = const {}});

  bool get sesionVencida => status == 401;

  @override
  String toString() => mensaje;
}

/// Respuesta del login / registro.
class Autenticacion {
  final String token;
  final Usuario usuario;
  const Autenticacion(this.token, this.usuario);
}

/// Vista previa del checkout: precio congelado por 15 min.
class VistaPrevia {
  final String orderPreviewId;
  final DateTime? expira;
  final String? holdId;
  final DesglosePrecio? precio;
  const VistaPrevia({required this.orderPreviewId, this.expira, this.holdId, this.precio});
}

/// Datos de facturación (RN27). Consumidor final ('07') solo hasta USD 50.
class Facturacion {
  final String tipoId; // 04 RUC · 05 cédula · 06 pasaporte · 07 consumidor final
  final String? numeroId;
  final String? nombre;
  final String? direccion;
  final String? email;
  const Facturacion({required this.tipoId, this.numeroId, this.nombre, this.direccion, this.email});

  Map<String, dynamic> toJson() => {
        'idType': tipoId,
        if (numeroId != null && numeroId!.isNotEmpty) 'idNumber': numeroId,
        if (nombre != null && nombre!.isNotEmpty) 'name': nombre,
        if (direccion != null && direccion!.isNotEmpty) 'address': direccion,
        if (email != null && email!.isNotEmpty) 'email': email,
      };
}

/// Cliente HTTP de RutaLibre. Solo consume rutas que YA existen en el backend (ver README §Rutas).
/// Todas pasan por el API Gateway. Nunca se envían secretos del sistema: solo el JWT del cliente.
class ApiService {
  ApiService(this.sesion, {http.Client? cliente}) : _http = cliente ?? http.Client();

  final Sesion sesion;
  final http.Client _http;
  static const _uuid = Uuid();

  /// Se invoca cuando la API responde 401 con sesión iniciada (token vencido o revocado).
  void Function()? alVencerSesion;

  Map<String, String> _headers({String? idempotencyKey}) => {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'X-Correlation-Id': 'cid-movil-${_uuid.v4()}',
        if (sesion.token != null) 'Authorization': 'Bearer ${sesion.token}',
        'Idempotency-Key': ?idempotencyKey,
      };

  Uri _uri(String ruta, [Map<String, String>? query]) =>
      Uri.parse('${ApiConfig.baseUrl}$ruta').replace(queryParameters: query);

  Future<dynamic> _get(String ruta, {Map<String, String>? query}) async {
    final res = await _http.get(_uri(ruta, query), headers: _headers()).timeout(ApiConfig.timeoutLectura);
    return _decodificar(res);
  }

  Future<dynamic> _post(String ruta, Object? body, {String? idempotencyKey, Duration? timeout}) async {
    final res = await _http
        .post(_uri(ruta), headers: _headers(idempotencyKey: idempotencyKey), body: body == null ? null : jsonEncode(body))
        .timeout(timeout ?? ApiConfig.timeoutLectura);
    return _decodificar(res);
  }

  dynamic _decodificar(http.Response res) {
    final body = utf8.decode(res.bodyBytes);
    if (res.statusCode >= 200 && res.statusCode < 300) {
      if (body.isEmpty) return null;
      try {
        return jsonDecode(body);
      } catch (_) {
        throw ApiException(res.statusCode, 'La respuesta del servidor no es válida.');
      }
    }
    var mensaje = _mensajePorEstado(res.statusCode);
    String? codigo;
    final campos = <String, String>{};
    try {
      final d = jsonDecode(body);
      if (d is Map) {
        mensaje = (d['detail'] ?? d['message'] ?? d['title'] ?? mensaje).toString();
        codigo = d['code']?.toString();
        for (final p in extraerLista(d['invalidParams'] ?? d['invalid_params'])) {
          final nombre = firstString(p, const ['name', 'field']);
          final razon = firstString(p, const ['reason', 'message']);
          if (nombre != null && razon != null) campos[nombre] = razon;
        }
      }
    } catch (_) {
      // Cuerpo no JSON (p. ej. un 502 del proxy): queda el mensaje genérico.
    }
    if (res.statusCode == 401 && sesion.token != null) alVencerSesion?.call();
    throw ApiException(res.statusCode, mensaje, codigo: codigo, campos: campos);
  }

  static String _mensajePorEstado(int status) => switch (status) {
        400 || 422 => 'Revisa los datos ingresados.',
        401 => 'Tu sesión expiró. Vuelve a iniciar sesión.',
        403 => 'No tienes permiso para esta acción.',
        404 => 'No se encontró lo que buscabas.',
        409 => 'La operación ya no es posible.',
        429 => 'Demasiados intentos. Espera un momento y vuelve a probar.',
        >= 500 => 'El servidor no está disponible en este momento.',
        _ => 'Error del servidor (HTTP $status).',
      };

  // ── Identidad (ms-identidad) ────────────────────────────────────────────────

  Future<Autenticacion> login(String email, String password) async =>
      _autenticacion(await _post('/api/auth/login', {'email': email, 'password': password}));

  Future<Autenticacion> registrar({
    required String email,
    required String password,
    required String nombre,
    required String apellido,
    String? telefono,
  }) async =>
      _autenticacion(await _post('/api/auth/register', {
        'email': email,
        'password': password,
        'firstName': nombre,
        'lastName': apellido,
        if (telefono != null && telefono.isNotEmpty) 'phone': telefono,
      }));

  Autenticacion _autenticacion(dynamic d) {
    final json = mapOf(d);
    final token = firstString(json, const ['accessToken', 'access_token', 'token']);
    if (token == null) throw ApiException(500, 'El servidor no devolvió la sesión.');
    return Autenticacion(token, Usuario.fromJson(mapOf(json['user'])));
  }

  // ── Catálogo (ms-reservas) ──────────────────────────────────────────────────

  Future<List<Ciudad>> ciudades() async => mapearTolerante(extraerLista(await _get('/api/locations')), Ciudad.fromJson);

  /// POST /api/search. La ubicación es una ciudad o una agencia (una de las dos).
  Future<ResultadoBusqueda> buscar({
    int? ciudadId,
    int? agenciaId,
    required String retiroRfc3339,
    required String devolucionRfc3339,
    required int edadConductor,
  }) async {
    final d = await _post('/api/search', {
      // Una sola ubicación: la agencia, si se eligió; si no, la ciudad.
      'pickupDepotId': ?agenciaId,
      if (agenciaId == null) 'pickupCityId': ?ciudadId,
      'pickupAt': retiroRfc3339,
      'dropoffAt': devolucionRfc3339,
      'driverAge': edadConductor,
      'currency': 'USD',
    });
    return ResultadoBusqueda.fromJson(mapOf(d));
  }

  Future<Auto> auto(String id) async => Auto.fromJson(mapOf(await _get('/api/vehicles/${Uri.encodeComponent(id)}')));

  // ── Checkout (reserva atómica e individual: sin carrito) ────────────────────

  /// Extras y coberturas opcionales (GPS, silla de bebé, CDW…) con su precio por día.
  Future<List<Extra>> extras() async => mapearTolerante(extraerLista(await _get('/api/extras')), Extra.fromJson);

  /// Bloquea el auto 15 min mientras el cliente revisa y paga. Repetirlo devuelve el bloqueo vigente.
  Future<({String holdId, DateTime? expira})> bloquear(String searchToken, String vehiculoId) async {
    final d = mapOf(await _post('/api/checkout/hold', {'searchToken': searchToken, 'vehicleId': vehiculoId},
        timeout: ApiConfig.timeoutReserva));
    final holdId = firstString(d, const ['holdId', 'hold_id']);
    if (holdId == null) throw ApiException(500, 'El servidor no devolvió el bloqueo del vehículo.');
    return (holdId: holdId, expira: toDate(d['expiresAt']));
  }

  /// Precio congelado (15 min) con los extras elegidos.
  Future<VistaPrevia> vistaPrevia(String searchToken, String vehiculoId, {String? holdId, List<String> extras = const []}) async {
    final d = mapOf(await _post('/api/checkout/preview', {
      'searchToken': searchToken,
      'vehicleId': vehiculoId,
      'holdId': ?holdId,
      'extras': extras,
    }, timeout: ApiConfig.timeoutReserva));
    final precio = mapOf(d['price']);
    return VistaPrevia(
      orderPreviewId: firstString(d, const ['orderPreviewId']) ?? '',
      expira: toDate(d['expiresAt']),
      holdId: firstString(d, const ['holdId']),
      precio: precio.isEmpty ? null : DesglosePrecio.fromJson(precio),
    );
  }

  /// Paga (token de la pasarela simulada) y confirma en una sola petición. La [idempotencyKey] la genera
  /// la pantalla UNA vez por intento de compra y la reutiliza en los reintentos: el backend devuelve la
  /// misma reserva en vez de crear dos.
  Future<ReservaItem> confirmar({
    required String orderPreviewId,
    required String nombre,
    required String apellido,
    required String email,
    String? telefono,
    required String tokenPago,
    Facturacion? facturacion,
    required String idempotencyKey,
  }) async {
    final d = await _post('/api/checkout/confirm', {
      'orderPreviewId': orderPreviewId,
      'driver': {
        'firstName': nombre,
        'lastName': apellido,
        'email': email,
        if (telefono != null && telefono.isNotEmpty) 'phone': telefono,
      },
      'paymentToken': tokenPago,
      'billing': ?facturacion?.toJson(),
    }, idempotencyKey: idempotencyKey, timeout: ApiConfig.timeoutReserva);
    return ReservaItem.fromJson(mapOf(d));
  }

  // ── Mis reservas ────────────────────────────────────────────────────────────

  Future<List<ReservaItem>> misReservas() async =>
      mapearTolerante(extraerLista(await _get('/api/me/reservations')), ReservaItem.fromJson);

  Future<ReservaItem> reserva(String id) async =>
      ReservaItem.fromJson(mapOf(await _get('/api/me/reservations/${Uri.encodeComponent(id)}')));

  /// El backend decide si procede y calcula el cargo/reembolso (RN22); la app solo lo refleja.
  Future<ReservaItem> cancelar(String id) async => ReservaItem.fromJson(mapOf(
      await _post('/api/me/reservations/${Uri.encodeComponent(id)}/cancel', null, timeout: ApiConfig.timeoutReserva)));

  /// Voucher público con el enlace firmado que va en el QR.
  Future<Voucher> voucher(String localizador, String token) async => Voucher.fromJson(mapOf(
      await _get('/api/vouchers/${Uri.encodeComponent(localizador)}', query: {'t': token})));
}
