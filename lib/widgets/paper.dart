import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Background: a soft vignette plus a deterministic speckle so large flat areas
/// don't read as plastic. Seeded, so it never shimmers between frames.
class PaperBackground extends StatelessWidget {
  const PaperBackground({super.key, required this.palette, required this.child});

  final Palette palette;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(-0.25, -0.7),
          radius: 1.35,
          colors: [palette.bg, palette.bgEdge],
        ),
      ),
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _GrainPainter(palette.grain),
          child: child,
        ),
      ),
    );
  }
}

class _GrainPainter extends CustomPainter {
  _GrainPainter(this.grain);
  final Color grain;

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(7);
    final paint = Paint()..color = grain;
    final n = (size.width * size.height / 1400).clamp(200, 2600).toInt();
    for (var i = 0; i < n; i++) {
      canvas.drawCircle(
        Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height),
        rnd.nextDouble() * 1.1 + 0.2,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_GrainPainter old) => old.grain != grain;
}

/// A slightly wobbly rule, as if drawn under a word with the same marker.
class SketchUnderline extends StatelessWidget {
  const SketchUnderline({
    super.key,
    required this.color,
    this.width = 90,
    this.thickness = 3,
    this.seed = 3,
  });

  final Color color;
  final double width;
  final double thickness;
  final int seed;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size(width, thickness * 2.4),
        painter: _UnderlinePainter(color, thickness, seed),
      );
}

class _UnderlinePainter extends CustomPainter {
  _UnderlinePainter(this.color, this.thickness, this.seed);
  final Color color;
  final double thickness;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(seed);
    final wobble = rnd.nextDouble() * 2 + 1;
    final phase = rnd.nextDouble() * math.pi;
    final path = Path()..moveTo(0, size.height / 2);
    const steps = 24;
    for (var i = 1; i <= steps; i++) {
      final t = i / steps;
      final x = size.width * t;
      final y = size.height / 2 +
          math.sin(t * math.pi * 1.6 + phase) * wobble * (1 - t * 0.35);
      path.lineTo(x, y);
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = thickness
        ..strokeCap = StrokeCap.round
        ..color = color.withValues(alpha: 0.85),
    );
  }

  @override
  bool shouldRepaint(_UnderlinePainter old) =>
      old.color != color || old.thickness != thickness || old.seed != seed;
}
