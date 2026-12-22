import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

/// Gubbi's natural voice: Gemini text to speech, returned as a WAV file.
/// Used instead of the tablet's own voice, because Fire tablets have no
/// Kannada voice and read Kannada text as punctuation ("dot").
const ttsModels = ['gemini-3.8-flash-tts', 'gemini-3.8-flash-lite-tts'];
const defaultVoice = 'Sulafat';
final kannadaScript = RegExp(r'[\u0C80-\u0CFF]');

/// File name of the built-in voice clip for [text] (in assets/voice/).
/// Uses the exact words and voice, so a changed answer gets a new clip.
String voiceClipName(String text) => '${sha1.convert(utf8.encode('$defaultVoice|$text'))}.m4a';

/// Why the last cloud voice request failed, shown to grown-ups (null when it worked).
String? lastSpeechError;

/// Which build this is (set by CI), shown to grown-ups so a bug report names the exact build.
const gubbiBuild = String.fromEnvironment('GUBBI_BUILD', defaultValue: 'dev');

/// What a child sees when Gubbi's voice could not be made. The reason is shown in Grown-ups.
const voiceBusyEn = 'Gubbi\'s voice is resting. Tap the answer to hear it again.';
const voiceBusyKn = 'ಗುಬ್ಬಿಯ ಧ್ವನಿ ಈಗ ಸಿಗುತ್ತಿಲ್ಲ. ಮತ್ತೆ ಕೇಳಲು ಉತ್ತರವನ್ನು ಒತ್ತು.';

/// Where the last voice failure happened, for tests and bug reports.
StackTrace? lastSpeechStack;

/// Text as it should be said: voices read "Gubbi" as "Gopi", so English text
/// spells it the way it sounds (rhymes with "chubby").
String forSpeech(String text) =>
    text.replaceAllMapped(RegExp(r'\bGubbi\b', caseSensitive: false), (m) => m[0]![0] == 'G' ? 'Gubby' : 'gubby');

Future<Uint8List?> geminiSpeech(
  String text, {
  required String apiKey,
  String voice = defaultVoice,
  http.Client? client,
  bool retried = false,
  Duration busyWait = const Duration(seconds: 2),
}) async {
  final c = client ?? http.Client();
  try {
    var busy = false; // a model said it is overloaded (503 "high demand") or failed (5xx)
    for (final m in ttsModels) {
      final r = await c
          .post(
            Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$m:generateContent'),
            headers: {'content-type': 'application/json', 'x-goog-api-key': apiKey},
            body: jsonEncode({
              // Only the words: style instructions in the input were sometimes read aloud.
              'contents': [
                {
                  'parts': [
                    {'text': forSpeech(text).replaceAll('!', '.')},
                  ],
                },
              ],
              'generationConfig': {
                'responseModalities': ['AUDIO'],
                'speechConfig': {
                  'languageCode': kannadaScript.hasMatch(text) ? 'kn-IN' : 'en-IN',
                  'voiceConfig': {
                    'prebuiltVoiceConfig': {'voiceName': voice},
                  },
                },
              },
            }),
          )
          .timeout(const Duration(seconds: 90)); // long Kannada answers can take a while
      if (r.statusCode == 404) continue; // model not available: try the next one
      if (r.statusCode == 429) {
        // Free limit reached. A per-minute limit says how long to wait: wait once if it is short.
        final wait = _retryDelay(r.body);
        if (wait != null && wait <= const Duration(seconds: 20) && !retried) {
          await Future<void>.delayed(wait + const Duration(milliseconds: 500));
          return await geminiSpeech(
            text,
            apiKey: apiKey,
            voice: voice,
            client: client,
            retried: true,
            busyWait: busyWait,
          );
        }
        lastSpeechError = 'free voice limit reached: ${_message(r.body)}';
        continue;
      }
      if (r.statusCode >= 500) {
        // Overloaded or down for a moment: try the other voice model, then once more after a pause.
        busy = true;
        lastSpeechError = 'voice ${r.statusCode}: ${_message(r.body)}';
        continue;
      }
      if (r.statusCode != 200) {
        lastSpeechError = 'voice ${r.statusCode}: ${_message(r.body)}';
        return null;
      }
      final parts = (jsonDecode(r.body)['candidates']?[0]?['content']?['parts'] as List?) ?? const [];
      for (final p in parts) {
        final data = p['inlineData'];
        if (data == null) continue;
        final rate = int.tryParse(RegExp(r'rate=(\d+)').firstMatch('${data['mimeType']}')?.group(1) ?? '') ?? 24000;
        lastSpeechError = null;
        return wavFromPcm(base64Decode(data['data'] as String), rate);
      }
      lastSpeechError = 'voice: no audio in reply';
      return null;
    }
    if (busy && !retried) {
      await Future<void>.delayed(busyWait);
      return await geminiSpeech(text, apiKey: apiKey, voice: voice, client: client, retried: true, busyWait: busyWait);
    }
    return null;
  } finally {
    if (client == null) c.close();
  }
}

Duration? _retryDelay(String body) {
  final m = RegExp(r'"retryDelay"\s*:\s*"(\d+(?:\.\d+)?)s"').firstMatch(body);
  return m == null ? null : Duration(milliseconds: (double.parse(m[1]!) * 1000).round());
}

String _message(String body) {
  try {
    return '${jsonDecode(body)['error']['message']}';
  } catch (_) {
    return body.length > 160 ? body.substring(0, 160) : body;
  }
}

/// Wraps 16-bit mono PCM in a WAV header so any player can play it.
Uint8List wavFromPcm(Uint8List pcm, int rate) {
  final h = ByteData(44);
  void tag(int at, String s) {
    for (var i = 0; i < 4; i++) {
      h.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  h.setUint32(4, 36 + pcm.length, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  h.setUint32(16, 16, Endian.little);
  h.setUint16(20, 1, Endian.little); // PCM
  h.setUint16(22, 1, Endian.little); // mono
  h.setUint32(24, rate, Endian.little);
  h.setUint32(28, rate * 2, Endian.little);
  h.setUint16(32, 2, Endian.little);
  h.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  h.setUint32(40, pcm.length, Endian.little);
  return Uint8List.fromList([...h.buffer.asUint8List(), ...pcm]);
}

/// Short lines Gubbi says when a child taps her. Made in the Google voice
/// ahead of time (tool/make_voice_pack.dart); until then she chirps instead.
const tapLinesEn = [
  'Hee hee, that tickles.',
  'I like flying round and round.',
  'Chirp chirp. That is sparrow for hello.',
  'Ask me a question. Tap the yellow button.',
];
const tapLinesKn = [
  'ಹಿ ಹಿ, ಕಚಗುಳಿ ಆಗುತ್ತೆ.',
  'ನನಗೆ ಹಾರೋದು ತುಂಬಾ ಇಷ್ಟ.',
  'ಚಿಂವ್ ಚಿಂವ್. ಗುಬ್ಬಿ ಭಾಷೆಯಲ್ಲಿ ಇದು ಹಲೋ.',
  'ಏನಾದರೂ ಕೇಳು. ಹಳದಿ ಬಟನ್ ಒತ್ತು.',
];
