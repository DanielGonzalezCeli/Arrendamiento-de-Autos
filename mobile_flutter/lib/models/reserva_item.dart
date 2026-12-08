import '../config/api_config.dart';
import 'json_utils.dart';
import 'precio.dart';

/// Reserva del cliente (GET /api/me/reservations y respuesta de /api/checkout/confirm).
class ReservaItem {
  final String id;
  final String localizador;
  final String estado; // CONFIRMED | CANCELLED | PENDING
  final String estadoAlquiler; // NOT_STARTED | PICKED_UP | RETURNED
  final DateTime? retiro;
  final DateTime? devolucion;
  final String vehiculo;
  final String? categoria;
  final String? imagenUrl;
  final String? agenciaRetiro;
  final String? agenciaDevolucion;
  final DesglosePrecio? precio;
  final double? total;
  final String moneda;
  final bool puedeCancelar; // lo decide el backend (canCancel)
  final DateTime? canceladaEn;
  final double? cargoCancelacion;
  final double? montoReembolso;
  final int? porcentajeReembolso;
  final String? codigoReembolso;
  final String? voucherPath;

  const ReservaItem({
    required this.id,
    required this.localizador,
    required this.estado,
    required this.estadoAlquiler,
    required this.vehiculo,
    required this.moneda,
    required this.puedeCancelar,
    this.retiro,
    this.devolucion,
    this.categoria,
    this.imagenUrl,
    this.agenciaRetiro,
    this.agenciaDevolucion,
    this.precio,
    this.total,
    this.canceladaEn,
    this.cargoCancelacion,
    this.montoReembolso,
    this.porcentajeReembolso,
    this.codigoReembolso,
    this.voucherPath,
  });

  factory ReservaItem.fromJson(Map<String, dynamic> json) {
    final vehiculo = mapOf(json['vehicle']);
    final ruta = mapOf(json['route']);
    final reembolso = mapOf(json['refund']);
    final precio = mapOf(json['price']);
    return ReservaItem(
      id: firstString(json, const ['id', 'reservation_id']) ?? '',
      localizador: firstString(json, const ['locator', 'pnr', 'codigo']) ?? '',
      estado: firstString(json, const ['status', 'estado']) ?? 'CONFIRMED',
      estadoAlquiler: firstString(json, const ['rentalStatus', 'rental_status']) ?? 'NOT_STARTED',
      retiro: toDate(json['pickupAt'] ?? mapOf(ruta['pickup'])['datetime']),
      devolucion: toDate(json['dropoffAt'] ?? mapOf(ruta['dropoff'])['datetime']),
      vehiculo: firstString(vehiculo, const ['display_name', 'displayName', 'name']) ?? 'Vehículo',
      categoria: firstString(mapOf(vehiculo['category']), const ['name']),
      imagenUrl: ApiConfig.absoluta(firstString(vehiculo, const ['image_url', 'imageUrl'])),
      agenciaRetiro: firstString(mapOf(ruta['pickup']), const ['name']),
      agenciaDevolucion: firstString(mapOf(ruta['dropoff']), const ['name']),
      precio: precio.isEmpty ? null : DesglosePrecio.fromJson(precio),
      total: toDouble(json['totalPrice'] ?? json['total']),
      moneda: firstString(json, const ['currency', 'moneda']) ?? 'USD',
      puedeCancelar: toBool(json['canCancel']) ?? false,
      canceladaEn: toDate(json['cancelledAt']),
      cargoCancelacion: toDouble(json['cancellationFee']),
      montoReembolso: toDouble(reembolso['amount']),
      porcentajeReembolso: toInt(reembolso['percentage']),
      codigoReembolso: firstString(reembolso, const ['refundId', 'refund_id']),
      voucherPath: firstString(json, const ['voucherPath']),
    );
  }

  bool get cancelada => estado == 'CANCELLED';

  /// Texto del estado para el cliente (combina estado de la orden y del alquiler).
  String get estadoTexto {
    if (cancelada) return 'Cancelada';
    return switch (estadoAlquiler) {
      'PICKED_UP' => 'En curso',
      'RETURNED' => 'Finalizada',
      _ => 'Confirmada',
    };
  }

  /// Política de la web (RN22): gratis con 24 h o más de anticipación; después se cobra un día.
  /// Solo informa: el backend decide (canCancel) y calcula el cargo real.
  bool get cancelacionConCargo {
    final r = retiro;
    return r != null && r.difference(DateTime.now()).inMinutes < 24 * 60;
  }

  /// Tarifa de un día (línea BASE): es lo que se retiene si se cancela con menos de 24 h.
  double? get tarifaDiaria => precio?.precioPorDia;

  /// Reembolso estimado con la regla de la web. El monto real lo calcula y devuelve el backend al cancelar.
  double? get reembolsoEstimado {
    final t = total;
    if (t == null) return null;
    if (!cancelacionConCargo) return t;
    final dia = tarifaDiaria;
    if (dia == null) return null;
    return (t - dia) < 0 ? 0 : t - dia;
  }

  /// Token firmado del voucher (`/voucher/{locator}?t=...`), necesario para GET /api/vouchers/{locator}.
  String? get tokenVoucher {
    final path = voucherPath;
    if (path == null) return null;
    return Uri.tryParse(path)?.queryParameters['t'];
  }
}

/// Voucher público (GET /api/vouchers/{locator}?t=...). `url` es el enlace firmado real que va en el QR.
class Voucher {
  final String localizador;
  final String url;
  final String vehiculo;
  final String? placa;
  final String? agenciaRetiro;
  final DateTime? retiro;
  final String? agenciaDevolucion;
  final DateTime? devolucion;
  final String? conductor;
  final double? total;
  final String moneda;
  final String estado;
  final String estadoAlquiler;

  const Voucher({
    required this.localizador,
    required this.url,
    required this.vehiculo,
    required this.moneda,
    required this.estado,
    required this.estadoAlquiler,
    this.placa,
    this.agenciaRetiro,
    this.retiro,
    this.agenciaDevolucion,
    this.devolucion,
    this.conductor,
    this.total,
  });

  factory Voucher.fromJson(Map<String, dynamic> json) {
    final vehiculo = mapOf(json['vehicle']);
    final retiro = mapOf(json['pickup']);
    final devolucion = mapOf(json['dropoff']);
    return Voucher(
      localizador: firstString(json, const ['locator']) ?? '',
      url: firstString(json, const ['url']) ?? '',
      vehiculo: firstString(vehiculo, const ['name']) ?? 'Vehículo',
      placa: firstString(vehiculo, const ['plate']),
      agenciaRetiro: firstString(retiro, const ['depot']),
      retiro: toDate(retiro['at']),
      agenciaDevolucion: firstString(devolucion, const ['depot']),
      devolucion: toDate(devolucion['at']),
      conductor: firstString(mapOf(json['driver']), const ['fullName']),
      total: toDouble(json['total']),
      moneda: firstString(json, const ['currency']) ?? 'USD',
      estado: firstString(json, const ['status']) ?? 'CONFIRMED',
      estadoAlquiler: firstString(json, const ['rentalStatus']) ?? 'NOT_STARTED',
    );
  }
}
