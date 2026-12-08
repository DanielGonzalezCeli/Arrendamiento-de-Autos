import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/auto.dart';
import '../models/criterios.dart';
import '../models/ubicacion.dart';
import '../services/api_service.dart';
import '../theme.dart';
import '../widgets/estados.dart';
import '../widgets/filtro_busqueda.dart';
import '../widgets/oferta_card.dart';
import '../services/sesion.dart';
import 'detalle_screen.dart';
import 'login_screen.dart';
import 'mis_reservas_screen.dart';

/// Catálogo: autos disponibles para la ubicación y el periodo elegidos (POST /api/search).
/// La disponibilidad se refresca sola cada 12 s y con pull-to-refresh (guía §4.3).
class CatalogoScreen extends StatefulWidget {
  const CatalogoScreen({super.key});

  @override
  State<CatalogoScreen> createState() => _CatalogoScreenState();
}

class _CatalogoScreenState extends State<CatalogoScreen> with WidgetsBindingObserver {
  static const intervaloSondeo = Duration(seconds: 12);

  late final ApiService _api = context.read<ApiService>();

  List<Ciudad>? _ciudades;
  CriteriosBusqueda? _criterios;
  ResultadoBusqueda? _resultado;
  bool _cargando = true;
  String? _error;

  /// Aviso no bloqueante cuando falla un refresco silencioso: se siguen mostrando los últimos datos.
  String? _aviso;
  DateTime? _actualizado;

  /// Cada búsqueda nueva sube la época; una respuesta de una época anterior se descarta (evita que un
  /// sondeo lento pise los resultados de un filtro recién aplicado).
  int _epoca = 0;
  bool _sondeando = false;
  Timer? _sondeo;
  bool _enPrimerPlano = true;
  bool _detalleAbierto = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _cargarUbicaciones();
  }

  @override
  void dispose() {
    _sondeo?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // En segundo plano no se consulta la API; al volver se refresca de inmediato.
    _enPrimerPlano = state == AppLifecycleState.resumed;
    if (_enPrimerPlano && !_detalleAbierto) {
      _buscar(silencioso: true);
      _iniciarSondeo();
    } else {
      _sondeo?.cancel();
    }
  }

  void _iniciarSondeo() {
    _sondeo?.cancel();
    _sondeo = Timer.periodic(intervaloSondeo, (_) => _buscar(silencioso: true));
  }

  Future<void> _cargarUbicaciones() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final ciudades = await _api.ciudades();
      if (!mounted) return;
      if (ciudades.isEmpty) {
        setState(() {
          _ciudades = ciudades;
          _cargando = false;
        });
        return;
      }
      final primera = ciudades.first;
      _ciudades = ciudades;
      _criterios ??= CriteriosBusqueda.porDefecto(ciudadId: primera.id, ubicacion: '${primera.nombre} — todas las agencias');
      await _buscar();
      _iniciarSondeo();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _mensaje(e);
        _cargando = false;
      });
    }
  }

  /// Ejecuta la búsqueda. En modo silencioso (sondeo) no muestra el spinner ni borra los datos si falla.
  Future<void> _buscar({bool silencioso = false}) async {
    final criterios = _criterios;
    if (criterios == null) return;
    if (silencioso && (_sondeando || _cargando || !_enPrimerPlano || _resultado == null)) return;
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
      final r = await _api.buscar(
        ciudadId: criterios.ciudadId,
        agenciaId: criterios.agenciaId,
        retiroRfc3339: criterios.retiroRfc3339,
        devolucionRfc3339: criterios.devolucionRfc3339,
        edadConductor: criterios.edad,
      );
      if (!mounted || epoca != _epoca) return;
      setState(() {
        _resultado = r;
        _error = null;
        _aviso = null;
        _actualizado = DateTime.now();
      });
    } catch (e) {
      if (!mounted || epoca != _epoca) return;
      setState(() {
        if (silencioso) {
          _aviso = 'No se pudo actualizar: ${_mensaje(e)}';
        } else {
          _error = _mensaje(e);
          _resultado = null;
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

  Future<void> _cambiarCriterios() async {
    final ciudades = _ciudades;
    final actuales = _criterios;
    if (ciudades == null || actuales == null) return;
    final nuevos = await editarCriterios(context, actuales, ciudades);
    if (nuevos == null || !mounted) return;
    _criterios = nuevos;
    await _buscar();
  }

  Future<void> _abrirDetalle(Oferta oferta) async {
    final resultado = _resultado;
    final criterios = _criterios;
    if (resultado == null || criterios == null) return;
    _sondeo?.cancel(); // sin sondeo mientras el catálogo no está a la vista
    _detalleAbierto = true;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => DetalleScreen(oferta: oferta, searchToken: resultado.searchToken, criterios: criterios),
      ),
    );
    _detalleAbierto = false;
    if (!mounted) return;
    _buscar(silencioso: true);
    _iniciarSondeo();
  }

  Future<void> _abrirMisReservas() async {
    _sondeo?.cancel();
    _detalleAbierto = true;
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const MisReservasScreen()));
    _detalleAbierto = false;
    if (!mounted) return;
    setState(() {}); // la sesión pudo cambiar
    _buscar(silencioso: true); // una cancelación libera autos: se refresca la disponibilidad
    _iniciarSondeo();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.directions_car_rounded, color: Marca.acento),
          SizedBox(width: 8),
          Text('RutaLibre', style: TextStyle(fontWeight: FontWeight.w800)),
        ]),
        actions: [
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            onPressed: _abrirMisReservas,
            icon: const Icon(Icons.receipt_long_outlined),
            label: const Text('Mis reservas'),
          ),
          _MenuCuenta(alCambiar: () => setState(() {})),
        ],
      ),
      body: Column(children: [
        if (_criterios != null) _Resumen(criterios: _criterios!, alCambiar: _cambiarCriterios),
        if (_aviso != null)
          MaterialBanner(
            content: Text(_aviso!),
            leading: const Icon(Icons.wifi_off_rounded),
            actions: [TextButton(onPressed: () => _buscar(), child: const Text('Reintentar'))],
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _ciudades == null ? _cargarUbicaciones() : _buscar(),
            child: _contenido(),
          ),
        ),
      ]),
    );
  }

  Widget _contenido() {
    if (_cargando && _resultado == null) return const EstadoCargando(texto: 'Buscando autos disponibles…');
    if (_error != null) {
      return EstadoError(mensaje: _error!, alReintentar: _ciudades == null ? _cargarUbicaciones : () => _buscar());
    }
    if (_ciudades != null && _ciudades!.isEmpty) {
      return const EstadoVacio(titulo: 'No hay ubicaciones disponibles', icono: Icons.location_off_outlined);
    }
    final ofertas = _resultado?.ofertas ?? const <Oferta>[];
    if (ofertas.isEmpty) {
      return const EstadoVacio(
        titulo: 'No hay autos disponibles para esas fechas',
        detalle: 'Prueba otras fechas u horas (las agencias tienen horario) u otra ubicación.',
      );
    }
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: ofertas.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: 14),
      itemBuilder: (_, i) {
        if (i == 0) {
          final hora = _actualizado == null ? '' : ' · actualizado ${DateFormat.Hms('es').format(_actualizado!)}';
          return Row(children: [
            Text('${ofertas.length} ${ofertas.length == 1 ? 'auto disponible' : 'autos disponibles'}$hora',
                style: TextStyle(color: Colors.grey.shade700, fontSize: 13)),
            if (_cargando) ...[const SizedBox(width: 8), const SizedBox.square(dimension: 12, child: CircularProgressIndicator(strokeWidth: 2))],
          ]);
        }
        final oferta = ofertas[i - 1];
        return OfertaCard(oferta: oferta, alTocar: () => _abrirDetalle(oferta));
      },
    );
  }
}

