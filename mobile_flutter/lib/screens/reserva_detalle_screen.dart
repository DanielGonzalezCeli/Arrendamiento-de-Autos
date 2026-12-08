import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/reserva_item.dart';
import '../services/api_service.dart';
import '../services/fechas.dart';
import '../theme.dart';
import '../widgets/imagen_auto.dart';
import '../widgets/sondeo.dart';
import 'mis_reservas_screen.dart' show EtiquetaEstado;
import 'voucher_screen.dart';

/// Detalle de una reserva propia (GET /api/me/reservations/{id}) con voucher y cancelación.
/// Se refresca solo cada 12 s: si la agencia entrega el auto, aquí se ve "En curso" sin recargar.
/// Al salir devuelve la reserva actualizada si cambió (para que la lista la refleje al instante).
class ReservaDetalleScreen extends StatefulWidget {
  const ReservaDetalleScreen({super.key, required this.reserva});
  final ReservaItem reserva;

  @override
  State<ReservaDetalleScreen> createState() => _ReservaDetalleScreenState();
}

class _ReservaDetalleScreenState extends State<ReservaDetalleScreen> with WidgetsBindingObserver, Sondeo {
  late final ApiService _api = context.read<ApiService>();
  late ReservaItem _r = widget.reserva;
  bool _cambio = false;
  bool _cancelando = false;

  /// Al cancelar sube la época: un sondeo que salió antes (con el estado viejo) ya no pisa la respuesta.
  int _epoca = 0;
  bool _sondeando = false;

  @override
  void initState() {
    super.initState();
    iniciarSondeo();
    alSondear();
  }

  @override
  Future<void> alSondear() async {
    if (_sondeando || _cancelando) return;
    _sondeando = true;
    final epoca = _epoca;
    try {
      final r = await _api.reserva(_r.id);
      if (mounted && epoca == _epoca && r.id.isNotEmpty) {
        setState(() {
          _cambio = _cambio || r.estado != _r.estado || r.estadoAlquiler != _r.estadoAlquiler;
          _r = r;
        });
      }
    } catch (_) {
      // Silencioso: se mantiene lo último que se mostró.
    } finally {
      _sondeando = false;
    }
  }

  Future<void> _refrescar() async {
    _sondeando = false;
    await alSondear();
  }

