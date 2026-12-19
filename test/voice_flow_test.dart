import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kids_ai/ai/brain.dart';
import 'package:kids_ai/ai/knowledge.dart';
import 'package:kids_ai/settings.dart';
import 'package:kids_ai/speech_end.dart';
import 'package:kids_ai/voice.dart';
import 'package:shared_preferences/shared_preferences.dart';

const step = Duration(milliseconds: 100);

/// Feeds loudness readings and returns after how many seconds listening stopped (null = never).
double? stopsAfter(List<double> readings, {bool? spoke}) {
  final d = SpeechEndDetector();
  for (var i = 0; i < readings.length; i++) {
    if (d.add(readings[i], step)) {
      if (spoke != null) expect(d.spoke, spoke);
      return (i + 1) / 10;
    }
  }
  return null;
}

List<double> secs(double s, double db) => List.filled((s * 10).round(), db);

void main() {
  group('knowing when she has finished talking', () {
    test('quiet room: stops about 1.2 s after she stops', () {
      expect(stopsAfter([...secs(0.5, -60), ...secs(2, -20), ...secs(3, -60)], spoke: true), closeTo(3.7, 0.15));
    });

    test('noisy room (fan or TV at -30 dB): still stops soon after she stops', () {
      // The old fixed -35 dB rule never heard "quiet" here and always waited the full 8 s.
      expect(stopsAfter([...secs(0.5, -30), ...secs(2, -12), ...secs(3, -30)], spoke: true), closeTo(3.7, 0.15));
    });

    test('nobody speaks: gives up after 6 s', () {
      expect(stopsAfter(secs(10, -50), spoke: false), closeTo(6, 0.05));
    });

    test('a single click or bump is not speech', () {
      expect(stopsAfter([...secs(1, -60), -10, ...secs(8, -60)], spoke: false), closeTo(6, 0.05));
    });

    test('a long question is cut at 12 s', () {
      // Talking non-stop with the short pauses between words.
      final talk = [
        for (var i = 0; i < 20; i++) ...[...secs(0.8, -15), ...secs(0.2, -55)],
      ];
      expect(stopsAfter([...secs(0.5, -55), ...talk]), closeTo(12, 0.05));
    });
  });

  test('long answers are split so the first sentence can play sooner', () {
    final p = splitForSpeech(
      'Krishna\'s father was Vasudeva, a kind man. Krishna grew up in Gokula with Nanda and Yashoda.',
    );
    expect(p, hasLength(2));
    expect(p.first, 'Krishna\'s father was Vasudeva, a kind man.');
    expect(splitForSpeech('Short answer.'), hasLength(1));
  });

  group('spoken questions', () {
    final pack = KnowledgePack.fromJson(File('assets/knowledge/pack.json').readAsStringSync());
    final wav = Uint8List(3200);

    Future<AppSettings> settings(Map<String, String> keys) async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues(keys);
      return AppSettings.load();
    }

    http.Response gemini(Map out) => http.Response.bytes(
      utf8.encode(
        jsonEncode({
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': jsonEncode(out)},
                ],
              },
            },
          ],
        }),
      ),
      200,
    );

    test('with a Gemini key, hearing and answering take one call to a fast model', () async {
      final calls = <http.Request>[];
      final client = MockClient((req) async {
        calls.add(req);
        return gemini({'heard': 'Why do cats purr?', 'reply': 'Cats purr when they feel calm and safe.'});
      });
      final b = Brain(await settings({'key_gemini': 'g', 'key_claude': 'c'}), null, client, pack);
      final out = await b.askVoice(wav);
      expect(out!.heard, 'Why do cats purr?');
      expect(out.reply.text, contains('purr'));
      expect(calls, hasLength(1));
      expect(calls.single.url.path, contains('gemini-3.5-flash-lite'));
      final body = jsonDecode(calls.single.body) as Map;
      expect(body['contents'].last['parts'].first['inlineData']['mimeType'], 'audio/wav');
    });

    test('a model the key cannot use is skipped', () async {
      final paths = <String>[];
      final client = MockClient((req) async {
        paths.add(req.url.path);
        if (paths.length == 1) return http.Response('{}', 404);
        return gemini({'heard': 'hello', 'reply': 'Hello.'});
      });
      final b = Brain(await settings({'key_gemini': 'g'}), null, client, pack);
      expect((await b.askVoice(wav))!.reply.text, 'Hello.');
      expect(paths, hasLength(2));
    });

    test('a spoken Kannada question about a known topic gets the built-in answer', () async {
      final client = MockClient((_) async => gemini({'heard': 'ಕೃಷ್ಣನ ತಂದೆ ಯಾರು?', 'reply': 'something vague'}));
      final b = Brain(await settings({'key_gemini': 'g'}), null, client, pack);
      final out = await b.askVoice(wav);
      expect(out!.reply.fromPack, isTrue);
      expect(out.reply.text, contains('ವಸುದೇವ'));
    });

    test('silence or mumbling: nothing is shown, she is asked to try again', () async {
      final client = MockClient((_) async => gemini({'heard': '', 'reply': 'Can you say that again?'}));
      final b = Brain(await settings({'key_gemini': 'g'}), null, client, pack);
      expect(await b.askVoice(wav), isNull);
    });

    test('follow-up questions carry the conversation', () async {
      final bodies = <Map>[];
      final client = MockClient((req) async {
        bodies.add(jsonDecode(req.body) as Map);
        return gemini({'heard': bodies.length == 1 ? 'Tell me about Hanuman' : 'what did he eat', 'reply': 'Answer.'});
      });
      final b = Brain(await settings({'key_gemini': 'g'}), null, client, pack);
      await b.askVoice(wav);
      await b.askVoice(wav);
      expect((bodies.last['contents'] as List).length, 3);
    });
  });
}
