import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:rutalibre_movil/main.dart';
import 'package:rutalibre_movil/models/criterios.dart';
import 'package:rutalibre_movil/services/api_service.dart';
import 'package:rutalibre_movil/services/sesion.dart';

/// Pruebas del catálogo con un HTTP simulado: no se llama a ninguna API real.
void main() {
  setUpAll(() => initializeDateFormatting('es'));

  http.Response json(Object body, [int status = 200]) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json'});

  final ciudades = [
    {
      'id': 1,
      'name': 'Quito',
      'airports': ['UIO'],
      'depots': [
        {'id': 3, 'name': 'Andes Rent a Car — Aeropuerto UIO'}
      ],
    }
  ];

  Future<void> abrir(WidgetTester tester, http.Response Function(http.Request) responder) async {
    final sesion = Sesion();
    final api = ApiService(sesion, cliente: MockClient((req) async => responder(req)));
    await tester.pumpWidget(RutaLibreApp(sesion: sesion, api: api));
    await tester.pumpAndSettle();
  }

  testWidgets('muestra las ofertas que devuelve la búsqueda', (tester) async {
    await abrir(tester, (req) {
      if (req.url.path == '/api/locations') return json(ciudades);
      return json({
        'searchToken': 'st',
        'offers': [
          {
            'vehicle': {'id': '7', 'displayName': 'Kia Sportage', 'category': {'name': 'SUV'}, 'seats': 5},
            'pickupDepot': {'id': 3, 'name': 'Andes Rent a Car — Aeropuerto UIO'},
            'availableUnits': 1,
            'price': {'currency': 'USD', 'rental_days': 3, 'lines': [], 'total': 138},
          }
        ],
      });
    });
    expect(find.text('Kia Sportage'), findsOneWidget);
    expect(find.text('¡Queda 1!'), findsOneWidget);
    expect(find.textContaining('Aeropuerto UIO · Andes Rent a Car'), findsOneWidget);
    expect(find.textContaining('1 auto disponible'), findsOneWidget);
  });

  testWidgets('lista vacía = estado vacío, sin autos inventados', (tester) async {
    await abrir(tester, (req) => req.url.path == '/api/locations' ? json(ciudades) : json({'searchToken': 'st', 'offers': []}));
    expect(find.text('No hay autos disponibles para esas fechas'), findsOneWidget);
  });

  testWidgets('error del servidor = mensaje claro y botón Reintentar', (tester) async {
    await abrir(tester, (_) => http.Response('Bad Gateway', 502));
    expect(find.textContaining('no está disponible'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
  });

  group('CriteriosBusqueda (mismas reglas que la web)', () {
    final ahora = DateTime.utc(2026, 11, 30, 15); // 10:00 en Ecuador
    CriteriosBusqueda base() => CriteriosBusqueda.porDefecto(ciudadId: 1, ubicacion: 'Quito', ahora: ahora);

    test('por defecto: en 2 días a las 10:00, por 3 días, 30 años', () {
      final c = base();
      expect(c.retiroRfc3339, '2026-12-02T10:00:00-05:00');
      expect(c.devolucionRfc3339, '2026-12-05T10:00:00-05:00');
      expect(c.validar(ahora: ahora), isNull);
    });

    test('rechaza devolución anterior, más de 30 días y edad fuera de rango', () {
      final c = base();
      expect(c.copiar(devolucion: c.retiro).validar(ahora: ahora), contains('posterior'));
      expect(c.copiar(devolucion: c.retiro.add(const Duration(days: 31))).validar(ahora: ahora), contains('30 días'));
      expect(c.copiar(edad: 17).validar(ahora: ahora), contains('18 y 99'));
      expect(c.copiar(retiro: DateTime(2026, 11, 29, 10)).validar(ahora: ahora), contains('pasada'));
    });
  });
}
