import 'package:flutter_test/flutter_test.dart';
import 'package:kids_ai/ai/prompt.dart';
import 'package:kids_ai/settings.dart';

void main() {
  test('blocks personal details before they leave the tablet', () {
    expect(privateInfo.hasMatch('my phone is 9876543210'), isTrue);
    expect(privateInfo.hasMatch('I live at 12 MG Road'), isTrue);
    expect(privateInfo.hasMatch('Why is the sky blue?'), isFalse);
  });

  test('prompt follows age band and language', () {
    final p = buildSystemPrompt(AgeBand.young, Lang.kn);
    expect(p, contains('3 to 5'));
    expect(p, contains('Kannada'));
  });
}
