import 'dart:isolate';

import 'package:flutter/services.dart' show rootBundle;

import '../../core/utils/geo_utils.dart';
import '../../core/utils/search_utils.dart';
import '../../domain/entities/bus_route.dart';
import '../../domain/entities/bus_stop.dart';

class _ParsedTransitCatalog {
  final Map<int, BusRoute> routes;
  final Map<int, BusStop> stations;
  final Map<int, List<(int seq, int stationId)>> routeStops;
  final Map<int, Set<int>> stationRoutes;
  final List<BusRoute> sortedRoutes;

  const _ParsedTransitCatalog({
    required this.routes,
    required this.stations,
    required this.routeStops,
    required this.stationRoutes,
    required this.sortedRoutes,
  });
}

/// Loads and indexes the bundled Ulaanbaatar transit CSV catalog off the main UI
/// isolate using [Isolate.run] for zero startup frame drops.
class CsvTransitDataSource {
  Map<int, BusRoute> routes = {};
  Map<int, BusStop> stations = {};
  Map<int, List<(int seq, int stationId)>> routeStops = {};
  Map<int, Set<int>> stationRoutes = {};
  List<BusRoute> _sortedRoutes = const [];

  // Cached resolved station lists & directions per route (avoid recomputing)
  final Map<int, List<BusStop>> _stationsCache = {};
  final Map<int, RouteDirections> _directionsCache = {};

  bool _loaded = false;
  bool get isLoaded => _loaded;

  Future<void> loadFromAssets() async {
    if (_loaded) return;
    final results = await Future.wait([
      rootBundle.loadString('assets/data/ulaanbaatar.csv'),
      rootBundle.loadString('assets/data/line-stops.csv'),
      rootBundle.loadString('assets/data/lines.csv'),
    ]);

    final stationsCsv = results[0];
    final lineStopsCsv = results[1];
    final linesCsv = results[2];

    final parsed = await Isolate.run(
      () => _parseCatalogInIsolate(
        stationsCsv: stationsCsv,
        lineStopsCsv: lineStopsCsv,
        linesCsv: linesCsv,
      ),
    );
    _applyParsed(parsed);
  }

  /// Synchronous entry point for unit tests.
  void loadFromStrings({
    required String stationsCsv,
    required String lineStopsCsv,
    required String linesCsv,
  }) {
    final parsed = _parseCatalogInIsolate(
      stationsCsv: stationsCsv,
      lineStopsCsv: lineStopsCsv,
      linesCsv: linesCsv,
    );
    _applyParsed(parsed);
  }

  void _applyParsed(_ParsedTransitCatalog parsed) {
    routes = parsed.routes;
    stations = parsed.stations;
    routeStops = parsed.routeStops;
    stationRoutes = parsed.stationRoutes;
    _sortedRoutes = parsed.sortedRoutes;
    _stationsCache.clear();
    _directionsCache.clear();
    _loaded = true;
  }

  List<BusRoute> searchRoutes(String query) {
    final raw = query.trim();
    if (raw.isEmpty) return _sortedRoutes;

    final normalized = SearchUtils.normalizeText(raw);
    final compact = normalized.replaceAll(' ', '');
    if (compact.isEmpty) return _sortedRoutes;

    final tokens = normalized
        .split(' ')
        .where((t) => t.isNotEmpty)
        .toList(growable: false);

    final scored = <(int score, int naturalIdx, BusRoute route)>[];
    for (var i = 0; i < _sortedRoutes.length; i++) {
      final route = _sortedRoutes[i];
      final score = route.matchScore(
        rawQuery: raw,
        normalizedQuery: normalized,
        compactQuery: compact,
        tokens: tokens,
      );
      if (score != null) {
        scored.add((score, i, route));
      }
    }

    scored.sort((a, b) {
      final cmp = a.$1.compareTo(b.$1);
      return cmp != 0 ? cmp : a.$2.compareTo(b.$2);
    });
    return scored.map((e) => e.$3).toList(growable: false);
  }

  List<BusStop> getRouteStations(int routeId) {
    return _stationsCache.putIfAbsent(routeId, () {
      final pairs = routeStops[routeId];
      if (pairs == null) return const [];
      final out = <BusStop>[];
      for (final (seq, stopId) in pairs) {
        final st = stations[stopId];
        if (st != null) out.add(st.withSequence(seq));
      }
      return List.unmodifiable(out);
    });
  }

  RouteDirections getRouteDirections(int routeId) {
    return _directionsCache.putIfAbsent(
      routeId,
      () => GeoUtils.computeRouteDirections(getRouteStations(routeId)),
    );
  }

