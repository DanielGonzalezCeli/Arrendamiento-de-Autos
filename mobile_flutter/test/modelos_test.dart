import 'package:flutter_test/flutter_test.dart';
import 'package:rutalibre_movil/models/auto.dart';
import 'package:rutalibre_movil/models/json_utils.dart';
import 'package:rutalibre_movil/models/reserva_item.dart';
import 'package:rutalibre_movil/services/pago_simulado.dart';

void main() {
  group('json_utils (nunca lanzan ni inventan)', () {
    test('toDouble acepta número, texto y objeto; null si no se puede', () {
      expect(toDouble(45), 45);
      expect(toDouble('45.50'), 45.5);
      expect(toDouble(r'$1,250.50'), 1250.5);
      expect(toDouble({'total': 30}), 30);
      expect(toDouble('sin precio'), isNull);
      expect(toDouble(null), isNull);
      expect(toDouble(true), isNull);
    });

    test('extraerLista acepta [..] y {data: [..]}', () {
      expect(extraerLista([{'a': 1}]), hasLength(1));
      expect(extraerLista({'data': [{'a': 1}, {'a': 2}]}), hasLength(2));
      expect(extraerLista({'otra': 1}), isEmpty);
      expect(extraerLista('texto'), isEmpty);
    });

    test('un ítem malformado no tumba la lista', () {
      final r = mapearTolerante<int>([{'n': 1}, {'n': 'x'}, {'n': 3}], (j) => j['n'] as int);
      expect(r, [1, 3]);
    });
  });

  group('Oferta y ResultadoBusqueda', () {
    test('lee la respuesta real de POST /api/search', () {
      final r = ResultadoBusqueda.fromJson({
        'searchToken': 'st-1',
        'expiresAt': '2026-12-01T10:30:00Z',
        'offers': [
          {
            'vehicle': {
              'id': '12',
              'displayName': 'Kia Sportage',
              'category': {'code': 'SUV', 'name': 'SUV'},
              'supplier': {'id': 1, 'name': 'Andes Rent a Car'},
              'transmission': 'AUTOMATIC',
              'seats': 5,
              'imageUrl': '/api/images/3',
            },
            'pickupDepot': {'id': 1, 'name': 'Aeropuerto UIO'},
            'availableUnits': 2,
            'price': {
              'currency': 'USD',
              'rental_days': 3,
              'lines': [
                {'code': 'BASE', 'description': 'Tarifa diaria', 'quantity': 3, 'unit_price': 40, 'amount': 120}
              ],
              'total': 138,
            },
          },
          {'vehicle': {}}, // sin id: se descarta
        ],
      });
      expect(r.searchToken, 'st-1');
      expect(r.ofertas, hasLength(1));
      final o = r.ofertas.single;
      expect(o.auto.nombre, 'Kia Sportage');
      expect(o.auto.categoria, 'SUV');
      expect(o.auto.transmisionTexto, 'Automático');
      expect(o.auto.imagenUrl, endsWith('/api/images/3'));
      expect(o.unidadesDisponibles, 2);
      expect(o.precio?.total, 138);
      expect(o.precio?.precioPorDia, 40);
    });

    test('precio ausente queda null (no se inventa)', () {
      final o = Oferta.fromJson({'vehicle': {'id': '1', 'displayName': 'X'}});
      expect(o.precio, isNull);
      expect(o.unidadesDisponibles, isNull);
    });
  });

  group('ReservaItem', () {
    test('lee la reserva de /api/me/reservations y el token del voucher', () {
      final r = ReservaItem.fromJson({
        'id': 'uuid-1',
        'locator': 'CARW2377',
        'status': 'CONFIRMED',
        'rentalStatus': 'NOT_STARTED',
        'pickupAt': '2026-12-10T15:00:00.000Z',
        'dropoffAt': '2026-12-12T15:00:00.000Z',
        'vehicle': {'display_name': 'Kia Sportage', 'category': {'name': 'SUV'}},
        'route': {'pickup': {'name': 'Aeropuerto UIO'}, 'dropoff': {'name': 'Aeropuerto UIO'}},
        'totalPrice': '138.00',
        'currency': 'USD',
        'canCancel': true,
        'refund': null,
        'voucherPath': '/voucher/CARW2377?t=abc.def',
      });
      expect(r.localizador, 'CARW2377');
      expect(r.total, 138);
      expect(r.puedeCancelar, isTrue);
      expect(r.estadoTexto, 'Confirmada');
      expect(r.tokenVoucher, 'abc.def');
      expect(r.agenciaRetiro, 'Aeropuerto UIO');
    });

    test('cancelada con reembolso', () {
      final r = ReservaItem.fromJson({
        'id': 'u',
        'locator': 'CAR1',
        'status': 'CANCELLED',
        'canCancel': false,
        'refund': {'refundId': 'REF-AUTO-1', 'amount': 99.5, 'percentage': 100, 'currency': 'USD'},
      });
      expect(r.cancelada, isTrue);
      expect(r.estadoTexto, 'Cancelada');
      expect(r.montoReembolso, 99.5);
      expect(r.porcentajeReembolso, 100);
    });
  });

  group('Cancelación (la app informa; el backend decide y calcula)', () {
    Map<String, dynamic> reserva(Duration faltan) => {
          'id': 'r',
          'locator': 'CAR9',
          'status': 'CONFIRMED',
          'canCancel': true,
          'pickupAt': DateTime.now().add(faltan).toUtc().toIso8601String(),
          'totalPrice': 110.4,
          'price': {
            'currency': 'USD',
            'lines': [
              {'code': 'BASE', 'description': 'Tarifa base', 'quantity': 3, 'unit_price': 32, 'amount': 96}
            ],
            'total': 110.4,
          },
        };

    test('con 24 h o más: sin cargo, reembolso del 100 %', () {
      final r = ReservaItem.fromJson(reserva(const Duration(days: 2)));
      expect(r.cancelacionConCargo, isFalse);
      expect(r.reembolsoEstimado, 110.4);
    });

    test('con menos de 24 h: se retiene un día de tarifa', () {
      final r = ReservaItem.fromJson(reserva(const Duration(hours: 5)));
      expect(r.cancelacionConCargo, isTrue);
      expect(r.tarifaDiaria, 32);
      expect(r.reembolsoEstimado, closeTo(78.4, 0.001));
    });

    test('lee el código de reembolso de la respuesta del cancel', () {
      final r = ReservaItem.fromJson({
        'id': 'r',
        'locator': 'CAR9',
        'status': 'CANCELLED',
        'refund': {'refundId': 'REF-AUTO-9', 'amount': 110.4, 'percentage': 100},
      });
      expect(r.codigoReembolso, 'REF-AUTO-9');
    });
  });

  group('PagoSimulado (mismas reglas que la web)', () {
    test('valida número, vencimiento y CVV', () {
      expect(PagoSimulado.validarNumero('4242 4242 4242 4242'), isNull);
      expect(PagoSimulado.validarNumero('4242 4242 4242 4241'), contains('no es válido'));
      expect(PagoSimulado.validarNumero('9999'), contains('no admitida'));
      expect(PagoSimulado.validarVencimiento('12/30', ahora: DateTime(2026, 11, 30)), isNull);
      expect(PagoSimulado.validarVencimiento('10/26', ahora: DateTime(2026, 11, 30)), contains('vencida'));
      expect(PagoSimulado.validarCvv('1234', '3782 822463 10005'), isNull); // Amex: 4 dígitos
      expect(PagoSimulado.validarCvv('123', '3782 822463 10005'), contains('4 dígitos'));
    });

    test('el token solo lleva la marca y los últimos 4 dígitos', () {
      final token = PagoSimulado.tokenizar('4000 0000 0000 0002');
      expect(token, matches(RegExp(r'^tok_sim_visa_0002_[0-9a-z]{8}$')));
      expect(token, isNot(contains('40000000')));
    });
  });
}
