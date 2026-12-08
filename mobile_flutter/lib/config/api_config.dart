/// Configuración de la API. La URL se fija al compilar, sin editar código:
///   flutter run --dart-define=API_URL=http://10.0.2.2:3000        (RutaLibre local, desde el emulador)
///   flutter build apk --release                                     (por defecto: gateway en Azure)
///
/// Todas las llamadas pasan por el API Gateway, la única entrada pública de RutaLibre.
class ApiConfig {
  static const String baseUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'https://rutalibre-autos-api.azurewebsites.net',
  );

  static const Duration timeoutLectura = Duration(seconds: 20);

  /// Reservas y cancelaciones (guía RDA3 §1.1: 45 s).
  static const Duration timeoutReserva = Duration(seconds: 45);

  /// Convierte una ruta relativa de la API (p. ej. una foto `/api/images/3`) en URL absoluta.
  /// Las fotos `/cars/...` son archivos estáticos de la web; se dejan tal cual (ver [assetFoto]).
  static String? absoluta(String? ruta) {
    if (ruta == null || ruta.isEmpty) return null;
    if (ruta.startsWith('/cars/')) return ruta;
    if (ruta.startsWith('http://') || ruta.startsWith('https://')) return ruta;
    return '$baseUrl${ruta.startsWith('/') ? '' : '/'}$ruta';
  }

  /// "/cars/kia-picanto.jpg" → "assets/cars/kia-picanto.jpg" (la foto empaquetada en la app), o null.
  static String? assetFoto(String? ruta) =>
      ruta != null && ruta.startsWith('/cars/') ? 'assets${ruta.split('?').first}' : null;
}
