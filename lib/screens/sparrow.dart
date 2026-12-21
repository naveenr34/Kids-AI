import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../sfx.dart';

/// What Gubbi is doing, so a child who can't read still knows what is going on.
enum Mood { idle, listening, thinking, talking, puzzled, sleepy, worry }

/// The things Gubbi does when a child taps her. Each tap picks one at random.
enum TapMove { hop, flap, loop, spin, puff, shake, giggle, line }

/// Gubbi the sparrow, drawn in code so she looks the same on every tablet.
/// A still picture, used where she doesn't need to move (the stage below
/// draws the living one).
class Sparrow extends StatelessWidget {
  const Sparrow({super.key, this.size = 160, this.listening = false});
  final double size;
  final bool listening;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Gubbi the sparrow',
    image: true,
    excludeSemantics: true,
    child: CustomPaint(
      size: Size(size, size * 0.9),
      painter: SparrowPainter(pose: Pose(mood: listening ? Mood.listening : Mood.idle), branch: true),
    ),
  );
}

/// Where Gubbi sits when she isn't flying. Put it in the page; [SparrowStage]
/// draws the bird over it.
class SparrowPerch extends StatelessWidget {
  const SparrowPerch({super.key, required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(size, size * 0.9),
    painter: SparrowPainter(pose: const Pose(), bird: false, branch: true),
  );
}

/// The whole screen, with a living Gubbi on top: she sits on her [perchKey]
/// branch, flies around while she talks, and reacts when she is tapped.
class SparrowStage extends StatefulWidget {
  const SparrowStage({
    super.key,
    required this.child,
    required this.perchKey,
    required this.size,
    required this.mood,
    this.ambient = true,
    this.sfx,
    this.tapLine,
  });

  final Widget child;
  final GlobalKey perchKey;
  final double size;
  final Mood mood;

  /// Blinking, looking around and soft chirps while waiting, and flying in
  /// loops while talking. Off in tests, which need the screen to settle.
  final bool ambient;
  final Sfx? sfx;

  /// A short spoken line for a tap (made in the Google voice ahead of time),
  /// or null to use a chirp.
  final Future<bool> Function()? tapLine;

  @override
  State<SparrowStage> createState() => SparrowStageState();
}

class SparrowStageState extends State<SparrowStage> with TickerProviderStateMixin {
  final _rnd = math.Random();
  late final _fly = AnimationController(vsync: this, duration: const Duration(seconds: 9));
  late final _takeOff = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  late final _wings = AnimationController(vsync: this, duration: const Duration(milliseconds: 220));
  late final _react = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  final _stageKey = GlobalKey();
  Offset? _perch; // top-left of the branch, in stage coordinates
  Timer? _idle, _rest;
  TapMove? move;
  TapMove? _lastMove;
  bool _eyesShut = false, _resting = false;
  double _look = 0;
  final _taps = <DateTime>[];

  /// How many taps reacted, for tests.
  int reactions = 0;

  bool get flying => widget.mood == Mood.talking;

  @override
  void initState() {
    super.initState();
    _wings.addStatusListener((s) {
      if (s == AnimationStatus.completed && _react.isAnimating && move == TapMove.flap) _wings.forward(from: 0);
    });
    _react.addStatusListener((s) {
      if (s == AnimationStatus.completed) {
        setState(() => move = null);
        if (!flying) _wings.value = 0;
      }
    });
    if (widget.ambient) _idle = Timer.periodic(const Duration(milliseconds: 3200), (_) => _idleTick());
    _syncFlight();
  }

  @override
  void didUpdateWidget(SparrowStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mood != widget.mood) _syncFlight();
  }

  void _syncFlight() {
    if (flying) {
      _takeOff.forward();
      if (widget.ambient) {
        _fly.repeat();
        _wings.repeat(reverse: true);
      } else {
        _fly.forward(from: 0); // one pass, so tests can settle
      }
    } else {
      _takeOff.reverse();
      _fly.stop();
      _wings.stop();
      _wings.value = 0;
    }
  }

  /// Waiting: blink, glance around, and now and then hop with a soft chirp.
  void _idleTick() {
    if (!mounted || widget.mood != Mood.idle || move != null || _resting) return;
    final r = _rnd.nextDouble();
    if (r < 0.45) {
      setState(() => _eyesShut = true);
      Future<void>.delayed(const Duration(milliseconds: 160), () {
        if (mounted) setState(() => _eyesShut = false);
      });
    } else if (r < 0.85) {
      setState(() => _look = _look == 0 ? (_rnd.nextBool() ? 1 : -1) : 0);
    } else {
      _start(TapMove.hop);
      widget.sfx?.play('soft_chirp');
    }
  }

