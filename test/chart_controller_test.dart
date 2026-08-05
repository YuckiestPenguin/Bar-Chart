import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nns_chart/model/chart.dart';
import 'package:nns_chart/state/chart_controller.dart';
import 'package:nns_chart/widgets/gesture_shell.dart';
import 'package:nns_chart/widgets/pad.dart';

import 'harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('entry', () {
    test('chords accumulate into the current bar until it is closed', () async {
      final c = await makeContainer();
      final ctrl = c.read(chartProvider.notifier);
      ctrl.insert(ChartChord.degree(1));
      ctrl.insert(ChartChord.degree(4));
      expect(ctrl.currentBar.chords.length, 2);

      ctrl.closeBar();
      expect(c.read(chartProvider).sections.single.bars.length, 2);
      expect(ctrl.currentBar.isEmpty, isTrue);
    });

    test('there is no auto-close at four chords', () async {
      final c = await makeContainer();
      final ctrl = c.read(chartProvider.notifier);
      for (var i = 0; i < 6; i++) {
        ctrl.insert(ChartChord.degree(1));
      }
      expect(c.read(chartProvider).sections.single.bars.length, 1);
      expect(ctrl.currentBar.chords.length, 6);
    });

    test('closing an already-empty bar does not stack blank bars', () async {
      final c = await makeContainer();
      final ctrl = c.read(chartProvider.notifier);
      ctrl.insert(ChartChord.degree(1));
      ctrl.closeBar();
      ctrl.closeBar();
      ctrl.closeBar();
      expect(c.read(chartProvider).sections.single.bars.length, 2);
    });

    test('new sections get a cheap positional name', () async {
      final c = await makeContainer();
      final ctrl = c.read(chartProvider.notifier);
      expect(c.read(chartProvider).sections.single.name, 'Intro');
      ctrl.insert(ChartChord.degree(1));
      ctrl.newSection();
      expect(c.read(chartProvider).sections.last.name, 'Verse');
      ctrl.insert(ChartChord.degree(1));
      ctrl.newSection();
      expect(c.read(chartProvider).sections.last.name, 'Chorus');
    });
  });

  group('section numbering', () {
    List<ChartSection> named(List<String> names) =>
        [for (final n in names) ChartSection(name: n)];

    List<String> labelsOf(List<String> names) {
      final s = named(names);
      return [for (var i = 0; i < s.length; i++) sectionLabel(s, i)];
    }

    test('a name used once is not numbered', () {
      expect(labelsOf(['Intro', 'Verse', 'Chorus', 'Outro']),
          ['Intro', 'Verse', 'Chorus', 'Outro']);
    });

    test('a repeated name increments in document order', () {
      expect(labelsOf(['Intro', 'Verse', 'Chorus', 'Verse', 'Chorus']),
          ['Intro', 'Verse 1', 'Chorus 1', 'Verse 2', 'Chorus 2']);
    });

    test('each name counts on its own', () {
      expect(labelsOf(['Verse', 'Verse', 'Verse', 'Bridge']),
          ['Verse 1', 'Verse 2', 'Verse 3', 'Bridge']);
    });

    test('deleting one renumbers the rest, with no gap', () async {
      final c = await makeContainer();
      final ctrl = c.read(chartProvider.notifier);
      for (var i = 0; i < 3; i++) {
        ctrl.insert(ChartChord.degree(1));
        ctrl.newSection();
      }
      final sections = c.read(chartProvider).sections;
      for (var i = 0; i < sections.length; i++) {
        ctrl.renameSection(sections[i].id, 'Verse');
      }
      var now = c.read(chartProvider).sections;
      expect([for (var i = 0; i < now.length; i++) sectionLabel(now, i)],
          ['Verse 1', 'Verse 2', 'Verse 3', 'Verse 4']);

      ctrl.deleteSection(now.first.id);
      now = c.read(chartProvider).sections;
      expect([for (var i = 0; i < now.length; i++) sectionLabel(now, i)],
          ['Verse 1', 'Verse 2', 'Verse 3'],
          reason: 'numbering is derived, so there is nothing to renumber');
    });

    test('renaming one out of a pair unnumbers the other', () {
      expect(labelsOf(['Verse', 'Verse']), ['Verse 1', 'Verse 2']);
      expect(labelsOf(['Verse', 'Bridge']), ['Verse', 'Bridge']);
    });

    test('free-text names get numbering too', () {
      expect(labelsOf(['Guitar solo', 'Guitar solo']),
          ['Guitar solo 1', 'Guitar solo 2']);
    });

    test('the positional guess produces alternating verses and choruses', () {
      expect(
        labelsOf([for (var i = 0; i < 5; i++) ChartSection.guessName(i)]),
        ['Intro', 'Verse 1', 'Chorus 1', 'Verse 2', 'Chorus 2'],
      );
    });
  });

  group('undo', () {
    test('walks back through chords, bars, and sections', () async {
      final c = await makeContainer();
      final ctrl = c.read(chartProvider.notifier);
      ctrl.insert(ChartChord.degree(1));
      ctrl.closeBar();
      ctrl.newSection();
      ctrl.insert(ChartChord.degree(5));

      ctrl.undo(); // the 5
      expect(c.read(chartProvider).sections.length, 2);
      expect(ctrl.currentBar.isEmpty, isTrue);

      ctrl.undo(); // the section
      expect(c.read(chartProvider).sections.length, 1);

      ctrl.undo(); // the bar close
      expect(c.read(chartProvider).sections.single.bars.length, 1);

      ctrl.undo(); // the 1
      expect(ctrl.currentBar.isEmpty, isTrue);
    });

    test('undoes radial edits, not just entry', () async {
      final c = await makeContainer();
      final ctrl = c.read(chartProvider.notifier);
      final chord = ChartChord.degree(6);
      ctrl.insert(chord);
      ctrl.setQuality(chord.id, 'm7');
      expect(ctrl.currentBar.chords.single.quality, 'm7');
      ctrl.undo();
      expect(ctrl.currentBar.chords.single.quality, 'm');
    });

    test('is a no-op on an empty stack', () async {
      final c = await makeContainer();
      final ctrl = c.read(chartProvider.notifier);
      ctrl.undo();
      expect(c.read(chartProvider).sections.single.bars.single.isEmpty, isTrue);
    });
  });

  group('beats', () {
    test('cycle caps at the time signature, not at four', () async {
      final c = await makeContainer();
      final ctrl = c.read(chartProvider.notifier);
      ctrl.setTimeSignature('3/4');
      final chord = ChartChord.degree(1);
      ctrl.insert(chord);
      for (var i = 1; i <= 3; i++) {
        ctrl.cycleBeats(chord.id);
        expect(ctrl.currentBar.chords.single.beats, i);
      }
      ctrl.cycleBeats(chord.id);
      expect(ctrl.currentBar.chords.single.beats, 0, reason: 'wraps at 3 in 3/4');
    });

    test('a bar with no dots reports no explicit beats', () async {
      final c = await makeContainer();
      final ctrl = c.read(chartProvider.notifier);
      ctrl.insert(ChartChord.degree(1));
      ctrl.insert(ChartChord.degree(5));
      expect(ctrl.currentBar.explicitBeats, 0);
    });
  });

  group('degree nudge', () {
    test('wraps 7 → 1 and 1 → 7', () async {
      final c = await makeContainer();
      final ctrl = c.read(chartProvider.notifier);
      final chord = ChartChord.degree(7);
      ctrl.insert(chord);
      ctrl.nudgeDegree(chord.id, 1);
      expect(ctrl.currentBar.chords.single.degree, 1);
      ctrl.nudgeDegree(chord.id, -1);
      expect(ctrl.currentBar.chords.single.degree, 7);
    });

    test('carries the new diatonic default when the old one was untouched',
        () async {
      final c = await makeContainer();
      final ctrl = c.read(chartProvider.notifier);
      final chord = ChartChord.degree(1); // maj
      ctrl.insert(chord);
      ctrl.nudgeDegree(chord.id, 1); // → 2, which is minor
      expect(ctrl.currentBar.chords.single.quality, 'm');
    });

    test('keeps a deliberately chosen quality across a nudge', () async {
      final c = await makeContainer();
      final ctrl = c.read(chartProvider.notifier);
      final chord = ChartChord.degree(1);
      ctrl.insert(chord);
      ctrl.setQuality(chord.id, 'maj7');
      ctrl.nudgeDegree(chord.id, 1);
      expect(ctrl.currentBar.chords.single.degree, 2);
      expect(ctrl.currentBar.chords.single.quality, 'maj7');
    });

    test('leaves repeat tokens alone', () async {
      final c = await makeContainer();
      final ctrl = c.read(chartProvider.notifier);
      final rep = ChartChord.repeat();
      ctrl.insert(rep);
      ctrl.nudgeDegree(rep.id, 1);
      expect(ctrl.currentBar.chords.single.isRepeat, isTrue);
      expect(ctrl.currentBar.chords.single.degree, isNull);
    });
  });

  group('replacing a charted chord', () {
    test('write appends when nothing is aimed at', () async {
      final c = await makeContainer();
      final ctrl = c.read(chartProvider.notifier);
      ctrl.write(ChartChord.degree(1));
      ctrl.write(ChartChord.degree(4));
      expect(ctrl.currentBar.chords.map((e) => e.degree), [1, 4]);
    });

    test('write replaces the aimed chord and stops aiming', () async {
      final c = await makeContainer();
      final ctrl = c.read(chartProvider.notifier);
      final first = ChartChord.degree(1);
      ctrl.insert(first);
      ctrl.insert(ChartChord.degree(5));

      c.read(selectedChordProvider.notifier).state = first.id;
      ctrl.write(ChartChord.degree(4));

      expect(ctrl.currentBar.chords.map((e) => e.degree), [4, 5]);
      expect(c.read(selectedChordProvider), isNull);
    });

    test('the id survives, so it is an edit and not a re-entry', () async {
      final c = await makeContainer();
      final ctrl = c.read(chartProvider.notifier);
      final first = ChartChord.degree(1);
      ctrl.insert(first);
      c.read(selectedChordProvider.notifier).state = first.id;
      ctrl.write(ChartChord.degree(6));
      expect(ctrl.currentBar.chords.single.id, first.id);
    });

    test('beat dots stay with the slot, everything else is replaced',
        () async {
      final c = await makeContainer();
      final ctrl = c.read(chartProvider.notifier);
      final first = ChartChord.degree(1);
      ctrl.insert(first);
      ctrl.cycleBeats(first.id);
      ctrl.cycleBeats(first.id);
      ctrl.setMark(first.id, ChordMark.diamond);

      c.read(selectedChordProvider.notifier).state = first.id;
      ctrl.write(ChartChord.degree(4).copyWith(accidental: 'b'));

      final now = ctrl.currentBar.chords.single;
      expect(now.beats, 2, reason: 'the bar rhythm is not what changed');
      expect(now.degree, 4);
      expect(now.accidental, 'b');
      expect(now.mark, ChordMark.none, reason: 'the mark belonged to the chord');
    });

    test('a stale aim falls back to appending rather than doing nothing',
        () async {
      final c = await makeContainer();
      final ctrl = c.read(chartProvider.notifier);
      final chord = ChartChord.degree(1);
      ctrl.insert(chord);
      c.read(selectedChordProvider.notifier).state = chord.id;
      ctrl.deleteChord(chord.id);

      ctrl.write(ChartChord.degree(5));
      expect(ctrl.currentBar.chords.map((e) => e.degree), [5]);
      expect(c.read(selectedChordProvider), isNull);
    });

    test('replacing a repeat token, and replacing with one', () async {
      final c = await makeContainer();
      final ctrl = c.read(chartProvider.notifier);
      final rep = ChartChord.repeat();
      ctrl.insert(ChartChord.degree(1));
      ctrl.insert(rep);

      c.read(selectedChordProvider.notifier).state = rep.id;
      ctrl.write(ChartChord.degree(4));
      expect(ctrl.currentBar.chords.last.isRepeat, isFalse);
      expect(ctrl.currentBar.chords.last.degree, 4);

      final target = ctrl.currentBar.chords.last;
      c.read(selectedChordProvider.notifier).state = target.id;
      ctrl.write(ChartChord.repeat());
      expect(ctrl.currentBar.chords.last.isRepeat, isTrue);
      expect(ctrl.currentBar.chords.last.degree, isNull);
    });

    test('anything that moves the tail of the chart drops the aim', () async {
      final c = await makeContainer();
      final ctrl = c.read(chartProvider.notifier);
      final chord = ChartChord.degree(1);
      ctrl.insert(chord);

      for (final move in <void Function()>[
        ctrl.closeBar,
        ctrl.newSection,
        ctrl.undo,
      ]) {
        c.read(selectedChordProvider.notifier).state = chord.id;
        move();
        expect(c.read(selectedChordProvider), isNull);
      }
    });
  });

  group('% resolution', () {
    test('points at the previous chord and stays unresolved in storage',
        () async {
      final c = await makeContainer();
      final ctrl = c.read(chartProvider.notifier);
      final first = ChartChord.degree(4);
      ctrl.insert(first);
      ctrl.closeBar();
      ctrl.insert(ChartChord.repeat());

      final bar = ctrl.currentBar;
      final resolved = resolveBar(bar, ctrl.flatChords);
      expect(resolved.single.chord.isRepeat, isTrue);
      expect(resolved.single.source?.degree, 4);
      expect(resolved.single.wholeBarRepeat, isTrue);
    });

    test('editing the earlier chord propagates through the token', () async {
      final c = await makeContainer();
      final ctrl = c.read(chartProvider.notifier);
      final first = ChartChord.degree(4);
      ctrl.insert(first);
      ctrl.closeBar();
      ctrl.insert(ChartChord.repeat());

      ctrl.setQuality(first.id, 'sus4');
      final resolved = resolveBar(ctrl.currentBar, ctrl.flatChords);
      expect(resolved.single.source?.quality, 'sus4');
    });

    test('a leading % with nothing before it resolves to nothing', () async {
      final c = await makeContainer();
      final ctrl = c.read(chartProvider.notifier);
      ctrl.insert(ChartChord.repeat());
      final resolved = resolveBar(ctrl.currentBar, ctrl.flatChords);
      expect(resolved.single.source, isNull);
    });

    test('chained %% both point at the last real chord', () async {
      final c = await makeContainer();
      final ctrl = c.read(chartProvider.notifier);
      final first = ChartChord.degree(6);
      ctrl.insert(first);
      ctrl.insert(ChartChord.repeat());
      ctrl.insert(ChartChord.repeat());
      final resolved = resolveBar(ctrl.currentBar, ctrl.flatChords);
      expect(resolved[1].source?.id, first.id);
      expect(resolved[2].source?.id, first.id);
    });
  });

  group('pad gestures', () {
    test('tap inserts the diatonic default', () {
      expect(chordForGesture(2, null).quality, 'm');
      expect(chordForGesture(5, null).quality, '');
      expect(chordForGesture(7, null).quality, 'dim');
    });

    test('swipe up adds a 7th, minor-aware', () {
      expect(chordForGesture(5, SwipeDir.up).quality, '7');
      expect(chordForGesture(6, SwipeDir.up).quality, 'm7');
      expect(chordForGesture(7, SwipeDir.up).quality, 'm7');
    });

    test('swipe down flips major and minor', () {
      expect(chordForGesture(1, SwipeDir.down).quality, 'm');
      expect(chordForGesture(2, SwipeDir.down).quality, '');
    });

    test('swipes left and right set accidentals', () {
      expect(chordForGesture(3, SwipeDir.left).accidental, 'b');
      expect(chordForGesture(4, SwipeDir.right).accidental, '#');
    });
  });

  group('persistence', () {
    test('round-trips through JSON with ids intact', () async {
      final c = await makeContainer();
      final ctrl = c.read(chartProvider.notifier);
      ctrl.setTitle('Test Song');
      ctrl.setTimeSignature('6/8');
      final chord = ChartChord.degree(4);
      ctrl.insert(chord);
      ctrl.setMark(chord.id, ChordMark.diamond);
      ctrl.closeBar();
      ctrl.insert(ChartChord.repeat());

      final json = jsonEncode(c.read(chartProvider).toJson());
      final back = Chart.fromJson(jsonDecode(json) as Map<String, dynamic>);

      expect(back.title, 'Test Song');
      expect(back.timeSignature, '6/8');
      expect(back.beatsPerBar, 6);
      expect(back.sections.single.bars.first.chords.single.id, chord.id);
      expect(back.sections.single.bars.first.chords.single.mark,
          ChordMark.diamond);
      expect(back.sections.single.bars.last.chords.single.isRepeat, isTrue);
    });

    test('the document carries the fields Firestore will need', () async {
      final c = await makeContainer();
      final json = c.read(chartProvider).toJson();
      expect(json.containsKey('ownerId'), isTrue,
          reason: 'security rules need a field to key on, with no back-fill');
      expect(json['schemaVersion'], kChartSchemaVersion);
      expect(json['updatedAt'], isA<String>());
      expect(json['sections'], isA<List>(),
          reason: 'array of maps of arrays is legal in Firestore; '
              'an array directly inside an array would not be');
    });

    test('clearing the chart keeps its identity in the library', () async {
      final c = await makeContainer();
      final ctrl = c.read(chartProvider.notifier);
      final id = c.read(chartProvider).id;
      ctrl.setTitle('Keeper');
      ctrl.insert(ChartChord.degree(1));
      ctrl.clearAll();

      expect(c.read(chartProvider).id, id,
          reason: 'a new id here would orphan the old document');
      expect(c.read(chartProvider).title, 'Keeper');
      expect(ctrl.flatChords, isEmpty);
    });
  });
}
