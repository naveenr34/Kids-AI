// Plays Gubbi's voice through the real Android audio player on a device or
// emulator: a built-in clip, a saved cloud clip, and a freshly made cloud clip.
// Any failure in the voice path is reported with its stack trace.
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kids_ai/ai/speech.dart';
import 'package:kids_ai/settings.dart';
import 'package:kids_ai/voice.dart';
import 'package:path_provider/path_provider.dart';

/// Half a second of a soft tone, as 16-bit mono PCM.
Uint8List tone(int rate) {
  final b = ByteData(rate);
  for (var i = 0; i < rate ~/ 2; i++) {
    b.setInt16(i * 2, (3000 * sin(2 * pi * 440 * i / rate)).round(), Endian.little);
  }
  return b.buffer.asUint8List();
}

void expectSpoken(bool ok, String what) {
  expect(lastSpeechError, isNull, reason: '$what: $lastSpeechError\n$lastSpeechStack');
  expect(ok, isTrue, reason: what);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late AppSettings settings;
  setUp(() async {
    settings = await AppSettings.load();
    lastSpeechError = null;
    lastSpeechStack = null;
  });

  testWidgets('plays a built-in Google voice clip', (t) async {
    final assets = (await AssetManifest.loadFromAssetBundle(rootBundle)).listAssets().toSet();
    final pack = jsonDecode(await rootBundle.loadString('assets/knowledge/pack.json'));
    final texts = [
      for (final e in pack['entries'] as List) ...[e['en'] as String, e['kn'] as String],
    ];
    final text = texts.firstWhere((x) => assets.contains('assets/voice/${voiceClipName(x)}'));
    final ok = await t.runAsync(() => Voice().speak(text, settings));
    expectSpoken(ok!, 'built-in clip');
  });

  testWidgets('plays a saved cloud voice clip', (t) async {
    const text = 'A saved answer from the test.';
    final dir = Directory('${(await getApplicationSupportDirectory()).path}/voice');
    await dir.create(recursive: true);
    final name = sha1.convert(utf8.encode('$defaultVoice|$text')).toString();
    await File('${dir.path}/$name.wav').writeAsBytes(wavFromPcm(tone(24000), 24000));
    lastSpeechError = 'an older problem'; // must not be shown for this answer
    final ok = await t.runAsync(() => Voice().speak(text, settings));
    expectSpoken(ok!, 'saved clip');
  });

  testWidgets('makes and plays a new cloud voice clip when the first voice model is busy (503)', (t) async {
    final text = 'A new answer from the test ${DateTime.now().microsecondsSinceEpoch}.';
    await settings.setKey(ProviderId.gemini, 'test-key');
    var calls = 0;
    // The first voice model is busy (503 "high demand", as seen on the tablet); the other one answers.
    final client = MockClient(
      (req) async => ++calls == 1
          ? http.Response('{"error":{"code":503,"message":"This model is currently experiencing high demand."}}', 503)
          : http.Response(
              jsonEncode({
                'candidates': [
                  {
                    'content': {
                      'parts': [
                        {
                          'inlineData': {
                            'mimeType': 'audio/L16;codec=pcm;rate=24000',
                            'data': base64Encode(tone(24000)),
                          },
                        },
                      ],
                    },
                  },
                ],
              }),
              200,
            ),
    );
    final ok = await t.runAsync(() => Voice(client).speak(text, settings));
    await settings.setKey(ProviderId.gemini, null);
    expect(calls, 2);
    expectSpoken(ok!, 'new cloud clip');
  });
}
