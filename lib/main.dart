import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/rota.dart';
import 'ui/inicio.dart';
import 'ui/tema.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  final rota = Rota(await SharedPreferences.getInstance());
  runApp(App(rota));
}

class App extends StatelessWidget {
  const App(this.rota, {super.key});
  final Rota rota;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Rota Certa',
        debugShowCheckedModeBanner: false,
        theme: tema(Brightness.light),
        darkTheme: tema(Brightness.dark),
        locale: const Locale('pt', 'BR'),
        supportedLocales: const [Locale('pt', 'BR')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Inicio(rota),
      );
}
