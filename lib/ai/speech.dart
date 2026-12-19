import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Gubbi's natural voice: Gemini text to speech, returned as a WAV file.
/// Used instead of the tablet's own voice, because Fire tablets have no
/// Kannada voice and read Kannada text as punctuation ("dot").
const ttsModels = ['gemini-3.8-flash-tts', 'gemini-3.8-flash-lite-tts'];
const defaultVoice = 'Sulafat';
final kannadaScript = RegExp(r'[\u0C80-\u0CFF]');

Future<Uint8List?> geminiSpeech(
  String text, {
  required String apiKey,
  String voice = defaultVoice,
  http.Client? client,
}) async {
  final c = client ?? http.Client();
  try {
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
                    {'text': text.replaceAll('!', '.')},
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
          .timeout(const Duration(seconds: 30));
      if (r.statusCode == 404) continue; // model not available: try the next one
      if (r.statusCode != 200) return null;
      final parts = (jsonDecode(r.body)['candidates']?[0]?['content']?['parts'] as List?) ?? const [];
      for (final p in parts) {
        final data = p['inlineData'];
        if (data == null) continue;
        final rate = int.tryParse(RegExp(r'rate=(\d+)').firstMatch('${data['mimeType']}')?.group(1) ?? '') ?? 24000;
        return wavFromPcm(base64Decode(data['data'] as String), rate);
      }
      return null;
    }
    return null;
  } finally {
    if (client == null) c.close();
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