  void _start(TapMove m) {
    move = m;
    _react.duration = Duration(milliseconds: m == TapMove.loop ? 1300 : (m == TapMove.giggle ? 1100 : 800));
    _react.forward(from: 0);
    if (m == TapMove.flap || m == TapMove.loop) _wings.forward(from: 0);
    if (m == TapMove.loop && !flying) _wings.repeat(reverse: true);
    setState(() {});
  }

  /// A tap on Gubbi always does something. While she listens, thinks or
  /// talks she only wiggles silently, so the answer and the mic aren't disturbed.
  void tap() {
    final now = DateTime.now();
    if (_resting) return;
    if (widget.mood != Mood.idle) {
      reactions++;
      _start(TapMove.shake);
      return;
    }
    if (move != null) return; // one reaction at a time: fast taps don't stack
    reactions++;
    _taps
      ..removeWhere((d) => now.difference(d) > const Duration(seconds: 4))
      ..add(now);
    if (_taps.length >= 5) {
      // Big finale, then a short rest.
      _taps.clear();
      _start(TapMove.loop);
      widget.sfx?.play('finale');
      _resting = true;
      _rest = Timer(const Duration(milliseconds: 4300), () => _resting = false);
      return;
    }
    TapMove m;
    do {
      m = TapMove.values[_rnd.nextInt(TapMove.values.length)];
    } while (m == _lastMove);
    _lastMove = m;
    _start(m == TapMove.line ? TapMove.hop : m);
    _soundFor(m);
  }

  Future<void> _soundFor(TapMove m) async {
    final s = widget.sfx;
    if (s == null) return;
    if (m == TapMove.line) {
      final line = widget.tapLine;
      if (line != null && await line()) return;
      m = TapMove.giggle; // no voice line made yet: giggle instead
    }
    s.play(switch (m) {
      TapMove.hop => _rnd.nextBool() ? 'chirp' : 'peep',
      TapMove.flap => 'chirp_double',
      TapMove.loop => 'wheee',
      TapMove.spin => 'tweet_up',
      TapMove.puff => 'puff',
      TapMove.shake => 'trill',
      TapMove.giggle || TapMove.line => 'giggle',
    });
  }

  @override
  void dispose() {
    _idle?.cancel();
    _rest?.cancel();
    _fly.dispose();
    _takeOff.dispose();
    _wings.dispose();
    _react.dispose();
    super.dispose();
  }

