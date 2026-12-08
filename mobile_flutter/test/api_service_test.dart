import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rutalibre_movil/services/api_service.dart';
import 'package:rutalibre_movil/services/sesion.dart';

/// Pruebas del ApiService con un cliente HTTP simulado: no se llama a ninguna API real.
void main() {
  late List<http.Request> enviadas;

  ApiService servicio(http.Response Function(http.Request) responder, {String? token}) {
    enviadas = [];
    final sesion = Sesion()..token = token;
    return ApiService(sesion, cliente: MockClient((req) async {
      enviadas.add(req);
      return responder(req);
    }));
  }

  http.Response json(Object body, int status) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json'});

  test('envía Correlation-Id, JWT del cliente e Idempotency-Key en el confirm', () async {
    final api = servicio((_) => json({'id': 'r1', 'locator': 'CAR1', 'status': 'CONFIRMED', 'canCancel': true}, 201), token: 'jwt-cliente');
    final reserva = await api.confirmar(
      orderPreviewId: 'p1',
      nombre: 'Ana',
      apellido: 'Pérez',
      email: 'ana@correo.ec',
      tokenPago: 'tok_sim_visa_4242_abcdefgh',
      idempotencyKey: 'clave-1',
    );
    final req = enviadas.single;
    expect(req.url.path, '/api/checkout/confirm');
    expect(req.headers['Authorization'], 'Bearer jwt-cliente');
    expect(req.headers['Idempotency-Key'], 'clave-1');
    expect(req.headers['X-Correlation-Id'], startsWith('cid-movil-'));
    final body = jsonDecode(req.body) as Map;
    expect(body['paymentToken'], 'tok_sim_visa_4242_abcdefgh');
    expect(body.containsKey('billing'), isFalse);
    expect(reserva.localizador, 'CAR1');
  });

  test('los reintentos reutilizan la misma Idempotency-Key', () async {
    final api = servicio((_) => json({'id': 'r1', 'locator': 'CAR1'}, 200));
    for (var i = 0; i < 2; i++) {
      await api.confirmar(orderPreviewId: 'p', nombre: 'a', apellido: 'b', email: 'c@d.ec', tokenPago: 't', idempotencyKey: 'misma');
    }
    expect(enviadas.map((r) => r.headers['Idempotency-Key']).toSet(), {'misma'});
  });

  test('traduce ProblemDetails con errores por campo', () async {
    final api = servicio((_) => json({
          'title': 'Datos inválidos',
          'status': 400,
          'code': 'VALIDATION_FAILED',
          'detail': 'Revisa la facturación',
          'invalidParams': [
            {'name': 'billing.idNumber', 'reason': 'Cédula no válida'}
          ],
        }, 400));
    await expectLater(
      api.misReservas(),
      throwsA(isA<ApiException>()
          .having((e) => e.mensaje, 'mensaje', 'Revisa la facturación')
          .having((e) => e.campos['billing.idNumber'], 'campo', 'Cédula no válida')),
    );
  });

  test('un 401 con sesión avisa que la sesión venció', () async {
    var avisado = false;
    final api = servicio((_) => json({'title': 'No autenticado', 'status': 401}, 401), token: 'vencido');
    api.alVencerSesion = () => avisado = true;
    await expectLater(api.misReservas(), throwsA(isA<ApiException>().having((e) => e.sesionVencida, 'vencida', isTrue)));
    expect(avisado, isTrue);
  });

  test('un 502 sin JSON da un mensaje claro', () async {
    final api = servicio((_) => http.Response('Bad Gateway', 502));
    await expectLater(api.ciudades(), throwsA(isA<ApiException>().having((e) => e.mensaje, 'm', contains('no está disponible'))));
  });

  test('búsqueda: ciudad o agencia, fechas RFC 3339 y edad', () async {
    final api = servicio((_) => json({'searchToken': 'st', 'offers': []}, 200));
    final r = await api.buscar(ciudadId: 1, retiroRfc3339: '2026-12-10T10:00:00-05:00', devolucionRfc3339: '2026-12-12T10:00:00-05:00', edadConductor: 30);
    final body = jsonDecode(enviadas.single.body) as Map;
    expect(body, containsPair('pickupCityId', 1));
    expect(body.containsKey('pickupDepotId'), isFalse);
    expect(body['pickupAt'], '2026-12-10T10:00:00-05:00');
    expect(r.ofertas, isEmpty); // lista vacía = estado "No hay autos", nunca datos falsos
  });
}
