import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../model/chart.dart';
import 'chart_repository.dart';

/// One `SharedPreferences` entry per chart, keyed like a document collection so
/// the shape carries over to Firestore unchanged.
class LocalChartRepository implements ChartRepository {
  LocalChartRepository(this._prefs);

  final SharedPreferences _prefs;

  static const docPrefix = 'nns.chart.';
  static const lastOpenedKey = 'nns.lastOpenedId';

  /// The single-chart key this app used before it had a library.
  static const legacyKey = 'nns.chart.v1';

  final _controller = StreamController<List<ChartSummary>>.broadcast();

  /// Parsed charts, held in memory. A library is tens to hundreds of songs of
  /// a few KB each, so keeping them resident costs nothing and removes the
  /// index-drift bug class entirely — the list is always derived from the
  /// documents, never from a second record that can disagree with them.
  final Map<String, Chart> _charts = {};

  @override
  Future<void> warmUp() async {
    _charts.clear();
    for (final key in _prefs.getKeys()) {
      if (!key.startsWith(docPrefix) || key == legacyKey) continue;
      final chart = _decode(_prefs.getString(key));
      if (chart != null) _charts[chart.id] = chart;
    }
    await _migrateLegacyChart();
    _emit();
  }

  /// Imports the pre-library single chart, if one is there. Deliberately not a
  /// silent drop: someone may have a real song saved under it.
  Future<void> _migrateLegacyChart() async {
    final raw = _prefs.getString(legacyKey);
    if (raw == null) return;
    final chart = _decode(raw);
    if (chart != null && !_charts.containsKey(chart.id)) {
      _charts[chart.id] = chart;
      await _write(chart);
      await setLastOpenedId(chart.id);
    }
    await _prefs.remove(legacyKey);
  }

  Chart? _decode(String? raw) {
    if (raw == null) return null;
    try {
      return Chart.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (e) {
      // A single unreadable document must not take the whole library down.
      debugPrint('nns: skipping unreadable chart: $e');
      return null;
    }
  }

  Future<void> _write(Chart c) =>
      _prefs.setString('$docPrefix${c.id}', jsonEncode(c.toJson()));

  List<ChartSummary> _summaries() {
    final out = _charts.values.map(ChartSummary.of).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return List.unmodifiable(out);
  }

  void _emit() {
    if (!_controller.isClosed) _controller.add(_summaries());
  }

  @override
  Stream<List<ChartSummary>> watchCharts() async* {
    yield _summaries();
    yield* _controller.stream;
  }

  @override
  Future<List<ChartSummary>> listCharts() async => _summaries();

  @override
  Future<Chart?> load(String id) async => _charts[id];

  @override
  Future<void> save(Chart chart) async {
    _charts[chart.id] = chart;
    await _write(chart);
    _emit();
  }

  @override
  Future<void> delete(String id) async {
    _charts.remove(id);
    await _prefs.remove('$docPrefix$id');
    if (await lastOpenedId() == id) await setLastOpenedId(null);
    _emit();
  }

  @override
  Future<String?> lastOpenedId() async {
    final id = _prefs.getString(lastOpenedKey);
    // Never hand back a pointer to a chart that is gone.
    return _charts.containsKey(id) ? id : null;
  }

  @override
  Future<void> setLastOpenedId(String? id) async {
    if (id == null) {
      await _prefs.remove(lastOpenedKey);
    } else {
      await _prefs.setString(lastOpenedKey, id);
    }
  }

  @override
  Future<void> dispose() => _controller.close();
}
