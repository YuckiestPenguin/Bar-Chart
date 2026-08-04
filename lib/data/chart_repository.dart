import '../model/chart.dart';

/// What the library list needs to draw a row, without deserializing a whole
/// chart. Against Firestore this is a projection of the same document; there
/// is deliberately no separate index collection to drift out of sync.
class ChartSummary {
  const ChartSummary({
    required this.id,
    required this.title,
    required this.artist,
    required this.keySemitone,
    required this.timeSignature,
    required this.barCount,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String? artist;
  final int? keySemitone;
  final String timeSignature;
  final int barCount;
  final DateTime updatedAt;

  String? get keyName =>
      keySemitone == null ? null : kKeyNames[keySemitone! % 12];

  /// True for a chart that has been opened but never written into — the row
  /// the library shows right after "New chart".
  bool get isEmpty => barCount == 0;

  factory ChartSummary.of(Chart c) => ChartSummary(
        id: c.id,
        title: c.title,
        artist: c.artist,
        keySemitone: c.keySemitone,
        timeSignature: c.timeSignature,
        barCount: c.sections
            .fold(0, (n, s) => n + s.bars.where((b) => b.chords.isNotEmpty).length),
        updatedAt: c.updatedAt,
      );
}

/// Storage for the chart library.
///
/// The interface is deliberately async and stream-shaped even though the only
/// implementation today is local and instantaneous, because the next one is
/// Firestore:
///
/// - [watchCharts] maps onto `collection.snapshots()`. The library screen
///   already rebuilds from a stream, so live updates across devices need no UI
///   change at all.
/// - [load], [save] and [delete] map onto `doc(id).get()/set()/delete()`.
///   `Chart.id` is the document id — every model object has carried an id from
///   the start, so nothing has to be re-keyed.
/// - [save] is called on a debounce by the controller, not on every keystroke.
///   Locally that is a nicety; against a billed, rate-limited backend it is the
///   difference between one write per chord and one write per pause.
///
/// The document shape (`Chart.toJson`) is already Firestore-legal. Firestore
/// forbids an array directly inside an array, and this nests
/// array → map → array → map → array → map, which is allowed. `ownerId` exists
/// so security rules and `where('ownerId', isEqualTo: uid)` have a field to
/// work with, and `schemaVersion` so a later migration can tell documents
/// apart. Both are written now, while there is nothing to back-fill.
abstract class ChartRepository {
  /// Anything the backend needs before first use — reading the local store,
  /// or for Firestore, enabling offline persistence and awaiting auth.
  Future<void> warmUp();

  /// Newest first.
  Stream<List<ChartSummary>> watchCharts();

  Future<List<ChartSummary>> listCharts();

  Future<Chart?> load(String id);

  Future<void> save(Chart chart);

  Future<void> delete(String id);

  /// The chart to reopen on launch. Null on a fresh install.
  Future<String?> lastOpenedId();

  Future<void> setLastOpenedId(String? id);

  /// Releases the stream controller. A Firestore implementation cancels its
  /// snapshot subscriptions here.
  Future<void> dispose();
}