  List<NearbyStopResult> findNearbyStops(
    double lat,
    double lon, {
    double radiusMeters = 600,
    int limit = 15,
  }) {
    if (limit <= 0) return const [];
    // GPS asks for the nearest three even outside the usual search radius.
    // Keep just the best k and prune using latitude, a lower bound on distance.
    final nearest = radiusMeters == double.infinity && limit <= 16;
    // Fast bounding-box pre-filter before trig Haversine
    final latDelta = radiusMeters / 111000.0 + 0.001;
    final lonDelta = radiusMeters / 74000.0 + 0.001;

    final hits = <(double dist, BusStop stop)>[];
    for (final st in stations.values) {
      if ((st.latitude - lat).abs() > latDelta ||
          (st.longitude - lon).abs() > lonDelta) {
        continue;
      }
      if (nearest && hits.length == limit &&
          (st.latitude - lat).abs() * 111000 > hits.last.$1) {
        continue;
      }
      final d = GeoUtils.haversineMeters(lat, lon, st.latitude, st.longitude);
      if (nearest) {
        if (hits.length == limit && d >= hits.last.$1) continue;
        var index = hits.length;
        while (index > 0 && d < hits[index - 1].$1) {
          index--;
        }
        hits.insert(index, (d, st));
        if (hits.length > limit) hits.removeLast();
      } else if (d <= radiusMeters) {
        hits.add((d, st));
      }
    }
    if (!nearest) hits.sort((a, b) => a.$1.compareTo(b.$1));

    final results = <NearbyStopResult>[];
    for (final (dist, st) in hits.take(limit)) {
      final rids = (stationRoutes[st.stationId] ?? const <int>{}).toList()..sort();
      final serving = rids.map((id) => routes[id]).whereType<BusRoute>().toList();
      results.add(
        NearbyStopResult(
          stop: st,
          distanceMeters: dist.round(),
          walkMinutes: (dist / 80.0).round().clamp(1, 99),
          servingRoutes: serving,
        ),
      );
    }
    return results;
  }

  static _ParsedTransitCatalog _parseCatalogInIsolate({
    required String stationsCsv,
    required String lineStopsCsv,
    required String linesCsv,
  }) {
    final routes = <int, BusRoute>{};
    final stations = <int, BusStop>{};
    final routeStops = <int, List<(int seq, int stationId)>>{};
    final stationRoutes = <int, Set<int>>{};

    for (final row in _parseCsvRows(stationsCsv)) {
      if (row.length < 6) continue;
      final code = int.tryParse(row[0].trim());
      final lat = double.tryParse(row[4].trim());
      final lon = double.tryParse(row[5].trim());
      if (code == null || lat == null || lon == null) continue;
      final lineCodes = row[3]
          .split('|')
          .map((e) => int.tryParse(e.trim()))
          .whereType<int>()
          .toList();
      stations[code] = BusStop(
        stationId: code,
        name: row[1].trim(),
        nameEn: row[2].trim(),
        latitude: lat,
        longitude: lon,
        lineCodes: lineCodes,
      );
      if (lineCodes.isNotEmpty) {
        stationRoutes.putIfAbsent(code, () => <int>{}).addAll(lineCodes);
      }
    }

    for (final row in _parseCsvRows(lineStopsCsv)) {
      if (row.length < 3) continue;
      final lineCode = int.tryParse(row[0].trim());
      final stopCode = int.tryParse(row[1].trim());
      final seq = int.tryParse(row[2].trim());
      if (lineCode == null || stopCode == null || seq == null) continue;
      routeStops.putIfAbsent(lineCode, () => []).add((seq, stopCode));
      stationRoutes.putIfAbsent(stopCode, () => <int>{}).add(lineCode);
    }
    for (final list in routeStops.values) {
      list.sort((a, b) => a.$1.compareTo(b.$1));
    }

    for (final row in _parseCsvRows(linesCsv)) {
      if (row.length < 3) continue;
      final code = int.tryParse(row[0].trim());
      if (code == null) continue;
      final pairs = routeStops[code] ?? const [];
      final ordered = <BusStop>[];
      for (final (seq, sid) in pairs) {
        final st = stations[sid];
        if (st != null) ordered.add(st.withSequence(seq));
      }
      final dirs = GeoUtils.computeRouteDirections(ordered);
      final uniqueStopNames = <String>{};
      for (final st in ordered) {
        if (st.name.isNotEmpty) uniqueStopNames.add(st.name);
        if (st.nameEn.isNotEmpty) uniqueStopNames.add(st.nameEn);
      }
      routes[code] = BusRoute(
        routeId: code,
        name: row[1].trim(),
        nameEn: row[2].trim(),
        stopCount: ordered.length,
        startStation: dirs.outbound.from,
        endStation: dirs.outbound.to,
        stopsText: uniqueStopNames.join(' '),
      );
    }

    final sorted = routes.values.toList()
      ..sort((a, b) {
        final p = a.prefixRank.compareTo(b.prefixRank);
        if (p != 0) return p;
        final n = a.numericOrder.compareTo(b.numericOrder);
        if (n != 0) return n;
        return a.codeCompact.compareTo(b.codeCompact);
      });

    return _ParsedTransitCatalog(
      routes: routes,
      stations: stations,
      routeStops: routeStops,
      stationRoutes: stationRoutes,
      sortedRoutes: List.unmodifiable(sorted),
    );
  }

  static List<List<String>> _parseCsvRows(String content) {
    final lines = content.split(RegExp(r'\r?\n'));
    final rows = <List<String>>[];
    for (var i = 1; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) continue;
      rows.add(_splitCsvLine(line));
    }
    return rows;
  }

  static List<String> _splitCsvLine(String line) {
    final out = <String>[];
    final buf = StringBuffer();
    var inQuotes = false;
    for (var i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == '"') {
        if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
          buf.write('"');
          i++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (ch == ',' && !inQuotes) {
        out.add(buf.toString());
        buf.clear();
      } else {
        buf.write(ch);
      }
    }
    out.add(buf.toString());
    return out;
  }
}
