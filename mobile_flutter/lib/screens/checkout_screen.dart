import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../models/auto.dart';
import '../models/criterios.dart';
import '../models/extra.dart';
import '../models/reserva_item.dart';
import '../services/api_service.dart';
import '../services/fechas.dart';
import '../services/sesion.dart';
import '../services/validaciones.dart';
import '../theme.dart';
import '../widgets/estados.dart';
import '../widgets/oferta_card.dart' show nombreAgencia;
import 'pago_screen.dart';
import 'voucher_screen.dart';

/// Checkout de UNA reserva (sin carrito): bloqueo del auto (hold, 15 min) → extras con precio congelado
/// (preview) → conductor y facturación → pago → un único POST /api/checkout/confirm con Idempotency-Key.
/// La app no calcula precios: el total es siempre el del preview del backend.
class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key, required this.oferta, required this.searchToken, required this.criterios});

  final Oferta oferta;
  final String searchToken;
  final CriteriosBusqueda criterios;

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  static const _uuid = Uuid();

  late final ApiService _api = context.read<ApiService>();
  final _form = GlobalKey<FormState>();

  // 1. Bloqueo
  ({String holdId, DateTime? expira})? _hold;
  bool _bloqueando = true;
  String? _errorBloqueo;
  Duration? _restante;
  Timer? _reloj;

  // 2. Extras y precio congelado
  List<Extra>? _extras;
  final _seleccion = <String>{};
  VistaPrevia? _preview;
  bool _calculando = false;
  String? _errorPreview;
  int _epocaPreview = 0;
  Timer? _espera;

  // 3. Conductor y facturación
  late final Usuario? _usuario = context.read<Sesion>().usuario;
  late final _nombre = TextEditingController(text: _usuario?.nombre ?? '');
  late final _apellido = TextEditingController(text: _usuario?.apellido ?? '');
  late final _correo = TextEditingController(text: _usuario?.email ?? '');
  late final _telefono = TextEditingController(text: _usuario?.telefono ?? '');
  String _tipoId = '05';
  final _numeroId = TextEditingController();
  late final _razonSocial = TextEditingController(text: _usuario?.nombreCompleto ?? '');
  final _direccion = TextEditingController();

  // 4. Confirmación
  /// Una clave por intento de compra (guía §1.1): se reutiliza si la red falla o hay timeout, así el
  /// reintento no crea dos reservas. Si el servidor ya respondió (p. ej. tarjeta rechazada), el siguiente
  /// intento es otro y usa una clave nueva (igual que la web).
  String _idempotencyKey = _uuid.v4();
  bool _pagando = false;
  String? _errorConfirmacion;
  Map<String, String> _camposServidor = const {};

  @override
  void initState() {
    super.initState();
    _bloquear();
    _cargarExtras();
  }

  @override
  void dispose() {
    _reloj?.cancel();
    _espera?.cancel();
    for (final c in [_nombre, _apellido, _correo, _telefono, _numeroId, _razonSocial, _direccion]) {
      c.dispose();
    }
    super.dispose();
  }

  static String _mensaje(Object e) => switch (e) {
        ApiException() => e.mensaje,
        TimeoutException() => 'El servidor tardó demasiado en responder.',
        _ => 'No hay conexión con RutaLibre. Revisa tu internet.',
      };

  Future<void> _bloquear() async {
    setState(() {
      _bloqueando = true;
      _errorBloqueo = null;
    });
    try {
      final hold = await _api.bloquear(widget.searchToken, widget.oferta.auto.id);
      if (!mounted) return;
      setState(() => _hold = hold);
      _iniciarReloj();
      await _calcularPrecio();
    } catch (e) {
      if (mounted) setState(() => _errorBloqueo = _mensaje(e));
    } finally {
      if (mounted) setState(() => _bloqueando = false);
    }
  }

  void _iniciarReloj() {
    _reloj?.cancel();
    void tic() {
      final expira = _hold?.expira;
      if (expira == null || !mounted) return;
      final r = expira.difference(DateTime.now());
      setState(() => _restante = r.isNegative ? Duration.zero : r);
      if (r.isNegative) _reloj?.cancel();
    }

    tic();
    _reloj = Timer.periodic(const Duration(seconds: 1), (_) => tic());
  }

  bool get _vencido => _restante == Duration.zero;

  Future<void> _cargarExtras() async {
    try {
      final extras = await _api.extras();
      if (mounted) setState(() => _extras = extras);
    } catch (_) {
      if (mounted) setState(() => _extras = const []); // sin extras se puede reservar igual
    }
  }

  void _alternarExtra(String codigo) {
    setState(() => _seleccion.contains(codigo) ? _seleccion.remove(codigo) : _seleccion.add(codigo));
    // Se espera un momento por si el cliente marca varios extras seguidos.
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 350), _calcularPrecio);
  }

  /// Precio congelado (POST /api/checkout/preview) con los extras elegidos. Solo vale la última respuesta.
  Future<void> _calcularPrecio() async {
    final hold = _hold;
    if (hold == null) return;
    final epoca = ++_epocaPreview;
    setState(() {
      _calculando = true;
      _errorPreview = null;
    });
    try {
      final p = await _api.vistaPrevia(widget.searchToken, widget.oferta.auto.id,
          holdId: hold.holdId, extras: _seleccion.toList()..sort());
      if (mounted && epoca == _epocaPreview) setState(() => _preview = p);
    } catch (e) {
      if (mounted && epoca == _epocaPreview) setState(() => _errorPreview = _mensaje(e));
    } finally {
      if (mounted && epoca == _epocaPreview) setState(() => _calculando = false);
    }
  }

  double? get _total => _preview?.precio?.total;

  /// El SRI no admite consumidor final por encima de USD 50: si el total lo supera, se pide cédula.
  String get _tipoEfectivo => _tipoId == '07' && (_total ?? 0) > Validar.maxConsumidorFinal ? '05' : _tipoId;

  Facturacion get _facturacion => _tipoEfectivo == '07'
      ? Facturacion(tipoId: '07', email: _correo.text.trim())
      : Facturacion(
          tipoId: _tipoEfectivo,
          numeroId: Validar.normalizarId(_numeroId.text),
          nombre: _razonSocial.text.trim(),
          direccion: _direccion.text.trim(),
          email: _correo.text.trim(),
        );

  /// Llamado por la pasarela con el token de la tarjeta.
  Future<ReservaItem> _confirmar(String tokenPago) async {
    final preview = _preview!;
    try {
      return await _api.confirmar(
        orderPreviewId: preview.orderPreviewId,
        nombre: _nombre.text.trim(),
        apellido: _apellido.text.trim(),
        email: _correo.text.trim(),
        telefono: Validar.telefonoE164(_telefono.text),
        tokenPago: tokenPago,
        facturacion: _facturacion,
        idempotencyKey: _idempotencyKey,
      );
    } on ApiException {
      _idempotencyKey = _uuid.v4(); // el servidor respondió: el próximo intento es otro
      rethrow;
    }
    // TimeoutException / sin red: se conserva la clave; reintentar devuelve la misma reserva si ya se creó.
  }

  Future<void> _continuarAlPago() async {
    if (_pagando) return;
    setState(() {
      _errorConfirmacion = null;
      _camposServidor = const {};
    });
    if (!_form.currentState!.validate() || _primerError() != null) {
      _mostrar(_primerError() ?? 'Revisa los datos marcados en rojo.');
      return;
    }
    final total = _total;
    if (total == null || _preview == null || _vencido) return;
    setState(() => _pagando = true);
    final resultado = await Navigator.push<Object>(
      context,
      MaterialPageRoute(
        builder: (_) => PagoScreen(
          monto: total,
          moneda: _preview!.precio?.moneda ?? 'USD',
          titular: '${_nombre.text.trim()} ${_apellido.text.trim()}'.trim().toUpperCase(),
          pagar: _confirmar,
        ),
      ),
    );
    if (!mounted) return;
    setState(() => _pagando = false);
    if (resultado is ReservaItem) {
      // Reserva creada: el catálogo queda debajo y se muestra el voucher.
      final navegador = Navigator.of(context);
      navegador.popUntil((r) => r.isFirst);
      navegador.push(MaterialPageRoute<void>(builder: (_) => VoucherScreen(reserva: resultado, recienCreada: true)));
      return;
    }
    if (resultado == null) return; // el cliente cerró la pasarela
    setState(() {
      if (resultado is ApiException) {
        _errorConfirmacion = resultado.mensaje;
        _camposServidor = resultado.campos;
      } else if (resultado is TimeoutException) {
        _errorConfirmacion =
            'No llegó la respuesta del servidor. Puedes volver a intentar el pago: no se creará una reserva duplicada.';
      } else {
        _errorConfirmacion = '${_mensaje(resultado)} Puedes reintentar: no se creará una reserva duplicada.';
      }
    });
    if (_camposServidor.isNotEmpty) _form.currentState!.validate();
    // Un preview vencido o usado necesita uno nuevo antes de reintentar.
    if (resultado is ApiException && (resultado.status == 409 || resultado.status == 410 || resultado.status == 404)) {
      _calcularPrecio();
    }
  }

  /// Respaldo de la validación del formulario (mismas reglas), por si algún campo no estuviera montado.
  String? _primerError() {
    final tipo = _tipoEfectivo;
    return Validar.nombre(_nombre.text, 'nombre') ??
        Validar.nombre(_apellido.text, 'apellido') ??
        Validar.correo(_correo.text) ??
        Validar.telefono(_telefono.text) ??
        Validar.identificacion(tipo, _numeroId.text) ??
        (tipo != '07' && _razonSocial.text.trim().length < 3 ? 'Ingresa el nombre o la razón social.' : null);
  }

  void _mostrar(String texto) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(texto)));

  String? Function(String?) _validador(String campo, String? Function(String) regla) =>
      (v) => _camposServidor[campo] ?? regla(v ?? '');

  @override
  Widget build(BuildContext context) {
    final auto = widget.oferta.auto;
    return Scaffold(
      appBar: AppBar(title: const Text('Completa tu reserva')),
      body: _cuerpo(auto),
      bottomNavigationBar: _hold == null ? null : _barraPago(),
    );
  }

  Widget _cuerpo(Auto auto) {
    if (_bloqueando && _hold == null) return const EstadoCargando(texto: 'Bloqueando el vehículo para ti…');
    if (_errorBloqueo != null && _hold == null) {
      return EstadoError(mensaje: _errorBloqueo!, alReintentar: _bloquear);
    }
    final precio = _preview?.precio;
    // SingleChildScrollView (no ListView): todos los campos existen siempre, así el Form valida también
    // los que están fuera de la pantalla.
    return Form(
      key: _form,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _avisoBloqueo(),
          const SizedBox(height: 12),
          _Tarjeta(
            titulo: auto.nombre,
            subtitulo: [auto.proveedor, auto.categoria].whereType<String>().join(' · '),
            children: [
              Text('Recogida: ${Fechas.diaHoraPared(widget.criterios.retiro)}'
                  '${widget.oferta.agenciaRetiro == null ? '' : '\n${nombreAgencia(widget.oferta.agenciaRetiro!.nombre)}'}'),
              const SizedBox(height: 6),
              Text('Devolución: ${Fechas.diaHoraPared(widget.criterios.devolucion)}'),
            ],
          ),
          const SizedBox(height: 12),
          _Tarjeta(titulo: '1. Extras y coberturas', subtitulo: 'Opcionales. El total se actualiza al instante.', children: [
            if (_extras == null)
              const Padding(padding: EdgeInsets.all(8), child: Center(child: CircularProgressIndicator()))
            else if (_extras!.isEmpty)
              const Text('No hay extras disponibles.')
            else
              for (final e in _extras!)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _seleccion.contains(e.codigo),
                  onChanged: _vencido ? null : (_) => _alternarExtra(e.codigo),
                  title: Text(e.nombre),
                  subtitle: Text([
                    if (e.precioPorDia != null) '${Fechas.dinero(e.precioPorDia, 'USD')} por día',
                    if (e.precioMaximo != null) 'máx. ${Fechas.dinero(e.precioMaximo, 'USD')}',
                    ?e.descripcion,
                  ].join(' · ')),
                ),
          ]),
          const SizedBox(height: 12),
          _Tarjeta(titulo: '2. Conductor principal', children: [
            TextFormField(
              controller: _nombre,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nombre'),
              validator: _validador('driver.firstName', (v) => Validar.nombre(v, 'nombre')),
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _apellido,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Apellido'),
              validator: _validador('driver.lastName', (v) => Validar.nombre(v, 'apellido')),
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _correo,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'Correo'),
              validator: _validador('driver.email', Validar.correo),
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _telefono,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Teléfono (opcional)', hintText: '0991234567'),
              validator: _validador('driver.phone', Validar.telefono),
            ),
          ]),
          const SizedBox(height: 12),
          _facturacionForm(),
          const SizedBox(height: 12),
          _Tarjeta(titulo: 'Resumen del precio', children: [
            if (_errorPreview != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  Expanded(child: Text(_errorPreview!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
                  TextButton(onPressed: _calcularPrecio, child: const Text('Reintentar')),
                ]),
              ),
            if (precio == null)
              const Center(child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator()))
            else ...[
              for (final l in precio.lineas) _filaPrecio(l.descripcion, l.monto, precio.moneda),
              const Divider(),
              if (precio.subtotal != null) _filaPrecio('Subtotal', precio.subtotal, precio.moneda),
              if (precio.iva != null) _filaPrecio('IVA', precio.iva, precio.moneda),
              _filaPrecio('Total', precio.total, precio.moneda, fuerte: true),
            ],
          ]),
          if (_errorConfirmacion != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Theme.of(context).colorScheme.errorContainer, borderRadius: BorderRadius.circular(12)),
              child: Text(_errorConfirmacion!, style: TextStyle(color: Theme.of(context).colorScheme.onErrorContainer)),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            'Cancelación gratis hasta 24 h antes del retiro; con menos anticipación se cobra un día.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
          ),
        ]),
      ),
    );
  }

  Widget _avisoBloqueo() {
    if (_vencido) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Theme.of(context).colorScheme.errorContainer, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          const Expanded(child: Text('El bloqueo del vehículo expiró.')),
          TextButton(onPressed: _bloqueando ? null : _bloquear, child: const Text('Volver a bloquear')),
        ]),
      );
    }
    final r = _restante;
    final texto = r == null
        ? 'Vehículo bloqueado para ti.'
        : 'Vehículo bloqueado para ti por ${r.inMinutes}:${(r.inSeconds % 60).toString().padLeft(2, '0')} min.';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: const Color(0xFFE6F4F1), borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        const Icon(Icons.timer_outlined, color: Marca.primario),
        const SizedBox(width: 8),
        Expanded(child: Text(texto)),
      ]),
    );
  }

  Widget _facturacionForm() {
    final total = _total;
    final consumidorFinalPermitido = total != null && total <= Validar.maxConsumidorFinal;
    final tipo = _tipoEfectivo;
    return _Tarjeta(titulo: '3. Datos de facturación (SRI)', children: [
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (final MapEntry(key: codigo, value: nombre) in Validar.tiposId.entries)
          ChoiceChip(
            label: Text(nombre),
            selected: tipo == codigo,
            onSelected: codigo == '07' && !consumidorFinalPermitido ? null : (_) => setState(() => _tipoId = codigo),
          ),
      ]),
      if (!consumidorFinalPermitido)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('Consumidor final solo hasta USD 50: para este total se factura con cédula, RUC o pasaporte.',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
        ),
      if (tipo != '07') ...[
        const SizedBox(height: 10),
        TextFormField(
          key: ValueKey('id-$tipo'),
          controller: _numeroId,
          keyboardType: tipo == '06' ? TextInputType.text : TextInputType.number,
          decoration: InputDecoration(labelText: 'Número de ${Validar.tiposId[tipo]!.toLowerCase()}'),
          validator: _validador('billing.idNumber', (v) => Validar.identificacion(tipo, v)),
        ),
        const SizedBox(height: 10),
        TextFormField(
          controller: _razonSocial,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Nombre o razón social'),
          validator: _validador('billing.name', (v) => v.trim().length < 3 ? 'Ingresa el nombre o la razón social.' : null),
        ),
        const SizedBox(height: 10),
        TextFormField(
          controller: _direccion,
          decoration: const InputDecoration(labelText: 'Dirección (opcional)'),
          validator: _validador('billing.address', (_) => null),
        ),
      ] else
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text('La factura se emite a consumidor final y se envía a tu correo.'),
        ),
    ]);
  }

  Widget _filaPrecio(String concepto, double? monto, String moneda, {bool fuerte = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Expanded(child: Text(concepto, style: TextStyle(fontWeight: fuerte ? FontWeight.w800 : FontWeight.normal))),
          Text(Fechas.dinero(monto, moneda), style: TextStyle(fontWeight: fuerte ? FontWeight.w800 : FontWeight.w500)),
        ]),
      );

  Widget _barraPago() {
    final total = _total;
    final listo = total != null && !_calculando && !_vencido && !_pagando && _errorPreview == null;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Row(children: [
          Expanded(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_calculando ? 'Calculando…' : 'Total', style: Theme.of(context).textTheme.bodySmall),
              Text(Fechas.dinero(total, _preview?.precio?.moneda ?? 'USD'),
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            ]),
          ),
          Expanded(
            child: FilledButton.icon(
              onPressed: listo ? _continuarAlPago : null,
              icon: const Icon(Icons.credit_card),
              label: const Text('Ir al pago'),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Tarjeta extends StatelessWidget {
  const _Tarjeta({required this.titulo, this.subtitulo, required this.children});
  final String titulo;
  final String? subtitulo;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(titulo, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            if (subtitulo != null && subtitulo!.isNotEmpty)
              Text(subtitulo!, style: TextStyle(fontSize: 13, color: Colors.grey.shade700)),
            const SizedBox(height: 10),
            ...children,
          ]),
        ),
      );
}
