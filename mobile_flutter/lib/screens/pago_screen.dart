import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/reserva_item.dart';
import '../services/api_service.dart';
import '../services/fechas.dart';
import '../services/pago_simulado.dart';
import '../theme.dart';

/// Pasarela RutaPay (simulada, sin cobros reales), igual que la web: la tarjeta se valida y se tokeniza
/// en el teléfono y solo el token `tok_sim_<marca>_<últimos 4>_<nonce>` viaja al backend.
///
/// Devuelve la [ReservaItem] confirmada, o el error (que no sea un rechazo de tarjeta) para que el
/// checkout lo muestre. Un rechazo (402) se queda aquí para probar otra tarjeta.
class PagoScreen extends StatefulWidget {
  const PagoScreen({super.key, required this.monto, required this.moneda, required this.titular, required this.pagar});

  final double monto;
  final String moneda;
  final String titular;

  /// Confirma la reserva con el token de pago (lo implementa el checkout, con su Idempotency-Key).
  final Future<ReservaItem> Function(String tokenPago) pagar;

  @override
  State<PagoScreen> createState() => _PagoScreenState();
}

class _PagoScreenState extends State<PagoScreen> {
  final _form = GlobalKey<FormState>();
  final _numero = TextEditingController();
  late final _titular = TextEditingController(text: widget.titular);
  final _vence = TextEditingController();
  final _cvv = TextEditingController();

  bool _procesando = false;
  String? _rechazo;

  @override
  void initState() {
    super.initState();
    _numero.addListener(() => setState(() {})); // la marca se detecta mientras se escribe
  }

  @override
  void dispose() {
    for (final c in [_numero, _titular, _vence, _cvv]) {
      c.dispose();
    }
    super.dispose();
  }

  void _usarPrueba(String numero) => setState(() {
        _numero.text = numero;
        if (_vence.text.isEmpty) _vence.text = '12/30';
        _cvv.clear();
        _rechazo = null;
      });

  Future<void> _pagar() async {
    if (_procesando) return; // protección contra doble toque
    if (!_form.currentState!.validate()) return;
    setState(() {
      _procesando = true;
      _rechazo = null;
    });
    try {
      final reserva = await widget.pagar(PagoSimulado.tokenizar(_numero.text));
      if (mounted) Navigator.pop<Object>(context, reserva);
    } on ApiException catch (e) {
      if (e.status == 402) {
        // Rechazo del banco: se queda en la pasarela para probar otra tarjeta.
        if (!mounted) return;
        setState(() {
          _rechazo = e.mensaje;
          _cvv.clear();
          _procesando = false;
        });
        return;
      }
      if (mounted) Navigator.pop<Object>(context, e);
    } catch (e) {
      if (mounted) Navigator.pop<Object>(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final marca = PagoSimulado.detectarMarca(_numero.text);
    return PopScope(
      canPop: !_procesando, // mientras se procesa no se puede salir (el cobro está en curso)
      child: Scaffold(
        appBar: AppBar(title: const Text('Pago con RutaPay'), automaticallyImplyLeading: !_procesando),
        body: _procesando ? _Procesando(monto: Fechas.dinero(widget.monto, widget.moneda)) : _formulario(marca),
      ),
    );
  }

  Widget _formulario(MarcaTarjeta? marca) => Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Marca.asfalto, borderRadius: BorderRadius.circular(16)),
              child: Row(children: [
                const Icon(Icons.lock_outline, color: Marca.acento),
                const SizedBox(width: 10),
                const Expanded(child: Text('Total a pagar', style: TextStyle(color: Colors.white70))),
                Text(Fechas.dinero(widget.monto, widget.moneda),
                    style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
              ]),
            ),
            const SizedBox(height: 16),
            if (_rechazo != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Theme.of(context).colorScheme.errorContainer, borderRadius: BorderRadius.circular(12)),
                child: Text('Pago rechazado. $_rechazo', style: TextStyle(color: Theme.of(context).colorScheme.onErrorContainer)),
              ),
              const SizedBox(height: 12),
            ],
            TextFormField(
              controller: _numero,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d ]')), LengthLimitingTextInputFormatter(23)],
              decoration: InputDecoration(
                labelText: 'Número de tarjeta',
                prefixIcon: const Icon(Icons.credit_card),
                suffixText: marca?.nombre,
              ),
              validator: (v) => PagoSimulado.validarNumero(v ?? ''),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _titular,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'Nombre del titular', prefixIcon: Icon(Icons.person_outline)),
              validator: (v) => (v ?? '').trim().length < 3 ? 'Ingresa el nombre como aparece en la tarjeta.' : null,
            ),
            const SizedBox(height: 12),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: TextFormField(
                  controller: _vence,
                  keyboardType: TextInputType.number,
                  inputFormatters: [_FormatoVencimiento()],
                  decoration: const InputDecoration(labelText: 'Vencimiento', hintText: 'MM/AA'),
                  validator: (v) => PagoSimulado.validarVencimiento(v ?? ''),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _cvv,
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
                  decoration: InputDecoration(labelText: 'CVV', helperText: marca?.cvv == 4 ? '4 dígitos al frente' : '3 dígitos al reverso'),
                  validator: (v) => PagoSimulado.validarCvv(v ?? '', _numero.text),
                ),
              ),
            ]),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _pagar,
              icon: const Icon(Icons.lock),
              label: Text('Pagar ${Fechas.dinero(widget.monto, widget.moneda)}'),
            ),
            const SizedBox(height: 24),
            Text('Tarjetas de prueba (pasarela simulada, sin cobros reales)', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (numero, texto) in PagoSimulado.tarjetasPrueba)
                ActionChip(
                  label: Text('•••• ${numero.substring(numero.length - 4)} · $texto'),
                  onPressed: () => _usarPrueba(numero),
                ),
            ]),
          ],
        ),
      );
}

class _Procesando extends StatelessWidget {
  const _Procesando({required this.monto});
  final String monto;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 20),
            Text('Procesando el pago de $monto…', textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            const Text('No cierres la app. Si se corta la conexión, al reintentar no se cobrará dos veces.', textAlign: TextAlign.center),
          ]),
        ),
      );
}

/// "1230" → "12/30" mientras se escribe.
class _FormatoVencimiento extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue anterior, TextEditingValue nuevo) {
    var d = nuevo.text.replaceAll(RegExp(r'\D'), '');
    if (d.length > 4) d = d.substring(0, 4);
    final texto = d.length > 2 ? '${d.substring(0, 2)}/${d.substring(2)}' : d;
    return TextEditingValue(text: texto, selection: TextSelection.collapsed(offset: texto.length));
  }
}
