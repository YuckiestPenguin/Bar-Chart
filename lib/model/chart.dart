import 'package:uuid/uuid.dart';

const _uuid = Uuid();

enum ChordMark { none, diamond, push, marcato, optional }

extension ChordMarkGlyph on ChordMark {
  /// Glyph drawn alongside the chord. Empty for [ChordMark.none].
  String get glyph => switch (this) {
        ChordMark.none => '',
        ChordMark.diamond => '◇',
        ChordMark.push => '>',
        ChordMark.marcato => '^',
        ChordMark.optional => '( )',
      };

  String get label => switch (this) {
        ChordMark.none => 'clear',
        ChordMark.diamond => '◇',
        ChordMark.push => '>',
        ChordMark.marcato => '^',
        ChordMark.optional => '( )',
      };
}

/// Diatonic default quality per degree, major-key assumption.
const Map<int, String> kDefaultQuality = {
  1: '',
  2: 'm',
  3: 'm',
  4: '',
  5: '',
  6: 'm',
  7: 'dim',
};

/// Qualities offered on the radial's upper arc, ordered so the most
/// frequently used sit nearest 12 o'clock (see handoff §4.4).
const List<String> kRingQualities = ['sus4', 'maj7', 'm7', '7', '6', '9', 'dim'];

const List<ChordMark> kRingMarks = [
  ChordMark.none,
  ChordMark.diamond,
  ChordMark.push,
  ChordMark.marcato,
  ChordMark.optional,
];

class ChartChord {
  ChartChord({
    String? id,
    this.degree,
    this.isRepeat = false,
    this.accidental = '',
    this.quality = '',
    this.beats = 0,
    this.mark = ChordMark.none,
  }) : id = id ?? _uuid.v4();

  final String id;
  final int? degree; // 1-7, null when isRepeat
  final bool isRepeat; // the % token
  final String accidental; // '', 'b', '#'
  final String quality; // '', 'm', 'dim', '7', 'm7', 'maj7', '6', '9', 'sus4', 'aug'
  final int beats; // 0 = use implicit even split
  final ChordMark mark;

  ChartChord copyWith({
    int? degree,
    bool? isRepeat,
    String? accidental,
    String? quality,
    int? beats,
    ChordMark? mark,
  }) =>
      ChartChord(
        id: id,
        degree: degree ?? this.degree,
        isRepeat: isRepeat ?? this.isRepeat,
        accidental: accidental ?? this.accidental,
        quality: quality ?? this.quality,
        beats: beats ?? this.beats,
        mark: mark ?? this.mark,
      );

  /// Builds the default chord for [degree] — diatonic quality, no accidental.
  factory ChartChord.degree(int degree) =>
      ChartChord(degree: degree, quality: kDefaultQuality[degree] ?? '');

  factory ChartChord.repeat() => ChartChord(isRepeat: true);

  bool get isMinorish => quality == 'm' || quality == 'm7' || quality == 'dim';

  Map<String, dynamic> toJson() => {
        'id': id,
        'degree': degree,
        'isRepeat': isRepeat,
        'accidental': accidental,
        'quality': quality,
        'beats': beats,
        'mark': mark.name,
      };

  factory ChartChord.fromJson(Map<String, dynamic> j) => ChartChord(
        id: j['id'] as String?,
        degree: j['degree'] as int?,
        isRepeat: j['isRepeat'] as bool? ?? false,
        accidental: j['accidental'] as String? ?? '',
        quality: j['quality'] as String? ?? '',
        beats: j['beats'] as int? ?? 0,
        mark: ChordMark.values.firstWhere(
          (m) => m.name == j['mark'],
          orElse: () => ChordMark.none,
        ),
      );
}

class ChartBar {
  ChartBar({String? id, List<ChartChord>? chords})
      : id = id ?? _uuid.v4(),
        chords = List.unmodifiable(chords ?? const []);

  final String id;
  final List<ChartChord> chords;

