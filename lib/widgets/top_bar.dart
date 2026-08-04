import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
        padding: const EdgeInsets.fromLTRB(16, 10, 10, 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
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