  Future<void> _confirmarCancelacion() async {
    final r = _r;
    final conCargo = r.cancelacionConCargo;
    final reembolso = r.reembolsoEstimado;
    final acepta = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Cancelar esta reserva?'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Se anulará la reserva ${r.localizador} y el ${r.vehiculo} volverá a estar disponible para otros clientes. '
              'Esta acción no se puede deshacer.'),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: conCargo ? Colors.orange.shade50 : const Color(0xFFE6F4F1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              conCargo
                  ? 'Faltan menos de 24 h para el retiro: se retiene un día de tarifa'
                      '${r.tarifaDiaria == null ? '' : ' (${Fechas.dinero(r.tarifaDiaria, r.moneda)})'}.'
                      '${reembolso == null ? '' : '\nReembolso estimado: ${Fechas.dinero(reembolso, r.moneda)}.'}'
                  : 'Reembolso: ${Fechas.dinero(reembolso, r.moneda)} (100 %, sin penalización).',
            ),
          ),
          const SizedBox(height: 6),
          const Text('El monto final lo calcula RutaLibre al cancelar.', style: TextStyle(fontSize: 12)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Volver')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sí, cancelar'),
          ),
        ],
      ),
    );
    if (acepta == true) await _cancelar();
  }

  Future<void> _cancelar() async {
    if (_cancelando) return; // doble toque
    setState(() => _cancelando = true);
    ++_epoca;
    try {
      final cancelada = await _api.cancelar(_r.id);
      if (!mounted) return;
      setState(() {
        _r = cancelada; // la respuesta del backend es la fuente de verdad, se muestra al instante
        _cambio = true;
      });
      await _mostrarCancelada(cancelada);
    } catch (e) {
      if (!mounted) return;
      final mensaje = switch (e) {
        ApiException() => e.mensaje,
        TimeoutException() => 'No llegó la respuesta. Desliza hacia abajo para ver si la cancelación se aplicó.',
        _ => 'No hay conexión con RutaLibre. Revisa tu internet.',
      };
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensaje)));
      _refrescar(); // el estado real lo dice el backend (p. ej. si ya no era cancelable)
    } finally {
      if (mounted) setState(() => _cancelando = false);
    }
  }

  Future<void> _mostrarCancelada(ReservaItem r) => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.check_circle, color: Marca.primario, size: 40),
          title: const Text('Reserva cancelada'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (r.codigoReembolso != null) Text('Código de reembolso: ${r.codigoReembolso}'),
            if (r.montoReembolso != null)
              Text('Monto reembolsado: ${Fechas.dinero(r.montoReembolso, r.moneda)}'
                  '${r.porcentajeReembolso == null ? '' : ' (${r.porcentajeReembolso} %)'}'),
            Text(r.cargoCancelacion != null && r.cargoCancelacion! > 0
                ? 'Penalización: ${Fechas.dinero(r.cargoCancelacion, r.moneda)}'
                : 'Sin penalización.'),
            const SizedBox(height: 8),
            const Text('El vehículo quedó disponible de nuevo.'),
          ]),
          actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Entendido'))],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final r = _r;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _cambio ? _r : null);
      },
      child: Scaffold(
        appBar: AppBar(title: Text(r.localizador)),
        body: RefreshIndicator(
          onRefresh: _refrescar,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              ImagenAuto(url: r.imagenUrl, alto: 190),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(r.vehiculo, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800))),
                    EtiquetaEstado(reserva: r),
                  ]),
                  if (r.categoria != null) Text('Categoría ${r.categoria}', style: TextStyle(color: Colors.grey.shade700)),
                  const SizedBox(height: 12),
                  _Dato('Recogida', '${Fechas.larga(r.retiro)}\n${r.agenciaRetiro ?? ''}'.trim()),
                  _Dato('Devolución', '${Fechas.larga(r.devolucion)}\n${r.agenciaDevolucion ?? ''}'.trim()),
                  _Dato('Total', Fechas.dinero(r.total, r.moneda)),
                  const SizedBox(height: 12),
                  if (!r.cancelada && r.tokenVoucher != null)
                    OutlinedButton.icon(
                      onPressed: () => conSondeoPausado(() => Navigator.push<void>(
                          context, MaterialPageRoute(builder: (_) => VoucherScreen(reserva: r)))),
                      icon: const Icon(Icons.qr_code_2),
                      label: const Text('Ver voucher (QR)'),
                    ),
                  const SizedBox(height: 16),
                  _seccionCancelacion(r),
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _seccionCancelacion(ReservaItem r) {
    if (r.cancelada) {
      return _Caja(
        color: Colors.red.shade50,
        children: [
          Text('Cancelada${r.canceladaEn == null ? '' : ' el ${Fechas.larga(r.canceladaEn)}'}.',
              style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(r.cargoCancelacion != null && r.cargoCancelacion! > 0
              ? 'Penalización: ${Fechas.dinero(r.cargoCancelacion, r.moneda)}.'
              : 'Sin penalización.'),
          if (r.montoReembolso != null)
            Text('Reembolso${r.codigoReembolso == null ? '' : ' ${r.codigoReembolso}'}: '
                '${Fechas.dinero(r.montoReembolso, r.moneda)}'
                '${r.porcentajeReembolso == null ? '' : ' (${r.porcentajeReembolso} %)'}.'),
        ],
      );
    }
    if (r.puedeCancelar) {
      return _Caja(
        color: Colors.white,
        children: [
          const Text('Cancelar reserva', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 4),
          Text(r.cancelacionConCargo ? 'Faltan menos de 24 h: se cobrará un día de tarifa.' : 'Aún puedes cancelar sin costo.'),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: Colors.red.shade700),
            onPressed: _cancelando ? null : _confirmarCancelacion,
            icon: _cancelando
                ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.cancel_outlined),
            label: Text(_cancelando ? 'Cancelando…' : 'Cancelar reserva'),
          ),
        ],
      );
    }
    final texto = switch (r.estadoAlquiler) {
      'PICKED_UP' => 'Vehículo entregado / Alquiler en curso (no cancelable).',
      'RETURNED' => 'Alquiler finalizado: el vehículo ya fue devuelto.',
      _ => 'Ya pasó la hora de recogida: la reserva no se puede cancelar.',
    };
    return _Caja(color: Colors.blue.shade50, children: [Text(texto)]);
  }
}

class _Caja extends StatelessWidget {
  const _Caja({required this.color, required this.children});
  final Color color;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE7E5E4)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
      );
}

class _Dato extends StatelessWidget {
  const _Dato(this.titulo, this.valor);
  final String titulo;
  final String valor;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titulo, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
          Text(valor, style: const TextStyle(fontWeight: FontWeight.w600)),
        ]),
      );
}
