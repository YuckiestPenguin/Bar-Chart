import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../model/chart.dart';
import '../theme/app_theme.dart';

// Geometry, from the prototype and kept tunable.
//
// The prototype put both arcs on one radius of 80. Seven qualities across 180°
// at that radius gives 36px of arc per item for a 38px target — they collide,
// which is the crowding flagged as open question 4. Rather than cut the option
// set, the quality arc moves out to its own radius: five marks stay roomy at
// 80, seven qualities get 45px of arc each at 100.
const double kMarkRadius = 80;
const double kQualityRadius = 100;
const double kItemD = 34;
const double kDeadZone = 30;
const double kSnap = 58;

/// Kept for callers that just want "the ring" — the marks arc is the inner one.
const double kRadius = kMarkRadius;

// Accidentals sit on the horizontal axis — the seam between the two arcs, which
// the arc layout deliberately leaves empty — pushed out far enough that
// nearest-item selection can still separate them from the end of each arc.
const double kAccRadius = 138;
const double kAccItemD = 32;

/// Minimum distance the centre must keep from each edge so nothing clips.
const double kEdgeX = kAccRadius + kAccItemD / 2 + 4;
const double kEdgeY = kQualityRadius + kItemD / 2 + 6;

enum RadialKind { quality, mark, accidental }

class RadialItem {
  const RadialItem(this.kind, this.label, this.value, this.offset,
      {this.diameter = kItemD});

  final RadialKind kind;
  final String label;
  final Object? value; // String quality, ChordMark, or 'b'/'#'
  final Offset offset; // relative to the radial centre
  final double diameter;
}

/// What the user landed on. [cancelled] means the hub, i.e. "insert plain".
class RadialResult {
  const RadialResult({
    this.quality,
    this.mark,
    this.accidental,
    this.cancelled = false,
  });

  final String? quality;
  final ChordMark? mark;
  final String? accidental;
  final bool cancelled;

  bool get isEmpty =>
      quality == null && mark == null && accidental == null;
}

class RadialRequest {
  RadialRequest({
    required this.center,
    required this.hubLabel,
    required this.onCommit,
    this.quality,
    this.mark,
    this.accidental = '',
    this.degree,
  });

  /// Global coordinates of the press.
  final Offset center;
  final String hubLabel;
  final void Function(RadialResult) onCommit;

  /// Pre-highlighted state when editing an existing chord.
  final String? quality;
  final ChordMark? mark;
  final String accidental;
  final int? degree;
}

List<RadialItem> buildItems() {
  final items = <RadialItem>[];

  // Upper arc: qualities, spread across the top 180°, half-step offset so the
  // middle item lands exactly at 12 o'clock and nothing sits at 3 or 9.
  final qn = kRingQualities.length;
  for (var i = 0; i < qn; i++) {
    final deg = 180 + (i + 0.5) * (180 / qn);
    final rad = deg * math.pi / 180;
    items.add(RadialItem(
      RadialKind.quality,
      kRingQualities[i],
      kRingQualities[i],
      Offset(math.cos(rad) * kQualityRadius, math.sin(rad) * kQualityRadius),
    ));
  }

  // Lower arc: marks, laid out left-to-right so index order matches the eye.
  final mn = kRingMarks.length;
  for (var i = 0; i < mn; i++) {
    final deg = 180 - (i + 0.5) * (180 / mn);
    final rad = deg * math.pi / 180;
    items.add(RadialItem(
      RadialKind.mark,
      kRingMarks[i].label,
      kRingMarks[i],
      Offset(math.cos(rad) * kMarkRadius, math.sin(rad) * kMarkRadius),
    ));
  }

  // Sticky accidentals on the seam.
  items.add(const RadialItem(RadialKind.accidental, '♭', 'b',
      Offset(-kAccRadius, 0),
      diameter: kAccItemD));
  items.add(const RadialItem(RadialKind.accidental, '♯', '#',
      Offset(kAccRadius, 0),
      diameter: kAccItemD));

  return items;
}

/// Drives the single app-level radial. The originating widget owns the pointer
/// and forwards moves here, which mirrors the prototype and keeps one source of
/// truth for "what is selected right now".
class RadialController extends ChangeNotifier {
  RadialRequest? request;
  final List<RadialItem> items = buildItems();
  int selected = -1;
  String pendingAccidental = '';
  bool haptics = true;

