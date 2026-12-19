// Runs on a real Android device or emulator (Android 11, the base of Fire OS 8),
// with the real database, encrypted key storage and screens. Only the AI services are faked.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kids_ai/ai/answer_memory.dart';
import 'package:kids_ai/main.dart';
import 'package:kids_ai/settings.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('ask, remember, fall back, and nap on a real device', (t) async {
    var calls = 0;
    var status = 200;
    final client = MockClient((req) async {
      calls++;
      if (status != 200) return http.Response('{"error":"quota"}', status);
      return http.Response.bytes(
        utf8.encode(jsonEncode({
          'content': [
            {'type': 'text', 'text': 'A rainbow happens when sunlight shines through raindrops.'},
          ],
        })),
        200,
      );
    });

    final settings = await AppSettings.load();
    for (final p in ProviderId.values) {
      await settings.setKey(p, null);
    }
    await settings.setKey(ProviderId.claude, 'test-key');
    expect(settings.hasKey(ProviderId.claude), isTrue);
    final memory = await AnswerMemory.open();
    await memory.forgetAll();

    await t.pumpWidget(GubbiApp(settings: settings, memory: memory, wake: false, client: client));
    await t.pumpAndSettle();

    Future<void> ask(String q) async {
      await t.enterText(find.byType(TextField), q);
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle(const Duration(seconds: 1));
    }

    await ask('How are rainbows made?');
    expect(find.textContaining('A rainbow happens'), findsOneWidget);
    expect(calls, 1);

    await ask('how are rainbows made');
    expect(calls, 1, reason: 'second time comes from the on-device database');
    // The 'remembered' label itself is checked in the widget tests.
    expect(await memory.count(), 1);

    status = 429;
    await ask('Why do birds sing in the morning?');
    for (var i = 0; i < 20 && find.text('Gubbi needs a little nap').evaluate().isEmpty; i++) {
      await t.pump(const Duration(milliseconds: 500));
    }
    expect(calls, 2, reason: 'the third question reached the AI and was refused for quota');
    expect(find.text('Gubbi needs a little nap'), findsOneWidget);
  });
}
