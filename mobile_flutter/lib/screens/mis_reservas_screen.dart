import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/reserva_item.dart';
import '../services/api_service.dart';
import '../services/fechas.dart';
import '../services/sesion.dart';
import '../theme.dart';
import '../widgets/estados.dart';
import '../widgets/imagen_auto.dart';
import '../widgets/sondeo.dart';
import 'login_screen.dart';
import 'reserva_detalle_screen.dart';

/// Mis reservas (GET /api/me/reservations), con pull-to-refresh y refresco silencioso cada 12 s.
class MisReservasScreen extends StatefulWidget {
  const MisReservasScreen({super.key});

  @override
  State<MisReservasScreen> createState() => _MisReservasScreenState();
}

class _MisReservasScreenState extends State<MisReservasScreen> with WidgetsBindingObserver, Sondeo {
  late final ApiService _api = context.read<ApiService>();
  late final Sesion _sesion = context.read<Sesion>();

  List<ReservaItem>? _reservas;
  bool _cargando = false;
  String? _error;
  String? _aviso;

  /// Sube con cada carga visible; una respuesta de una época anterior se descarta.
  int _epoca = 0;
  bool _sondeando = false;

  @override
  void initState() {
    super.initState();
    iniciarSondeo();
    if (_sesion.activa) _cargar();
  }

  @override
  Future<void> alSondear() => _cargar(silencioso: true);

  Future<void> _cargar({bool silencioso = false}) async {
    if (!_sesion.activa) return;
    if (silencioso && (_sondeando || _cargando)) return;
    final epoca = silencioso ? _epoca : ++_epoca;
    if (silencioso) {
      _sondeando = true;
    } else {
      setState(() {
        _cargando = true;
        _error = null;
      });
    }
    try {
      final lista = await _api.misReservas();
      if (!mounted || epoca != _epoca) return;
      setState(() {
        _reservas = lista;
        _error = null;
        _aviso = null;
      });
    } catch (e) {
      if (!mounted || epoca != _epoca) return;
      final mensaje = _mensaje(e);
      setState(() {
        if (e is ApiException && e.sesionVencida) {
          _reservas = null; // la sesión se cerró: se muestra la invitación a iniciar sesión
        } else if (silencioso && _reservas != null) {
          _aviso = 'No se pudo actualizar: $mensaje';
        } else {
          _error = mensaje;
        }
      });
    } finally {
      if (silencioso) {
        _sondeando = false;
      } else if (mounted && epoca == _epoca) {
        setState(() => _cargando = false);
      }
    }
  }

  static String _mensaje(Object e) => switch (e) {
        ApiException() => e.mensaje,
        TimeoutException() => 'El servidor tardó demasiado en responder.',
        _ => 'No hay conexión con RutaLibre. Revisa tu internet.',
      };

  Future<void> _iniciarSesion() async {
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen(motivo: 'Inicia sesión para ver tus reservas')),
    );
    if (ok == true && mounted) _cargar();
  }

  Future<void> _abrir(ReservaItem r) async {
    final actualizada = await conSondeoPausado(
      () => Navigator.push<ReservaItem>(context, MaterialPageRoute(builder: (_) => ReservaDetalleScreen(reserva: r))),
    );
    // Si en el detalle se canceló, la lista refleja la respuesta del backend de inmediato.
    if (actualizada != null && mounted) {
      ++_epoca; // descarta cualquier sondeo en vuelo con el estado anterior
      setState(() => _reservas = [for (final x in _reservas ?? <ReservaItem>[]) x.id == actualizada.id ? actualizada : x]);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Mis reservas')),
        body: Column(children: [
          if (_aviso != null)
            MaterialBanner(
              content: Text(_aviso!),
              leading: const Icon(Icons.wifi_off_rounded),
              actions: [TextButton(onPressed: () => _cargar(), child: const Text('Reintentar'))],
            ),
          Expanded(child: RefreshIndicator(onRefresh: () => _cargar(), child: _contenido())),
        ]),
      );

  Widget _contenido() {
    if (!_sesion.activa) {
      return LayoutBuilder(
        builder: (context, c) => ListView(children: [
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: c.maxHeight),
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.lock_outline, size: 56, color: Colors.grey.shade500),
                const SizedBox(height: 12),
                const Text('Inicia sesión para ver tus reservas', textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton(onPressed: _iniciarSesion, child: const Text('Iniciar sesión')),
              ]),
            ),
          ),
        ]),
      );
    }
    final reservas = _reservas;
    if (reservas == null && _error == null) return const EstadoCargando(texto: 'Cargando tus reservas…');
    if (_error != null && reservas == null) return EstadoError(mensaje: _error!, alReintentar: () => _cargar());
    if (reservas!.isEmpty) {
      return const EstadoVacio(
        titulo: 'Aún no tienes reservas',
        detalle: 'Cuando reserves, aquí verás tu código, las fechas y el estado del alquiler.',
        icono: Icons.receipt_long_outlined,
      );
    }
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      itemCount: reservas.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (_, i) => _TarjetaReserva(reserva: reservas[i], alTocar: () => _abrir(reservas[i])),
    );
  }
}

class _TarjetaReserva extends StatelessWidget {
  const _TarjetaReserva({required this.reserva, required this.alTocar});
  final ReservaItem reserva;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final r = reserva;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: alTocar,
        child: Row(children: [
          SizedBox(width: 110, height: 110, child: ImagenAuto(url: r.imagenUrl, alto: 110)),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: Marca.asfalto, borderRadius: BorderRadius.circular(6)),
                    child: Text(r.localizador,
                        style: const TextStyle(color: Marca.acento, fontWeight: FontWeight.w800, fontSize: 12, letterSpacing: 1)),
                  ),
                  EtiquetaEstado(reserva: r),
                ]),
                const SizedBox(height: 6),
                Text(r.vehiculo, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                Text('${Fechas.corta(r.retiro)} → ${Fechas.corta(r.devolucion)}',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                const SizedBox(height: 4),
                Text(Fechas.dinero(r.total, r.moneda), style: const TextStyle(fontWeight: FontWeight.w800)),
              ]),
            ),
          ),
          const Icon(Icons.chevron_right),
          const SizedBox(width: 6),
        ]),
      ),
    );
  }
}

/// Etiqueta de estado (Confirmada / En curso / Finalizada / Cancelada).
class EtiquetaEstado extends StatelessWidget {
  const EtiquetaEstado({super.key, required this.reserva});
  final ReservaItem reserva;

  @override
  Widget build(BuildContext context) {
    final (fondo, color) = switch (reserva.estadoTexto) {
      'Cancelada' => (Colors.red.shade50, Colors.red.shade800),
      'En curso' => (Colors.blue.shade50, Colors.blue.shade800),
      'Finalizada' => (Colors.grey.shade200, Colors.grey.shade800),
      _ => (const Color(0xFFE6F4F1), Marca.primario),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(20)),
      child: Text(reserva.estadoTexto, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12)),
    );
  }
}
