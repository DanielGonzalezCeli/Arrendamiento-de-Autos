import 'package:material_ui/material_ui.dart';

/// Estados de una vista (guía §4.2: cargando, error con Reintentar, vacío y datos). Los tres primeros
/// van dentro de un ListView desplazable para que el pull-to-refresh funcione también en ellos.
class EstadoCargando extends StatelessWidget {
  const EstadoCargando({super.key, this.texto = 'Cargando…'});
  final String texto;

  @override
  Widget build(BuildContext context) => _Centrado(children: [
        const CircularProgressIndicator(),
        const SizedBox(height: 16),
        Text(texto, textAlign: TextAlign.center),
      ]);
}

class EstadoError extends StatelessWidget {
  const EstadoError({super.key, required this.mensaje, required this.alReintentar});
  final String mensaje;
  final VoidCallback alReintentar;

  @override
  Widget build(BuildContext context) => _Centrado(children: [
        Icon(Icons.cloud_off_rounded, size: 56, color: Theme.of(context).colorScheme.error),
        const SizedBox(height: 12),
        Text(mensaje, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
        const SizedBox(height: 16),
        FilledButton.icon(onPressed: alReintentar, icon: const Icon(Icons.refresh), label: const Text('Reintentar')),
      ]);
}

class EstadoVacio extends StatelessWidget {
  const EstadoVacio({super.key, required this.titulo, this.detalle, this.icono = Icons.directions_car_outlined});
  final String titulo;
  final String? detalle;
  final IconData icono;

  @override
  Widget build(BuildContext context) => _Centrado(children: [
        Icon(icono, size: 56, color: Colors.grey.shade500),
        const SizedBox(height: 12),
        Text(titulo, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
        if (detalle != null) ...[
          const SizedBox(height: 6),
          Text(detalle!, textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade700)),
        ],
      ]);
}

class _Centrado extends StatelessWidget {
  const _Centrado({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, c) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: c.maxHeight),
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: children),
              ),
            ),
          ],
        ),
      );
}
