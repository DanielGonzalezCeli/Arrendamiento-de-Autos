import 'dart:math';

/// Pasarela de pagos SIMULADA ("RutaPay, entorno de pruebas"), igual que en la web.
///
/// Como una pasarela real, la tarjeta se valida y se "tokeniza" en el teléfono: al backend solo llega
/// `tok_sim_<marca>_<últimos 4>_<nonce>`. El número completo y el CVV nunca salen del dispositivo.
/// El backend autoriza el token (terminación 0002 = rechazada, 9995 = fondos insuficientes).
class MarcaTarjeta {
  final String codigo;
  final String nombre;
  final RegExp patron;
  final List<int> longitudes;
  final int cvv;

  const MarcaTarjeta(this.codigo, this.nombre, this.patron, this.longitudes, this.cvv);
}

class PagoSimulado {
  static final List<MarcaTarjeta> marcas = [
    MarcaTarjeta('visa', 'Visa', RegExp(r'^4'), const [13, 16, 19], 3),
    MarcaTarjeta('mastercard', 'Mastercard', RegExp(r'^(5[1-5]|2(2[2-9]|[3-6]\d|7[01]|720))'), const [16], 3),
    MarcaTarjeta('amex', 'American Express', RegExp(r'^3[47]'), const [15], 4),
    MarcaTarjeta('diners', 'Diners Club', RegExp(r'^3(0[0-5]|[68])'), const [14], 3),
    MarcaTarjeta('discover', 'Discover', RegExp(r'^6(011|5|4[4-9])'), const [16], 3),
  ];

  /// Tarjetas de prueba (mismas que la web).
  static const tarjetasPrueba = [
    ('4242 4242 4242 4242', 'Visa · aprobada'),
    ('5555 5555 5555 4444', 'Mastercard · aprobada'),
    ('4000 0000 0000 0002', 'Rechazada por el banco'),
    ('4000 0000 0000 9995', 'Fondos insuficientes'),
  ];

  static String soloDigitos(String v) => v.replaceAll(RegExp(r'\D'), '');

  static MarcaTarjeta? detectarMarca(String numero) {
    final d = soloDigitos(numero);
    for (final m in marcas) {
      if (m.patron.hasMatch(d)) return m;
    }
    return null;
  }

  /// Algoritmo de Luhn: detecta errores de tipeo.
  static bool pasaLuhn(String numero) {
    final d = soloDigitos(numero);
    var suma = 0;
    for (var i = 0; i < d.length; i++) {
      var n = int.parse(d[d.length - 1 - i]);
      if (i.isOdd) {
        n *= 2;
        if (n > 9) n -= 9;
      }
      suma += n;
    }
    return d.isNotEmpty && suma % 10 == 0;
  }

  static String? validarNumero(String numero) {
    final d = soloDigitos(numero);
    if (d.isEmpty) return 'Ingresa el número de la tarjeta.';
    final marca = detectarMarca(d);
    if (marca == null) return 'Tarjeta no admitida (Visa, Mastercard, American Express, Diners o Discover).';
    if (!marca.longitudes.contains(d.length)) {
      return 'Una tarjeta ${marca.nombre} tiene ${marca.longitudes.join(' o ')} dígitos.';
    }
    if (!pasaLuhn(d)) return 'El número de tarjeta no es válido. Revisa que esté bien escrito.';
    return null;
  }

  /// "MM/AA"; la tarjeta vale hasta el último día de ese mes.
  static String? validarVencimiento(String valor, {DateTime? ahora}) {
    final m = RegExp(r'^(\d{2})/(\d{2})$').firstMatch(valor.trim());
    if (m == null) return 'Usa el formato MM/AA.';
    final mes = int.parse(m.group(1)!);
    final anio = 2000 + int.parse(m.group(2)!);
    if (mes < 1 || mes > 12) return 'El mes debe estar entre 01 y 12.';
    final hoy = ahora ?? DateTime.now();
    if (!DateTime(anio, mes + 1, 1).isAfter(hoy)) return 'La tarjeta está vencida.';
    if (anio > hoy.year + 20) return 'Revisa el año de vencimiento.';
    return null;
  }

  static String? validarCvv(String cvv, String numero) {
    final esperado = detectarMarca(numero)?.cvv ?? 3;
    if (!RegExp(r'^\d+$').hasMatch(cvv)) return 'Ingresa el código de seguridad.';
    if (cvv.length != esperado) return 'El código de seguridad tiene $esperado dígitos.';
    return null;
  }

  /// Tokeniza la tarjeta: solo la marca y los últimos 4 dígitos salen del teléfono.
  static String tokenizar(String numero, {Random? aleatorio}) {
    final d = soloDigitos(numero);
    final marca = detectarMarca(d);
    if (marca == null) throw ArgumentError('Tarjeta no admitida');
    final rnd = aleatorio ?? Random.secure();
    const alfabeto = '0123456789abcdefghijklmnopqrstuvwxyz';
    final nonce = List.generate(8, (_) => alfabeto[rnd.nextInt(alfabeto.length)]).join();
    return 'tok_sim_${marca.codigo}_${d.substring(d.length - 4)}_$nonce';
  }
}
