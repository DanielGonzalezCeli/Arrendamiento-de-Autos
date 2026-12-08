/// Validaciones de comodidad antes de llamar al backend. Son las mismas de la web
/// (frontend/src/lib/validation.ts y sri.ts); el backend vuelve a validar todo y sus errores por campo
/// (`invalidParams`) se muestran en el formulario.
class Validar {
  static final _nombrePersona = RegExp(r"^\p{L}+(?:[ '’-]\p{L}+)*$", unicode: true);
  static final _correo = RegExp(
      r'^[A-Za-z0-9](?:[A-Za-z0-9._%+-]*[A-Za-z0-9])?@(?:[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?\.)+[A-Za-z]{2,24}$');

  static String? nombre(String valor, String etiqueta) {
    final n = valor.trim();
    if (n.isEmpty) return 'Ingresa tu $etiqueta.';
    if (n.length < 2) return 'El $etiqueta debe tener al menos 2 letras.';
    if (n.length > 60) return 'El $etiqueta no puede superar 60 caracteres.';
    if (RegExp(r'\d').hasMatch(n)) return 'El $etiqueta no puede contener números.';
    if (!_nombrePersona.hasMatch(n)) return "El $etiqueta solo admite letras, espacios, apóstrofo (') o guion (-).";
    return null;
  }

  /// [reglasProveedor]: reglas de Gmail (registro y checkout). En el login se desactivan, como en la web.
  static String? correo(String valor, {bool reglasProveedor = true}) {
    final c = valor.trim();
    if (c.isEmpty) return 'Ingresa tu correo.';
    if (!c.contains('@')) return 'Falta la "@" (ej. nombre@dominio.com).';
    if (c.length > 120 || c.contains('..') || !_correo.hasMatch(c)) return 'Correo inválido: usa el formato nombre@dominio.com.';
    return reglasProveedor ? _problemaGmail(c) : null;
  }

  static String? _problemaGmail(String valor) {
    final partes = valor.trim().toLowerCase().split('@');
    if (partes.length != 2 || !{'gmail.com', 'googlemail.com'}.contains(partes[1])) return null;
    final mas = partes[0].indexOf('+');
    final usuario = mas < 0 ? partes[0] : partes[0].substring(0, mas);
    final etiqueta = mas < 0 ? null : partes[0].substring(mas + 1);
    if (!RegExp(r'^[a-z0-9.]+$').hasMatch(usuario)) return 'Un correo de Gmail solo admite letras, números y puntos.';
    if (usuario.startsWith('.') || usuario.endsWith('.') || usuario.contains('..')) {
      return 'Un correo de Gmail no puede empezar ni terminar con punto ni tener dos puntos seguidos.';
    }
    final largo = usuario.replaceAll('.', '').length;
    if (largo < 6 || largo > 30) return 'Un correo de Gmail tiene entre 6 y 30 caracteres antes de la @.';
    if (largo >= 8 && !RegExp(r'[a-z]').hasMatch(usuario)) return 'Un correo de Gmail de 8 o más caracteres debe incluir al menos una letra.';
    if (etiqueta != null && !RegExp(r'^[a-z0-9._-]+$').hasMatch(etiqueta)) {
      return 'La etiqueta después de "+" solo admite letras, números, punto, guion y guion bajo.';
    }
    return null;
  }

  static String? contrasena(String valor) {
    if (valor.length < 8) return 'Mínimo 8 caracteres.';
    if (valor.length > 72) return 'Máximo 72 caracteres.';
    if (!RegExp(r'[A-Za-z]').hasMatch(valor) || !RegExp(r'\d').hasMatch(valor)) return 'Debe combinar letras y números.';
    return null;
  }

  /// Teléfono opcional → E.164. "0991234567" (Ecuador) → "+593991234567"; "+57…" se deja igual.
  /// Devuelve null si está vacío. El backend valida el número completo por país.
  static String? telefonoE164(String valor) {
    final limpio = valor.replaceAll(RegExp(r'[\s()-]'), '');
    if (limpio.isEmpty) return null;
    if (limpio.startsWith('+')) return limpio;
    if (limpio.startsWith('0')) return '+593${limpio.substring(1)}';
    return '+593$limpio';
  }

  static String? telefono(String valor) {
    final e164 = telefonoE164(valor);
    if (e164 == null) return null;
    if (!RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(e164)) return 'Número inválido: usa 09XXXXXXXX o +código de país.';
    if (e164.startsWith('+593') && e164.length != 13) return 'Un celular de Ecuador tiene 10 dígitos (09XXXXXXXX).';
    return null;
  }

  // ── SRI (RN27) ─────────────────────────────────────────────────────────────

  /// Por encima de este total el SRI no admite facturar a consumidor final.
  static const maxConsumidorFinal = 50.0;

  static const tiposId = {'05': 'Cédula', '04': 'RUC', '06': 'Pasaporte', '07': 'Consumidor final'};

  static bool cedulaValida(String v) {
    if (!RegExp(r'^\d{10}$').hasMatch(v)) return false;
    final provincia = int.parse(v.substring(0, 2));
    if (!((provincia >= 1 && provincia <= 24) || provincia == 30) || int.parse(v[2]) >= 6) return false;
    var suma = 0;
    for (var i = 0; i < 9; i++) {
      final p = int.parse(v[i]) * (i.isEven ? 2 : 1);
      suma += p > 9 ? p - 9 : p;
    }
    return (10 - suma % 10) % 10 == int.parse(v[9]);
  }

  static int _mod11(String digitos, List<int> pesos) {
    var suma = 0;
    for (var i = 0; i < digitos.length; i++) {
      suma += int.parse(digitos[i]) * pesos[i];
    }
    final resto = 11 - suma % 11;
    return resto == 11 ? 0 : resto;
  }

  static bool rucValido(String v) {
    if (!RegExp(r'^\d{13}$').hasMatch(v) || v.endsWith('000')) return false;
    final tercero = int.parse(v[2]);
    if (tercero < 6) return cedulaValida(v.substring(0, 10));
    if (tercero == 9) return _mod11(v.substring(0, 9), const [4, 3, 2, 7, 6, 5, 4, 3, 2]) == int.parse(v[9]);
    if (tercero == 6) return _mod11(v.substring(0, 8), const [3, 2, 7, 6, 5, 4, 3, 2]) == int.parse(v[8]);
    return false;
  }

  static String normalizarId(String v) => v.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();

  static String? identificacion(String tipo, String valor) {
    final v = normalizarId(valor);
    if (tipo == '07') return null;
    if (v.isEmpty) return 'Ingresa el número de identificación.';
    if (tipo == '05' && !cedulaValida(v)) return 'La cédula no es válida (revisa los 10 dígitos).';
    if (tipo == '04' && !rucValido(v)) return 'El RUC no es válido (13 dígitos).';
    if (tipo == '06' && !RegExp(r'^[A-Z0-9]{5,20}$').hasMatch(v)) return 'El pasaporte debe tener de 5 a 20 letras o números.';
    return null;
  }
}
