import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nns_chart/data/chart_repository.dart';
import 'package:nns_chart/data/local_chart_repository.dart';
import 'package:nns_chart/model/chart.dart';
import 'package:nns_chart/state/chart_controller.dart';
import 'package:nns_chart/widgets/chart_screen.dart';
import 'package:nns_chart/widgets/library_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'harness.dart';

Future<LocalChartRepository> repoWith([Map<String, Object> prefs = const {}]) async {
  SharedPreferences.setMockInitialValues(prefs);
  final store = await SharedPreferences.getInstance();
  final repo = LocalChartRepository(store);
  await repo.warmUp();
  return repo;
}

Chart songNamed(String title, {int bars = 1}) => Chart(
      title: title,
      sections: [
        ChartSection(
          name: 'Verse',
          bars: [
            for (var i = 0; i < bars; i++)
              ChartBar(chords: [ChartChord.degree(1)]),
          ],
        ),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  group('repository', () {
    test('saves, loads, lists newest first, and deletes', () async {
      final repo = await repoWith();
      expect(await repo.listCharts(), isEmpty);

      final a = songNamed('Older').copyWith(
          updatedAt: DateTime(2026, 1, 1));
      final b = songNamed('Newer').copyWith(
          updatedAt: DateTime(2026, 6, 1));
      await repo.save(a);
      await repo.save(b);

      expect((await repo.listCharts()).map((s) => s.title), ['Newer', 'Older']);
      expect((await repo.load(a.id))!.title, 'Older');

      await repo.delete(a.id);
      expect((await repo.listCharts()).map((s) => s.title), ['Newer']);
      expect(await repo.load(a.id), isNull);
    });

    test('survives a reopen of the same store', () async {
      final repo = await repoWith();
      final chart = songNamed('Persisted');
      await repo.save(chart);
      await repo.setLastOpenedId(chart.id);

      final again = LocalChartRepository(await SharedPreferences.getInstance());
      await again.warmUp();
      expect((await again.load(chart.id))!.title, 'Persisted');
      expect(await again.lastOpenedId(), chart.id);
    });

    test('emits on the stream whenever the library changes', () async {
      final repo = await repoWith();
      final seen = <int>[];
      final sub = repo.watchCharts().listen((l) => seen.add(l.length));
      await pumpEventQueue();

      await repo.save(songNamed('One'));
      await pumpEventQueue();
      final id = (await repo.listCharts()).single.id;
      await repo.delete(id);
      await pumpEventQueue();

      expect(seen, [0, 1, 0]);
      await sub.cancel();
    });

    test('never hands back a pointer to a deleted chart', () async {
      final repo = await repoWith();
      final chart = songNamed('Gone');
      await repo.save(chart);
      await repo.setLastOpenedId(chart.id);
      await repo.delete(chart.id);
      expect(await repo.lastOpenedId(), isNull);
    });

    test('one unreadable document does not take the library down', () async {
      final good = songNamed('Fine');
      final repo = await repoWith({
        '${LocalChartRepository.docPrefix}${good.id}':
            jsonEncode(good.toJson()),
        '${LocalChartRepository.docPrefix}broken': '{not json',
      });
      expect((await repo.listCharts()).map((s) => s.title), ['Fine']);
    });

    test('imports the pre-library single chart instead of dropping it',
        () async {
      final legacy = songNamed('Written before there was a library');
      final repo = await repoWith({
        LocalChartRepository.legacyKey: jsonEncode(legacy.toJson()),
      });

      final listed = await repo.listCharts();
      expect(listed.single.title, 'Written before there was a library');
      expect(await repo.lastOpenedId(), legacy.id);
      expect(
        (await SharedPreferences.getInstance())
            .getString(LocalChartRepository.legacyKey),
        isNull,
        reason: 'the old key is consumed, not left to be imported twice',
      );
    });
  });

  group('summaries', () {
    test('count only bars with something in them', () {
      final s = ChartSummary.of(songNamed('x', bars: 3));
      expect(s.barCount, 3);

      final withTrailingEmpty = Chart(sections: [
        ChartSection(name: 'Verse', bars: [
          ChartBar(chords: [ChartChord.degree(1)]),
          ChartBar(),
        ]),
      ]);
      expect(ChartSummary.of(withTrailingEmpty).barCount, 1,
          reason: 'the open bar is not written yet');
    });

    test('a brand new chart reads as empty', () {
      expect(ChartSummary.of(ChartController.blank()).isEmpty, isTrue);
    });
  });

  group('switching charts', () {
    test('opening another chart swaps the state and resets undo', () async {
      final c = await makeContainer();
      final ctrl = c.read(chartProvider.notifier);
      ctrl.setTitle('First');
      ctrl.insert(ChartChord.degree(1));
      ctrl.flush();
      final first = c.read(chartProvider).id;

      final second = await ctrl.newChart(title: 'Second');
      expect(c.read(chartProvider).id, second.id);
      expect(ctrl.canUndo, isFalse, reason: 'undo must not cross charts');

      await ctrl.openChart(first);
      expect(c.read(chartProvider).title, 'First');
      expect(ctrl.flatChords, hasLength(1));
      expect(ctrl.canUndo, isFalse);
    });

    test('edits are flushed before the chart is swapped out', () async {
      final c = await makeContainer();
      final ctrl = c.read(chartProvider.notifier);
      final first = c.read(chartProvider).id;
      ctrl.setTitle('Unsaved when we leave');

      await ctrl.newChart();
      final repo = c.read(chartRepositoryProvider);
      expect((await repo.load(first))!.title, 'Unsaved when we leave');
    });

    test('opening a chart that has been deleted is a no-op', () async {
      final c = await makeContainer();
      final ctrl = c.read(chartProvider.notifier);
      final open = c.read(chartProvider).id;
      final other = await ctrl.newChart(title: 'Doomed');
      await ctrl.openChart(open);
      await ctrl.deleteChart(other.id);

      await ctrl.openChart(other.id);
      expect(c.read(chartProvider).id, open,
          reason: 'a dangling id must not blank the editor');
    });

    test('duplicating copies the music but shares no ids', () async {
      final c = await makeContainer();
      final ctrl = c.read(chartProvider.notifier);
      ctrl.setTitle('Original');
      ctrl.insert(ChartChord.degree(4));
      ctrl.setKey(7);
      ctrl.flush();
      final source = c.read(chartProvider);

      final copy = await ctrl.duplicateChart(source.id);
      expect(copy.id, isNot(source.id));
      expect(copy.title, 'Original copy');
      expect(copy.keySemitone, 7);

      final sourceIds = {
        for (final s in source.sections) ...[
          s.id,
          for (final b in s.bars) ...[b.id, for (final ch in b.chords) ch.id],
        ],
      };
      final copyIds = {
        for (final s in copy.sections) ...[
          s.id,
          for (final b in s.bars) ...[b.id, for (final ch in b.chords) ch.id],
        ],
      };
      expect(sourceIds.intersection(copyIds), isEmpty,
          reason: 'shared ids would make widget keys and undo ambiguous');
    });
  });

  group('debounced writes', () {
    test('a burst of edits becomes one write, and leaving forces it', () async {
      SharedPreferences.setMockInitialValues({});
      final store = await SharedPreferences.getInstance();
      final repo = _CountingRepository(LocalChartRepository(store));
      await repo.warmUp();
      final boot = ChartController.blank();
      await repo.save(boot);
      repo.writes = 0;

      final c = ProviderContainer(overrides: [
        prefsProvider.overrideWithValue(store),
        chartRepositoryProvider.overrideWithValue(repo),
        bootChartProvider.overrideWithValue(boot),
        saveDebounceProvider
            .overrideWithValue(const Duration(milliseconds: 600)),
      ]);
      final ctrl = c.read(chartProvider.notifier);

      for (var i = 0; i < 8; i++) {
        ctrl.insert(ChartChord.degree(1));
      }
      expect(repo.writes, 0, reason: 'nothing goes out mid-burst');

      ctrl.flush();
      await pumpEventQueue();
      expect(repo.writes, 1, reason: 'eight chords, one write');
    });
  });

  group('search', () {
    ChartSummary row(String title, {String? artist, int? key, String ts = '4/4'}) =>
        ChartSummary(
          id: title,
          title: title,
          artist: artist,
          keySemitone: key,
          timeSignature: ts,
          barCount: 4,
          updatedAt: DateTime(2026),
        );

    final all = [
      row('Wagon Wheel', artist: 'Old Crow Medicine Show', key: 7),
      row('Wichita Lineman', artist: 'Glen Campbell', key: 3),
      row('Ring of Fire', artist: 'Johnny Cash', ts: '3/4'),
    ];

    test('an empty query is not a filter', () {
      expect(filterCharts(all, ''), all);
      expect(filterCharts(all, '   '), all);
    });

    test('matches title, artist, key and time signature', () {
      expect(filterCharts(all, 'wagon').single.title, 'Wagon Wheel');
      expect(filterCharts(all, 'campbell').single.title, 'Wichita Lineman');
      expect(filterCharts(all, 'E♭').single.title, 'Wichita Lineman');
      expect(filterCharts(all, '3/4').single.title, 'Ring of Fire');
    });

    test('is case- and position-insensitive', () {
      expect(filterCharts(all, 'WHEEL').single.title, 'Wagon Wheel');
      expect(filterCharts(all, 'ineman').single.title, 'Wichita Lineman');
    });

    test('every term has to match, across different fields', () {
      expect(filterCharts(all, 'wagon crow').single.title, 'Wagon Wheel',
          reason: 'half the title and half the artist should still find it');
      expect(filterCharts(all, 'wagon cash'), isEmpty);
    });

    test('a chart with no artist or key is still searchable by title', () {
      final sparse = [row('Untitled')];
      expect(filterCharts(sparse, 'untitled'), hasLength(1));
      expect(filterCharts(sparse, 'nope'), isEmpty);
    });
  });

  group('library screen', () {
    testWidgets('a fresh install lands on an empty library', (tester) async {
      await pumpLibrary(tester);
      expect(find.byType(LibraryPage), findsOneWidget);
      expect(find.byType(ChartScreen), findsNothing);
      expect(find.text('Nothing charted yet'), findsOneWidget);
    });

    testWidgets('New chart creates one and opens it', (tester) async {
      final c = await pumpLibrary(tester);
      await tester.tap(find.text('New chart'));
      await tester.pumpAndSettle();

      expect(find.byType(ChartScreen), findsOneWidget);
      expect(await c.read(chartRepositoryProvider).listCharts(), hasLength(1));
    });

    testWidgets('backing out of a chart lands on the library', (tester) async {
      final c = await pumpChart(tester);
      expect(find.byType(ChartScreen), findsOneWidget);

      await tester.tap(inChart(find.byIcon(Icons.arrow_back)));
      await tester.pumpAndSettle();

      expect(find.byType(ChartScreen), findsNothing);
      expect(find.byType(LibraryPage), findsOneWidget);
      // The chart it came from is listed.
      expect(await c.read(chartRepositoryProvider).listCharts(), hasLength(1));
    });

    testWidgets('launch reopens the last chart, with the library beneath it',
        (tester) async {
      await pumpChart(tester);
      expect(find.byType(ChartScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(LibraryPage), findsOneWidget,
          reason: 'resuming must not strand the user on a rootless screen');
    });

    testWidgets('rows show what the song is, and tapping opens it',
        (tester) async {
      final c = await pumpLibrary(tester);
      final repo = c.read(chartRepositoryProvider);
      final chart = songNamed('Wagon Wheel', bars: 4).copyWith(
        artist: 'OCMS',
        keySemitone: 7,
      );
      await repo.save(chart);
      await tester.pumpAndSettle();

      expect(find.text('Wagon Wheel'), findsOneWidget);
      expect(find.textContaining('OCMS'), findsOneWidget);
      expect(find.textContaining('4 bars'), findsOneWidget);
      expect(find.text('G'), findsOneWidget, reason: 'key tag');

      await tester.tap(find.text('Wagon Wheel'));
      await tester.pumpAndSettle();
      expect(find.byType(ChartScreen), findsOneWidget);
      expect(c.read(chartProvider).id, chart.id);
    });

    testWidgets('typing in the search bar filters the list', (tester) async {
      final c = await pumpLibrary(tester);
      final repo = c.read(chartRepositoryProvider);
      await repo.save(songNamed('Wagon Wheel').copyWith(artist: 'OCMS'));
      await repo.save(songNamed('Ring of Fire').copyWith(artist: 'Cash'));
      await tester.pumpAndSettle();
      expect(find.text('Wagon Wheel'), findsOneWidget);
      expect(find.text('Ring of Fire'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'ring');
      await tester.pumpAndSettle();
      expect(find.text('Wagon Wheel'), findsNothing);
      expect(find.text('Ring of Fire'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'nothing like this');
      await tester.pumpAndSettle();
      expect(find.text('Nothing matches'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(find.text('Wagon Wheel'), findsOneWidget);
      expect(find.text('Ring of Fire'), findsOneWidget);
    });

    testWidgets('New chart clears a filter that would hide it', (tester) async {
      final c = await pumpLibrary(tester);
      await c.read(chartRepositoryProvider).save(songNamed('Wagon Wheel'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'wagon');
      await tester.pumpAndSettle();
      await tester.tap(find.text('New chart'));
      await tester.pumpAndSettle();

      await tester.tap(inChart(find.byIcon(Icons.arrow_back)));
      await tester.pumpAndSettle();
      expect(find.text('Untitled'), findsOneWidget,
          reason: 'a new chart hidden behind a stale filter reads as a no-op');
      expect(find.text('Wagon Wheel'), findsOneWidget);
    });

    testWidgets('searching does not disturb chart entry underneath',
        (tester) async {
      final c = await pumpLibrary(tester);
      await c.read(chartRepositoryProvider).save(songNamed('Wagon Wheel'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'wagon');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Wagon Wheel'));
      await tester.pumpAndSettle();
      final before = c.read(chartProvider.notifier).flatChords.length;
      await tester.tap(find.text('5').first);
      await tester.pumpAndSettle();
      expect(c.read(chartProvider.notifier).flatChords, hasLength(before + 1));
    });

    testWidgets('deleting a chart takes it off the list', (tester) async {
      final c = await pumpLibrary(tester);
      await c.read(chartRepositoryProvider).save(songNamed('Delete me'));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(find.text('Delete me'), findsNothing);
      expect(await c.read(chartRepositoryProvider).listCharts(), isEmpty);
    });

    testWidgets('the library reflects a rename made in the editor',
        (tester) async {
      final c = await pumpChart(tester);
      c.read(chartProvider.notifier).setTitle('Renamed in the editor');
      await tester.pumpAndSettle();

      await tester.tap(inChart(find.byIcon(Icons.arrow_back)));
      await tester.pumpAndSettle();
      expect(find.text('Renamed in the editor'), findsOneWidget);
    });
  });
}

/// Counts writes reaching storage, to prove the debounce actually batches.
class _CountingRepository implements ChartRepository {
  _CountingRepository(this._inner);
  final ChartRepository _inner;
  int writes = 0;

  @override
  Future<void> save(Chart chart) {
    writes++;
    return _inner.save(chart);
  }

  @override
  Future<void> warmUp() => _inner.warmUp();
  @override
  Stream<List<ChartSummary>> watchCharts() => _inner.watchCharts();
  @override
  Future<List<ChartSummary>> listCharts() => _inner.listCharts();
  @override
  Future<Chart?> load(String id) => _inner.load(id);
  @override
  Future<void> delete(String id) => _inner.delete(id);
  @override
  Future<String?> lastOpenedId() => _inner.lastOpenedId();
  @override
  Future<void> setLastOpenedId(String? id) => _inner.setLastOpenedId(id);
  @override
  Future<void> dispose() => _inner.dispose();
}
