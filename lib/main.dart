import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'ai/answer_memory.dart';
import 'ai/knowledge.dart';
import 'screens/home.dart';
import 'settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = await AppSettings.load();
  final memory = await AnswerMemory.open();
  final knowledge = await KnowledgePack.load();
  runApp(GubbiApp(settings: settings, memory: memory, knowledge: knowledge));
}

class GubbiApp extends StatelessWidget {
  const GubbiApp({super.key, required this.settings, this.memory, this.wake = true, this.client, this.knowledge});
  final KnowledgePack? knowledge;
  final AppSettings settings;
  final http.Client? client;
  final AnswerStore? memory;
  final bool wake;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Gubbi',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorSchemeSeed: const Color(0xFF1D2A5C),
      useMaterial3: true,
      fontFamilyFallback: const ['Noto Sans Kannada'],
    ),
    home: HomeScreen(settings: settings, memory: memory, wake: wake, client: client, knowledge: knowledge),
  );
}
