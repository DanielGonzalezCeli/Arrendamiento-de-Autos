import 'package:intl/intl.dart';

/// RutaLibre opera en Ecuador (UTC-5, sin horario de verano): la fecha y hora que elige el cliente se
/// interpretan siempre en hora de Ecuador, igual que en la web (toRfc3339 con offset -05:00).
class Fechas {
  static const offsetEcuador = '-05:00';

  /// DateTime elegido en los selectores → "2026-12-10T10:00:00-05:00".
  static String aRfc3339Ecuador(DateTime fechaHora) =>
      '${DateFormat('yyyy-MM-dd\'T\'HH:mm').format(fechaHora)}:00$offsetEcuador';

  /// Hora de Ecuador de un instante (para mostrar retiros y devoluciones tal como los ve la agencia).
  static DateTime aEcuador(DateTime instante) => instante.toUtc().subtract(const Duration(hours: 5));

  static final _formatoCorto = DateFormat('EEE d MMM · HH:mm', 'es');
  static final _formatoDia = DateFormat('d MMM yyyy', 'es');

  static final _formatoLargo = DateFormat("EEE d 'de' MMM yyyy, HH:mm", 'es');

  /// Fecha y hora "de pared" que eligió el cliente (ya está en hora de Ecuador).
  static String diaHoraPared(DateTime fechaHora) => _formatoLargo.format(fechaHora);

  /// Instante de la API mostrado en hora de Ecuador, con día y año.
  static String larga(DateTime? instante) => instante == null ? '—' : _formatoLargo.format(aEcuador(instante));

  static String corta(DateTime? instante) => instante == null ? '—' : _formatoCorto.format(aEcuador(instante));
  static String dia(DateTime? instante) => instante == null ? '—' : _formatoDia.format(aEcuador(instante));

  /// Igual que la web (Intl es-EC): "$110,40" en USD; otras monedas con su código ("EUR 95,00").
  static String dinero(double? monto, String moneda) {
    if (monto == null) return 'Precio no disponible';
    final numero = NumberFormat('#,##0.00', 'es_EC').format(monto);
    return moneda == 'USD' ? '\$$numero' : '$moneda $numero';
  }
}
