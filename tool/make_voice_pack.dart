// Makes Gubbi's Google voice audio for every built-in answer (English and
// Kannada) and saves it in assets/voice/, so those answers play instantly,
// offline, and without using the live voice limit.
//
// Run: GEMINI_API_KEY=... dart run tool/make_voice_pack.dart
// It skips clips that already exist, so it can be run again after a free
// daily limit runs out. Needs ffmpeg (to make small .m4a files).
import 'dart:convert';
import 'dart:io';

import 'package:kids_ai/ai/speech.dart';

Future<void> main() async {
  final key = Platform.environment['GEMINI_API_KEY'];
  if (key == null || key.isEmpty) {
    stderr.writeln('GEMINI_API_KEY is not set');
    exit(2);
  }
  final pack = jsonDecode(File('assets/knowledge/pack.json').readAsStringSync()) as Map<String, dynamic>;
  final texts = <String>[
    for (final e in pack['entries'] as List) ...[e['en'] as String, e['kn'] as String],
    ...tapLinesEn,
    ...tapLinesKn,
  ];
  final out = Directory('assets/voice')..createSync(recursive: true);
  final tmp = Directory.systemTemp.createTempSync('gubbi_voice');
  var made = 0, had = 0, failed = 0;
  for (final text in texts) {
    final file = File('${out.path}/${voiceClipName(text)}');
    if (file.existsSync()) {
      had++;
      continue;
    }
    final wav = await geminiSpeech(text, apiKey: key);
    if (wav == null) {
      failed++;
      stderr.writeln(
        'No audio (${lastSpeechError ?? 'unknown'}): ${text.substring(0, text.length < 40 ? text.length : 40)}...',
      );
      if ((lastSpeechError ?? '').contains('limit')) break; // free limit used up: stop and keep what we have
      continue;
    }
    final w = File('${tmp.path}/clip.wav')..writeAsBytesSync(wav);
    final r = await Process.run('ffmpeg', [
      '-y',
      '-loglevel',
      'error',
      '-i',
      w.path,
      '-ac',
      '1',
      '-c:a',
      'aac',
      '-b:a',
      '40k',
      file.path,
    ]);
    if (r.exitCode != 0) {
      stderr.writeln('ffmpeg failed: ${r.stderr}');
      exit(1);
    }
    made++;
    await Future<void>.delayed(const Duration(seconds: 2));
  }
  final total = texts.length;
  stdout.writeln('VOICE PACK | made $made | already had $had | missing ${total - made - had} of $total');
  if (failed > 0 && made == 0 && had == 0) exit(1);
}
