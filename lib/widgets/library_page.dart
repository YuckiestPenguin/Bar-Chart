import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/chart_repository.dart';
import '../state/chart_controller.dart';
import '../theme/app_theme.dart';
import 'chart_screen.dart';
import 'paper.dart';
import 'settings_page.dart';

/// The app's home. A chart is pushed on top of it, so backing out of a chart
/// lands here — which is the whole point of it being the root and not a
/// sibling screen reached from a button.
class LibraryPage extends ConsumerStatefulWidget {
  const LibraryPage({super.key});

  @override
  ConsumerState<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends ConsumerState<LibraryPage> {
  @override
  void initState() {
    super.initState();
    // Resume where the user left off, but with the library underneath, so the
    // back gesture goes somewhere sensible instead of nowhere.
    final resume = ref.read(resumeChartIdProvider);
    if (resume != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).push(ChartScreen.route());
      });
    }
  }

  Future<void> _open(String id) async {
    await ref.read(chartProvider.notifier).openChart(id);
    if (mounted) Navigator.of(context).push(ChartScreen.route());
  }

  Future<void> _create() async {
    await ref.read(chartProvider.notifier).newChart();
    if (mounted) Navigator.of(context).push(ChartScreen.route());
  }

  @override
  Widget build(BuildContext context) {
    final look = ChartLook.of(context);
    final p = look.palette;
    final library = ref.watch(libraryProvider);

    return Scaffold(
      backgroundColor: p.bg,
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: p.accent,
        foregroundColor: p.isDark ? Colors.black : Colors.white,
        onPressed: _create,
        icon: const Icon(Icons.add, size: 20),
        label: Text('New chart', style: uiFont(size: 14)),
      ),
      body: PaperBackground(
        palette: p,
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 10, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Charts',
                              style: look.font
                                  .style(size: 34, color: p.ink, height: 1.0)),
                          SketchUnderline(
                            color: p.ink.withValues(alpha: 0.35),
                            width: 84,
                            thickness: 2.4,
                            seed: 5,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.tune, size: 19, color: p.ink),
                      onPressed: () =>
                          Navigator.of(context).push(SettingsPage.route()),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: library.when(
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (e, _) => _Message(
                    title: 'The library could not be read',
                    detail: '$e',
                  ),
                  data: (charts) => charts.isEmpty
                      ? const _Message(
                          title: 'Nothing charted yet',
                          detail: 'New chart, then start tapping numbers.',
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                          itemCount: charts.length,
                          itemBuilder: (context, i) => _ChartRow(
                            summary: charts[i],
                            onTap: () => _open(charts[i].id),
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.title, required this.detail});

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final look = ChartLook.of(context);
    final p = look.palette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title,
                textAlign: TextAlign.center,
                style: look.font.style(size: 28, color: p.inkSoft)),
            const SizedBox(height: 6),
            Text(detail,
                textAlign: TextAlign.center,
                style: uiFont(
                    size: 13, color: p.inkSoft, weight: FontWeight.w400)),
          ],
        ),
      ),
    );
  }
}

class _ChartRow extends ConsumerWidget {
  const _ChartRow({required this.summary, required this.onTap});

  final ChartSummary summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = ChartLook.of(context);
    final p = look.palette;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 12),
        decoration: BoxDecoration(
          color: p.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: p.cardEdge, width: 1.2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: p.isDark ? 0.3 : 0.05),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    summary.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: look.font.style(size: 27, color: p.ink, height: 1.05),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (summary.artist != null && summary.artist!.isNotEmpty)
                        summary.artist!,
                      summary.isEmpty
                          ? 'empty'
                          : '${summary.barCount} '
                              '${summary.barCount == 1 ? "bar" : "bars"}',
                      _ago(summary.updatedAt),
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: uiFont(
                        size: 11, color: p.inkSoft, weight: FontWeight.w400),
                  ),
                ],
              ),
            ),
            if (summary.keyName != null) ...[
              _Tag(text: summary.keyName!, accent: true),
              const SizedBox(width: 6),
            ],
            _Tag(text: summary.timeSignature),
            _RowMenu(summary: summary),
          ],
        ),
      ),
    );
  }

  static String _ago(DateTime when) {
    final d = DateTime.now().difference(when);
    if (d.inMinutes < 1) return 'just now';
    if (d.inHours < 1) return '${d.inMinutes}m ago';
    if (d.inDays < 1) return '${d.inHours}h ago';
    if (d.inDays < 7) return '${d.inDays}d ago';
    return '${when.year}-${when.month.toString().padLeft(2, '0')}-'
        '${when.day.toString().padLeft(2, '0')}';
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text, this.accent = false});

  final String text;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final look = ChartLook.of(context);
    final p = look.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: accent ? p.accentSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: accent ? p.accent : p.cardEdge, width: 1.2),
      ),
      child: Text(
        text,
        style: accent
            ? look.font.style(size: 19, color: p.accent, height: 1.0)
            : uiFont(size: 12, color: p.inkSoft),
      ),
    );
  }
}

class _RowMenu extends ConsumerWidget {
  const _RowMenu({required this.summary});

  final ChartSummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ChartLook.of(context).palette;
    return PopupMenuButton<String>(
      icon: Icon(Icons.more_vert, size: 18, color: p.inkSoft),
      color: p.card,
      onSelected: (value) async {
        final ctrl = ref.read(chartProvider.notifier);
        if (value == 'duplicate') {
          await ctrl.duplicateChart(summary.id);
        } else if (value == 'delete') {
          final sure = await _confirmDelete(context, p, summary.title);
          if (sure) await ctrl.deleteChart(summary.id);
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          value: 'duplicate',
          child: Text('Duplicate', style: uiFont(size: 13, color: p.ink)),
        ),
        PopupMenuItem(
          value: 'delete',
          child: Text('Delete', style: uiFont(size: 13, color: p.warn)),
        ),
      ],
    );
  }

  Future<bool> _confirmDelete(
      BuildContext context, Palette p, String title) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: p.card,
        title: Text('Delete "$title"?',
            style: uiFont(size: 16, color: p.ink)),
        content: Text(
          'The chart and everything in it goes. This cannot be undone.',
          style: uiFont(size: 13, color: p.inkSoft, weight: FontWeight.w400),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Keep', style: uiFont(size: 14, color: p.inkSoft)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Delete', style: uiFont(size: 14, color: p.warn)),
          ),
        ],
      ),
    );
    return sure ?? false;
  }
}
