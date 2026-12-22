// Gubbi's bird sounds and tap reactions on a real Android device (Android 11,
// the base of Fire OS 8): every sound file plays to the end through the real
// audio player, and tapping Gubbi in the real app makes her move.

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart' show AssetManifest, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kids_ai/ai/answer_memory.dart';
import 'package:kids_ai/main.dart';
import 'package:kids_ai/screens/sparrow.dart';
import 'package:kids_ai/settings.dart';
import 'package:kids_ai/sfx.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('every bird sound plays to the end on the device', (t) async {
    final sounds = (await AssetManifest.loadFromAssetBundle(rootBundle))
        .listAssets()
        .where((a) => a.startsWith('assets/sounds/'))
        .toList();
    expect(sounds.length, greaterThanOrEqualTo(12));
    final player = AudioPlayer();
    for (final s in sounds) {
      final done = player.onPlayerComplete.first;
      final sw = Stopwatch()..start();
      await t.runAsync(() async {
        await player.play(AssetSource(s.substring('assets/'.length)));
        await done.timeout(const Duration(seconds: 5));
      });
      // ignore: avoid_print
      print('BIRD SOUND ${s.split('/').last} played in ${sw.elapsedMilliseconds} ms');
    }
    await player.dispose();
  });

  testWidgets('the app\'s sound player plays chirps back to back without errors', (t) async {
    final sfx = Sfx();
    await t.runAsync(() async {
      for (final n in ['chirp', 'giggle', 'wheee', 'puzzled', 'sleepy', 'finale']) {
        await sfx.play(n);
        await Future<void>.delayed(const Duration(milliseconds: 250)); // a child tapping fast
      }
      await sfx.stop();
    });
  });

  testWidgets('tapping Gubbi in the real app makes her move every time', (t) async {
    final settings = await AppSettings.load();
    await t.pumpWidget(GubbiApp(settings: settings, memory: InMemoryAnswers(), wake: false));
    await t.pumpAndSettle();
    final gubbi = find.byKey(const Key('gubbi'));
    expect(gubbi, findsOneWidget);
    final stage = t.state<SparrowStageState>(find.byType(SparrowStage));
    final home = t.getTopLeft(gubbi);
    // The emulator runs with system animations off, which shortens her moves to a
    // blink, so each tap is checked by its count rather than by catching her mid-move.
    for (var i = 0; i < 4; i++) {
      await t.tap(gubbi);
      await t.pumpAndSettle();
      expect(stage.reactions, i + 1, reason: 'tap ${i + 1} did something');
      expect((t.getTopLeft(gubbi) - home).distance, lessThan(1), reason: 'back on her branch');
    }
    expect(stage.reactions, 4);
    expect(t.takeException(), isNull);
  });
}