/// Resumen de la búsqueda actual con botón para cambiarla.
class _Resumen extends StatelessWidget {
  const _Resumen({required this.criterios, required this.alCambiar});
  final CriteriosBusqueda criterios;
  final VoidCallback alCambiar;

  static final _formato = DateFormat("EEE d MMM, HH:mm", 'es');

  @override
  Widget build(BuildContext context) => Material(
        color: Marca.asfalto,
        child: InkWell(
          onTap: alCambiar,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 12, 14),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(criterios.ubicacion,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
                  const SizedBox(height: 2),
                  Text('${_formato.format(criterios.retiro)} → ${_formato.format(criterios.devolucion)}',
                      style: const TextStyle(color: Colors.white70, fontSize: 13)),
                  Text('Conductor de ${criterios.edad} años', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                ]),
              ),
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 40), backgroundColor: Marca.acento, foregroundColor: Marca.asfalto),
                onPressed: alCambiar,
                icon: const Icon(Icons.tune, size: 18),
                label: const Text('Cambiar'),
              ),
            ]),
          ),
        ),
      );
}

/// Menú de cuenta: iniciar sesión o, con sesión, ver quién es y cerrarla (borra el JWT del teléfono).
class _MenuCuenta extends StatelessWidget {
  const _MenuCuenta({required this.alCambiar});
  final VoidCallback alCambiar;

  @override
  Widget build(BuildContext context) {
    final sesion = context.read<Sesion>();
    if (!sesion.activa) {
      return IconButton(
        tooltip: 'Iniciar sesión',
        icon: const Icon(Icons.account_circle_outlined),
        onPressed: () async {
          await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
          alCambiar();
        },
      );
    }
    return PopupMenuButton<String>(
      tooltip: 'Cuenta',
      icon: const Icon(Icons.account_circle),
      onSelected: (_) async {
        await sesion.cerrar();
        alCambiar();
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sesión cerrada.')));
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem<String>(
          enabled: false,
          child: Text('${sesion.usuario?.nombreCompleto ?? ''}\n${sesion.usuario?.email ?? ''}'.trim()),
        ),
        const PopupMenuItem<String>(value: 'salir', child: Text('Cerrar sesión')),
      ],
    );
  }
}
