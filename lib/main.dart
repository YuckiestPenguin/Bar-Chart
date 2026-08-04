import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/local_chart_repository.dart';
import 'state/chart_controller.dart';
import 'state/settings.dart';
import 'theme/app_theme.dart';
import 'widgets/library_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();

  final repo = LocalChartRepository(prefs);
  await repo.warmUp();

  // Resolve the chart to reopen before the first frame. A networked repository
  // would do this behind a splash instead of blocking startup, which is the
  // only part of this sequence that would have to change.
  final resumeId = await repo.lastOpenedId();
  final boot = (resumeId == null ? null : await repo.load(resumeId)) ??
      ChartController.blank();

  runApp(ProviderScope(
    overrides: [
      prefsProvider.overrideWithValue(prefs),
      chartRepositoryProvider.overrideWithValue(repo),
      bootChartProvider.overrideWithValue(boot),
      resumeChartIdProvider.overrideWithValue(resumeId),
    ],
    child: const NnsApp(),
  ));
}

class NnsApp extends ConsumerWidget {
  const NnsApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    return MaterialApp(
      title: 'NNS Chart',
      debugShowCheckedModeBanner: false,
      themeMode: settings.themeMode,
      theme: ThemeData(useMaterial3: true, brightness: Brightness.light),
      darkTheme: ThemeData(useMaterial3: true, brightness: Brightness.dark),
      // The look is injected above the Navigator so dialogs, sheets, and the
      // settings route — which build in the overlay, not under `home` — can
      // still read it. It is also the first place with a MediaQuery, which is
      // what ThemeMode.system needs to resolve against.
      builder: (context, child) {
        final palette =
            settings.paletteFor(MediaQuery.platformBrightnessOf(context));
        return ChartLook(
          palette: palette,
          font: settings.font,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const LibraryPage(),
    );
  }
}