  ChartBar copyWith({List<ChartChord>? chords}) =>
      ChartBar(id: id, chords: chords ?? this.chords);

  bool get isEmpty => chords.isEmpty;

  /// Sum of explicit beat dots. 0 when every chord uses the implicit split.
  int get explicitBeats => chords.fold(0, (a, c) => a + c.beats);

  Map<String, dynamic> toJson() =>
      {'id': id, 'chords': chords.map((c) => c.toJson()).toList()};

  factory ChartBar.fromJson(Map<String, dynamic> j) => ChartBar(
        id: j['id'] as String?,
        chords: (j['chords'] as List)
            .map((c) => ChartChord.fromJson(c as Map<String, dynamic>))
            .toList(),
      );
}

const List<String> kSectionNames = [
  'Intro',
  'Verse',
  'Chorus',
  'Tag',
  'Bridge',
  'Outro',
  'Turnaround',
  'Solo',
];

class ChartSection {
  ChartSection({String? id, required this.name, List<ChartBar>? bars})
      : id = id ?? _uuid.v4(),
        bars = List.unmodifiable(bars ?? const []);

  final String id;
  final String name;
  final List<ChartBar> bars;

  ChartSection copyWith({String? name, List<ChartBar>? bars}) =>
      ChartSection(id: id, name: name ?? this.name, bars: bars ?? this.bars);

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'bars': bars.map((b) => b.toJson()).toList()};

  factory ChartSection.fromJson(Map<String, dynamic> j) => ChartSection(
        id: j['id'] as String?,
        name: j['name'] as String? ?? 'Verse',
        bars: (j['bars'] as List)
            .map((b) => ChartBar.fromJson(b as Map<String, dynamic>))
            .toList(),
      );

  /// Cheap positional guess — retapping the label is faster than a picker.
  /// Alternating Verse/Chorus is what [sectionLabel] turns into
  /// Verse 1 · Chorus 1 · Verse 2 · Chorus 2.
  static String guessName(int index) {
    if (index == 0) return 'Intro';
    return index.isOdd ? 'Verse' : 'Chorus';
  }
}

/// How a section reads on the chart: its name, plus an ordinal once the same
/// name is used more than once.
///
/// The number is derived from position rather than stored in [ChartSection.name]
/// so it stays honest — delete the first of three verses and the other two
/// become 1 and 2, with nothing to renumber and no gap left behind. It also
/// means a free-text rename gets numbering for free: two sections called
/// "Guitar solo" become "Guitar solo 1" and "Guitar solo 2".
///
/// A name used once is not numbered. A lone "Verse 1" on a chart with no
/// second verse is noise, and it appears the moment the second verse is added.
String sectionLabel(List<ChartSection> sections, int index) {
  final name = sections[index].name;
  var ordinal = 0;
  var total = 0;
  for (var i = 0; i < sections.length; i++) {
    if (sections[i].name != name) continue;
    total++;
    if (i == index) ordinal = total;
  }
  return total < 2 ? name : '$name $ordinal';
}

/// Practical spellings, not theoretical ones: the black keys are written the
/// way a working chart writes them.
const List<String> kKeyNames = [
  'C', 'C♯', 'D', 'E♭', 'E', 'F', 'F♯', 'G', 'A♭', 'A', 'B♭', 'B',
];

/// Bumped when the document shape changes in a way a reader has to know about.
/// Written on every save so a later migration can tell documents apart without
/// having to guess from which fields happen to be present.
const int kChartSchemaVersion = 1;

class Chart {
  Chart({
    String? id,
    this.title = 'Untitled',
    this.artist,
    this.keySemitone,
    this.timeSignature = '4/4',
    this.ownerId,
    this.schemaVersion = kChartSchemaVersion,
    List<ChartSection>? sections,
    DateTime? updatedAt,
  })  : id = id ?? _uuid.v4(),
        sections = List.unmodifiable(sections ?? const []),
        updatedAt = updatedAt ?? DateTime.now();

