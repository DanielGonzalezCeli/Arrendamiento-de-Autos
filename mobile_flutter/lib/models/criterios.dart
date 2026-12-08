import '../services/fechas.dart';

/// Criterios del buscador del catálogo. Mismas reglas de comodidad que la web (search-criteria.ts);
/// el backend valida lo mismo y más, así que esto solo evita llamadas que sabemos que fallarán.
class CriteriosBusqueda {
  /// Una de las dos: la agencia, si se eligió una; si no, la ciudad (todas sus agencias).
  final int? ciudadId;
  final int? agenciaId;

  /// Texto que se muestra en el resumen ("Quito — todas las agencias").
  final String ubicacion;

  /// Fecha y hora de pared en Ecuador (lo que eligió el cliente).
  final DateTime retiro;
  final DateTime devolucion;
  final int edad;

  const CriteriosBusqueda({
    this.ciudadId,
    this.agenciaId,
    required this.ubicacion,
    required this.retiro,
    required this.devolucion,
    required this.edad,
  });

  static const horaInicio = 6;
  static const horaFin = 22;
  static const maxDias = 30;

  /// Horas que se pueden elegir (06:00–22:00 cada 30 min), igual que la web.
  static List<({int hora, int minuto})> get horas => [
        for (var m = horaInicio * 60; m <= horaFin * 60; m += 30) (hora: m ~/ 60, minuto: m % 60),
      ];

  /// "Hoy" en Ecuador, sin hora.
  static DateTime hoyEcuador([DateTime? ahora]) {
    final e = Fechas.aEcuador(ahora ?? DateTime.now());
    return DateTime(e.year, e.month, e.day);
  }

  /// Valores iniciales de la web: retiro en 2 días y devolución en 5, a las 10:00; conductor de 30 años.
  factory CriteriosBusqueda.porDefecto({int? ciudadId, required String ubicacion, DateTime? ahora}) {
    final hoy = hoyEcuador(ahora);
    return CriteriosBusqueda(
      ciudadId: ciudadId,
      ubicacion: ubicacion,
      retiro: DateTime(hoy.year, hoy.month, hoy.day + 2, 10),
      devolucion: DateTime(hoy.year, hoy.month, hoy.day + 5, 10),
      edad: 30,
    );
  }

  CriteriosBusqueda copiar({
    int? ciudadId,
    int? agenciaId,
    bool limpiarAgencia = false,
    String? ubicacion,
    DateTime? retiro,
    DateTime? devolucion,
    int? edad,
  }) =>
      CriteriosBusqueda(
        ciudadId: ciudadId ?? this.ciudadId,
        agenciaId: limpiarAgencia ? null : (agenciaId ?? this.agenciaId),
        ubicacion: ubicacion ?? this.ubicacion,
        retiro: retiro ?? this.retiro,
        devolucion: devolucion ?? this.devolucion,
        edad: edad ?? this.edad,
      );

  String get retiroRfc3339 => Fechas.aRfc3339Ecuador(retiro);
  String get devolucionRfc3339 => Fechas.aRfc3339Ecuador(devolucion);

  /// Días de calendario entre retiro y devolución (para el límite de 30 días).
  int get diasCalendario => DateTime.utc(devolucion.year, devolucion.month, devolucion.day)
      .difference(DateTime.utc(retiro.year, retiro.month, retiro.day))
      .inDays;

  /// Primer problema encontrado, o null si los criterios son válidos.
  String? validar({DateTime? ahora}) {
    if (ciudadId == null && agenciaId == null) return 'Elige dónde recoger el vehículo.';
    if (retiro.isBefore(hoyEcuador(ahora))) return 'La recogida no puede ser en una fecha pasada.';
    if (!devolucion.isAfter(retiro)) return 'La devolución debe ser posterior a la recogida.';
    if (diasCalendario > maxDias) return 'El alquiler máximo es de $maxDias días.';
    if (edad < 18 || edad > 99) return 'La edad del conductor debe estar entre 18 y 99 años.';
    return null;
  }
}
