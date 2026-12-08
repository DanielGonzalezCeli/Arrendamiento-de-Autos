import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/criterios.dart';
import '../models/ubicacion.dart';
import 'oferta_card.dart' show nombreAgencia;

/// Hoja inferior para cambiar ubicación, fechas, horas y edad. Devuelve los criterios nuevos o null.
Future<CriteriosBusqueda?> editarCriterios(BuildContext context, CriteriosBusqueda actuales, List<Ciudad> ciudades) =>
    showModalBottomSheet<CriteriosBusqueda>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _FiltroBusqueda(actuales: actuales, ciudades: ciudades),
    );

class _FiltroBusqueda extends StatefulWidget {
  const _FiltroBusqueda({required this.actuales, required this.ciudades});
  final CriteriosBusqueda actuales;
  final List<Ciudad> ciudades;

  @override
  State<_FiltroBusqueda> createState() => _FiltroBusquedaState();
}

class _FiltroBusquedaState extends State<_FiltroBusqueda> {
  late CriteriosBusqueda _c = widget.actuales;
  late final _edad = TextEditingController(text: '${widget.actuales.edad}');
  String? _error;

  static final _fecha = DateFormat("EEE d 'de' MMM yyyy", 'es');

  @override
  void dispose() {
    _edad.dispose();
    super.dispose();
  }

  /// Valor del desplegable: "c:1" (ciudad) o "a:3" (agencia).
  String get _ubicacion => _c.agenciaId != null ? 'a:${_c.agenciaId}' : 'c:${_c.ciudadId}';

  void _elegirUbicacion(String? valor) {
    if (valor == null) return;
    final id = int.parse(valor.substring(2));
    for (final ciudad in widget.ciudades) {
      if (valor.startsWith('c:') && ciudad.id == id) {
        setState(() => _c = _c.copiar(ciudadId: ciudad.id, limpiarAgencia: true, ubicacion: '${ciudad.nombre} — todas las agencias'));
        return;
      }
      for (final agencia in ciudad.agencias) {
        if (valor.startsWith('a:') && agencia.id == id) {
          setState(() => _c = _c.copiar(ciudadId: ciudad.id, agenciaId: agencia.id, ubicacion: nombreAgencia(agencia.nombre)));
          return;
        }
      }
    }
  }

  Future<void> _elegirFecha({required bool retiro}) async {
    final actual = retiro ? _c.retiro : _c.devolucion;
    final hoy = CriteriosBusqueda.hoyEcuador();
    final elegida = await showDatePicker(
      context: context,
      initialDate: actual.isBefore(hoy) ? hoy : actual,
      firstDate: hoy,
      lastDate: hoy.add(const Duration(days: 365)),
      helpText: retiro ? 'Fecha de recogida' : 'Fecha de devolución',
    );
    if (elegida == null) return;
    final nueva = DateTime(elegida.year, elegida.month, elegida.day, actual.hour, actual.minute);
    setState(() {
      if (retiro) {
        // Si la recogida pasa a la devolución, se corre la devolución para mantener la duración.
        final duracion = _c.devolucion.difference(_c.retiro);
        _c = _c.copiar(retiro: nueva, devolucion: nueva.isBefore(_c.devolucion) ? null : nueva.add(duracion));
      } else {
        _c = _c.copiar(devolucion: nueva);
      }
    });
  }

  void _elegirHora(({int hora, int minuto})? h, {required bool retiro}) {
    if (h == null) return;
    final base = retiro ? _c.retiro : _c.devolucion;
    final nueva = DateTime(base.year, base.month, base.day, h.hora, h.minuto);
    setState(() => _c = retiro ? _c.copiar(retiro: nueva) : _c.copiar(devolucion: nueva));
  }

  void _aplicar() {
    final edad = int.tryParse(_edad.text.trim()) ?? 0;
    final criterios = _c.copiar(edad: edad);
    final problema = criterios.validar();
    if (problema != null) {
      setState(() => _error = problema);
      return;
    }
    Navigator.pop(context, criterios);
  }

