import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../model/chart.dart';

const _prefsKey = 'nns.chart.v1';

final prefsProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('overridden in main'),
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

  @override
  Chart build() {
    final raw = ref.read(prefsProvider).getString(_prefsKey);
    if (raw != null) {
      try {
        return Chart.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {
        // Corrupt payload — start clean rather than trap the user on launch.
      }
    }
    return _blank();
  }

  static Chart _blank() => Chart(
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
    ref.read(prefsProvider).setString(_prefsKey, jsonEncode(state.toJson()));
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
    if (_undo.isEmpty) return;
    state = _undo.removeLast();
    _persist();
  }

  void clearAll() => _commit(_blank());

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
