import 'package:flutter_test/flutter_test.dart';
import 'package:rutalibre_movil/services/validaciones.dart';

/// Mismas reglas que la web (validation.ts y sri.ts).
void main() {
  test('cédula y RUC con su dígito verificador', () {
    expect(Validar.identificacion('05', '1710034065'), isNull);
    expect(Validar.identificacion('05', '1710034066'), contains('no es válida'));
    expect(Validar.identificacion('04', '1710034065001'), isNull); // RUC de persona natural
    expect(Validar.identificacion('04', '1710034065000'), contains('RUC'));
    expect(Validar.identificacion('06', 'ab-12345'), isNull);
    expect(Validar.identificacion('06', 'A1'), contains('pasaporte'));
    expect(Validar.identificacion('07', ''), isNull); // consumidor final no lleva número
  });

  test('nombre, correo (reglas de Gmail) y contraseña', () {
    expect(Validar.nombre('María José', 'nombre'), isNull);
    expect(Validar.nombre("O'Neil-Ruiz", 'apellido'), isNull);
    expect(Validar.nombre('Ana2', 'nombre'), contains('números'));
    expect(Validar.correo('ana.perez@correo.ec'), isNull);
    expect(Validar.correo('ana@gmail.com'), contains('entre 6 y 30'));
    expect(Validar.correo('ana@gmail.com', reglasProveedor: false), isNull); // login
    expect(Validar.contrasena('solotexto'), contains('letras y números'));
    expect(Validar.contrasena('Clave2026'), isNull);
  });

  test('teléfono opcional a E.164', () {
    expect(Validar.telefonoE164(''), isNull);
    expect(Validar.telefonoE164('099 123 4567'), '+593991234567');
    expect(Validar.telefonoE164('+57 300 1234567'), '+573001234567');
    expect(Validar.telefono('0991234567'), isNull);
    expect(Validar.telefono('09912'), isNotNull);
  });
}
