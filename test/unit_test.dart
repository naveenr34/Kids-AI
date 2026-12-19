import 'package:flutter_test/flutter_test.dart';
import 'package:kids_ai/ai/answer_memory.dart';
import 'package:kids_ai/ai/prompt.dart';
import 'package:kids_ai/settings.dart';

void main() {
  test('blocks personal details before they leave the tablet', () {
    expect(privateInfo.hasMatch('my phone is 9876543210'), isTrue);
    expect(privateInfo.hasMatch('call 987-654-3210'), isTrue);
    expect(privateInfo.hasMatch('I live at 12 MG Road'), isTrue);
    expect(privateInfo.hasMatch('mail papa@example.com'), isTrue);
    expect(privateInfo.hasMatch('Why is the sky blue?'), isFalse);
  });

  test('prompt follows age band and language', () {
    expect(buildSystemPrompt(AgeBand.young, Lang.kn), allOf(contains('3 to 5'), contains('Kannada script')));
    expect(buildSystemPrompt(AgeBand.older, Lang.en), allOf(contains('6 to 10'), contains('simple English')));
  });

  test('auto language replies in the language she speaks', () {
    expect(buildSystemPrompt(AgeBand.young, Lang.auto), contains('SAME language'));
  });

  test('memory matches the same question asked differently', () {
    expect(
      keyFor('Why is the sky BLUE?', Lang.en, AgeBand.young),
      keyFor('hey gubbi, why is the sky blue', Lang.en, AgeBand.young),
    );
    expect(keyFor('ಆಕಾಶ ಏಕೆ ನೀಲಿ?', Lang.kn, AgeBand.young), keyFor('ಆಕಾಶ ಏಕೆ ನೀಲಿ', Lang.kn, AgeBand.young));
    expect(
      keyFor('why is the sky blue', Lang.en, AgeBand.young),
      isNot(keyFor('why is the sky blue', Lang.kn, AgeBand.young)),
    );
  });

  test('follow-ups and time-sensitive questions are not remembered', () {
    expect(isRememberable('why?'), isFalse);
    expect(isRememberable('tell me more about it'), isFalse);
    expect(isRememberable('what is the weather today'), isFalse);
    expect(isRememberable('Who is Lord Ganesha?'), isTrue);
  });

  test('unsafe AI answers are caught before she sees them', () {
    expect(looksUnsafe('Sure! Here is how to buy beer.'), isTrue);
    expect(looksUnsafe('Visit https://example.com for more'), isTrue);
    expect(looksUnsafe('Ganesha has an elephant head and loves sweets called modaks.'), isFalse);
    expect(looksUnsafe('Elephants are the biggest animals that live on land.'), isFalse);
  });
}
