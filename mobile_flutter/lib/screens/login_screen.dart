import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../services/api_service.dart';
import '../services/sesion.dart';
import '../services/validaciones.dart';
import '../theme.dart';

/// Inicio de sesión o registro del cliente (ms-identidad). Devuelve `true` si quedó con sesión.
/// La app solo guarda el JWT del propio cliente; no contiene credenciales del sistema.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.motivo});

  /// Por qué se pide la sesión (p. ej. "Inicia sesión para reservar").
  final String? motivo;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _correo = TextEditingController();
  final _clave = TextEditingController();
  final _nombre = TextEditingController();
  final _apellido = TextEditingController();
  final _telefono = TextEditingController();

  bool _registro = false;
  bool _enviando = false;
  bool _verClave = false;
  String? _error;
  Map<String, String> _camposServidor = const {};

  @override
  void dispose() {
    for (final c in [_correo, _clave, _nombre, _apellido, _telefono]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _enviar() async {
    if (_enviando) return;
    setState(() => _camposServidor = const {});
    if (!_form.currentState!.validate()) return;
    setState(() {
      _enviando = true;
      _error = null;
    });
    final api = context.read<ApiService>();
    final sesion = context.read<Sesion>();
    try {
      final auth = _registro
          ? await api.registrar(
              email: _correo.text.trim(),
              password: _clave.text,
              nombre: _nombre.text.trim(),
              apellido: _apellido.text.trim(),
              telefono: Validar.telefonoE164(_telefono.text),
            )
          : await api.login(_correo.text.trim(), _clave.text);
      await sesion.guardar(auth.token, auth.usuario);
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      setState(() {
        _error = e.status == 401 ? 'Correo o contraseña incorrectos.' : e.mensaje;
        _camposServidor = e.campos;
      });
      _form.currentState!.validate();
    } on TimeoutException {
      setState(() => _error = 'El servidor tardó demasiado en responder. Intenta de nuevo.');
    } catch (_) {
      setState(() => _error = 'No hay conexión con RutaLibre. Revisa tu internet.');
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  String? Function(String?) _validador(String campo, String? Function(String) regla) =>
      (v) => _camposServidor[campo] ?? regla(v ?? '');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_registro ? 'Crear cuenta' : 'Iniciar sesión')),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Icon(Icons.directions_car_rounded, size: 56, color: Marca.primario),
              const SizedBox(height: 8),
              Text(
                widget.motivo ?? (_registro ? 'Crea tu cuenta de RutaLibre' : 'Bienvenido a RutaLibre'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 20),
              if (_error != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.errorContainer, borderRadius: BorderRadius.circular(12)),
                  child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.onErrorContainer)),
                ),
                const SizedBox(height: 12),
              ],
              if (_registro) ...[
                TextFormField(
                  controller: _nombre,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Nombre'),
                  validator: _validador('firstName', (v) => Validar.nombre(v, 'nombre')),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _apellido,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Apellido'),
                  validator: _validador('lastName', (v) => Validar.nombre(v, 'apellido')),
                ),
                const SizedBox(height: 12),
              ],
              TextFormField(
                controller: _correo,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: const InputDecoration(labelText: 'Correo', prefixIcon: Icon(Icons.mail_outline)),
                validator: _validador('email', (v) => Validar.correo(v, reglasProveedor: _registro)),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _clave,
                obscureText: !_verClave,
                decoration: InputDecoration(
                  labelText: 'Contraseña',
                  prefixIcon: const Icon(Icons.lock_outline),
                  helperText: _registro ? 'Mínimo 8 caracteres, con letras y números.' : null,
                  suffixIcon: IconButton(
                    tooltip: _verClave ? 'Ocultar' : 'Mostrar',
                    icon: Icon(_verClave ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setState(() => _verClave = !_verClave),
                  ),
                ),
                validator: _validador('password', (v) => _registro ? Validar.contrasena(v) : (v.isEmpty ? 'Ingresa tu contraseña.' : null)),
                onFieldSubmitted: (_) => _enviar(),
              ),
              if (_registro) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _telefono,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Teléfono (opcional)', hintText: '0991234567', prefixIcon: Icon(Icons.phone_outlined)),
                  validator: _validador('phone', Validar.telefono),
                ),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _enviando ? null : _enviar,
                child: _enviando
                    ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                    : Text(_registro ? 'Crear cuenta' : 'Ingresar'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _enviando
                    ? null
                    : () => setState(() {
                          _registro = !_registro;
                          _error = null;
                          _camposServidor = const {};
                        }),
                child: Text(_registro ? '¿Ya tienes cuenta? Inicia sesión' : '¿No tienes cuenta? Regístrate'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
