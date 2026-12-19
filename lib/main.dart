import 'package:material_ui/material_ui.dart';

import 'screens/home.dart';
import 'settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = await AppSettings.load();
  runApp(GubbiApp(settings: settings));
}

class GubbiApp extends StatelessWidget {
  const GubbiApp({super.key, required this.settings});
  final AppSettings settings;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Gubbi',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorSchemeSeed: const Color(0xFF1D2A5C), useMaterial3: true),
        home: HomeScreen(settings: settings),
      );
}
