import 'package:material_ui/material_ui.dart';

/// Gubbi the sparrow, drawn in code so it looks the same on every tablet.
class Sparrow extends StatelessWidget {
  const Sparrow({super.key, this.size = 160, this.listening = false});
  final double size;
  final bool listening;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Gubbi the sparrow',
    image: true,
    excludeSemantics: true,
    child: CustomPaint(size: Size(size, size * 0.9), painter: _SparrowPainter(listening)),
  );
}

class _SparrowPainter extends CustomPainter {
  _SparrowPainter(this.listening);
  final bool listening;

  @override
  void paint(Canvas c, Size s) {
    final u = s.width / 300; // drawn on a 300 x 270 grid
    Paint p(int color) => Paint()..color = Color(color);
    Offset o(double x, double y) => Offset(x * u, y * u);
    c.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(40 * u, 225 * u, 220 * u, 14 * u), Radius.circular(7 * u)),
      p(0xFF8A5A3C),
    );
    c.drawOval(Rect.fromCenter(center: o(150, 160), width: 156 * u, height: 140 * u), p(0xFFB9825A));
    c.drawOval(Rect.fromCenter(center: o(150, 182), width: 104 * u, height: 88 * u), p(0xFFF3DCC0));
    final wing = Path()
      ..moveTo(90 * u, 150 * u)
      ..quadraticBezierTo(60 * u, 190 * u, 100 * u, 220 * u)
      ..quadraticBezierTo(130 * u, 210 * u, 140 * u, 180 * u)
      ..close();
    c.drawPath(wing, p(0xFF8A5A3C));
    c.drawCircle(o(150, 105), 50 * u, p(0xFFB9825A));
    for (final x in [132.0, 168.0]) {
      c.drawOval(Rect.fromCenter(center: o(x, 105), width: 18 * u, height: (listening ? 22 : 18) * u), p(0xFF22264A));
      c.drawCircle(o(x + 3, 102), 3 * u, p(0xFFFFFFFF));
    }
    final beak = Path()
      ..moveTo(142 * u, 120 * u)
      ..lineTo(158 * u, 120 * u)
      ..lineTo(150 * u, 134 * u)
      ..close();
    c.drawPath(beak, p(0xFFFFB347));
    c.drawCircle(o(120, 123), 7 * u, p(0x99FF8FA3));
    c.drawCircle(o(180, 123), 7 * u, p(0x99FF8FA3));
  }

  @override
  bool shouldRepaint(_SparrowPainter old) => old.listening != listening;
}