  @override
  Widget build(BuildContext context) {
    final opciones = <DropdownMenuItem<String>>[
      for (final ciudad in widget.ciudades) ...[
        DropdownMenuItem(
          value: 'c:${ciudad.id}',
          child: Text('${ciudad.nombre} — todas las agencias', style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
        for (final a in ciudad.agencias)
          DropdownMenuItem(
            value: 'a:${a.id}',
            child: Padding(padding: const EdgeInsets.only(left: 12), child: Text(nombreAgencia(a.nombre), overflow: TextOverflow.ellipsis)),
          ),
      ],
    ];
    final valido = opciones.any((o) => o.value == _ubicacion);

    return Padding(
      padding: EdgeInsets.only(left: 20, right: 20, bottom: MediaQuery.viewInsetsOf(context).bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Buscar autos', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Theme.of(context).colorScheme.errorContainer, borderRadius: BorderRadius.circular(12)),
                child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.onErrorContainer)),
              ),
              const SizedBox(height: 12),
            ],
            DropdownButtonFormField<String>(
              initialValue: valido ? _ubicacion : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Lugar de recogida', prefixIcon: Icon(Icons.place_outlined)),
              items: opciones,
              onChanged: _elegirUbicacion,
            ),
            const SizedBox(height: 12),
            _FechaHora(
              etiqueta: 'Recogida',
              fecha: _fecha.format(_c.retiro),
              hora: (hora: _c.retiro.hour, minuto: _c.retiro.minute),
              alTocarFecha: () => _elegirFecha(retiro: true),
              alElegirHora: (h) => _elegirHora(h, retiro: true),
            ),
            const SizedBox(height: 12),
            _FechaHora(
              etiqueta: 'Devolución',
              fecha: _fecha.format(_c.devolucion),
              hora: (hora: _c.devolucion.hour, minuto: _c.devolucion.minute),
              alTocarFecha: () => _elegirFecha(retiro: false),
              alElegirHora: (h) => _elegirHora(h, retiro: false),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _edad,
              keyboardType: TextInputType.number,
              maxLength: 2,
              decoration: const InputDecoration(
                labelText: 'Edad del conductor',
                helperText: 'Menores de 25 tienen recargo.',
                prefixIcon: Icon(Icons.badge_outlined),
                counterText: '',
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(onPressed: _aplicar, icon: const Icon(Icons.search), label: const Text('Buscar vehículos')),
          ],
        ),
      ),
    );
  }
}

class _FechaHora extends StatelessWidget {
  const _FechaHora({
    required this.etiqueta,
    required this.fecha,
    required this.hora,
    required this.alTocarFecha,
    required this.alElegirHora,
  });

  final String etiqueta;
  final String fecha;
  final ({int hora, int minuto}) hora;
  final VoidCallback alTocarFecha;
  final ValueChanged<({int hora, int minuto})?> alElegirHora;

  static String _texto(({int hora, int minuto}) h) =>
      '${h.hora.toString().padLeft(2, '0')}:${h.minuto.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final horas = CriteriosBusqueda.horas;
    final enLista = horas.contains(hora);
    return Row(children: [
      Expanded(
        flex: 3,
        child: InkWell(
          onTap: alTocarFecha,
          borderRadius: BorderRadius.circular(12),
          child: InputDecorator(
            decoration: InputDecoration(labelText: etiqueta, prefixIcon: const Icon(Icons.calendar_today_outlined)),
            child: Text(fecha),
          ),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        flex: 2,
        child: DropdownButtonFormField<({int hora, int minuto})>(
          initialValue: enLista ? hora : null,
          decoration: const InputDecoration(labelText: 'Hora'),
          items: [for (final h in horas) DropdownMenuItem(value: h, child: Text(_texto(h)))],
          onChanged: alElegirHora,
        ),
      ),
    ]);
  }
}
