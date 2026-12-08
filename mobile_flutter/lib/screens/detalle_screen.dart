import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/auto.dart';
import '../models/criterios.dart';
import '../models/precio.dart';
import '../services/api_service.dart';
import '../services/fechas.dart';
import '../services/sesion.dart';
import '../theme.dart';
import '../widgets/imagen_auto.dart';
import '../widgets/oferta_card.dart';
import 'checkout_screen.dart';
import 'login_screen.dart';

/// Detalle de un auto: ficha (GET /api/vehicles/{id}), periodo, agencias y desglose de precio de la oferta.
/// El precio es el que calculó el backend en la búsqueda; la app no lo recalcula.
class DetalleScreen extends StatefulWidget {
  const DetalleScreen({super.key, required this.oferta, required this.searchToken, required this.criterios});

  final Oferta oferta;
  final String searchToken;
  final CriteriosBusqueda criterios;

  @override
  State<DetalleScreen> createState() => _DetalleScreenState();
}

class _DetalleScreenState extends State<DetalleScreen> {
  late final ApiService _api = context.read<ApiService>();

  /// Ficha completa del auto; mientras llega (o si falla) se usa la de la oferta.
  Auto? _ficha;
  bool _cargando = true;
  String? _aviso;

  @override
  void initState() {
    super.initState();
    _cargarFicha();
  }

  Future<void> _cargarFicha() async {
    setState(() {
      _cargando = true;
      _aviso = null;
    });
    try {
      final ficha = await _api.auto(widget.oferta.auto.id);
      if (!mounted) return;
      setState(() => _ficha = ficha);
    } catch (e) {
      if (!mounted) return;
      setState(() => _aviso = e is ApiException
          ? 'No se pudo cargar la ficha completa: ${e.mensaje}'
          : e is TimeoutException
              ? 'La ficha completa tardó demasiado; se muestran los datos de la búsqueda.'
              : 'Sin conexión; se muestran los datos de la búsqueda.');
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  /// La ficha completa manda; lo que no traiga se toma de la oferta.
  Auto get _auto {
    final o = widget.oferta.auto;
    final f = _ficha;
    if (f == null) return o;
    return Auto(
      id: o.id,
      nombre: f.nombre.isNotEmpty ? f.nombre : o.nombre,
      categoria: f.categoria ?? o.categoria,
      transmision: f.transmision ?? o.transmision,
      combustible: f.combustible ?? o.combustible,
      asientos: f.asientos ?? o.asientos,
      puertas: f.puertas ?? o.puertas,
      maletas: f.maletas ?? o.maletas,
      aireAcondicionado: f.aireAcondicionado ?? o.aireAcondicionado,
      imagenUrl: f.imagenUrl ?? o.imagenUrl,
      proveedor: f.proveedor ?? o.proveedor,
      descripcion: f.descripcion ?? o.descripcion,
    );
  }

  /// Reservar exige sesión del cliente (el checkout usa su JWT). Sin carrito: va directo al checkout.
  Future<void> _reservar() async {
    final sesion = context.read<Sesion>();
    if (!sesion.activa) {
      final ok = await Navigator.push<bool>(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen(motivo: 'Inicia sesión o crea tu cuenta para reservar')),
      );
      if (ok != true || !mounted) return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => CheckoutScreen(oferta: widget.oferta, searchToken: widget.searchToken, criterios: widget.criterios),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auto = _auto;
    final oferta = widget.oferta;
    final precio = oferta.precio;
    final texto = Theme.of(context).textTheme;
    final formato = DateFormat("EEEE d 'de' MMMM, HH:mm", 'es');

    return Scaffold(
      appBar: AppBar(title: Text(auto.nombre.isEmpty ? 'Detalle del auto' : auto.nombre)),
      body: RefreshIndicator(
        onRefresh: _cargarFicha,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            Stack(children: [
              ImagenAuto(url: auto.imagenUrl, alto: 230),
              if (_cargando) const Positioned(left: 0, right: 0, bottom: 0, child: LinearProgressIndicator(minHeight: 2)),
            ]),
            if (_aviso != null)
              MaterialBanner(
                content: Text(_aviso!),
                leading: const Icon(Icons.info_outline),
                actions: [TextButton(onPressed: _cargarFicha, child: const Text('Reintentar'))],
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (auto.proveedor != null)
                  Text(auto.proveedor!.toUpperCase(),
                      style: texto.labelMedium?.copyWith(color: Marca.primario, fontWeight: FontWeight.w700, letterSpacing: 0.6)),
                Text(auto.nombre, style: texto.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                if (auto.categoria != null)
                  Text('Categoría ${auto.categoria}', style: texto.bodyMedium?.copyWith(color: Colors.grey.shade700)),
                const SizedBox(height: 12),
                Caracteristicas(auto: auto),
                if (auto.descripcion != null) ...[
                  const SizedBox(height: 12),
                  Text(auto.descripcion!, style: texto.bodyMedium),
                ],
                if (oferta.unidadesDisponibles != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    oferta.unidadesDisponibles == 1
                        ? 'Queda 1 unidad para estas fechas'
                        : '${oferta.unidadesDisponibles} unidades disponibles para estas fechas',
                    style: TextStyle(color: (oferta.unidadesDisponibles ?? 9) <= 2 ? Colors.deepOrange.shade700 : Colors.grey.shade700),
                  ),
                ],
              ]),
            ),
            _Seccion(titulo: 'Tu alquiler', children: [
              _Fila(Icons.login_rounded, 'Recogida', formato.format(widget.criterios.retiro),
                  detalle: oferta.agenciaRetiro == null ? null : nombreAgencia(oferta.agenciaRetiro!.nombre),
                  direccion: oferta.agenciaRetiro?.direccion),
              _Fila(Icons.logout_rounded, 'Devolución', formato.format(widget.criterios.devolucion),
                  detalle: nombreAgencia((oferta.soloIda ? oferta.agenciaDevolucion : oferta.agenciaRetiro)?.nombre ?? ''),
                  direccion: (oferta.soloIda ? oferta.agenciaDevolucion : oferta.agenciaRetiro)?.direccion),
              _Fila(Icons.badge_outlined, 'Conductor', '${widget.criterios.edad} años'),
            ]),
            _Seccion(titulo: 'Precio', children: [
              if (precio == null)
                const Text('Precio no disponible')
              else
                _Desglose(precio: precio),
            ]),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(children: [
            Expanded(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Total', style: texto.bodySmall),
                Text(Fechas.dinero(precio?.total, precio?.moneda ?? 'USD'),
                    style: texto.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              ]),
            ),
            Expanded(
              child: FilledButton.icon(
                onPressed: precio?.total == null ? null : _reservar,
                icon: const Icon(Icons.event_available),
                label: const Text('Reservar'),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Seccion extends StatelessWidget {
  const _Seccion({required this.titulo, required this.children});
  final String titulo;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(titulo, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              ...children,
            ]),
          ),
        ),
      );
}

class _Fila extends StatelessWidget {
  const _Fila(this.icono, this.titulo, this.valor, {this.detalle, this.direccion});
  final IconData icono;
  final String titulo;
  final String valor;
  final String? detalle;
  final String? direccion;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icono, size: 20, color: Marca.primario),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(titulo, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
              Text(valor, style: const TextStyle(fontWeight: FontWeight.w600)),
              if (detalle != null && detalle!.isNotEmpty) Text(detalle!),
              if (direccion != null) Text(direccion!, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
            ]),
          ),
        ]),
      );
}

