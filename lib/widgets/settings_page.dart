import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/chart_controller.dart';
import '../state/settings.dart';
import '../theme/app_theme.dart';
import 'paper.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const SettingsPage());

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = ChartLook.of(context);
    final p = look.palette;

    return Scaffold(
      backgroundColor: p.bg,
      body: PaperBackground(
        palette: p,
        child: SafeArea(
          child: Column(
            children: [
              _Header(),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
                  children: const [
                    _ThemeSection(),
                    _LayoutSection(),
                    _FontSection(),
                    _FeelSection(),
                    _DangerSection(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final look = ChartLook.of(context);
    final p = look.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 20, 6),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: Icon(Icons.arrow_back, color: p.ink, size: 20),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Settings',
                  style: look.font.style(size: 30, color: p.ink, height: 1.0)),
              SketchUnderline(
                color: p.ink.withValues(alpha: 0.35),
                width: 96,
                thickness: 2,
                seed: 11,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, this.note, required this.child});

  final String title;
  final String? note;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = ChartLook.of(context).palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title.toUpperCase(),
              style: uiFont(size: 11, color: p.inkSoft, letterSpacing: 1.2)),
          if (note != null) ...[
            const SizedBox(height: 3),
            Text(note!,
                style: uiFont(
                    size: 12, color: p.inkSoft, weight: FontWeight.w400)),
          ],
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

/// Pill used by the theme and bars-per-row pickers.
class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final p = ChartLook.of(context).palette;
    final fg = selected ? (p.isDark ? Colors.black : Colors.white) : p.ink;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? p.accent : p.card,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
              color: selected ? p.accent : p.cardEdge,
              width: selected ? 1.8 : 1.2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: fg),
              const SizedBox(width: 6),
            ],
            Text(label, style: uiFont(size: 13, color: fg)),
          ],
        ),
      ),
    );
  }
}

class _ThemeSection extends ConsumerWidget {
  const _ThemeSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(settingsProvider).themeMode;
    final ctrl = ref.read(settingsProvider.notifier);
    return _Section(
      title: 'Appearance',
      note: 'Stage is the dark one — built for reading a chart in a dark room.',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _Choice(
            label: 'System',
            icon: Icons.brightness_auto_outlined,
            selected: mode == ThemeMode.system,
            onTap: () => ctrl.setThemeMode(ThemeMode.system),
          ),
          _Choice(
            label: 'Paper',
            icon: Icons.light_mode_outlined,
            selected: mode == ThemeMode.light,
            onTap: () => ctrl.setThemeMode(ThemeMode.light),
          ),
          _Choice(
            label: 'Stage',
            icon: Icons.dark_mode_outlined,
            selected: mode == ThemeMode.dark,
            onTap: () => ctrl.setThemeMode(ThemeMode.dark),
          ),
        ],
      ),
    );
  }
}

class _LayoutSection extends ConsumerWidget {
  const _LayoutSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bars = ref.watch(settingsProvider).barsPerRow;
    final ctrl = ref.read(settingsProvider.notifier);
    final auto = (MediaQuery.sizeOf(context).width / 172).floor().clamp(2, 8);

    return _Section(
      title: 'Bars per row',
      note: 'Responsive fits the screen — $auto across at this width. '
          'Override it if you want a fixed grid, or bigger chords to read from '
          'a stand.',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final n in kBarsPerRowChoices)
            _Choice(
              label: n == 0 ? 'Responsive' : '$n',
              selected: n == 0 ? bars == null : bars == n,
              onTap: () => ctrl.setBarsPerRow(n),
            ),
        ],
      ),
    );
  }
}

class _FontSection extends ConsumerWidget {
  const _FontSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ChartLook.of(context).palette;
    final current = ref.watch(settingsProvider).font;
    final ctrl = ref.read(settingsProvider.notifier);

    return _Section(
      title: 'Chart hand',
      note: 'Each sample is a real bar of chart — the only preview that tells '
          'you anything is how ♭7 looks at size.',
      child: Column(
        children: [
          for (final f in ChartFont.values)
            GestureDetector(
              onTap: () => ctrl.setFont(f),
              behavior: HitTestBehavior.opaque,
              child: Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                decoration: BoxDecoration(
                  color: f == current
                      ? Color.alphaBlend(p.accentSoft, p.card)
                      : p.card,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color: f == current ? p.accent : p.cardEdge,
                    width: f == current ? 1.8 : 1.2,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text('1  ♭7  4sus4  5',
                                style: f.style(size: 32, color: p.ink)),
                          ),
                        ),
                        if (f == current)
                          Icon(Icons.check, color: p.accent, size: 20),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(f.label, style: uiFont(size: 12, color: p.ink)),
                    Text(
                      f.note,
                      style: uiFont(
                          size: 11, color: p.inkSoft, weight: FontWeight.w400),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _FeelSection extends ConsumerWidget {
  const _FeelSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ChartLook.of(context).palette;
    final s = ref.watch(settingsProvider);
    final ctrl = ref.read(settingsProvider.notifier);

    return _Section(
      title: 'Feel',
      note: 'Both thresholds want testing on the hardware you actually chart '
          'on, with a song playing.',
      child: Column(
        children: [
          _slider(p, 'Hold to open the ring', '${s.holdMs} ms',
              s.holdMs.toDouble(), 180, 700, (v) => ctrl.setHold(v.round())),
          _slider(p, 'Swipe threshold', '${s.swipePx.round()} px', s.swipePx, 8,
              40, ctrl.setSwipe),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: s.haptics,
            activeThumbColor: p.accent,
            onChanged: (_) => ctrl.toggleHaptics(),
            title: Text('Haptics', style: uiFont(size: 14, color: p.ink)),
          ),
        ],
      ),
    );
  }

  Widget _slider(Palette p, String label, String value, double v, double min,
      double max, ValueChanged<double> onChanged) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: uiFont(size: 13, color: p.ink)),
            Text(value, style: uiFont(size: 12, color: p.inkSoft)),
          ],
        ),
        SliderTheme(
          data: SliderThemeData(
            activeTrackColor: p.accent,
            thumbColor: p.accent,
            inactiveTrackColor: p.cardEdge,
          ),
          child: Slider(value: v, min: min, max: max, onChanged: onChanged),
        ),
      ],
    );
  }
}

class _DangerSection extends ConsumerWidget {
  const _DangerSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ChartLook.of(context).palette;
    return _Section(
      title: 'Chart',
      child: Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () async {
            final sure = await showDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                backgroundColor: p.card,
                title: Text('Clear this chart?',
                    style: uiFont(size: 16, color: p.ink)),
                content: Text(
                  'Every section, bar, and chord is deleted. This cannot be '
                  'undone.',
                  style: uiFont(
                      size: 13, color: p.inkSoft, weight: FontWeight.w400),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child:
                        Text('Keep', style: uiFont(size: 14, color: p.inkSoft)),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: Text('Clear', style: uiFont(size: 14, color: p.warn)),
                  ),
                ],
              ),
            );
            if (sure ?? false) ref.read(chartProvider.notifier).clearAll();
          },
          icon: Icon(Icons.delete_outline, color: p.warn, size: 18),
          label: Text('Clear chart', style: uiFont(size: 13, color: p.warn)),
        ),
      ),
    );
  }
}
