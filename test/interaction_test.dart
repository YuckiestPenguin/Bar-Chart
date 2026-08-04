import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nns_chart/main.dart';
import 'package:nns_chart/model/chart.dart';
import 'package:nns_chart/state/chart_controller.dart';
import 'package:nns_chart/widgets/chord_glyph.dart';
import 'package:nns_chart/widgets/radial.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Drives the real widget tree end to end: pad gesture → radial → chart.
Future<ProviderContainer> pumpApp(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [prefsProvider.overrideWithValue(prefs)],
  );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const NnsApp(),
    ),
  );
  await tester.pump();
  return container;
}

Finder padCell(int degree) => find.ancestor(
      of: find.text('$degree'),
      matching: find.byType(AnimatedContainer),
    );

/// The radial clamps its centre so no item lands off-screen, so a press near
/// an edge does not open where the finger is. Selection targets are relative
/// to the clamped centre, not the press.
Offset clampedCentre(WidgetTester tester, Offset press) {
  final size = tester.view.physicalSize / tester.view.devicePixelRatio;
  return Offset(
    press.dx.clamp(kEdgeX, size.width - kEdgeX),
    press.dy.clamp(kEdgeY, size.height - kEdgeY),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // No network in tests; fall back to the bundled face.
  GoogleFonts.config.allowRuntimeFetching = false;

  testWidgets('tapping a pad cell inserts the diatonic default',
      (tester) async {
    final c = await pumpApp(tester);
    await tester.tap(padCell(2).first);
    await tester.pump(const Duration(milliseconds: 200));

    final chords = c.read(chartProvider.notifier).currentBar.chords;
    expect(chords.length, 1);
    expect(chords.single.degree, 2);
    expect(chords.single.quality, 'm');
  });

  testWidgets('swiping up on a pad cell inserts a 7th', (tester) async {
    final c = await pumpApp(tester);
    final center = tester.getCenter(padCell(5).first);
    final g = await tester.startGesture(center);
    await g.moveBy(const Offset(0, -40));
    await g.up();
    await tester.pump(const Duration(milliseconds: 200));

    expect(c.read(chartProvider.notifier).currentBar.chords.single.quality, '7');
  });

  testWidgets('holding a pad cell and sliding up commits the 12 o\'clock quality',
      (tester) async {
    final c = await pumpApp(tester);
    final center = tester.getCenter(padCell(1).first);
    final g = await tester.startGesture(center);

    // Past the hold threshold without straying.
    await tester.pump(const Duration(milliseconds: 500));
    // Straight up from the clamped centre = the 12 o'clock item.
    await g.moveTo(clampedCentre(tester, center) - const Offset(0, kQualityRadius));
    await tester.pump();
    await g.up();
    await tester.pump(const Duration(milliseconds: 200));

    final chords = c.read(chartProvider.notifier).currentBar.chords;
    expect(chords.length, 1, reason: 'a hold produces exactly one chord');
    expect(chords.single.degree, 1);
    expect(chords.single.quality, '7');
  });

  testWidgets('releasing a hold on the hub still inserts the plain chord',
      (tester) async {
    final c = await pumpApp(tester);
    final center = tester.getCenter(padCell(4).first);
    final g = await tester.startGesture(center);
    await tester.pump(const Duration(milliseconds: 500));
    await g.moveTo(clampedCentre(tester, center) + const Offset(6, 6));
    await tester.pump();
    await g.up();
    await tester.pump(const Duration(milliseconds: 200));

    final chords = c.read(chartProvider.notifier).currentBar.chords;
    expect(chords.single.degree, 4);
    expect(chords.single.quality, '', reason: 'the hub is cancel, not a no-op');
  });

  testWidgets('the Bar button closes the current bar', (tester) async {
    final c = await pumpApp(tester);
    await tester.tap(padCell(1).first);
    await tester.pump();
    await tester.tap(find.text('Bar'));
    await tester.pump(const Duration(milliseconds: 200));

    expect(c.read(chartProvider).sections.single.bars.length, 2);
  });

  testWidgets('tapping a charted chord cycles its beat count', (tester) async {
    final c = await pumpApp(tester);
    final ctrl = c.read(chartProvider.notifier);
    final chord = ChartChord.degree(3);
    ctrl.insert(chord);
    await tester.pump();

    // Charted numerals are Text.rich, so find.text won't reach them.
    await tester.tap(find.byType(ChordGlyph));
    await tester.pump();
    expect(ctrl.currentBar.chords.single.beats, 1);
  });

  testWidgets('swiping a charted chord sideways nudges its degree',
      (tester) async {
    final c = await pumpApp(tester);
    final ctrl = c.read(chartProvider.notifier);
    ctrl.insert(ChartChord.degree(4));
    await tester.pump();

    await tester.drag(find.byType(ChordGlyph), const Offset(60, 0));
    await tester.pump();
    expect(ctrl.currentBar.chords.single.degree, 5,
        reason: 'the fix for a mis-entered degree must not need undo');
  });

  testWidgets('tapping a section name cycles it', (tester) async {
    final c = await pumpApp(tester);
    expect(c.read(chartProvider).sections.single.name, 'Intro');
    await tester.tap(find.text('Intro'));
    await tester.pump();
    expect(c.read(chartProvider).sections.single.name, 'Verse');
  });

  testWidgets('a long chart still scrolls when the drag starts on a chord',
      (tester) async {
    final c = await pumpApp(tester);
    final ctrl = c.read(chartProvider.notifier);
    for (var i = 0; i < 40; i++) {
      ctrl.insert(ChartChord.degree((i % 7) + 1));
      ctrl.closeBar();
    }
    await tester.pump();

    final scrollable = find.byType(Scrollable).first;
    final before = tester.widget<Scrollable>(scrollable).controller!.offset;
    await tester.drag(find.byType(ListView), const Offset(0, -200));
    await tester.pump();
    final after = tester.widget<Scrollable>(scrollable).controller!.offset;
    expect(after, greaterThan(before),
        reason: 'chords opt out of the vertical axis so the list keeps it');
  });
}