  bool get isOpen => request != null;

  /// Centre after clamping so no item renders off-screen.
  Offset center = Offset.zero;

  void open(RadialRequest r, Size screen) {
    request = r;
    pendingAccidental = r.accidental;
    center = Offset(
      r.center.dx.clamp(kEdgeX, math.max(kEdgeX, screen.width - kEdgeX)),
      r.center.dy.clamp(kEdgeY, math.max(kEdgeY, screen.height - kEdgeY)),
    );
    // Pre-highlight what the chord already is.
    selected = -1;
    if (r.quality != null) {
      selected = items.indexWhere(
          (i) => i.kind == RadialKind.quality && i.value == r.quality);
    }
    if (selected < 0 && r.mark != null && r.mark != ChordMark.none) {
      selected =
          items.indexWhere((i) => i.kind == RadialKind.mark && i.value == r.mark);
    }
    if (haptics) HapticFeedback.lightImpact();
    notifyListeners();
  }

  /// Nearest-item selection. Angle-sector maths misbehaves where the two arcs
  /// meet on the horizontal; distance is more forgiving under a moving thumb.
  void move(Offset global) {
    if (request == null) return;
    final v = global - center;
    var next = -1;
    if (v.distance > kDeadZone) {
      var best = kSnap;
      for (var i = 0; i < items.length; i++) {
        final d = (v - items[i].offset).distance;
        if (d < best) {
          best = d;
          next = i;
        }
      }
    }
    if (next == selected) return;
    selected = next;
    // Accidentals toggle on entry so the same gesture can continue to a
    // quality — this is what makes ♭3maj7 reachable in one move.
    if (next >= 0 && items[next].kind == RadialKind.accidental) {
      final v = items[next].value as String;
      pendingAccidental = pendingAccidental == v ? '' : v;
    }
    if (haptics) HapticFeedback.selectionClick();
    notifyListeners();
  }

  /// Keyboard selection: `←`/`→` walk the current ring, `↑`/`↓` switch rings.
  void keySelect(RadialKind ring, int delta) {
    if (request == null) return;
    final ids = [
      for (var i = 0; i < items.length; i++)
        if (items[i].kind == ring) i
    ];
    if (ids.isEmpty) return;
    final at = ids.indexOf(selected);
    final next = at < 0
        ? (delta >= 0 ? 0 : ids.length - 1)
        : (at + delta) % ids.length;
    selected = ids[(next + ids.length) % ids.length];
    if (haptics) HapticFeedback.selectionClick();
    notifyListeners();
  }

  void toggleAccidental(String acc) {
    if (request == null) return;
    pendingAccidental = pendingAccidental == acc ? '' : acc;
    notifyListeners();
  }

  void release() {
    final r = request;
    if (r == null) return;
    final accChanged = pendingAccidental != r.accidental;
    RadialResult result;
    if (selected < 0) {
      result = accChanged
          ? RadialResult(accidental: pendingAccidental)
          : const RadialResult(cancelled: true);
    } else {
      final item = items[selected];
      result = switch (item.kind) {
        RadialKind.quality => RadialResult(
            quality: item.value as String,
            accidental: accChanged ? pendingAccidental : null),
        RadialKind.mark => RadialResult(
            mark: item.value as ChordMark,
            accidental: accChanged ? pendingAccidental : null),
        RadialKind.accidental => RadialResult(accidental: pendingAccidental),
      };
    }
    request = null;
    selected = -1;
    notifyListeners();
    r.onCommit(result);
  }

  void cancel() {
    if (request == null) return;
    final r = request!;
    request = null;
    selected = -1;
    notifyListeners();
    r.onCommit(const RadialResult(cancelled: true));
  }
}

class RadialOverlay extends StatelessWidget {
  const RadialOverlay({super.key, required this.controller});

  final RadialController controller;

