import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../model/chart.dart';
import '../state/chart_controller.dart';
import '../state/settings.dart';
import '../theme/app_theme.dart';
import 'chord_glyph.dart';
import 'gesture_shell.dart';
import 'paper.dart';
import 'radial.dart';

final radialProvider = Provider<RadialController>((ref) => RadialController());

class ChartView extends ConsumerWidget {
  const ChartView({super.key, required this.scrollController});

  final ScrollController scrollController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chart = ref.watch(chartProvider);
    final override = ref.watch(settingsProvider).barsPerRow;
    final flat = ref.read(chartProvider.notifier).flatChords;
    final currentBarId = chart.sections.last.bars.last.id;

    return LayoutBuilder(
      builder: (context, constraints) {
        // Responsive from available width, not from a device-type check:
        // 2 up on phone portrait, 4 on tablet/landscape, up to 8 on wide web.
        // A user override wins outright — someone reading off a stand may want
        // two fat bars on a screen that would happily hold six.
        final cols = override ?? (constraints.maxWidth / 172).floor().clamp(2, 8);
        return ListView.builder(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          itemCount: chart.sections.length,
          itemBuilder: (context, i) => _SectionBlock(
            section: chart.sections[i],
            label: sectionLabel(chart.sections, i),
            columns: cols,
            currentBarId: currentBarId,
            flat: flat,
          ),
        );
      },
    );
  }
}

class _SectionBlock extends ConsumerWidget {
  const _SectionBlock({
    required this.section,
    required this.label,
    required this.columns,
    required this.currentBarId,
    required this.flat,
  });

  final ChartSection section;

  /// Display name, numbered when the name repeats. Not [ChartSection.name].
  final String label;
  final int columns;
  final String currentBarId;
  final List<ChartChord> flat;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = ChartLook.of(context);
    final p = look.palette;

    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionLabel(section: section, label: label),
          const SizedBox(height: 8),
          LayoutBuilder(builder: (context, c) {
            const gap = 10.0;
            final w = ((c.maxWidth - gap * (columns - 1)) / columns)
                .clamp(0.0, double.infinity);
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final bar in section.bars)
                  SizedBox(
                    width: w,
                    child: BarTile(
                      bar: bar,
                      isCurrent: bar.id == currentBarId,
                      flat: flat,
                    ),
                  ),
              ],
            );
          }),
          if (section.bars.isEmpty)
            Text('—', style: look.font.style(size: 20, color: p.inkSoft)),
        ],
      ),
    );
  }
}

class _SectionLabel extends ConsumerWidget {
  const _SectionLabel({required this.section, required this.label});

  final ChartSection section;
  final String label;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = ChartLook.of(context);
    final p = look.palette;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () =>
          ref.read(chartProvider.notifier).cycleSectionName(section.id),
      onLongPress: () => _rename(context, ref),
      child: Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 2, right: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: look.font.style(size: 27, color: p.marker, height: 1.05),
            ),
            SketchUnderline(
              color: p.marker,
              width: (label.length * 12.0).clamp(48.0, 220.0),
              thickness: 2.6,
              seed: section.id.hashCode,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _rename(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController(text: section.name);
    final look = ChartLook.of(context);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: look.palette.card,
        title: Text('Section name',
            style: uiFont(size: 16, color: look.palette.ink)),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: look.font.style(size: 24, color: look.palette.ink),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Cancel',
                style: uiFont(size: 14, color: look.palette.inkSoft)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: Text('Save',
                style: uiFont(size: 14, color: look.palette.accent)),
          ),
        ],
      ),
    );
    if (name != null && name.trim().isNotEmpty) {
      ref.read(chartProvider.notifier).renameSection(section.id, name.trim());
    }
  }
}

class BarTile extends ConsumerWidget {
  const BarTile({
    super.key,
    required this.bar,
    required this.isCurrent,
    required this.flat,
  });

  final ChartBar bar;
  final bool isCurrent;
  final List<ChartChord> flat;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = ChartLook.of(context);
    final p = look.palette;
    final chart = ref.watch(chartProvider);
    final resolved = resolveBar(bar, flat);

    // Permissive during entry: a bar whose explicit dots don't fill the
    // measure gets a tint, never a dialog.
    final explicit = bar.explicitBeats;
    final mismatched = explicit > 0 && explicit != chart.beatsPerBar;

