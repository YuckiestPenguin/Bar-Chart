import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../model/chart.dart';
import '../state/chart_controller.dart';
import '../theme/app_theme.dart';
import 'paper.dart';
import 'settings_page.dart';

const List<String> kTimeSignatures = ['4/4', '3/4', '6/8', '2/4', '12/8', '5/4'];

class TopBar extends ConsumerWidget {
  const TopBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = ChartLook.of(context);
    final p = look.palette;
    final chart = ref.watch(chartProvider);

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // The way back to the library. The platform gesture works too, but
            // web has no such gesture and a stand-mounted tablet is nobody's
            // idea of a place to go hunting for one.
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).maybePop(),
              child: Padding(
                padding: const EdgeInsets.only(right: 8, top: 4, bottom: 4),
                child: Icon(Icons.arrow_back, size: 20, color: p.inkSoft),
              ),
            ),
            Flexible(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _editMeta(context, ref),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      chart.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: look.font.style(size: 30, color: p.ink, height: 1.0),
                    ),
                    const SizedBox(height: 1),
                    SketchUnderline(
                      color: p.ink.withValues(alpha: 0.35),
                      width: (chart.title.length * 11.0).clamp(60.0, 260.0),
                      thickness: 2,
                      seed: chart.id.hashCode,
                    ),
                    if (chart.artist != null && chart.artist!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          chart.artist!,
                          style: uiFont(
                              size: 11,
                              color: p.inkSoft,
                              weight: FontWeight.w500,
                              letterSpacing: 0.6),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            // The key sits with the song, not with the settings — it belongs to
            // this chart, and it is the first thing anyone asks at a rehearsal.
            const _KeyChip(),
            const SizedBox(width: 6),
            _Chip(
              label: chart.timeSignature,
              onTap: () {
                final i = kTimeSignatures.indexOf(chart.timeSignature);
                ref.read(chartProvider.notifier).setTimeSignature(
                    kTimeSignatures[(i + 1) % kTimeSignatures.length]);
              },
            ),
            const SizedBox(width: 6),
            _IconChip(
              icon: Icons.tune,
              onTap: () => Navigator.of(context).push(SettingsPage.route()),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editMeta(BuildContext context, WidgetRef ref) async {
    final chart = ref.read(chartProvider);
    final look = ChartLook.of(context);
    final title = TextEditingController(text: chart.title);
    final artist = TextEditingController(text: chart.artist ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: look.palette.card,
        title: Text('Song', style: uiFont(size: 16, color: look.palette.ink)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: title,
              autofocus: true,
              style: look.font.style(size: 26, color: look.palette.ink),
              decoration: InputDecoration(
                  labelText: 'Title',
                  labelStyle: uiFont(size: 12, color: look.palette.inkSoft)),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: artist,
              style: uiFont(size: 14, color: look.palette.ink),
              decoration: InputDecoration(
                  labelText: 'Artist',
                  labelStyle: uiFont(size: 12, color: look.palette.inkSoft)),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel',
                style: uiFont(size: 14, color: look.palette.inkSoft)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Save',
                style: uiFont(size: 14, color: look.palette.accent)),
          ),
        ],
      ),
    );
    if (ok ?? false) {
      final c = ref.read(chartProvider.notifier);
      if (title.text.trim().isNotEmpty) c.setTitle(title.text.trim());
      c.setArtist(artist.text.trim());
    }
  }

}

/// Shows the song key at a glance and opens the picker on tap. Deliberately
/// the loudest thing in the top bar after the title: on a stand, at distance,
/// the key is what someone is squinting for.
class _KeyChip extends ConsumerWidget {
  const _KeyChip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = ChartLook.of(context);
    final p = look.palette;
    final name = ref.watch(chartProvider).keyName;
    final set = name != null;

    return GestureDetector(
      onTap: () => showKeyPicker(context, ref),
      child: Container(
        constraints: const BoxConstraints(minWidth: 44),
        padding: const EdgeInsets.fromLTRB(9, 3, 9, 5),
        decoration: BoxDecoration(
          color: set ? p.accentSoft : p.card,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: set ? p.accent : p.cardEdge,
            width: set ? 1.6 : 1.2,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('KEY',
                style: uiFont(
                    size: 8,
                    color: set ? p.accent : p.inkSoft,
                    letterSpacing: 1.4)),
            Text(
              name ?? '–',
              style: look.font.style(
                size: 24,
                color: set ? p.accent : p.inkSoft,
                height: 1.0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Twelve keys in one grid — every key is one tap away, because cycling
/// through a chromatic scale to reach A♭ is not "quick".
Future<void> showKeyPicker(BuildContext context, WidgetRef ref) {
  final look = ChartLook.of(context);
  final p = look.palette;
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: p.card,
    showDragHandle: true,
    builder: (context) => Consumer(builder: (context, ref, _) {
      final chart = ref.watch(chartProvider);
      final ctrl = ref.read(chartProvider.notifier);
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Key of', style: uiFont(size: 16, color: p.ink)),
                  if (chart.keySemitone != null)
                    TextButton(
                      onPressed: () {
                        ctrl.setKey(null);
                        Navigator.pop(context);
                      },
                      child: Text('Clear',
                          style: uiFont(size: 13, color: p.inkSoft)),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              // Fixed-size tiles in a Wrap rather than a stretched grid: a
              // grid would balloon each tile on a tablet and, on a short
              // screen, push the bottom row of keys outside the sheet.
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < kKeyNames.length; i++)
                    _KeyTile(
                      label: kKeyNames[i],
                      selected: chart.keySemitone == i,
                      onTap: () {
                        ctrl.setKey(i);
                        Navigator.pop(context);
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    }),
  );
}

class _KeyTile extends StatelessWidget {
  const _KeyTile({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final look = ChartLook.of(context);
    final p = look.palette;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 74,
        height: 54,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? p.accent : p.bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? p.accent : p.cardEdge,
            width: selected ? 1.8 : 1.2,
          ),
        ),
        child: Text(
          label,
          style: look.font.style(
            size: 28,
            color: selected ? (p.isDark ? Colors.black : Colors.white) : p.ink,
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = ChartLook.of(context).palette;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: p.card,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: p.cardEdge, width: 1.2),
        ),
        child: Text(label, style: uiFont(size: 13, color: p.ink)),
      ),
    );
  }
}

class _IconChip extends StatelessWidget {
  const _IconChip({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = ChartLook.of(context).palette;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 34,
        decoration: BoxDecoration(
          color: p.card,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: p.cardEdge, width: 1.2),
        ),
        child: Icon(icon, size: 17, color: p.ink),
      ),
    );
  }
}