  @override
  Widget build(BuildContext context) {
    final look = ChartLook.of(context);
    final p = look.palette;
    final req = controller.request;
    if (req == null) return const SizedBox.shrink();

    final preview = _preview(req, controller.pendingAccidental,
        controller.selected >= 0 ? controller.items[controller.selected] : null);

    return Positioned.fill(
      child: IgnorePointer(
        child: TweenAnimationBuilder<double>(
          key: ValueKey(req),
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 130),
          curve: Curves.easeOutBack,
          builder: (context, t, _) => Stack(
            children: [
              // Scrim — dims the chart so the ring reads without hiding context.
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: (p.isDark ? Colors.black : const Color(0xFF2A241A))
                        .withValues(alpha: 0.34 * t),
                  ),
                ),
              ),
              // Everything is placed on this one full-screen stack. A nested
              // stack around the centre would have to be given a size, and any
              // size it could be given would clip or squash the ring.
              Positioned(
                left: controller.center.dx - kQualityRadius - 30,
                top: controller.center.dy - kQualityRadius - 30,
                width: (kQualityRadius + 30) * 2,
                height: (kQualityRadius + 30) * 2,
                child: CustomPaint(painter: _ArcGuidePainter(p, t)),
              ),
              _hub(p, look, preview, t),
              for (var i = 0; i < controller.items.length; i++)
                _item(p, look, i, t),
            ],
          ),
        ),
      ),
    );
  }

  Widget _hub(Palette p, ChartLook look, String preview, double t) {
    return Positioned(
      left: controller.center.dx - kDeadZone - 12,
      top: controller.center.dy - kDeadZone - 12,
      child: Container(
        width: (kDeadZone + 12) * 2,
        height: (kDeadZone + 12) * 2,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: p.card,
          border: Border.all(color: p.cardEdge, width: 1.4),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: p.isDark ? 0.5 : 0.16),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              preview,
              style: look.font.style(size: 26, color: p.ink),
            ),
          ),
        ),
      ),
    );
  }

  Widget _item(Palette p, ChartLook look, int i, double t) {
    final item = controller.items[i];
    final isSel = controller.selected == i;
    final isAcc = item.kind == RadialKind.accidental;
    final accOn = isAcc && controller.pendingAccidental == item.value;
    final active = isSel || accOn;
    final d = item.diameter * (active ? 1.14 : 1.0);
    return Positioned(
      left: controller.center.dx + item.offset.dx * t - d / 2,
      top: controller.center.dy + item.offset.dy * t - d / 2,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 90),
        width: d,
        height: d,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: active ? p.accent : p.card,
          border: Border.all(
            color: active ? p.accent : p.cardEdge,
            width: active ? 2 : 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: active
                  ? p.accent.withValues(alpha: 0.45)
                  : Colors.black.withValues(alpha: p.isDark ? 0.45 : 0.12),
              blurRadius: active ? 16 : 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              item.label,
              style: item.kind == RadialKind.quality || isAcc
                  ? look.font.style(
                      size: 19,
                      color: active
                          ? (p.isDark ? Colors.black : Colors.white)
                          : p.ink,
                    )
                  : uiFont(
                      size: 14,
                      color: active
                          ? (p.isDark ? Colors.black : Colors.white)
                          : p.ink,
                    ),
            ),
          ),
        ),
      ),
    );
  }

  String _preview(RadialRequest req, String acc, RadialItem? sel) {
    final accGlyph = switch (acc) { 'b' => '♭', '#' => '♯', _ => '' };
    final deg = req.degree?.toString() ?? req.hubLabel;
    var quality = req.quality ?? '';
    if (sel != null && sel.kind == RadialKind.quality) {
      quality = sel.value as String;
    }
    var markGlyph = (req.mark ?? ChordMark.none).glyph;
    if (sel != null && sel.kind == RadialKind.mark) {
      markGlyph = (sel.value as ChordMark).glyph;
    }
    final mark = markGlyph.isEmpty ? '' : ' $markGlyph';
    return '$accGlyph$deg$quality$mark';
  }
}

class _ArcGuidePainter extends CustomPainter {
  _ArcGuidePainter(this.p, this.t);

  final Palette p;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = p.ink.withValues(alpha: 0.14 * t);
    canvas.drawCircle(c, kMarkRadius, paint);
    canvas.drawCircle(c, kQualityRadius, paint);
    // The seam is where the two arcs meet — hint it so the split reads.
    final seam = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = p.ink.withValues(alpha: 0.10 * t);
    canvas.drawLine(
        c + const Offset(-kQualityRadius - 8, 0),
        c + const Offset(kQualityRadius + 8, 0),
        seam);
  }

  @override
  bool shouldRepaint(_ArcGuidePainter old) => old.t != t || old.p != p;
}
