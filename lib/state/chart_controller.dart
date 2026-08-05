import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/chart_repository.dart';
import '../model/chart.dart';

final prefsProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('overridden in main'),
);

final chartRepositoryProvider = Provider<ChartRepository>(
  (ref) => throw UnimplementedError('overridden in main'),
);

/// The chart the app opens with. `main` resolves it before the first frame so
/// the editor never has to render an empty placeholder; a networked repository
/// would resolve it behind a splash instead.
final bootChartProvider = Provider<Chart>(
  (ref) => Chart(
    title: 'Untitled',
    sections: [
      ChartSection(name: ChartSection.guessName(0), bars: [ChartBar()]),
    ],
  ),
);

/// The charted chord the pad writes into, or null when the pad appends to the
/// end as usual. Ephemeral UI state — never persisted, cleared whenever the
/// tail of the chart moves.
final selectedChordProvider = StateProvider<String?>((ref) => null);

/// How long a burst of edits is batched before it reaches storage. Overridden
/// to zero in tests; a Firestore deployment may want it longer still.
final saveDebounceProvider =
    Provider<Duration>((ref) => const Duration(milliseconds: 600));

/// The chart id to reopen on launch, or null on a fresh install. The library
/// pushes the editor for it after the first frame, so the user lands where
/// they left off *with the library underneath* rather than on a screen with
/// nowhere to go back to.
final resumeChartIdProvider = Provider<String?>((ref) => null);

/// Live library listing. Backed by a stream so a Firestore `snapshots()` can
/// replace it without the library screen changing.
final libraryProvider = StreamProvider<List<ChartSummary>>(
  (ref) => ref.watch(chartRepositoryProvider).watchCharts(),
);

final chartProvider =
    NotifierProvider<ChartController, Chart>(ChartController.new);

/// Owns the whole chart tree plus a linear undo stack.
///
/// Undo is a snapshot stack rather than an inverse-op log: every model class is
/// immutable, so a snapshot is one pointer copy. It costs nothing and it means
/// radial edits and renames are undoable too, not just chord entry.
class ChartController extends Notifier<Chart> {
  final List<Chart> _undo = [];
  static const _undoLimit = 200;

  Timer? _saveDebounce;

  /// Whether the open chart has changed since it was last written. Guards
  /// against writing a chart nobody has touched — which on a fresh install
  /// would otherwise put a phantom "Untitled" into the library the moment the
  /// user pressed New chart, and against a networked backend is a billed
  /// write for no content.
  bool _dirty = false;

  ChartRepository get _repo => ref.read(chartRepositoryProvider);

  @override
  Chart build() {
    ref.onDispose(() {
      _saveDebounce?.cancel();
    });
    return ref.read(bootChartProvider);
  }

  static Chart blank() => Chart(
        title: 'Untitled',
        sections: [
          ChartSection(name: ChartSection.guessName(0), bars: [ChartBar()]),
        ],
      );

  void _commit(Chart next, {bool undoable = true}) {
    if (undoable) {
      _undo.add(state);
      if (_undo.length > _undoLimit) _undo.removeAt(0);
    }
    state = next;
    _persist();
  }

  void _persist() {
    _dirty = true;
    _saveDebounce?.cancel();
    _saveDebounce = Timer(ref.read(saveDebounceProvider), flush);
  }

  /// Writes immediately. Called on the debounce, and directly whenever the
  /// chart is about to stop being the open one — switching, deleting, leaving.
  void flush() {
    _saveDebounce?.cancel();
    _saveDebounce = null;
    if (!_dirty) return;
    _dirty = false;
    final chart = state;
    // A networked repository has to surface this to the user rather than log
    // it; locally there is nothing a user could do about a failed write.
    unawaited(_repo.save(chart).catchError((Object e) {
      debugPrint('nns: save failed for ${chart.id}: $e');
    }));
  }

  // ── Library ───────────────────────────────────────────────────────────────

