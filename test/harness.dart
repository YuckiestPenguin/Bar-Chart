import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nns_chart/data/local_chart_repository.dart';
import 'package:nns_chart/main.dart';
import 'package:nns_chart/model/chart.dart';
import 'package:nns_chart/state/chart_controller.dart';
import 'package:nns_chart/widgets/chart_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A container wired to a real local repository over mock preferences.
///
/// [resume] controls whether the app boots straight into a chart (the normal
/// case, and what most tests want) or lands on an empty library.
Future<ProviderContainer> makeContainer({
  Map<String, Object> prefs = const {},
  bool resume = true,
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final store = await SharedPreferences.getInstance();
  final repo = LocalChartRepository(store);
  await repo.warmUp();

  var resumeId = await repo.lastOpenedId();
  var boot = resumeId == null ? null : await repo.load(resumeId);
  if (boot == null && resume) {
    boot = ChartController.blank();
    await repo.save(boot);
    await repo.setLastOpenedId(boot.id);
    resumeId = boot.id;
  }

  return ProviderContainer(
    overrides: [
      prefsProvider.overrideWithValue(store),
      chartRepositoryProvider.overrideWithValue(repo),
      bootChartProvider.overrideWithValue(boot ?? ChartController.blank()),
      resumeChartIdProvider.overrideWithValue(resume ? resumeId : null),
      // No debounce in tests: a pending timer at teardown is a test failure,
      // and the timing itself is covered separately.
      saveDebounceProvider.overrideWithValue(Duration.zero),
    ],
  );
}

/// Pumps the app and settles on the chart editor, which is pushed over the
/// library on launch.
Future<ProviderContainer> pumpChart(WidgetTester tester,
    {Map<String, Object> prefs = const {}}) async {
  final c = await makeContainer(prefs: prefs);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: c, child: const NnsApp()),
  );
  await tester.pumpAndSettle();
  expect(find.byType(ChartScreen), findsOneWidget);
  return c;
}

/// Pumps the app and stays on the library.
Future<ProviderContainer> pumpLibrary(WidgetTester tester,
    {Map<String, Object> prefs = const {}}) async {
  final c = await makeContainer(prefs: prefs, resume: false);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: c, child: const NnsApp()),
  );
  await tester.pumpAndSettle();
  return c;
}

/// Scopes a finder to the chart editor — the library sits underneath it in the
/// tree, and both have a settings button.
Finder inChart(Finder f) =>
    find.descendant(of: find.byType(ChartScreen), matching: f);

Chart chartOf(ProviderContainer c) => c.read(chartProvider);