/// Líneas del desglose tal como las devuelve el backend (tarifa, recargos, extras, IVA) y el total.
class _Desglose extends StatelessWidget {
  const _Desglose({required this.precio});
  final DesglosePrecio precio;

  @override
  Widget build(BuildContext context) {
    Widget fila(String concepto, double? monto, {bool fuerte = false, String? nota}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(concepto, style: TextStyle(fontWeight: fuerte ? FontWeight.w800 : FontWeight.normal)),
                if (nota != null) Text(nota, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
              ]),
            ),
            Text(Fechas.dinero(monto, precio.moneda), style: TextStyle(fontWeight: fuerte ? FontWeight.w800 : FontWeight.w500)),
          ]),
        );

    String? nota(LineaPrecio l) {
      if (l.cantidad == null || l.precioUnitario == null || l.cantidad == 1) return null;
      final cantidad = l.cantidad! == l.cantidad!.roundToDouble() ? l.cantidad!.toInt().toString() : l.cantidad.toString();
      return '$cantidad × ${Fechas.dinero(l.precioUnitario, precio.moneda)}';
    }

    return Column(children: [
      for (final l in precio.lineas) fila(l.descripcion, l.monto, nota: nota(l)),
      if (precio.subtotal != null || precio.iva != null) const Divider(),
      if (precio.subtotal != null) fila('Subtotal', precio.subtotal),
      if (precio.iva != null)
        fila(precio.tasaIva == null ? 'IVA' : 'IVA ${_porcentaje(precio.tasaIva!)}', precio.iva),
      const Divider(),
      fila(precio.dias == null ? 'Total' : 'Total (${precio.dias} ${precio.dias == 1 ? 'día' : 'días'})', precio.total, fuerte: true),
    ]);
  }

  /// La tasa puede venir como 0.15 o como 15.
  static String _porcentaje(double tasa) {
    final p = tasa <= 1 ? tasa * 100 : tasa;
    return '${p == p.roundToDouble() ? p.toInt() : p.toStringAsFixed(1)} %';
  }
}