  /// Opens [id], flushing whatever was open first. No-op if it is already
  /// open, or if the chart has since been deleted.
  Future<void> openChart(String id) async {
    if (id == state.id) return;
    flush();
    final next = await _repo.load(id);
    if (next == null) return;
    clearSelection();
    _undo.clear();
    _dirty = false;
    state = next;
    await _repo.setLastOpenedId(id);
  }

  /// Creates an empty chart, saves it so it appears in the library
  /// immediately, and opens it.
  Future<Chart> newChart({String title = 'Untitled'}) async {
    flush();
    final chart = blank().copyWith(title: title);
    clearSelection();
    _undo.clear();
    _dirty = false;
    state = chart;
    await _repo.save(chart);
    await _repo.setLastOpenedId(chart.id);
    return chart;
  }

  /// Deletes [id]. If it was the open chart, the caller is expected to send
  /// the user back to the library rather than leave a deleted chart on screen.
  Future<void> deleteChart(String id) async {
    if (id == state.id) {
      clearSelection();
      _saveDebounce?.cancel();
      _saveDebounce = null;
      _dirty = false;
      _undo.clear();
    }
    await _repo.delete(id);
  }

  /// Copies a chart under a new id, including a fresh id for every section,
  /// bar and chord — ids are how widgets key and how undo will one day be made
  /// non-destructive, so two charts must never share them.
  Future<Chart> duplicateChart(String id) async {
    final source = await _repo.load(id);
    if (source == null) return state;
    final copy = Chart(
      title: '${source.title} copy',
      artist: source.artist,
      keySemitone: source.keySemitone,
      timeSignature: source.timeSignature,
      ownerId: source.ownerId,
      sections: [
        for (final s in source.sections)
          ChartSection(
            name: s.name,
            bars: [
              for (final b in s.bars)
                ChartBar(
                  chords: [
                    for (final c in b.chords)
                      ChartChord(
                        degree: c.degree,
                        isRepeat: c.isRepeat,
                        accidental: c.accidental,
                        quality: c.quality,
                        beats: c.beats,
                        mark: c.mark,
                      ),
                  ],
                ),
            ],
          ),
      ],
    );
    await _repo.save(copy);
    return copy;
  }

  bool get canUndo => _undo.isNotEmpty;

  // ── Structure helpers ─────────────────────────────────────────────────────

  ChartSection get _lastSection => state.sections.last;
  ChartBar get currentBar => _lastSection.bars.last;

  Chart _replaceSection(int index, ChartSection s) {
    final sections = [...state.sections]..[index] = s;
    return state.copyWith(sections: sections);
  }

  /// Every chord in document order — used to resolve `%` tokens.
  List<ChartChord> get flatChords => [
        for (final s in state.sections)
          for (final b in s.bars) ...b.chords,
      ];

  // ── Entry ─────────────────────────────────────────────────────────────────

  void insert(ChartChord chord) {
    final si = state.sections.length - 1;
    final section = _lastSection;
    final bi = section.bars.length - 1;
    final bar = section.bars[bi];
    final bars = [...section.bars]
      ..[bi] = bar.copyWith(chords: [...bar.chords, chord]);
    _commit(_replaceSection(si, section.copyWith(bars: bars)));
  }

  void closeBar() {
    clearSelection();
    final si = state.sections.length - 1;
    final section = _lastSection;
    // Closing an already-empty bar is a no-op — avoids stacking blank bars
    // when the button is fat-fingered twice.
    if (section.bars.last.isEmpty) return;
    _commit(_replaceSection(
      si,
      section.copyWith(bars: [...section.bars, ChartBar()]),
    ));
  }

  void newSection() {
    clearSelection();
    final sections = [...state.sections];
    // Drop a trailing empty bar from the section we are leaving.
    final last = sections.last;
    if (last.bars.length > 1 && last.bars.last.isEmpty) {
      sections[sections.length - 1] =
          last.copyWith(bars: last.bars.sublist(0, last.bars.length - 1));
    }
    sections.add(ChartSection(
      name: ChartSection.guessName(sections.length),
      bars: [ChartBar()],
    ));
    _commit(state.copyWith(sections: sections));
  }

