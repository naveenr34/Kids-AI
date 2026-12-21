// Runs the real "Gubbi" wake word engine (native sherpa-onnx, the bundled model) on an
// Android device or emulator. Recorded clips stand in for the microphone, and a second
// test checks the real microphone streams audio into the engine.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kids_ai/wake.dart';
import 'package:record/record.dart';

import 'wake_clips.dart';

/// Splits [pcm] into 40 ms chunks like a microphone, with a second of quiet on each side.
Stream<Uint8List> play(Uint8List pcm) async* {
  final all = Uint8List(32000 + pcm.length + 32000)..setRange(32000, 32000 + pcm.length, pcm);
  for (var i = 0; i < all.length; i += 1280) {
    yield Uint8List.sublistView(all, i, i + 1280 > all.length ? all.length : i + 1280);
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  for (final clip in wakeClips) {
    testWidgets('${clip.shouldWake ? 'wakes on' : 'stays asleep for'} ${clip.label}', (t) async {
      await t.runAsync(() async {
        final pcm = base64Decode(clip.pcm16Base64);
        final wake = WakeWord();
        var woke = 0;
        final err = await wake.start(() => woke++, audio: () => play(pcm));
        expect(err, isNull);
        await Future<void>.delayed(const Duration(seconds: 3));
        expect(wake.chunks, greaterThan(50));
        expect(woke > 0, clip.shouldWake);
        await wake.stop();
      });
    });
  }

  testWidgets('wakes again after answering a question (pause, then resume)', (t) async {
    await t.runAsync(() async {
      final pcm = base64Decode(wakeClips.firstWhere((c) => c.shouldWake).pcm16Base64);
      final wake = WakeWord();
      var woke = 0;
      expect(await wake.start(() => woke++, audio: () => play(pcm)), isNull);
      await Future<void>.delayed(const Duration(seconds: 3));
      expect(woke, 1);
      await wake.pause(); // what the home screen does while she asks
      await wake.resume();
      await Future<void>.delayed(const Duration(seconds: 3));
      expect(woke, 2);
      await wake.stop();
    });
  });

  // Needs the microphone permission, which CI grants with adb while running it with
  // --dart-define=MIC_TEST=true (a permission dialog would otherwise wait forever).
  testWidgets('the real microphone streams into the wake word engine', (t) async {
    await t.runAsync(() async {
      // CI keeps granting RECORD_AUDIO with adb while this runs (installing resets it).
      final rec = AudioRecorder();
      var granted = false;
      for (var i = 0; i < 60 && !granted; i++) {
        granted = await rec.hasPermission(request: false);
        if (!granted) await Future<void>.delayed(const Duration(seconds: 1));
      }
      await rec.dispose();
      expect(granted, isTrue, reason: 'grant RECORD_AUDIO with adb');
      final wake = WakeWord();
      final err = await wake.start(() {}).timeout(const Duration(seconds: 20));
      expect(err, isNull);
      await Future<void>.delayed(const Duration(seconds: 3));
      expect(wake.chunks, greaterThan(10));
      await wake.stop().timeout(const Duration(seconds: 20));
    });
  }, skip: !const bool.fromEnvironment('MIC_TEST'));
}
