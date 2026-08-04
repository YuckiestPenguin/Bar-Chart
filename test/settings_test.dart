import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nns_chart/main.dart';
import 'package:nns_chart/model/chart.dart';
import 'package:nns_chart/state/chart_controller.dart';
import 'package:nns_chart/state/settings.dart';
import 'package:nns_chart/theme/app_theme.dart';
import 'package:nns_chart/widgets/chart_view.dart';
import 'package:nns_chart/widgets/pad.dart';
import 'package:nns_chart/widgets/settings_page.dart';

import 'harness.dart';

Future<ProviderContainer> container([Map<String, Object> prefs = const {}]) =>
    makeContainer(prefs: prefs);

/// The chart's own settings button — the library underneath has one too.
Finder get chartSettingsButton => inChart(find.byIcon(Icons.tune));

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
      await tester.pumpAndSettle();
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
      await tester.pumpAndSettle();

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

  group('navigating back to the chart', () {
    testWidgets('the back arrow returns to the chart', (tester) async {
      final c = await container();
      await tester.pumpWidget(UncontrolledProviderScope(
          container: c, child: const NnsApp()));
      await tester.pumpAndSettle();

      await tester.tap(chartSettingsButton);
      await tester.pumpAndSettle();
      expect(find.byType(SettingsPage), findsOneWidget);

      await tester.tap(find.descendant(
          of: find.byType(SettingsPage), matching: find.byIcon(Icons.arrow_back)));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsPage), findsNothing);
      expect(find.byType(Pad), findsOneWidget);
    });

    testWidgets('the platform back gesture returns to the chart',
        (tester) async {
      final c = await container();
      await tester.pumpWidget(UncontrolledProviderScope(
          container: c, child: const NnsApp()));
      await tester.pumpAndSettle();
      await tester.tap(chartSettingsButton);
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(SettingsPage), findsNothing);
    });

    testWidgets('typing on the settings page does not write chords behind it',
        (tester) async {
      final c = await container();
      await tester.pumpWidget(UncontrolledProviderScope(
          container: c, child: const NnsApp()));
      await tester.pumpAndSettle();
      await tester.tap(chartSettingsButton);
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.digit5);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(c.read(chartProvider.notifier).flatChords, isEmpty,
          reason: 'chart entry has to stand down while a route is on top');

      await tester.tap(find.descendant(
          of: find.byType(SettingsPage), matching: find.byIcon(Icons.arrow_back)));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.digit5);
      await tester.pump();
      expect(c.read(chartProvider.notifier).flatChords, hasLength(1),
          reason: 'and pick straight back up on the way out');
    });
  });

  group('song key', () {
    test('starts unset and reads back by name', () async {
      final c = await container();
      final ctrl = c.read(chartProvider.notifier);
      expect(c.read(chartProvider).keyName, isNull);
      ctrl.setKey(7);
      expect(c.read(chartProvider).keyName, 'G');
      ctrl.setKey(3);
      expect(c.read(chartProvider).keyName, 'E♭');
      ctrl.setKey(null);
      expect(c.read(chartProvider).keyName, isNull);
    });

    test('survives a relaunch, and clearing survives too', () async {
      final c = await container();
      c.read(chartProvider.notifier).setKey(8);
      c.read(chartProvider.notifier).flush();
      final id = c.read(chartProvider).id;
      final repo = c.read(chartRepositoryProvider);
      expect((await repo.load(id))!.keyName, 'A♭');

      c.read(chartProvider.notifier).setKey(null);
      c.read(chartProvider.notifier).flush();
      expect((await repo.load(id))!.keySemitone, isNull,
          reason: 'clearing must not be swallowed by copyWith null-coalescing');
    });

    test('editing other song metadata leaves the key alone', () async {
      final c = await container();
      final ctrl = c.read(chartProvider.notifier);
      ctrl.setKey(2);
      ctrl.setTitle('Whatever');
      ctrl.setTimeSignature('3/4');
      expect(c.read(chartProvider).keyName, 'D');
    });

    testWidgets('the chip shows the key and the picker sets it in one tap',
        (tester) async {
      final c = await container();
      await tester.pumpWidget(UncontrolledProviderScope(
          container: c, child: const NnsApp()));
      await tester.pumpAndSettle();

      expect(find.text('KEY'), findsOneWidget);
      expect(find.text('–'), findsOneWidget, reason: 'unset reads as a dash');

      await tester.tap(find.text('KEY'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('B♭').last);
      await tester.pumpAndSettle();

      expect(c.read(chartProvider).keyName, 'B♭');
      expect(find.text('B♭'), findsOneWidget, reason: 'now on the chip');
    });

    testWidgets('the picker can clear a key that was set', (tester) async {
      final c = await container();
      c.read(chartProvider.notifier).setKey(0);
      await tester.pumpWidget(UncontrolledProviderScope(
          container: c, child: const NnsApp()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('KEY'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();
      expect(c.read(chartProvider).keySemitone, isNull);
    });
  });

  group('settings page', () {
    testWidgets('opens from the top bar and changes the chart hand',
        (tester) async {
      final c = await container();
      await tester.pumpWidget(UncontrolledProviderScope(
          container: c, child: const NnsApp()));
      await tester.pumpAndSettle();

      await tester.tap(chartSettingsButton);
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
      await tester.pumpAndSettle();
      await tester.tap(chartSettingsButton);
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
      await tester.pumpAndSettle();
      await tester.tap(chartSettingsButton);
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
