import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'screens/catalogo_screen.dart';
import 'services/api_service.dart';
import 'services/sesion.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('es');
  final sesion = Sesion();
  await sesion.cargar();
  // Un 401 con sesión (token vencido o revocado) cierra la sesión local; la próxima acción pide login.
  final api = ApiService(sesion)..alVencerSesion = sesion.cerrar;
  runApp(RutaLibreApp(sesion: sesion, api: api));
}

class RutaLibreApp extends StatelessWidget {
  const RutaLibreApp({super.key, required this.sesion, required this.api});

  final Sesion sesion;
  final ApiService api;

  @override
  Widget build(BuildContext context) => MultiProvider(
        providers: [
          Provider<Sesion>.value(value: sesion),
          Provider<ApiService>.value(value: api),
        ],
        child: MaterialApp(
          title: 'RutaLibre',
          debugShowCheckedModeBanner: false,
          theme: temaRutaLibre(),
          locale: const Locale('es', 'EC'),
          supportedLocales: const [Locale('es', 'EC'), Locale('es')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const CatalogoScreen(),
        ),
      );
}
