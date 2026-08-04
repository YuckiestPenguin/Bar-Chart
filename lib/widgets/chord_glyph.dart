import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../model/chart.dart';
import '../theme/app_theme.dart';

/// One chord as it appears in a bar: beat dots above, the numeral with its
/// quality set as a superior, and the Nashville mark drawn around it.
class ChordGlyph extends StatelessWidget {
  const ChordGlyph({
    super.key,
    required this.resolved,
    required this.size,
    this.dim = false,
  });

  final ResolvedChord resolved;
  final double size;
  final bool dim;

  @override
  Widget build(BuildContext context) {
    final look = ChartLook.of(context);
    final p = look.palette;
    final c = resolved.chord;
    final ink = dim ? p.inkSoft : p.ink;

    Widget body;
    if (c.isRepeat) {
      body = CustomPaint(
        size: Size(size * (resolved.wholeBarRepeat ? 1.5 : 1.0), size * 1.05),
        painter: _RepeatPainter(ink),
      );
    } else {
      body = _numeral(look, ink);
    }

    if (c.mark == ChordMark.optional) {
      body = Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text('(', style: look.font.style(size: size * 0.92, color: p.inkSoft)),
          body,
          Text(')', style: look.font.style(size: size * 0.92, color: p.inkSoft)),
        ],
      );
    }

    if (c.mark == ChordMark.push) {
      body = Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Padding(
            padding: EdgeInsets.only(right: size * 0.06, bottom: size * 0.12),
            child: Text('>',
                style: look.font.style(size: size * 0.62, color: p.accent)),
          ),
          body,
        ],
      );
    }

    if (c.mark == ChordMark.diamond) {
      body = CustomPaint(
        painter: _DiamondPainter(dim ? p.inkSoft : p.ink),
        child: Padding(
          padding: EdgeInsets.symmetric(
              horizontal: size * 0.30, vertical: size * 0.14),
          child: body,
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          height: size * 0.34,
          child: c.mark == ChordMark.marcato
              ? CustomPaint(
                  size: Size(size * 0.44, size * 0.26),
                  painter: _MarcatoPainter(p.accent),
                )
              : _beatDots(p, c.beats, size),
        ),
        body,
      ],
    );
  }

  Widget _numeral(ChartLook look, Color ink) {
    final c = resolved.chord;
    final acc = switch (c.accidental) { 'b' => '♭', '#' => '♯', _ => '' };
    // Accidental and quality are lifted off the baseline so the numeral stays
    // the thing the eye lands on — the way these get written by hand.
    return Text.rich(
      TextSpan(children: [
        if (acc.isNotEmpty)
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Transform.translate(
              offset: Offset(0, -size * 0.16),
              child: Text(acc,
                  style: look.font.style(size: size * 0.62, color: ink)),
            ),
          ),
        TextSpan(
          text: '${c.degree}',
          style: look.font.style(size: size, color: ink, height: 1.0),
        ),
        if (c.quality.isNotEmpty)
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Transform.translate(
              offset: Offset(0, -size * 0.14),
              child: Text(c.quality,
                  style: look.font.style(size: size * 0.50, color: ink)),
            ),
          ),
      ]),
      textAlign: TextAlign.center,
      maxLines: 1,
    );
  }

  Widget _beatDots(Palette p, int beats, double size) {
    if (beats <= 0) return const SizedBox.shrink();
    final d = math.max(3.0, size * 0.10);
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < beats; i++)
          Container(
            width: d,
            height: d,
            margin: EdgeInsets.symmetric(horizontal: d * 0.28),
            decoration: BoxDecoration(color: p.ink, shape: BoxShape.circle),
          ),
      ],
    );
  }
}

/// Marcato — drawn rather than set, so it keeps its weight at any chord size.
class _MarcatoPainter extends CustomPainter {
  _MarcatoPainter(this.ink);
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, size.height)
      ..lineTo(size.width / 2, 0)
      ..lineTo(size.width, size.height);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(2.0, size.height * 0.30)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = ink,
    );
  }

  @override
  bool shouldRepaint(_MarcatoPainter old) => old.ink != ink;
}

/// Measure-repeat sign: a slash flanked by two dots.
class _RepeatPainter extends CustomPainter {
  _RepeatPainter(this.ink);
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final stroke = Paint()
      ..color = ink
      ..strokeWidth = math.max(2.0, w * 0.075)
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
        Offset(w * 0.28, h * 0.80), Offset(w * 0.72, h * 0.20), stroke);
    final dot = Paint()..color = ink;
    final r = math.max(1.6, w * 0.055);
    canvas.drawCircle(Offset(w * 0.30, h * 0.30), r, dot);
    canvas.drawCircle(Offset(w * 0.70, h * 0.70), r, dot);
  }

  @override
  bool shouldRepaint(_RepeatPainter old) => old.ink != ink;
}

/// The NNS diamond — "hold this chord" — drawn as a hand-inked outline.
class _DiamondPainter extends CustomPainter {
  _DiamondPainter(this.ink);
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final path = Path()
      ..moveTo(w / 2, 1)
      ..lineTo(w - 1, h / 2)
      ..lineTo(w / 2, h - 1)
      ..lineTo(1, h / 2)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeJoin = StrokeJoin.round
        ..color = ink.withValues(alpha: 0.72),
    );
  }

  @override
  bool shouldRepaint(_DiamondPainter old) => old.ink != ink;
}
