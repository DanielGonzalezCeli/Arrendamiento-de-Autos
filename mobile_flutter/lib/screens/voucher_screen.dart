import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../models/reserva_item.dart';
import '../services/api_service.dart';
import '../services/fechas.dart';
import '../theme.dart';
import '../widgets/estados.dart';

/// Voucher de una reserva (GET /api/vouchers/{locator}?t=...). El QR contiene el enlace firmado real
/// (`url`) que devuelve el backend: la agencia lo escanea en el mostrador. Nada se genera en la app.
class VoucherScreen extends StatefulWidget {
  const VoucherScreen({super.key, required this.reserva, this.recienCreada = false});

  final ReservaItem reserva;

  /// true al llegar desde el pago (muestra "¡Reserva confirmada!").
  final bool recienCreada;

  @override
  State<VoucherScreen> createState() => _VoucherScreenState();
}

class _VoucherScreenState extends State<VoucherScreen> {
  late final ApiService _api = context.read<ApiService>();
  Voucher? _voucher;
  bool _cargando = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final token = widget.reserva.tokenVoucher;
    if (token == null) {
      setState(() {
        _cargando = false;
        _error = 'El servidor no informó el voucher de esta reserva.';
      });
      return;
    }
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final v = await _api.voucher(widget.reserva.localizador, token);
      if (mounted) setState(() => _voucher = v);
    } catch (e) {
      if (mounted) {
        setState(() => _error = switch (e) {
              ApiException() => e.mensaje,
              TimeoutException() => 'El servidor tardó demasiado en responder.',
              _ => 'No hay conexión con RutaLibre. Revisa tu internet.',
            });
      }
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Voucher ${widget.reserva.localizador}')),
      body: RefreshIndicator(onRefresh: _cargar, child: _contenido()),
    );
  }

  Widget _contenido() {
    final v = _voucher;
    if (v == null && _cargando) return const EstadoCargando(texto: 'Cargando tu voucher…');
    if (v == null) return EstadoError(mensaje: _error ?? 'No se pudo cargar el voucher.', alReintentar: _cargar);
    final r = widget.reserva;
    final texto = Theme.of(context).textTheme;
    final cancelada = v.estado == 'CANCELLED';
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        if (widget.recienCreada)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: const Color(0xFFE6F4F1), borderRadius: BorderRadius.circular(14)),
            child: const Row(children: [
              Icon(Icons.check_circle, color: Marca.primario, size: 30),
              SizedBox(width: 10),
              Expanded(
                child: Text('¡Reserva confirmada! Presenta este código en la agencia al retirar el auto.',
                    style: TextStyle(fontWeight: FontWeight.w600)),
              ),
            ]),
          ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(children: [
              Text('Código de reserva', style: texto.bodySmall),
              SelectableText(v.localizador,
                  style: texto.headlineMedium?.copyWith(fontWeight: FontWeight.w900, letterSpacing: 2)),
              const SizedBox(height: 12),
              if (cancelada)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('Reserva cancelada: este voucher ya no es válido.', textAlign: TextAlign.center),
                )
              else if (v.url.isEmpty)
                const Text('El servidor no devolvió el enlace del voucher.')
              else
                QrImageView(data: v.url, size: 230, backgroundColor: Colors.white),
              const SizedBox(height: 8),
              _Estado(texto: _estadoTexto(v)),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _Dato('Vehículo', [v.vehiculo, if (v.placa != null) 'Placa ${v.placa}'].join(' · ')),
              if (v.conductor != null) _Dato('Conductor', v.conductor!),
              _Dato('Recogida', '${Fechas.larga(v.retiro ?? r.retiro)}\n${v.agenciaRetiro ?? r.agenciaRetiro ?? ''}'.trim()),
              _Dato('Devolución', '${Fechas.larga(v.devolucion ?? r.devolucion)}\n${v.agenciaDevolucion ?? r.agenciaDevolucion ?? ''}'.trim()),
              _Dato('Total pagado', Fechas.dinero(v.total ?? r.total, v.moneda)),
            ]),
          ),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).popUntil((ruta) => ruta.isFirst),
          icon: const Icon(Icons.directions_car_outlined),
          label: const Text('Volver al catálogo'),
        ),
      ],
    );
  }

  static String _estadoTexto(Voucher v) => switch ((v.estado, v.estadoAlquiler)) {
        ('CANCELLED', _) => 'Cancelada',
        (_, 'PICKED_UP') => 'En curso',
        (_, 'RETURNED') => 'Finalizada',
        _ => 'Confirmada',
      };
}

class _Estado extends StatelessWidget {
  const _Estado({required this.texto});
  final String texto;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: texto == 'Cancelada' ? Colors.red.shade50 : const Color(0xFFE6F4F1),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(texto,
            style: TextStyle(fontWeight: FontWeight.w700, color: texto == 'Cancelada' ? Colors.red.shade800 : Marca.primario)),
      );
}

class _Dato extends StatelessWidget {
  const _Dato(this.titulo, this.valor);
  final String titulo;
  final String valor;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titulo, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
          Text(valor, style: const TextStyle(fontWeight: FontWeight.w600)),
        ]),
      );
}
