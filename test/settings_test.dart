import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nns_chart/main.dart';
import 'package:nns_chart/model/chart.dart';
import 'package:nns_chart/state/chart_controller.dart';
import 'package:nns_chart/state/settings.dart';
import 'package:nns_chart/theme/app_theme.dart';
import 'package:nns_chart/widgets/chart_view.dart';
import 'package:nns_chart/widgets/settings_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> container([Map<String, Object> prefs = const {}]) async {
  SharedPreferences.setMockInitialValues(prefs);
  final p = await SharedPreferences.getInstance();
  return ProviderContainer(overrides: [prefsProvider.overrideWithValue(p)]);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  group('defaults and persistence', () {
    test('a fresh install charts in Just Another Hand, following the system',
        () async {
      final s = (await container()).read(settingsProvider);
      expect(s.font, ChartFont.justAnotherHand);
      expect(s.themeMode, ThemeMode.system);
      expect(s.barsPerRow, isNull, reason: 'responsive until told otherwise');
    });

    test('every setting survives a relaunch', () async {
      final c = await container();
      final ctrl = c.read(settingsProvider.notifier);
      ctrl.setFont(ChartFont.rockSalt);
      ctrl.setThemeMode(ThemeMode.dark);
      ctrl.setBarsPerRow(3);
      ctrl.setHold(500);

      // Same backing store, fresh providers.
      final again = ProviderContainer(
        overrides: [prefsProvider.overrideWithValue(c.read(prefsProvider))],
      );
      final s = again.read(settingsProvider);
      expect(s.font, ChartFont.rockSalt);
      expect(s.themeMode, ThemeMode.dark);
      expect(s.barsPerRow, 3);
      expect(s.holdMs, 500);
    });

    test('an install that predates ThemeMode keeps its dark preference',
        () async {
      final c = await container({'nns.dark': true});
      expect(c.read(settingsProvider).themeMode, ThemeMode.dark);
    });
  });

  group('theme mode', () {
    test('system follows the platform, light and dark pin it', () {
      const s = Settings();
      expect(s.paletteFor(Brightness.dark), Palette.stage);
      expect(s.paletteFor(Brightness.light), Palette.paper);

      const light = Settings(themeMode: ThemeMode.light);
      expect(light.paletteFor(Brightness.dark), Palette.paper);

      const dark = Settings(themeMode: ThemeMode.dark);
      expect(dark.paletteFor(Brightness.light), Palette.stage);
    });

    testWidgets('the running app repaints when the platform flips',
        (tester) async {
      final c = await container();
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

      await tester.pumpWidget(UncontrolledProviderScope(
          container: c, child: const NnsApp()));
      await tester.pump();
      expect(
        tester
            .widget<ChartLook>(find.byType(ChartLook).first)
            .palette
            .isDark,
        isFalse,
      );

      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ChartLook>(find.byType(ChartLook).first)
            .palette
            .isDark,
        isTrue,
      );
    });
  });

  group('bars per row', () {
    test('0 and null both mean responsive', () async {
      final c = await container();
      final ctrl = c.read(settingsProvider.notifier);
      ctrl.setBarsPerRow(4);
      expect(c.read(settingsProvider).barsPerRow, 4);
      ctrl.setBarsPerRow(0);
      expect(c.read(settingsProvider).barsPerRow, isNull);
      ctrl.setBarsPerRow(4);
      ctrl.setBarsPerRow(null);
      expect(c.read(settingsProvider).barsPerRow, isNull);
    });

    testWidgets('an override beats what the width would have chosen',
        (tester) async {
      final c = await container();
      final chart = c.read(chartProvider.notifier);
      for (var i = 0; i < 6; i++) {
        chart.insert(ChartChord.degree(1));
        chart.closeBar();
      }
      await tester.pumpWidget(UncontrolledProviderScope(
          container: c, child: const NnsApp()));
      await tester.pump();

      // 800pt wide would otherwise lay out four across.
      double rowWidth() =>
          tester.getSize(find.byType(BarTile).first).width;
      final responsive = rowWidth();

      c.read(settingsProvider.notifier).setBarsPerRow(2);
      await tester.pump();
      expect(rowWidth(), greaterThan(responsive),
          reason: 'two per row means each bar gets more of the width');

      c.read(settingsProvider.notifier).setBarsPerRow(6);
      await tester.pump();
      expect(rowWidth(), lessThan(responsive));
    });
  });

  group('settings page', () {
    testWidgets('opens from the top bar and changes the chart hand',
        (tester) async {
      final c = await container();
      await tester.pumpWidget(UncontrolledProviderScope(
          container: c, child: const NnsApp()));
      await tester.pump();

      await tester.tap(find.byIcon(Icons.tune));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsPage), findsOneWidget);

      // Far enough down the list to need scrolling, which is the point.
      await tester.ensureVisible(find.text('Rock Salt'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rock Salt'));
      await tester.pump();
      expect(c.read(settingsProvider).font, ChartFont.rockSalt);
    });

    testWidgets('offers every theme mode and applies the pick', (tester) async {
      final c = await container();
      await tester.pumpWidget(UncontrolledProviderScope(
          container: c, child: const NnsApp()));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.tune));
      await tester.pumpAndSettle();

      for (final label in ['System', 'Paper', 'Stage']) {
        expect(find.text(label), findsOneWidget);
      }
      await tester.tap(find.text('Stage'));
      await tester.pump();
      expect(c.read(settingsProvider).themeMode, ThemeMode.dark);
    });

    testWidgets('the bars-per-row picker writes the override', (tester) async {
      final c = await container();
      await tester.pumpWidget(UncontrolledProviderScope(
          container: c, child: const NnsApp()));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.tune));
      await tester.pumpAndSettle();

      expect(find.text('Responsive'), findsOneWidget);
      await tester.tap(find.text('3'));
      await tester.pump();
      expect(c.read(settingsProvider).barsPerRow, 3);

      await tester.tap(find.text('Responsive'));
      await tester.pump();
      expect(c.read(settingsProvider).barsPerRow, isNull);
    });
  });
}
