// Gubbi the living sparrow: moods, flying while she talks, and tap reactions.
import 'package:flutter/semantics.dart' show debugSemanticsDisableAnimations;
import 'package:flutter_test/flutter_test.dart';
import 'package:kids_ai/screens/sparrow.dart';
import 'package:material_ui/material_ui.dart';

Future<GlobalKey<SparrowStageState>> stage(WidgetTester t, Mood mood) async {
  final key = GlobalKey<SparrowStageState>();
  final perch = GlobalKey();
  t.view.physicalSize = const Size(1280, 800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SparrowStage(
          key: key,
          perchKey: perch,
          size: 200,
          mood: mood,
          ambient: false,
          child: Align(
            alignment: Alignment.bottomLeft,
            child: SparrowPerch(key: perch, size: 200),
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  return key;
}

Offset bird(WidgetTester t) => t.getTopLeft(find.byKey(const Key('gubbi')));

void main() {
  animationsOffTest();
  testWidgets('Gubbi sits on her branch while waiting', (t) async {
    await stage(t, Mood.idle);
    final perch = t.getTopLeft(find.byType(SparrowPerch));
    expect((bird(t) - perch).distance, lessThan(1));
  });

  testWidgets('a tap always does something, then she lands back on her branch', (t) async {
    final s = await stage(t, Mood.idle);
    final start = bird(t);
    for (var i = 0; i < 4; i++) {
      await t.tap(find.byKey(const Key('gubbi')));
      await t.pump(const Duration(milliseconds: 100));
      expect(s.currentState!.move, isNotNull);
      await t.pumpAndSettle();
      expect(s.currentState!.move, isNull);
      expect((bird(t) - start).distance, lessThan(1));
    }
    expect(s.currentState!.reactions, 4);
  });

  testWidgets('fast taps do not stack up', (t) async {
    final s = await stage(t, Mood.idle);
    await t.tap(find.byKey(const Key('gubbi')));
    await t.pump(const Duration(milliseconds: 50));
    await t.tap(find.byKey(const Key('gubbi')), warnIfMissed: false);
    await t.pump(const Duration(milliseconds: 50));
    expect(s.currentState!.reactions, 1);
    await t.pumpAndSettle();
  });

  testWidgets('five taps in a row: a big loop, then a short rest', (t) async {
    final s = await stage(t, Mood.idle);
    for (var i = 0; i < 5; i++) {
      await t.tap(find.byKey(const Key('gubbi')), warnIfMissed: false);
      await t.pumpAndSettle();
    }
    expect(s.currentState!.reactions, 5);
    await t.tap(find.byKey(const Key('gubbi')), warnIfMissed: false); // resting: no reaction
    await t.pumpAndSettle();
    expect(s.currentState!.reactions, 5);
    await t.pump(const Duration(seconds: 5));
    await t.tap(find.byKey(const Key('gubbi')), warnIfMissed: false);
    await t.pumpAndSettle();
    expect(s.currentState!.reactions, 6);
  });

  testWidgets('while she talks she flies off her branch around the screen', (t) async {
    final key = GlobalKey<SparrowStageState>();
    final perch = GlobalKey();
    t.view.physicalSize = const Size(1280, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Widget app(Mood m) => MaterialApp(
      home: Scaffold(
        body: SparrowStage(
          key: key,
          perchKey: perch,
          size: 200,
          mood: m,
          ambient: false,
          child: Align(
            alignment: Alignment.bottomLeft,
            child: SparrowPerch(key: perch, size: 200),
          ),
        ),
      ),
    );
    await t.pumpWidget(app(Mood.idle));
    await t.pumpAndSettle();
    final home = bird(t);
    await t.pumpWidget(app(Mood.talking));
    final seen = <Offset>[];
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(seconds: 1));
      seen.add(bird(t));
    }
    expect(seen.every((p) => (p - home).distance > 100), isTrue, reason: 'she is up in the air');
    expect((seen.first - seen[4]).distance, greaterThan(100), reason: 'she moves around');
    await t.pumpWidget(app(Mood.idle));
    await t.pumpAndSettle();
    expect((bird(t) - home).distance, lessThan(1), reason: 'and lands back when the answer ends');
  });

  testWidgets('while listening a tap only wiggles her', (t) async {
    final s = await stage(t, Mood.listening);
    await t.tap(find.byKey(const Key('gubbi')));
    await t.pump(const Duration(milliseconds: 100));
    expect(s.currentState!.move, TapMove.shake);
    await t.pumpAndSettle();
  });

  for (final m in Mood.values) {
    testWidgets('draws the $m mood', (t) async {
      await stage(t, m);
      await t.pump(const Duration(milliseconds: 500));
      expect(t.takeException(), isNull);
      await t.pumpAndSettle();
    });
  }
}

void animationsOffTest() {
  testWidgets('with the tablet\'s animations turned off, a tap still counts and she stays on her branch', (t) async {
    // The CI emulator runs with animations off, like a tablet with "remove animations" on.
    debugSemanticsDisableAnimations = true;
    addTearDown(() => debugSemanticsDisableAnimations = null);
    final s = await stage(t, Mood.idle);
    final start = bird(t);
    await t.tap(find.byKey(const Key('gubbi')));
    await t.pump(const Duration(milliseconds: 150));
    await t.pump(const Duration(milliseconds: 150)); // on a real device frames keep coming
    // Her move is cut very short, so check the tap was counted, not that she is still moving.
    expect(s.currentState!.reactions, 1);
    await t.pumpAndSettle();
    expect((bird(t) - start).distance, lessThan(1));
  });
}