  void _findPerch() {
    final perch = widget.perchKey.currentContext?.findRenderObject() as RenderBox?;
    final stage = _stageKey.currentContext?.findRenderObject() as RenderBox?;
    if (perch == null || stage == null || !perch.attached || !stage.attached) return;
    final p = stage.globalToLocal(perch.localToGlobal(Offset.zero));
    if (p != _perch) setState(() => _perch = p);
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _findPerch();
    });
    final w = widget.size, h = widget.size * 0.9;
    return NotificationListener<ScrollNotification>(
      onNotification: (_) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _findPerch();
        });
        return false;
      },
      child: LayoutBuilder(
        builder: (context, box) => Stack(
          key: _stageKey,
          children: [
            Positioned.fill(child: widget.child),
            if (_perch != null)
              AnimatedBuilder(
                animation: Listenable.merge([_fly, _takeOff, _wings, _react]),
                builder: (context, _) {
                  final perch = _perch!;
                  // While talking she flies a slow figure of eight over the screen.
                  final t = _fly.value * 2 * math.pi;
                  final flyW = w * 0.7;
                  final sky = Offset(
                    (box.maxWidth - flyW) / 2 + math.sin(t) * (box.maxWidth - flyW) * 0.42,
                    box.maxHeight * 0.32 + math.sin(2 * t) * box.maxHeight * 0.18 - flyW * 0.45,
                  );
                  final k = Curves.easeInOut.transform(_takeOff.value);
                  var pos = Offset.lerp(perch, sky, k)!;
                  final size = w + (flyW - w) * k;
                  final r = _react.value;
                  var angle = 0.0, scale = 1.0;
                  switch (move) {
                    case TapMove.hop || TapMove.line:
                      pos += Offset(0, -math.sin(r * math.pi) * h * 0.28);
                    case TapMove.loop:
                      final a = r * 2 * math.pi;
                      pos += Offset(math.sin(a) * w * 0.55, -(1 - math.cos(a)) * h * 0.55);
                      angle = -math.sin(a) * 0.35;
                    case TapMove.spin:
                      angle = Curves.easeInOut.transform(r) * 2 * math.pi;
                      pos += Offset(0, -math.sin(r * math.pi) * h * 0.12);
                    case TapMove.puff:
                      scale = 1 + 0.22 * math.sin(r * math.pi);
                    case TapMove.shake:
                      pos += Offset(math.sin(r * math.pi * 8) * w * 0.04 * (1 - r), 0);
                    case TapMove.giggle:
                      angle = math.sin(r * math.pi * 6) * 0.12 * (1 - r);
                      pos += Offset(0, -math.sin(r * math.pi * 6).abs() * h * 0.05);
                    case TapMove.flap || null:
                      break;
                  }
                  if (flying && move == null) angle = math.cos(t) * 0.12; // leans into the turns
                  final wing = _wings.value;
                  return Positioned(
                    left: pos.dx,
                    top: pos.dy,
                    width: size,
                    height: size * 0.9,
                    child: Semantics(
                      label: 'Gubbi the sparrow. Tap her to play.',
                      button: true,
                      excludeSemantics: true,
                      child: GestureDetector(
                        key: const Key('gubbi'),
                        behavior: HitTestBehavior.opaque,
                        onTap: tap,
                        child: Transform.rotate(
                          angle: angle,
                          child: Transform.scale(
                            scale: scale,
                            child: CustomPaint(
                              size: Size(size, size * 0.9),
                              painter: SparrowPainter(
                                pose: Pose(
                                  mood: widget.mood,
                                  wing: wing,
                                  eyesShut: _eyesShut || widget.mood == Mood.sleepy || move == TapMove.giggle,
                                  look: _look,
                                  beak: widget.mood == Mood.talking ? (math.sin(t * 30) + 1) / 2 : 0,
                                  flying: k > 0.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

/// How Gubbi is drawn at one moment.
class Pose {
  const Pose({
    this.mood = Mood.idle,
    this.wing = 0,
    this.eyesShut = false,
    this.look = 0,
    this.beak = 0,
    this.flying = false,
  });
  final Mood mood;
  final double wing; // 0 = folded, 1 = raised
  final bool eyesShut;
  final double look; // -1 left, 0 ahead, 1 right
  final double beak; // 0 closed, 1 open
  final bool flying;

  @override
  bool operator ==(Object other) =>
      other is Pose &&
      other.mood == mood &&
      other.wing == wing &&
      other.eyesShut == eyesShut &&
      other.look == look &&
      other.beak == beak &&
      other.flying == flying;

  @override
  int get hashCode => Object.hash(mood, wing, eyesShut, look, beak, flying);
}

class SparrowPainter extends CustomPainter {
  SparrowPainter({required this.pose, this.bird = true, this.branch = false});
  final Pose pose;
  final bool bird, branch;

  @override
  void paint(Canvas c, Size s) {
    final u = s.width / 300; // drawn on a 300 x 270 grid
    Paint p(int color) => Paint()..color = Color(color);
    Offset o(double x, double y) => Offset(x * u, y * u);
    if (branch) {
      c.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(40 * u, 225 * u, 220 * u, 14 * u), Radius.circular(7 * u)),
        p(0xFF8A5A3C),
      );
      c.drawOval(Rect.fromCenter(center: o(215, 222), width: 34 * u, height: 14 * u), p(0xFF6FAF5E)); // a leaf
    }
    if (!bird) return;
    final mood = pose.mood;
    final brown = mood == Mood.worry ? 0xFFC9987A : 0xFFB9825A;
    // Feet, tucked up when flying.
    if (!pose.flying) {
      for (final x in [132.0, 168.0]) {
        c.drawLine(o(x, 215), o(x, 228), p(0xFFFFB347)..strokeWidth = 4 * u);
      }
    }
    // Tail.
    final tail = Path()
      ..moveTo(205 * u, 185 * u)
      ..lineTo(250 * u, 170 * u)
      ..lineTo(240 * u, 200 * u)
      ..close();
    c.drawPath(tail, p(0xFF8A5A3C));
    c.drawOval(Rect.fromCenter(center: o(150, 160), width: 156 * u, height: 140 * u), p(brown));
    c.drawOval(Rect.fromCenter(center: o(150, 182), width: 104 * u, height: 88 * u), p(0xFFF3DCC0));
    // Wings: folded at rest, raised and lowered when flapping.
    for (final side in [-1.0, 1.0]) {
      c.save();
      final shoulder = o(150 + side * 52, 150);
      c.translate(shoulder.dx, shoulder.dy);
      c.rotate(side * -pose.wing * 1.1);
      if (mood == Mood.listening && side > 0) c.rotate(-1.2); // a wing cupped by her ear
      final wing = Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(side * 30 * u, 40 * u, side * -10 * u, 70 * u)
        ..quadraticBezierTo(side * -40 * u, 60 * u, side * -12 * u, 30 * u)
        ..close();
      c.drawPath(wing, p(0xFF8A5A3C));
      c.restore();
    }
    // Head, tilted when puzzled or thinking.
    c.save();
    final tilt = switch (mood) {
      Mood.puzzled => 0.28,
      Mood.thinking => -0.18,
      Mood.sleepy => 0.2,
      _ => 0.0,
    };
    c.translate(150 * u, 105 * u);
    c.rotate(tilt);
    c.translate(-150 * u, -105 * u);
    c.drawCircle(o(150, 105), 50 * u, p(brown));
    c.drawOval(Rect.fromCenter(center: o(150, 70), width: 60 * u, height: 26 * u), p(0xFF8A5A3C)); // cap
    final eyeH = mood == Mood.listening ? 22.0 : 18.0;
    for (final x in [132.0, 168.0]) {
      if (pose.eyesShut) {
        c.drawArc(
          Rect.fromCenter(center: o(x, 106), width: 18 * u, height: 12 * u),
          0,
          math.pi,
          false,
          p(0xFF22264A)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3 * u,
        );
      } else {
        c.drawOval(Rect.fromCenter(center: o(x + pose.look * 3, 105), width: 18 * u, height: eyeH * u), p(0xFF22264A));
        c.drawCircle(o(x + 3 + pose.look * 3, 102), 3 * u, p(0xFFFFFFFF));
      }
    }
    final open = pose.beak * 7;
    final top = Path()
      ..moveTo(142 * u, 120 * u)
      ..lineTo(158 * u, 120 * u)
      ..lineTo(150 * u, (132 - open / 2) * u)
      ..close();
    c.drawPath(top, p(0xFFFFB347));
    if (open > 0.5) {
      final low = Path()
        ..moveTo(144 * u, (124 + open / 2) * u)
        ..lineTo(156 * u, (124 + open / 2) * u)
        ..lineTo(150 * u, (134 + open / 2) * u)
        ..close();
      c.drawPath(low, p(0xFFF0A030));
    }
    c.drawCircle(o(120, 123), 7 * u, p(0x99FF8FA3));
    c.drawCircle(o(180, 123), 7 * u, p(0x99FF8FA3));
    c.restore();
    // Little signs above her head that say what she is doing.
    final ink = p(0xFFFDF8EC);
    switch (mood) {
      case Mood.thinking:
        c.drawCircle(o(205, 52), 6 * u, ink);
        c.drawCircle(o(222, 34), 9 * u, ink);
        c.drawOval(Rect.fromCenter(center: o(258, 16), width: 62 * u, height: 32 * u), ink);
        for (final x in [244.0, 258.0, 272.0]) {
          c.drawCircle(o(x, 16), 4 * u, p(0xFF1D2A5C));
        }
      case Mood.listening:
        final ring = Paint()
          ..color = const Color(0xFFFFD36E)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4 * u;
        for (final r in [16.0, 28.0]) {
          c.drawArc(Rect.fromCircle(center: o(208, 92), radius: r * u), -0.8, 1.6, false, ring);
        }
      case Mood.puzzled:
        final tp = TextPainter(
          text: TextSpan(
            text: '?',
            style: TextStyle(fontSize: 60 * u, fontWeight: FontWeight.w900, color: const Color(0xFFFFD36E)),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(c, o(205, 0));
      case Mood.sleepy:
        final tp = TextPainter(
          text: TextSpan(
            text: 'z z',
            style: TextStyle(fontSize: 36 * u, fontWeight: FontWeight.w800, color: const Color(0xFFD9ECFF)),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(c, o(200, 20));
      case Mood.worry:
        final heart = Path()
          ..moveTo(250 * u, 60 * u)
          ..cubicTo(220 * u, 35 * u, 230 * u, 5 * u, 250 * u, 22 * u)
          ..cubicTo(270 * u, 5 * u, 280 * u, 35 * u, 250 * u, 60 * u)
          ..close();
        c.drawPath(heart, p(0xFFFF8FA3));
      case Mood.idle || Mood.talking:
        break;
    }
  }

  @override
  bool shouldRepaint(SparrowPainter old) => old.pose != pose || old.bird != bird || old.branch != branch;
}
