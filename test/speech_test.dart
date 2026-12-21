import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kids_ai/ai/providers.dart';
import 'package:kids_ai/ai/speech.dart';

void main() {
  test('Kannada text goes to Gemini voice as kn-IN with only the words, and comes back as WAV', () async {
    late Map sent;
    final pcm = Uint8List(4800);
    final client = MockClient((req) async {
      sent = jsonDecode(req.body) as Map;
      return http.Response(
        jsonEncode({
          'candidates': [
            {
              'content': {
                'parts': [
                  {
                    'inlineData': {'mimeType': 'audio/L16;codec=pcm;rate=24000', 'data': base64Encode(pcm)},
                  },
                ],
              },
            },
          ],
        }),
        200,
      );
    });
    final wav = await geminiSpeech('ರಾಮನ ತಂದೆ ದಶರಥ!', apiKey: 'g', client: client);
    expect(sent['generationConfig']['speechConfig']['languageCode'], 'kn-IN');
    expect(sent['contents'][0]['parts'][0]['text'], 'ರಾಮನ ತಂದೆ ದಶರಥ.');
    expect(String.fromCharCodes(wav!.sublist(0, 4)), 'RIFF');
    expect(wav.length, 44 + pcm.length);
    expect(ByteData.sublistView(wav).getUint32(24, Endian.little), 24000);
  });

  test('falls back to the next voice model, and gives up quietly on errors', () async {
    final urls = <String>[];
    final client = MockClient((req) async {
      urls.add(req.url.path);
      return http.Response('{}', urls.length == 1 ? 404 : 429);
    });
    expect(await geminiSpeech('Hello', apiKey: 'g', client: client), isNull);
    expect(urls.first, contains('gemini-3.8-flash-tts'));
    expect(urls.last, contains('gemini-3.8-flash-lite-tts'));
  });

  test('"Gubbi" is spelled the way it sounds for the voice, Kannada is left alone', () {
    expect(forSpeech('I am Gubbi, your friend. gubbi means sparrow.'), 'I am Gubby, your friend. gubby means sparrow.');
    expect(forSpeech('ನಾನು ಗುಬ್ಬಿ'), 'ನಾನು ಗುಬ್ಬಿ');
  });

  test('a short per-minute limit is waited out once, then it tries again', () async {
    var n = 0;
    final client = MockClient((req) async {
      n++;
      if (n == 1) {
        return http.Response('{"error":{"code":429,"message":"Quota exceeded","details":[{"retryDelay":"1s"}]}}', 429);
      }
      return http.Response(
        jsonEncode({
          'candidates': [
            {
              'content': {
                'parts': [
                  {
                    'inlineData': {'mimeType': 'audio/L16;codec=pcm;rate=24000', 'data': base64Encode(Uint8List(10))},
                  },
                ],
              },
            },
          ],
        }),
        200,
      );
    });
    expect(await geminiSpeech('Hello', apiKey: 'g', client: client), isNotNull);
    expect(n, 2);
  });

  test('built-in voice clips are named by their exact words', () {
    expect(voiceClipName('Hello'), voiceClipName('Hello'));
    expect(voiceClipName('Hello'), isNot(voiceClipName('Hello.')));
    expect(voiceClipName('ರಾಮ'), endsWith('.m4a'));
  });

  http.Response audio() => http.Response(
    jsonEncode({
      'candidates': [
        {
          'content': {
            'parts': [
              {
                'inlineData': {'mimeType': 'audio/L16;codec=pcm;rate=24000', 'data': base64Encode(Uint8List(10))},
              },
            ],
          },
        },
      ],
    }),
    200,
  );
  const busy503 =
      '{"error":{"code":503,"message":"This model is currently experiencing high demand. Spikes in demand are usually temporary. Please try again later.","status":"UNAVAILABLE"}}';

  test('503 "high demand" on the voice model: the other voice model is used', () async {
    final urls = <String>[];
    final client = MockClient((req) async {
      urls.add(req.url.path);
      return urls.length == 1 ? http.Response(busy503, 503) : audio();
    });
    expect(await geminiSpeech('Hello', apiKey: 'g', client: client, busyWait: Duration.zero), isNotNull);
    expect(urls, hasLength(2));
    expect(urls.last, contains('gemini-3.8-flash-lite-tts'));
    expect(lastSpeechError, isNull);
  });

  test('503 on both voice models: waits a moment and tries again once', () async {
    var n = 0;
    final client = MockClient((req) async => ++n <= 2 ? http.Response(busy503, 503) : audio());
    expect(await geminiSpeech('Hello', apiKey: 'g', client: client, busyWait: Duration.zero), isNotNull);
    expect(n, 3);
  });

  test('503 that does not go away: gives up after one retry, reason kept for grown-ups', () async {
    var n = 0;
    final client = MockClient((req) async {
      n++;
      return http.Response(busy503, 503);
    });
    expect(await geminiSpeech('Hello', apiKey: 'g', client: client, busyWait: Duration.zero), isNull);
    expect(n, 4);
    expect(lastSpeechError, contains('503'));
  });

  test('the child sees a calm line, never the raw error', () {
    for (final line in [voiceBusyEn, voiceBusyKn]) {
      expect(line, isNot(contains('503')));
      expect(line.toLowerCase(), isNot(contains('model')));
    }
  });

  test('503 on the answer model: the next Gemini model answers', () async {
    final urls = <String>[];
    final client = MockClient((req) async {
      urls.add(req.url.path);
      if (urls.length == 1) return http.Response(busy503, 503);
      return http.Response(
        jsonEncode({
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': '{"heard":"hi","reply":"Hello!"}'},
                ],
              },
            },
          ],
        }),
        200,
      );
    });
    final r = await askGeminiByVoice(
      apiKey: 'g',
      model: geminiFast.first,
      system: 's',
      history: const [],
      wav: Uint8List(10),
      client: client,
    );
    expect(r.reply, 'Hello!');
    expect(urls, hasLength(2));
  });
}
