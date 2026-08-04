import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/app_theme.dart';
import 'chart_controller.dart';

/// Tunables that will need field testing on real hardware (handoff §1.2), plus
/// the look controls. All persisted so a gig setup survives a relaunch.
class Settings {
  const Settings({
    this.font = ChartFont.justAnotherHand,
    this.themeMode = ThemeMode.system,
    this.barsPerRow,
    this.holdMs = 360,
    this.swipePx = 18,
    this.haptics = true,
  });

  final ChartFont font;
  final ThemeMode themeMode;

  /// Manual override for bars per row. `null` derives it from the available
  /// width, which is the right answer almost always — but "almost" is why the
  /// override exists.
  final int? barsPerRow;

  final int holdMs;
  final double swipePx;
  final bool haptics;

  /// Resolves [themeMode] against the platform. Needs a context below a
  /// `MediaQuery`, which is why this isn't a plain getter on the state.
  Palette paletteFor(Brightness platform) => switch (themeMode) {
        ThemeMode.light => Palette.paper,
        ThemeMode.dark => Palette.stage,
        ThemeMode.system =>
          platform == Brightness.dark ? Palette.stage : Palette.paper,
      };

  Settings copyWith({
    ChartFont? font,
    ThemeMode? themeMode,
    int? barsPerRow,
    bool clearBarsPerRow = false,
    int? holdMs,
    double? swipePx,
    bool? haptics,
  }) =>
      Settings(
        font: font ?? this.font,
        themeMode: themeMode ?? this.themeMode,
        barsPerRow: clearBarsPerRow ? null : (barsPerRow ?? this.barsPerRow),
        holdMs: holdMs ?? this.holdMs,
        swipePx: swipePx ?? this.swipePx,
        haptics: haptics ?? this.haptics,
      );
}

/// Bars-per-row values the picker offers. 0 stands for "responsive".
const List<int> kBarsPerRowChoices = [0, 1, 2, 3, 4, 5, 6, 8];

final settingsProvider =
    NotifierProvider<SettingsController, Settings>(SettingsController.new);

class SettingsController extends Notifier<Settings> {
  @override
  Settings build() {
    final p = ref.read(prefsProvider);
    final stored = p.getString('nns.themeMode');
    return Settings(
      font: ChartFont.values.firstWhere(
        (f) => f.name == p.getString('nns.font'),
        orElse: () => ChartFont.justAnotherHand,
      ),
      themeMode: ThemeMode.values.firstWhere(
        (m) => m.name == stored,
        // Falls back to the boolean this setting used to be.
        orElse: () => (p.getBool('nns.dark') ?? false)
            ? ThemeMode.dark
            : ThemeMode.system,
      ),
      barsPerRow: p.getInt('nns.barsPerRow'),
      holdMs: p.getInt('nns.holdMs') ?? 360,
      swipePx: p.getDouble('nns.swipePx') ?? 18,
      haptics: p.getBool('nns.haptics') ?? true,
    );
  }

  void _save(Settings s) {
    state = s;
    final p = ref.read(prefsProvider);
    p.setString('nns.font', s.font.name);
    p.setString('nns.themeMode', s.themeMode.name);
    if (s.barsPerRow == null) {
      p.remove('nns.barsPerRow');
    } else {
      p.setInt('nns.barsPerRow', s.barsPerRow!);
    }
    p.setInt('nns.holdMs', s.holdMs);
    p.setDouble('nns.swipePx', s.swipePx);
    p.setBool('nns.haptics', s.haptics);
  }

  void setFont(ChartFont f) => _save(state.copyWith(font: f));
  void setThemeMode(ThemeMode m) => _save(state.copyWith(themeMode: m));
  void setHold(int ms) => _save(state.copyWith(holdMs: ms));
  void setSwipe(double px) => _save(state.copyWith(swipePx: px));
  void toggleHaptics() => _save(state.copyWith(haptics: !state.haptics));

  /// 0 or null both mean "back to responsive".
  void setBarsPerRow(int? bars) => _save(
        (bars == null || bars <= 0)
            ? state.copyWith(clearBarsPerRow: true)
            : state.copyWith(barsPerRow: bars),
      );

  void nextFont() {
    final i =
        (ChartFont.values.indexOf(state.font) + 1) % ChartFont.values.length;
    setFont(ChartFont.values[i]);
  }
}