  final String id;
  final String title;
  final String? artist;
  /// 0 = C … 11 = B. Null means the key was never set — charts get written
  /// before anyone decides what key the singer wants.
  final int? keySemitone;
  final String timeSignature;

  /// Null while the app is single-user and local. It exists now so Firestore
  /// security rules and `where('ownerId', isEqualTo: uid)` have a field to key
  /// on, rather than needing a back-fill over every existing document later.
  final String? ownerId;

  final int schemaVersion;
  final List<ChartSection> sections;

  /// Last write. Orders the library, and is the tiebreaker a last-write-wins
  /// sync needs.
  final DateTime updatedAt;

  Chart copyWith({
    String? title,
    String? artist,
    int? keySemitone,
    bool clearKey = false,
    String? timeSignature,
    String? ownerId,
    List<ChartSection>? sections,
    DateTime? updatedAt,
  }) =>
      Chart(
        id: id,
        title: title ?? this.title,
        artist: artist ?? this.artist,
        keySemitone: clearKey ? null : (keySemitone ?? this.keySemitone),
        timeSignature: timeSignature ?? this.timeSignature,
        ownerId: ownerId ?? this.ownerId,
        schemaVersion: schemaVersion,
        sections: sections ?? this.sections,
        updatedAt: updatedAt ?? DateTime.now(),
      );

  /// How the key reads on the chart. Null renders as a dash, not as "C" —
  /// guessing C would be worse than admitting nothing was set.
  String? get keyName =>
      keySemitone == null ? null : kKeyNames[keySemitone! % 12];

  /// Beats in a measure, derived from the time signature. Drives the beat-dot
  /// cap and the "bar doesn't add up" tint.
  int get beatsPerBar {
    final parts = timeSignature.split('/');
    final top = int.tryParse(parts.first) ?? 4;
    final bottom = parts.length > 1 ? int.tryParse(parts[1]) ?? 4 : 4;
    // 6/8 and 12/8 are felt in 2 and 4, but dots are written per eighth here.
    if (bottom == 8 && top % 3 == 0) return top;
    return top;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'artist': artist,
        'keySemitone': keySemitone,
        'timeSignature': timeSignature,
        'ownerId': ownerId,
        'schemaVersion': schemaVersion,
        'sections': sections.map((s) => s.toJson()).toList(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory Chart.fromJson(Map<String, dynamic> j) => Chart(
        id: j['id'] as String?,
        title: j['title'] as String? ?? 'Untitled',
        artist: j['artist'] as String?,
        keySemitone: j['keySemitone'] as int?,
        timeSignature: j['timeSignature'] as String? ?? '4/4',
        ownerId: j['ownerId'] as String?,
        schemaVersion: j['schemaVersion'] as int? ?? kChartSchemaVersion,
        sections: (j['sections'] as List)
            .map((s) => ChartSection.fromJson(s as Map<String, dynamic>))
            .toList(),
        updatedAt: DateTime.tryParse(j['updatedAt'] as String? ?? ''),
      );
}

/// A resolved chord ready to render. `%` tokens keep their token identity in
/// storage; resolution happens here, at render and export time only.
class ResolvedChord {
  const ResolvedChord(this.chord, this.source, {this.wholeBarRepeat = false});

  /// The token as stored — `%` stays `%`.
  final ChartChord chord;

  /// What the token points at. Same as [chord] unless it is a repeat.
  final ChartChord? source;

  /// True when a `%` is the only token in its bar — drawn as a measure repeat.
  final bool wholeBarRepeat;

  String get text {
    if (chord.isRepeat) return '∓'; // placeholder, painter draws the glyph
    return spell(chord);
  }

  static String spell(ChartChord c) {
    if (c.degree == null) return '%';
    final acc = switch (c.accidental) { 'b' => '♭', '#' => '♯', _ => '' };
    return '$acc${c.degree}${c.quality}';
  }
}
