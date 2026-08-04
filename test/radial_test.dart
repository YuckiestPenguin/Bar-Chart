import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:nns_chart/model/chart.dart';
import 'package:nns_chart/widgets/radial.dart';

RadialController openAt(Offset center, {Size screen = const Size(400, 800)}) {
  final c = RadialController()..haptics = false;
  c.open(
    RadialRequest(center: center, hubLabel: '1', degree: 1, onCommit: (_) {}),
    screen,
  );
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('geometry', () {
    test('the middle quality lands exactly at 12 o\'clock', () {
      final items = buildItems()
          .where((i) => i.kind == RadialKind.quality)
          .toList();
      expect(items.length, kRingQualities.length);
      final mid = items[items.length ~/ 2];
      expect(mid.offset.dx, closeTo(0, 0.001));
      expect(mid.offset.dy, closeTo(-kQualityRadius, 0.001));
      expect(mid.value, '7',
          reason: 'the free 12 o\'clock slot holds the most-used quality');
    });

    test('no arc item sits on the horizontal seam', () {
      for (final i in buildItems()) {
        if (i.kind == RadialKind.accidental) continue;
        expect(i.offset.dy.abs(), greaterThan(4),
            reason: 'items at 3 or 9 o\'clock are ambiguous between arcs');
      }
    });

    test('no two targets overlap anywhere on the ring', () {
      final items = buildItems();
      for (var a = 0; a < items.length; a++) {
        for (var b = a + 1; b < items.length; b++) {
          final gap = (items[a].offset - items[b].offset).distance;
          final touching = (items[a].diameter + items[b].diameter) / 2;
          expect(gap, greaterThan(touching),
              reason: '${items[a].label} and ${items[b].label} collide');
        }
      }
    });

    test('accidentals are far enough out to beat the nearest arc item', () {
      final items = buildItems();
      final flat = items.firstWhere(
          (i) => i.kind == RadialKind.accidental && i.value == 'b');
      for (final other in items) {
        if (other.kind == RadialKind.accidental) continue;
        expect((flat.offset - other.offset).distance, greaterThan(kItemD),
            reason: 'targets must not overlap under nearest-item selection');
      }
    });

    test('the centre is clamped so no item renders off-screen', () {
      final c = openAt(const Offset(4, 4));
      expect(c.center.dx, greaterThanOrEqualTo(kEdgeX));
      expect(c.center.dy, greaterThanOrEqualTo(kEdgeY));

      final d = openAt(const Offset(396, 796));
      expect(d.center.dx, lessThanOrEqualTo(400 - kEdgeX));
      expect(d.center.dy, lessThanOrEqualTo(800 - kEdgeY));
    });
  });

  group('selection', () {
    test('the dead zone selects nothing, so the hub reads as cancel', () {
      final c = openAt(const Offset(200, 400));
      c.move(const Offset(200, 400) + const Offset(10, 4));
      expect(c.selected, -1);
    });

    test('sliding straight up picks the 12 o\'clock quality', () {
      final c = openAt(const Offset(200, 400));
      c.move(const Offset(200, 400 - kQualityRadius));
      expect(c.items[c.selected].value, '7');
    });

    test('sliding straight down picks a mark, not a quality', () {
      final c = openAt(const Offset(200, 400));
      c.move(const Offset(200, 400 + kRadius));
      expect(c.items[c.selected].kind, RadialKind.mark);
    });

    test('nothing is selected beyond the snap distance', () {
      final c = openAt(const Offset(200, 400));
      c.move(const Offset(200, 400 - kQualityRadius * 3));
      expect(c.selected, -1);
    });
  });

  group('commit', () {
    test('releasing on the hub cancels', () {
      RadialResult? got;
      final c = RadialController()..haptics = false;
      c.open(
        RadialRequest(
            center: const Offset(200, 400),
            hubLabel: '1',
            degree: 1,
            onCommit: (r) => got = r),
        const Size(400, 800),
      );
      c.move(const Offset(202, 402));
      c.release();
      expect(got!.cancelled, isTrue);
      expect(got!.isEmpty, isTrue);
    });

    test('a quality commit leaves the mark untouched', () {
      RadialResult? got;
      final c = RadialController()..haptics = false;
      c.open(
        RadialRequest(
          center: const Offset(200, 400),
          hubLabel: '6',
          degree: 6,
          quality: 'm',
          mark: ChordMark.diamond,
          onCommit: (r) => got = r,
        ),
        const Size(400, 800),
      );
      c.move(const Offset(200, 400 - kQualityRadius));
      c.release();
      expect(got!.quality, '7');
      expect(got!.mark, isNull, reason: 'quality and mark are independent');
    });

    test('an existing chord opens pre-highlighted on its own quality', () {
      final c = RadialController()..haptics = false;
      c.open(
        RadialRequest(
          center: const Offset(200, 400),
          hubLabel: '2',
          degree: 2,
          quality: 'm7',
          onCommit: (_) {},
        ),
        const Size(400, 800),
      );
      expect(c.items[c.selected].value, 'm7');
    });

    test('an accidental toggles on entry and rides along to a quality', () {
      RadialResult? got;
      final c = RadialController()..haptics = false;
      c.open(
        RadialRequest(
            center: const Offset(200, 400),
            hubLabel: '3',
            degree: 3,
            quality: 'm',
            onCommit: (r) => got = r),
        const Size(400, 800),
      );
      // Out to the flat, then up to maj7 — one continuous slide.
      c.move(const Offset(200 - kAccRadius, 400));
      expect(c.pendingAccidental, 'b');
      final maj7 = c.items.indexWhere((i) => i.value == 'maj7');
      c.move(const Offset(200, 400) + c.items[maj7].offset);
      c.release();
      expect(got!.quality, 'maj7');
      expect(got!.accidental, 'b',
          reason: '♭3maj7 has to be reachable in a single gesture');
    });

    test('passing over an accidental twice clears it again', () {
      final c = openAt(const Offset(200, 400));
      c.move(const Offset(200 + kAccRadius, 400));
      expect(c.pendingAccidental, '#');
      c.move(const Offset(200, 400)); // back through the hub
      c.move(const Offset(200 + kAccRadius, 400));
      expect(c.pendingAccidental, '');
    });
  });

  group('keyboard', () {
    test('arrow selection walks one ring without jumping to the other', () {
      final c = openAt(const Offset(200, 400));
      c.selected = -1;
      c.keySelect(RadialKind.quality, 1);
      expect(c.items[c.selected].kind, RadialKind.quality);
      for (var i = 0; i < kRingQualities.length; i++) {
        c.keySelect(RadialKind.quality, 1);
        expect(c.items[c.selected].kind, RadialKind.quality);
      }
    });

    test('escape commits nothing', () {
      RadialResult? got;
      final c = RadialController()..haptics = false;
      c.open(
        RadialRequest(
            center: const Offset(200, 400),
            hubLabel: '1',
            degree: 1,
            onCommit: (r) => got = r),
        const Size(400, 800),
      );
      c.move(const Offset(200, 400 - kQualityRadius));
      c.cancel();
      expect(got!.cancelled, isTrue);
      expect(c.isOpen, isFalse);
    });
  });
}
