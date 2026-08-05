import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../model/chart.dart';
import '../state/chart_controller.dart';
import '../state/settings.dart';
import '../theme/app_theme.dart';
import 'chart_view.dart';
import 'gesture_shell.dart';
import 'radial.dart';

/// Builds the chord a pad gesture means. Kept out of the widget so the
/// keyboard layer can call exactly the same code.
ChartChord chordForGesture(int degree, SwipeDir? swipe) {
  final base = ChartChord.degree(degree);
  return switch (swipe) {
    null => base,
    SwipeDir.up => base.copyWith(
        quality: base.isMinorish ? 'm7' : '7',
      ),
    SwipeDir.down => base.copyWith(
        quality: base.quality == '' ? 'm' : '',
      ),
    SwipeDir.left => base.copyWith(accidental: 'b'),
    SwipeDir.right => base.copyWith(accidental: '#'),
  };
}

class Pad extends ConsumerWidget {
  const Pad({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = ChartLook.of(context);
    final p = look.palette;

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
      decoration: BoxDecoration(
        color: p.isDark
            ? Color.alphaBlend(Colors.white.withValues(alpha: 0.03), p.bgEdge)
            : Color.alphaBlend(Colors.white.withValues(alpha: 0.45), p.bgEdge),
        border: Border(top: BorderSide(color: p.cardEdge, width: 1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: p.isDark ? 0.5 : 0.10),
            blurRadius: 22,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: LayoutBuilder(builder: (context, c) {
          const gap = 8.0;
          // The first web frame can arrive with a zero-width viewport, which
          // would otherwise produce a negative cell width.
          final cellW = ((c.maxWidth - gap * 3) / 4).clamp(0.0, 200.0);
          final cellH = cellW.clamp(52.0, 78.0) * 0.86;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const _ReplacingBanner(),
              for (final row in const [
                [1, 2, 3, 4],
                [5, 6, 7, 0]
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: gap),
                  child: Row(
                    children: [
                      for (var i = 0; i < row.length; i++) ...[
                        if (i > 0) const SizedBox(width: gap),
                        SizedBox(
                          width: cellW,
                          height: cellH,
                          child: row[i] == 0
                              ? const _RepeatCell()
                              : _PadCell(degree: row[i]),
                        ),
                      ],
                    ],
                  ),
                ),
              const _ChromeRow(),
            ],
          );
        }),
      ),
    );
  }
}

/// Replacing a charted chord is a mode, and the design premise says modes have
/// to be visible and cheap to leave. This is the whole of it: what is being
/// replaced, and a way out.
class _ReplacingBanner extends ConsumerWidget {
  const _ReplacingBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = ChartLook.of(context);
    final p = look.palette;
    final selected = ref.watch(selectedChordProvider);
    if (selected == null) return const SizedBox.shrink();

