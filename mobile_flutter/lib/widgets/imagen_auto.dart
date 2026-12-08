import 'package:material_ui/material_ui.dart';

import '../config/api_config.dart';

/// Foto del auto que devuelve la API. Sin foto (o si no carga) se muestra un ícono, no una imagen inventada.
class ImagenAuto extends StatelessWidget {
  const ImagenAuto({super.key, required this.url, this.alto = 180});
  final String? url;
  final double alto;

  @override
  Widget build(BuildContext context) {
    final sinFoto = Container(
      height: alto,
      color: const Color(0xFFEDEBE9),
      alignment: Alignment.center,
      child: Icon(Icons.directions_car_filled_rounded, size: alto * 0.4, color: Colors.grey.shade400),
    );
    if (url == null) return sinFoto;
    final asset = ApiConfig.assetFoto(url);
    if (asset != null) {
      return Image.asset(asset, height: alto, width: double.infinity, fit: BoxFit.cover, errorBuilder: (_, _, _) => sinFoto);
    }
    return Image.network(
      url!,
      height: alto,
      width: double.infinity,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => sinFoto,
      loadingBuilder: (_, hijo, progreso) => progreso == null
          ? hijo
          : Container(height: alto, color: const Color(0xFFEDEBE9), alignment: Alignment.center, child: const CircularProgressIndicator(strokeWidth: 2)),
    );
  }
}
