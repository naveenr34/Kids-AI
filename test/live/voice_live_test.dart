@Tags(['live'])
library;

import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kids_ai/ai/brain.dart';
import 'package:kids_ai/ai/knowledge.dart';
import 'package:kids_ai/ai/speech.dart';
import 'package:kids_ai/settings.dart';
import 'package:kids_ai/voice.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Real end-to-end voice test against Gemini: a question is spoken (Gemini voice
/// plays the child), Gubbi hears and answers it, then speaks the answer. Prints
/// how long each step takes. Needs GEMINI_API_KEY; runs in CI when the secret is set.
void main() {
  final key = Platform.environment['GEMINI_API_KEY'];
  final pack = KnowledgePack.fromJson(File('assets/knowledge/pack.json').readAsStringSync());

  final questions = {
    'Why do cats purr?': 'purr',
    'ಆನೆಗೆ ಸೊಂಡಿಲು ಯಾಕೆ ಇದೆ?': 'ಆನೆ',
    'How far away is the moon?': 'moon',
    'ಕೃಷ್ಣನ ತಂದೆ ಯಾರು?': 'ಕೃಷ್ಣ',
  };

  for (final q in questions.entries) {
    test('spoken: ${q.key}', () async {
      if (key == null || key.isEmpty) {
        markTestSkipped('GEMINI_API_KEY not set');
        return;
      }
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({'key_gemini': key});
      final settings = await AppSettings.load();
      final brain = Brain(settings, null, null, pack);

      final child = await geminiSpeech(q.key, apiKey: key, voice: 'Leda');
      expect(child, isNotNull, reason: 'could not make the test question audio');

      final t = Stopwatch()..start();
      final out = await brain.askVoice(child!);
      final answerMs = t.elapsedMilliseconds;
      expect(out, isNotNull, reason: 'Gubbi heard nothing');
      expect(out!.heard.toLowerCase(), contains(q.value), reason: 'heard "${out.heard}"');

      t.reset();
      final first = splitForSpeech(out.reply.text).first;
      final audio = await geminiSpeech(first, apiKey: key);
      final voiceMs = t.elapsedMilliseconds;
      expect(audio, isNotNull, reason: 'no voice for the answer');

      // ignore: avoid_print
      print(
        'LIVE | ${q.key} | heard: ${out.heard} | hear+answer ${answerMs}ms | '
        'first words ready ${voiceMs}ms | total ${answerMs + voiceMs}ms | '
        '${out.reply.fromPack ? 'built-in' : 'AI'}: ${out.reply.text}',
      );
    }, timeout: const Timeout(Duration(minutes: 2)));
  }
}