  void undo() {
    clearSelection();
    if (_undo.isEmpty) return;
    state = _undo.removeLast();
    _persist();
  }

  /// Empties the open chart, keeping its identity — this is "start over on
  /// this song", not "delete this song". The id has to survive, or the library
  /// keeps the old document and gains a second one.
  void clearAll() => _commit(Chart(
        id: state.id,
        title: state.title,
        artist: state.artist,
        keySemitone: state.keySemitone,
        timeSignature: state.timeSignature,
        ownerId: state.ownerId,
        sections: [
          ChartSection(name: ChartSection.guessName(0), bars: [ChartBar()]),
        ],
      ));

  // ── Editing existing chords ───────────────────────────────────────────────

  /// Applies [f] to the chord with [chordId], wherever it lives.
  void updateChord(String chordId, ChartChord Function(ChartChord) f) {
    for (var si = 0; si < state.sections.length; si++) {
      final section = state.sections[si];
      for (var bi = 0; bi < section.bars.length; bi++) {
        final bar = section.bars[bi];
        final ci = bar.chords.indexWhere((c) => c.id == chordId);
        if (ci < 0) continue;
        final chords = [...bar.chords]..[ci] = f(bar.chords[ci]);
        final bars = [...section.bars]..[bi] = bar.copyWith(chords: chords);
        _commit(_replaceSection(si, section.copyWith(bars: bars)));
        return;
      }
    }
  }

  void deleteChord(String chordId) {
    for (var si = 0; si < state.sections.length; si++) {
      final section = state.sections[si];
      for (var bi = 0; bi < section.bars.length; bi++) {
        final bar = section.bars[bi];
        if (!bar.chords.any((c) => c.id == chordId)) continue;
        final chords =
            bar.chords.where((c) => c.id != chordId).toList(growable: false);
        final bars = [...section.bars]..[bi] = bar.copyWith(chords: chords);
        _commit(_replaceSection(si, section.copyWith(bars: bars)));
        return;
      }
    }
  }

  /// Tap cycles the beat count: 0 → 1 → … → beatsPerBar → 0.
  void cycleBeats(String chordId) {
    final cap = state.beatsPerBar;
    updateChord(chordId, (c) => c.copyWith(beats: c.beats >= cap ? 0 : c.beats + 1));
  }

  /// Nudges a charted chord's degree by [delta], wrapping 1..7 and resetting
  /// the quality to the new degree's diatonic default only when the old
  /// quality *was* the old degree's default.
  void nudgeDegree(String chordId, int delta) {
    updateChord(chordId, (c) {
      if (c.isRepeat || c.degree == null) return c;
      final next = ((c.degree! - 1 + delta) % 7 + 7) % 7 + 1;
      final wasDefault = c.quality == (kDefaultQuality[c.degree] ?? '');
      return c.copyWith(
        degree: next,
        quality: wasDefault ? (kDefaultQuality[next] ?? '') : c.quality,
      );
    });
  }

  /// Writes [chord] into the selected slot if there is one, otherwise appends
  /// it. Every entry path goes through here — pad tap, pad swipe, ring commit,
  /// keyboard — so "tap a chord, then tap a number" works identically
  /// everywhere without each call site knowing about selection.
  void write(ChartChord chord) {
    final selected = ref.read(selectedChordProvider);
    if (selected != null) {
      // A stale selection — the chord was undone away — falls through to an
      // append rather than silently doing nothing.
      final replaced = replaceChord(selected, chord);
      ref.read(selectedChordProvider.notifier).state = null;
      if (replaced) return;
    }
    insert(chord);
  }

