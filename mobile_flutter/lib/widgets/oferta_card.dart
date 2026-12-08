import 'package:material_ui/material_ui.dart';

import '../models/auto.dart';
import '../services/fechas.dart';
import '../theme.dart';
import 'imagen_auto.dart';

/// Tarjeta de una oferta del catálogo: foto, proveedor, modelo, características, agencia y precio total.
class OfertaCard extends StatelessWidget {
  const OfertaCard({super.key, required this.oferta, required this.alTocar});
  final Oferta oferta;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final auto = oferta.auto;
    final precio = oferta.precio;
    final unidades = oferta.unidadesDisponibles;
    // Igual que la web: el "por día" es el total (IVA incluido) dividido para los días.
    final total = precio?.total;
    final dias = precio?.dias;
    final porDia = total != null && dias != null && dias > 0 ? total / dias : null;
    final texto = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: alTocar,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Stack(children: [
              ImagenAuto(url: auto.imagenUrl, alto: 170),
              if (auto.categoria != null) Positioned(top: 10, left: 10, child: _Etiqueta(auto.categoria!, fondo: Marca.asfalto)),
              if (unidades != null && unidades <= 2)
                Positioned(
                  bottom: 10,
                  left: 10,
                  child: _Etiqueta(unidades == 1 ? '¡Queda 1!' : '¡Quedan $unidades!', fondo: Marca.acento, oscuro: true),
                ),
            ]),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (auto.proveedor != null)
                    Text(auto.proveedor!.toUpperCase(),
                        style: texto.labelSmall?.copyWith(color: Marca.primario, fontWeight: FontWeight.w700, letterSpacing: 0.6)),
                  Text(auto.nombre.isEmpty ? 'Vehículo' : auto.nombre, style: texto.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Caracteristicas(auto: auto),
                  if (oferta.agenciaRetiro != null) ...[
                    const SizedBox(height: 10),
                    _Linea(Icons.place_outlined, 'Retiras en ${nombreAgencia(oferta.agenciaRetiro!.nombre)}'),
                  ],
                  if (oferta.soloIda && oferta.agenciaDevolucion != null)
                    _Linea(Icons.flag_outlined, 'Devuelves en ${nombreAgencia(oferta.agenciaDevolucion!.nombre)}'),
                  const Divider(height: 24),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (porDia != null)
                              Text('${Fechas.dinero(porDia, precio!.moneda)} / día', style: texto.bodySmall),
                            Text(Fechas.dinero(precio?.total, precio?.moneda ?? 'USD'),
                                style: texto.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                            if (precio?.dias != null)
                              Text('Total ${precio!.dias} ${precio.dias == 1 ? 'día' : 'días'} · IVA incluido',
                                  style: texto.bodySmall?.copyWith(color: Colors.grey.shade600)),
                          ],
                        ),
                      ),
                      FilledButton.tonal(onPressed: alTocar, child: const Text('Ver detalle')),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Andes Rent a Car — Aeropuerto UIO" → "Aeropuerto UIO · Andes Rent a Car" (igual que depotLabel en la web).
String nombreAgencia(String nombre) {
  final partes = nombre.split(' — ');
  return partes.length > 1 ? '${partes.skip(1).join(' — ')} · ${partes.first}' : nombre;
}

/// Chips con las características que informa la API (las ausentes no se muestran).
class Caracteristicas extends StatelessWidget {
  const Caracteristicas({super.key, required this.auto});
  final Auto auto;

  @override
  Widget build(BuildContext context) {
    final chips = <(IconData, String)>[
      if (auto.asientos != null) (Icons.people_outline, '${auto.asientos} asientos'),
      if (auto.maletas != null) (Icons.work_outline, '${auto.maletas} ${auto.maletas == 1 ? 'maleta' : 'maletas'}'),
      if (auto.puertas != null) (Icons.sensor_door_outlined, '${auto.puertas} puertas'),
      if (auto.transmisionTexto.isNotEmpty) (Icons.settings_outlined, auto.transmisionTexto),
      if (auto.combustible != null) (Icons.local_gas_station_outlined, combustibleTexto(auto.combustible!)),
      if (auto.aireAcondicionado == true) (Icons.ac_unit, 'A/C'),
    ];
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final (icono, texto) in chips)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(color: const Color(0xFFF1EFED), borderRadius: BorderRadius.circular(20)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icono, size: 14, color: Colors.grey.shade600),
              const SizedBox(width: 4),
              Text(texto, style: const TextStyle(fontSize: 12)),
            ]),
          ),
      ],
    );
  }
}

String combustibleTexto(String c) => switch (c) {
      'GASOLINE' => 'Gasolina',
      'DIESEL' => 'Diésel',
      'HYBRID' => 'Híbrido',
      'ELECTRIC' => 'Eléctrico',
      _ => c,
    };

class _Etiqueta extends StatelessWidget {
  const _Etiqueta(this.texto, {required this.fondo, this.oscuro = false});
  final String texto;
  final Color fondo;
  final bool oscuro;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: fondo.withValues(alpha: 0.9), borderRadius: BorderRadius.circular(20)),
        child: Text(texto,
            style: TextStyle(color: oscuro ? Marca.asfalto : Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
      );
}

class _Linea extends StatelessWidget {
  const _Linea(this.icono, this.texto);
  final IconData icono;
  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icono, size: 16, color: Marca.primario),
          const SizedBox(width: 6),
          Expanded(child: Text(texto, style: TextStyle(fontSize: 13, color: Colors.grey.shade800))),
        ]),
      );
}
