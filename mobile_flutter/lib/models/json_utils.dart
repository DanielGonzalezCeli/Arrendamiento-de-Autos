// Helpers tolerantes para leer JSON (guía RDA3 §4.1): nunca lanzan y nunca inventan valores.
// Un cast directo (`as int`, `as List`) revienta en tiempo de ejecución si el backend cambia un tipo.

/// Primer valor no vacío entre [keys], como texto. Ignora mapas y listas.
String? firstString(Map<String, dynamic> json, List<String> keys) {
  for (final k in keys) {
    final v = json[k];
    if (v == null || v is Map || v is List) continue;
    final s = v.toString().trim();
    if (s.isNotEmpty) return s;
  }
  return null;
}

/// Número desde 45, 45.5, "45.00", "$1,250.50" o {total|amount|value: ...}. Null si no se puede leer.
double? toDouble(dynamic v) {
  if (v == null || v is bool) return null;
  if (v is num) return v.toDouble();
  if (v is String) {
    final limpio = v.replaceAll(RegExp(r'[^0-9.\-]'), '');
    return double.tryParse(limpio);
  }
  if (v is Map) {
    for (final k in const ['total', 'amount', 'value', 'precio', 'price']) {
      final r = toDouble(v[k]);
      if (r != null) return r;
    }
  }
  return null;
}

int? toInt(dynamic v) => toDouble(v)?.round();

bool? toBool(dynamic v) {
  if (v is bool) return v;
  if (v is String) {
    if (v.toLowerCase() == 'true') return true;
    if (v.toLowerCase() == 'false') return false;
  }
  return null;
}

/// Fecha ISO-8601 / RFC 3339 → DateTime local. Null si no se puede interpretar.
DateTime? toDate(dynamic v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;

/// Sub-objeto como mapa (vacío si no existe o no es un objeto).
Map<String, dynamic> mapOf(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : const {};

/// Lista de objetos desde `[...]`, `{data: [...]}`, `{items: [...]}` o `{results: [...]}`.
List<Map<String, dynamic>> extraerLista(dynamic decoded) {
  dynamic lista = decoded;
  if (decoded is Map) {
    lista = decoded['data'] ?? decoded['items'] ?? decoded['results'] ?? decoded['content'];
  }
  if (lista is! List) return const [];
  return lista.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList();
}

/// Lista de textos (ignora lo que no sea texto o número).
List<String> listaTextos(dynamic v) =>
    v is List ? v.where((e) => e is String || e is num).map((e) => e.toString()).toList() : const [];

/// Mapea cada elemento con [fromJson]; un elemento malformado se descarta sin tumbar la lista.
List<T> mapearTolerante<T>(List<Map<String, dynamic>> items, T Function(Map<String, dynamic>) fromJson) {
  final salida = <T>[];
  for (final json in items) {
    try {
      salida.add(fromJson(json));
    } catch (_) {
      // Ítem malformado: se omite.
    }
  }
  return salida;
}
