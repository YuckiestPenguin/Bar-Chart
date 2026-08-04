import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nns_chart/theme/app_theme.dart';
import 'package:nns_chart/widgets/radial.dart';

/// The radial is hard to eyeball in a running app — it only exists while a
/// finger is down. These goldens pin its layout so a geometry change has to be
/// looked at on purpose.
Widget harness(RadialController c, Palette palette) => MaterialApp(
      debugShowCheckedModeBanner: false,
      home: ChartLook(
        palette: palette,
        font: ChartFont.caveatBrush,
        child: Scaffold(
          backgroundColor: palette.bg,
          body: Stack(children: [RadialOverlay(controller: c)]),
        ),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  Future<void> shoot(
    WidgetTester tester,
    String name,
    Palette palette, {
    Offset? slideTo,
    String? accidental,
  }) async {
    tester.view.physicalSize = const Size(440, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final c = RadialController()..haptics = false;
    c.open(
      RadialRequest(
        center: const Offset(220, 350),
        hubLabel: '6',
        degree: 6,
        quality: 'm',
        accidental: accidental ?? '',
        onCommit: (_) {},
      ),
      const Size(440, 700),
    );
    if (slideTo != null) c.move(slideTo);

    await tester.pumpWidget(harness(c, palette));
    await tester.pump(const Duration(milliseconds: 200));
    await expectLater(
      find.byType(RadialOverlay),
      matchesGoldenFile('goldens/$name.png'),
    );
  }

  testWidgets('radial, paper, pre-highlighted on the chord it opened from',
      (tester) async {
    await shoot(tester, 'radial_paper', Palette.paper);
  });

  testWidgets('radial, stage, sliding onto a mark', (tester) async {
    await shoot(tester, 'radial_stage_mark', Palette.stage,
        slideTo: const Offset(220, 350 + kRadius));
  });

  testWidgets('radial with a flat armed and a quality under the thumb',
      (tester) async {
    await shoot(tester, 'radial_flat_armed', Palette.paper,
        accidental: 'b', slideTo: const Offset(220, 350 - kRadius));
  });
}
