import 'package:material_ui/material_ui.dart';

/// Colores de la marca (mismos tonos que la web: verde azulado + ámbar de acento).
class Marca {
  static const primario = Color(0xFF0F766E);
  static const acento = Color(0xFFF59E0B);
  static const asfalto = Color(0xFF1C2431);
}

ThemeData temaRutaLibre() {
  final esquema = ColorScheme.fromSeed(seedColor: Marca.primario, primary: Marca.primario, secondary: Marca.acento);
  return ThemeData(
    useMaterial3: true,
    colorScheme: esquema,
    scaffoldBackgroundColor: const Color(0xFFF6F5F3),
    appBarTheme: const AppBarTheme(backgroundColor: Marca.asfalto, foregroundColor: Colors.white, centerTitle: false),
    cardTheme: CardThemeData(
      elevation: 0,
      color: Colors.white,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE7E5E4)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 48), // en columnas "stretch" ocupan todo el ancho; en filas, solo lo necesario
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}
