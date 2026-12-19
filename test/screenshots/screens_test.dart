// Renders the child and grown-up screens at Fire tablet sizes with real fonts,
// for the UI/UX review. Run: flutter test test/screenshots --update-goldens
@Tags(['screenshots'])
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kids_ai/ai/answer_memory.dart';
import 'package:kids_ai/main.dart';
import 'package:kids_ai/screens/parent.dart';
import 'package:kids_ai/settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> loadFonts() async {
  final sdk = Platform.environment['FLUTTER_ROOT'] ?? '';
  final dir = '$sdk/bin/cache/artifacts/material_fonts';
  final roboto = FontLoader('Roboto');
  for (final f in ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf', 'Roboto-Black.ttf']) {
    roboto.addFont(Future.value(ByteData.sublistView(File('$dir/$f').readAsBytesSync())));
  }
  await roboto.load();
  final icons = FontLoader('MaterialIcons')
    ..addFont(Future.value(ByteData.sublistView(File('$dir/MaterialIcons-Regular.otf').readAsBytesSync())));
  await icons.load();
  final kn = File(Platform.environment['KANNADA_FONT'] ?? '');
  if (kn.existsSync()) {
    final l = FontLoader('Noto Sans Kannada')..addFont(Future.value(ByteData.sublistView(kn.readAsBytesSync())));
    await l.load();
  }
}

void main() {
  setUpAll(loadFonts);

  for (final (name, size, lang) in const [
    ('fire_hd10_landscape', Size(1280, 800), 'en'),
    ('fire_7_portrait', Size(600, 1024), 'en'),
    ('fire_hd10_kannada', Size(1280, 800), 'kn'),
    ('small_phone', Size(360, 740), 'en'),
  ]) {
    testWidgets('home $name', (t) async {
      SharedPreferences.setMockInitialValues({'lang': lang});
      FlutterSecureStorage.setMockInitialValues({'key_claude': 'c'});
      final settings = await AppSettings.load();
      t.view.physicalSize = size * 1.5;
      t.view.devicePixelRatio = 1.5;
      addTearDown(t.view.reset);
      await t.pumpWidget(GubbiApp(settings: settings, memory: InMemoryAnswers(), wake: false));
      await t.pumpAndSettle();
      await expectLater(find.byType(GubbiApp), matchesGoldenFile('out/home_$name.png'));
    });
  }

  testWidgets('grown-ups settings', (t) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({'key_claude': 'c'});
    final settings = await AppSettings.load();
    t.view.physicalSize = const Size(800, 1280) * 1.5;
    t.view.devicePixelRatio = 1.5;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: ParentScreen(settings: settings, memory: InMemoryAnswers()),
      ),
    );
    await t.pumpAndSettle();
    await expectLater(find.byType(ParentScreen), matchesGoldenFile('out/parent.png'));
  });
}
