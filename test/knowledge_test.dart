import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kids_ai/ai/brain.dart';
import 'package:kids_ai/ai/knowledge.dart';
import 'package:kids_ai/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final pack = KnowledgePack.fromJson(File('assets/knowledge/pack.json').readAsStringSync());

  String? en(String q) => pack.find(q, Lang.auto)?.text;
  bool exact(String q) => pack.find(q, Lang.auto)?.exact ?? false;

  test('pack loads and the web preview copy is the same file', () {
    expect(pack.length, greaterThan(100));
    expect(File('docs/knowledge.json').readAsStringSync(), File('assets/knowledge/pack.json').readAsStringSync());
  });

  test('answers common questions about gods in English', () {
    expect(en("Who is Rama's father?"), contains('Dasharatha'));
    expect(en('who is the mother of krishna'), contains('Devaki'));
    expect(en('How many avatars does Vishnu have?'), contains('ten'));
    expect(en('Who wrote the Ramayana?'), contains('Valmiki'));
    expect(en('What is the Ramayana'), contains('story of Prince Rama'));
    expect(en('tell me about hanuman'), contains('monkey god'));
    expect(en('why does ganesha have an elephant head'), contains("elephant's head"));
    expect(exact("Who is Rama's father?"), isTrue);
  });

  test('answers in Kannada when asked in Kannada', () {
    expect(pack.find('ರಾಮನ ತಂದೆ ಯಾರು?', Lang.auto)!.text, contains('ದಶರಥ'));
    expect(pack.find('ಕೃಷ್ಣನ ತಂದೆ ಯಾರು', Lang.auto)!.text, contains('ವಸುದೇವ'));
    expect(pack.find('ವಿಷ್ಣುವಿಗೆ ಎಷ್ಟು ಅವತಾರಗಳು', Lang.auto)!.text, contains('ಹತ್ತು'));
    expect(pack.find('ರಾಮಾಯಣ ಬರೆದವರು ಯಾರು', Lang.auto)!.text, contains('ವಾಲ್ಮೀಕಿ'));
    expect(pack.find('ರಾಮನ ತಂದೆ ಯಾರು?', Lang.auto)!.exact, isTrue);
    expect(pack.find('who is rama', Lang.kn)!.text, contains('ರಾಮ'));
  });

  test('trivia and Karnataka topics', () {
    expect(en('Why is the sky blue?'), contains('blue light'));
    expect(en('What is the national bird of India?'), contains('peacock'));
    expect(en('capital of karnataka'), contains('Bengaluru'));
    expect(en('what is ugadi'), contains('Kannada New Year'));
    expect(en('how many planets are there'), contains('eight'));
  });

  test('questions with extra details are not exact, so the AI can answer them', () {
    expect(exact('Did Rama like mangoes when he was small?'), isFalse);
    expect(en('What is a computer?'), isNull);
    expect(en('ramp'), isNull);
  });

  group('Brain', () {
    Future<AppSettings> settings(Map<String, String> keys) async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues(keys);
      return AppSettings.load();
    }

    test('answers from the pack with no keys and no internet', () async {
      final b = Brain(await settings({}), null, null, pack);
      final r = await b.ask('Who is Krishna?');
      expect(r.fromPack, isTrue);
      expect(r.text, contains('Krishna'));
    });

    test('exact pack answers skip the AI even with a key', () async {
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        return http.Response('{}', 500);
      });
      final b = Brain(await settings({'key_claude': 'c'}), null, client, pack);
      expect((await b.ask('Who is the father of Rama?')).text, contains('Dasharatha'));
      expect(calls, 0);
    });

    test('offline: closest pack answer, or a kind offline message', () async {
      final client = MockClient((_) async => throw http.ClientException('no network'));
      final b = Brain(await settings({'key_claude': 'c'}), null, client, pack);
      final near = await b.ask('Did Rama have a pet?');
      expect(near.fromPack, isTrue);
      final none = await b.ask('What is a computer?');
      expect(none.text, contains('internet'));
    });
  });
}