    final border = isCurrent
        ? p.accent
        : mismatched
            ? p.warn.withValues(alpha: 0.75)
            : p.cardEdge;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      height: 84,
      decoration: BoxDecoration(
        color: mismatched ? Color.alphaBlend(p.warn.withValues(alpha: 0.07), p.card) : p.card,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: border, width: isCurrent ? 2.2 : 1.2),
        boxShadow: [
          if (isCurrent)
            BoxShadow(
              color: p.accent.withValues(alpha: 0.22),
              blurRadius: 16,
              offset: const Offset(0, 3),
            )
          else
            BoxShadow(
              color: Colors.black.withValues(alpha: p.isDark ? 0.30 : 0.05),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
        ],
      ),
      child: bar.isEmpty
          ? GestureDetector(
              behavior: HitTestBehavior.opaque,
              // The open bar is where appending happens, so tapping it is a
              // natural "never mind, back to the end".
              onTap: () => ref.read(chartProvider.notifier).clearSelection(),
              child: Center(
                child: Text(
                  isCurrent ? '⌶' : '',
                  style: look.font
                      .style(size: 22, color: p.accent.withValues(alpha: 0.5)),
                ),
              ),
            )
          : Row(
              children: [
                for (var i = 0; i < resolved.length; i++) ...[
                  if (i > 0)
                    Container(
                      width: 1,
                      margin: const EdgeInsets.symmetric(vertical: 16),
                      color: p.cardEdge.withValues(alpha: 0.8),
                    ),
                  Expanded(
                    // Flex follows explicit beats when present, otherwise the
                    // implicit even split — n chords, n equal shares.
                    flex: bar.chords[i].beats > 0 ? bar.chords[i].beats : 1,
                    child: _ChordSlot(
                      resolved: resolved[i],
                      size: resolved.length >= 4 ? 26 : 33,
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

class _ChordSlot extends ConsumerWidget {
  const _ChordSlot({required this.resolved, required this.size});

  final ResolvedChord resolved;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ChartLook.of(context).palette;
    final settings = ref.watch(settingsProvider);
    final radial = ref.read(radialProvider);
    final chord = resolved.chord;
    final selected = ref.watch(selectedChordProvider) == chord.id;

    return GestureShell(
      holdMs: settings.holdMs,
      swipePx: settings.swipePx,
      // Vertical belongs to the list — a chart longer than a screen has to
      // scroll from anywhere, including from on top of a chord.
      swipeAxes: const {SwipeDir.left, SwipeDir.right},
      onTap: () {
        // First tap aims the pad at this chord; tapping the one already aimed
        // at cycles its beats, which is what the tap used to do outright.
        if (selected) {
          ref.read(chartProvider.notifier).cycleBeats(chord.id);
        } else {
          ref.read(selectedChordProvider.notifier).state = chord.id;
        }
      },
      onSwipe: (dir) {
        // Answers the known gap in handoff §1.4: until now a mis-entered
        // degree could only be fixed by undoing back to it.
        if (chord.isRepeat) return;
        ref
            .read(chartProvider.notifier)
            .nudgeDegree(chord.id, dir == SwipeDir.right ? 1 : -1);
      },
      onHoldStart: (global) {
        radial.haptics = settings.haptics;
        radial.open(
          RadialRequest(
            center: global,
            hubLabel: chord.isRepeat ? '%' : '${chord.degree}',
            degree: chord.degree,
            quality: chord.quality,
            mark: chord.mark,
            accidental: chord.accidental,
            onCommit: (r) {
              final c = ref.read(chartProvider.notifier);
              // Quality and mark are independent — committing one must not
              // clear the other.
              if (r.accidental != null) c.setAccidental(chord.id, r.accidental!);
              if (r.quality != null) c.setQuality(chord.id, r.quality!);
              if (r.mark != null) c.setMark(chord.id, r.mark!);
            },
          ),
          MediaQuery.sizeOf(context),
        );
      },
      onHoldMove: radial.move,
      onHoldEnd: radial.release,
      onHoldCancel: radial.cancel,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        decoration: selected
            ? BoxDecoration(
                color: p.accentSoft,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: p.accent, width: 1.6),
              )
            : null,
        alignment: Alignment.center,
        // A chord carrying both a quality and a mark — `(5sus4)` — is wider
        // than a quarter of a narrow bar. Scaling down beats clipping it.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: ChordGlyph(
            resolved: resolved,
            size: size,
            dim: chord.isRepeat,
          ),
        ),
      ),
    );
  }
}