    final chord = ref
        .watch(chartProvider.notifier)
        .flatChords
        .where((c) => c.id == selected)
        .firstOrNull;
    if (chord == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: p.accentSoft,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: p.accent, width: 1.4),
        ),
        child: Row(
          children: [
            Icon(Icons.edit_outlined, size: 15, color: p.accent),
            const SizedBox(width: 8),
            Text('Replacing', style: uiFont(size: 12, color: p.accent)),
            const SizedBox(width: 6),
            Text(
              chord.isRepeat ? '%' : ResolvedChord.spell(chord),
              style: look.font.style(size: 20, color: p.accent, height: 1.0),
            ),
            const Spacer(),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => ref.read(chartProvider.notifier).clearSelection(),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Icon(Icons.close, size: 17, color: p.accent),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PadCell extends ConsumerStatefulWidget {
  const _PadCell({required this.degree});

  final int degree;

  @override
  ConsumerState<_PadCell> createState() => _PadCellState();
}

class _PadCellState extends ConsumerState<_PadCell> {
  bool _lit = false;
  Timer? _flashTimer;

  @override
  void dispose() {
    _flashTimer?.cancel();
    super.dispose();
  }

  void _flash() {
    setState(() => _lit = true);
    _flashTimer?.cancel();
    _flashTimer = Timer(const Duration(milliseconds: 140), () {
      if (mounted) setState(() => _lit = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final look = ChartLook.of(context);
    final p = look.palette;
    final settings = ref.watch(settingsProvider);
    final radial = ref.read(radialProvider);
    final defaultQuality = kDefaultQuality[widget.degree] ?? '';

    return GestureShell(
      holdMs: settings.holdMs,
      swipePx: settings.swipePx,
      onTap: () {
        if (settings.haptics) HapticFeedback.selectionClick();
        _flash();
        ref.read(chartProvider.notifier).write(chordForGesture(widget.degree, null));
      },
      onSwipe: (dir) {
        if (settings.haptics) HapticFeedback.selectionClick();
        _flash();
        ref.read(chartProvider.notifier).write(chordForGesture(widget.degree, dir));
      },
      onHoldStart: (global) {
        radial.haptics = settings.haptics;
        radial.open(
          RadialRequest(
            center: global,
            hubLabel: '${widget.degree}',
            degree: widget.degree,
            quality: defaultQuality,
            onCommit: (r) {
              _flash();
              var chord = ChartChord.degree(widget.degree);
              if (r.accidental != null) {
                chord = chord.copyWith(accidental: r.accidental!);
              }
              if (r.quality != null) chord = chord.copyWith(quality: r.quality!);
              if (r.mark != null) chord = chord.copyWith(mark: r.mark!);
              // Releasing on the hub means "plain" — still an entry, not a
              // dead gesture, so the hold is never a wasted press.
              ref.read(chartProvider.notifier).write(chord);
            },
          ),
          MediaQuery.sizeOf(context),
        );
      },
      onHoldMove: radial.move,
      onHoldEnd: radial.release,
      onHoldCancel: radial.cancel,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        decoration: BoxDecoration(
          color: _lit ? p.accent : p.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: _lit ? p.accent : p.cardEdge, width: _lit ? 2 : 1.2),
          boxShadow: [
            BoxShadow(
              color: _lit
                  ? p.accent.withValues(alpha: 0.4)
                  : Colors.black.withValues(alpha: p.isDark ? 0.34 : 0.07),
              blurRadius: _lit ? 14 : 5,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '${widget.degree}',
              style: look.font.style(
                size: 30,
                color: _lit ? (p.isDark ? Colors.black : Colors.white) : p.ink,
                height: 1.0,
              ),
            ),
            Text(
              defaultQuality.isEmpty ? 'maj' : defaultQuality,
              style: uiFont(
                size: 10,
                color: _lit
                    ? (p.isDark ? Colors.black54 : Colors.white70)
                    : p.inkSoft,
                letterSpacing: 0.6,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RepeatCell extends ConsumerWidget {
  const _RepeatCell();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = ChartLook.of(context);
    final p = look.palette;
    final settings = ref.watch(settingsProvider);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (settings.haptics) HapticFeedback.selectionClick();
        ref.read(chartProvider.notifier).write(ChartChord.repeat());
      },
      child: Container(
        decoration: BoxDecoration(
          color: p.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: p.cardEdge, width: 1.2),
        ),
        child: Center(
          child: Text('%', style: look.font.style(size: 30, color: p.ink)),
        ),
      ),
    );
  }
}

class _ChromeRow extends ConsumerWidget {
  const _ChromeRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ChartLook.of(context).palette;
    final c = ref.read(chartProvider.notifier);
    final settings = ref.watch(settingsProvider);

    void haptic() {
      if (settings.haptics) HapticFeedback.mediumImpact();
    }

    return Row(
      children: [
        // `Bar` is the most-pressed control in the app — more than any single
        // number — so it gets the widest target on the row.
        Expanded(
          flex: 5,
          child: _ChromeButton(
            label: 'Bar',
            emphasis: true,
            onTap: () {
              haptic();
              c.closeBar();
            },
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 3,
          child: _ChromeButton(
            label: 'Section',
            onTap: () {
              haptic();
              c.newSection();
            },
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: _ChromeButton(
            label: 'Undo',
            onTap: () {
              haptic();
              c.undo();
            },
            color: p.inkSoft,
          ),
        ),
      ],
    );
  }
}

class _ChromeButton extends StatelessWidget {
  const _ChromeButton({
    required this.label,
    required this.onTap,
    this.emphasis = false,
    this.color,
  });

  final String label;
  final VoidCallback onTap;
  final bool emphasis;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = ChartLook.of(context).palette;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 46,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: emphasis ? p.accent : p.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: emphasis ? p.accent : p.cardEdge,
            width: 1.2,
          ),
          boxShadow: emphasis
              ? [
                  BoxShadow(
                    color: p.accent.withValues(alpha: 0.28),
                    blurRadius: 12,
                    offset: const Offset(0, 3),
                  )
                ]
              : null,
        ),
        child: Text(
          label,
          style: uiFont(
            size: 14,
            color: emphasis
                ? (p.isDark ? Colors.black : Colors.white)
                : (color ?? p.ink),
            letterSpacing: 0.4,
          ),
        ),
      ),
    );
  }
}