  /// Swaps the chord at [id] for [replacement] in place. Returns false if the
  /// chord is gone.
  ///
  /// The id survives, so this is an edit rather than a delete and an insert —
  /// widget keys stay stable and undo keeps pointing at the same thing. So do
  /// the beat dots: they describe how much of the bar this slot occupies,
  /// which is a property of the bar's rhythm, not of which chord is sitting
  /// in it.
  bool replaceChord(String id, ChartChord replacement) {
    var found = false;
    updateChord(id, (old) {
      found = true;
      return ChartChord(
        id: old.id,
        degree: replacement.degree,
        isRepeat: replacement.isRepeat,
        accidental: replacement.accidental,
        quality: replacement.quality,
        beats: old.beats,
        mark: replacement.mark,
      );
    });
    return found;
  }

  /// Clears the selection. Called whenever the tail of the chart moves, since
  /// closing a bar or starting a section means the user is back to appending.
  void clearSelection() =>
      ref.read(selectedChordProvider.notifier).state = null;

  void setQuality(String chordId, String quality) =>
      updateChord(chordId, (c) => c.copyWith(quality: quality));

  void setMark(String chordId, ChordMark mark) =>
      updateChord(chordId, (c) => c.copyWith(mark: mark));

  void setAccidental(String chordId, String accidental) =>
      updateChord(chordId, (c) => c.copyWith(accidental: accidental));

  /// Applies a swipe modifier to the most recently entered chord. Backs the
  /// keyboard's `-` / `=` and arrow bindings.
  ChartChord? get lastChord {
    for (var si = state.sections.length - 1; si >= 0; si--) {
      final bars = state.sections[si].bars;
      for (var bi = bars.length - 1; bi >= 0; bi--) {
        if (bars[bi].chords.isNotEmpty) return bars[bi].chords.last;
      }
    }
    return null;
  }

  // ── Sections ──────────────────────────────────────────────────────────────

  void cycleSectionName(String sectionId) {
    final si = state.sections.indexWhere((s) => s.id == sectionId);
    if (si < 0) return;
    final current = state.sections[si].name;
    final at = kSectionNames.indexOf(current);
    final next = kSectionNames[(at + 1) % kSectionNames.length];
    _commit(_replaceSection(si, state.sections[si].copyWith(name: next)));
  }

  void renameSection(String sectionId, String name) {
    final si = state.sections.indexWhere((s) => s.id == sectionId);
    if (si < 0) return;
    _commit(_replaceSection(si, state.sections[si].copyWith(name: name)));
  }

  void deleteSection(String sectionId) {
    if (state.sections.length <= 1) return;
    _commit(state.copyWith(
      sections: state.sections.where((s) => s.id != sectionId).toList(),
    ));
  }

  // ── Song metadata ─────────────────────────────────────────────────────────

  void setTitle(String title) => _commit(state.copyWith(title: title));
  void setArtist(String artist) => _commit(state.copyWith(artist: artist));
  void setTimeSignature(String ts) => _commit(state.copyWith(timeSignature: ts));

  /// Null clears the key back to unset.
  void setKey(int? semitone) => _commit(semitone == null
      ? state.copyWith(clearKey: true)
      : state.copyWith(keySemitone: semitone % 12));
}

/// Resolves `%` tokens against the chord that precedes them in document order.
///
/// Decision (handoff §2, open question 3): `%` repeats the *previous chord*,
/// not the previous measure — it is the reading that survives a bar with two
/// chords in it. A `%` alone in a bar is still drawn as a measure-repeat glyph,
/// which is what it means in practice when a whole bar holds.
List<ResolvedChord> resolveBar(ChartBar bar, List<ChartChord> flat) {
  final out = <ResolvedChord>[];
  for (final c in bar.chords) {
    if (!c.isRepeat) {
      out.add(ResolvedChord(c, c));
      continue;
    }
    final idx = flat.indexWhere((f) => f.id == c.id);
    ChartChord? src;
    for (var i = idx - 1; i >= 0; i--) {
      if (!flat[i].isRepeat) {
        src = flat[i];
        break;
      }
    }
    out.add(ResolvedChord(c, src,
        wholeBarRepeat: bar.chords.length == 1));
  }
  return out;
}
