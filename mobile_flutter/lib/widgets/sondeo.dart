import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// Refresco silencioso cada 12 s (guía §4.3) para pantallas que muestran estado vivo (reservas).
/// Se pausa con la app en segundo plano y mientras otra pantalla está encima, y se cancela en dispose.
mixin Sondeo<T extends StatefulWidget> on State<T>, WidgetsBindingObserver {
  static const intervalo = Duration(seconds: 12);

  Timer? _timer;
  bool _enPrimerPlano = true;
  bool _pausado = false;

  /// Lo que se ejecuta en cada vuelta (debe ser silencioso: sin spinner y sin borrar datos si falla).
  Future<void> alSondear();

  void iniciarSondeo() {
    WidgetsBinding.instance.addObserver(this);
    _programar();
  }

  void _programar() {
    _timer?.cancel();
    if (_enPrimerPlano && !_pausado) _timer = Timer.periodic(intervalo, (_) => alSondear());
  }

  /// Pausa el sondeo mientras [pantalla] está abierta encima y lo reanuda (con un refresco) al volver.
  Future<R?> conSondeoPausado<R>(Future<R?> Function() pantalla) async {
    _pausado = true;
    _timer?.cancel();
    try {
      return await pantalla();
    } finally {
      _pausado = false;
      if (mounted) {
        alSondear();
        _programar();
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _enPrimerPlano = state == AppLifecycleState.resumed;
    if (_enPrimerPlano && !_pausado) alSondear();
    _programar();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
