import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/json_utils.dart';

/// Cliente autenticado (lo que devuelve ms-identidad junto al JWT).
class Usuario {
  final String id;
  final String email;
  final String nombre;
  final String apellido;
  final String? telefono;

  const Usuario({required this.id, required this.email, required this.nombre, required this.apellido, this.telefono});

  factory Usuario.fromJson(Map<String, dynamic> json) => Usuario(
        id: firstString(json, const ['id', 'sub']) ?? '',
        email: firstString(json, const ['email']) ?? '',
        nombre: firstString(json, const ['firstName', 'first_name', 'nombre']) ?? '',
        apellido: firstString(json, const ['lastName', 'last_name', 'apellido']) ?? '',
        telefono: firstString(json, const ['phone', 'telefono']),
      );

  Map<String, dynamic> toJson() =>
      {'id': id, 'email': email, 'firstName': nombre, 'lastName': apellido, 'phone': telefono};

  String get nombreCompleto => '$nombre $apellido'.trim();
}

/// Sesión del cliente: el JWT de ms-identidad (vigencia de 2 h) y sus datos básicos.
/// Solo se guarda el token del USUARIO; la app no contiene secretos del sistema (guía §5.2).
class Sesion {
  static const _claveToken = 'rutalibre.token';
  static const _claveUsuario = 'rutalibre.usuario';

  String? token;
  Usuario? usuario;

  bool get activa => token != null && !_expirado(token!);

  Future<void> cargar() async {
    final prefs = await SharedPreferences.getInstance();
    token = prefs.getString(_claveToken);
    final crudo = prefs.getString(_claveUsuario);
    if (crudo != null) {
      try {
        usuario = Usuario.fromJson(Map<String, dynamic>.from(jsonDecode(crudo) as Map));
      } catch (_) {
        usuario = null;
      }
    }
    if (token != null && _expirado(token!)) await cerrar();
  }

  Future<void> guardar(String nuevoToken, Usuario nuevoUsuario) async {
    token = nuevoToken;
    usuario = nuevoUsuario;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_claveToken, nuevoToken);
    await prefs.setString(_claveUsuario, jsonEncode(nuevoUsuario.toJson()));
  }

  Future<void> cerrar() async {
    token = null;
    usuario = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_claveToken);
    await prefs.remove(_claveUsuario);
  }

  /// Lee `exp` del JWT (sin verificar la firma: eso lo hace el backend) para no usar un token vencido.
  static bool _expirado(String jwt) {
    try {
      final partes = jwt.split('.');
      if (partes.length != 3) return true;
      final payload = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(partes[1]))));
      final exp = toInt(mapOf(payload)['exp']);
      if (exp == null) return false;
      return DateTime.fromMillisecondsSinceEpoch(exp * 1000).isBefore(DateTime.now().add(const Duration(seconds: 30)));
    } catch (_) {
      return true;
    }
  }
}
