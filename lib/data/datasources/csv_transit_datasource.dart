import 'package:flutter/services.dart' show rootBundle;

import '../../core/utils/geo_utils.dart';
import '../../domain/entities/bus_route.dart';
import '../../domain/entities/bus_stop.dart';

/// Loads and indexes the bundled Ulaanbaatar transit CSV catalog (`iebb/card-stations`).
class CsvTransitDataSource {
  final Map<int, BusRoute> routes = {};
  final Map<int, BusStop> stations = {};
  final Map<int, List<(int seq, int stationId)>> routeStops = {};
  final Map<int, Set<int>> stationRoutes = {};

  bool _loaded = false;
  bool get isLoaded => _loaded;

  Future<void> loadFromAssets() async {
    if (_loaded) return;
    final results = await Future.wait([
      rootBundle.loadString('assets/data/ulaanbaatar.csv'),
      rootBundle.loadString('assets/data/line-stops.csv'),
      rootBundle.loadString('assets/data/lines.csv'),
    ]);
    loadFromStrings(
      stationsCsv: results[0],
      lineStopsCsv: results[1],
      linesCsv: results[2],
    );
  }

  void loadFromStrings({
    required String stationsCsv,
    required String lineStopsCsv,
    required String linesCsv,
  }) {
    routes.clear();
    stations.clear();
    routeStops.clear();
    stationRoutes.clear();

    // 1. Stations: code,name,name_en,line_code,latitude,longitude,data_source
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

    // 2. Line stops: line_code,code,sequence,data_source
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

    // 3. Lines: code,name,name_en,data_source
    for (final row in _parseCsvRows(linesCsv)) {
      if (row.length < 3) continue;
      final code = int.tryParse(row[0].trim());
      if (code == null) continue;
      final ordered = getRouteStations(code);
      final dirs = GeoUtils.computeRouteDirections(ordered);
      routes[code] = BusRoute(
        routeId: code,
        name: row[1].trim(),
        nameEn: row[2].trim(),
        stopCount: ordered.length,
        startStation: dirs.outbound.from,
        endStation: dirs.outbound.to,
      );
    }

    _loaded = true;
  }

  List<BusRoute> searchRoutes(String query) {
    final q = query.trim().toLowerCase();
    final list = routes.values.where((r) {
      if (q.isEmpty) return true;
      return r.routeId.toString().contains(q) ||
          r.name.toLowerCase().contains(q) ||
          r.nameEn.toLowerCase().contains(q) ||
          r.startStation.toLowerCase().contains(q) ||
          r.endStation.toLowerCase().contains(q);
    }).toList();
    list.sort((a, b) => a.routeId.compareTo(b.routeId));
    return list;
  }

  List<BusStop> getRouteStations(int routeId) {
    final pairs = routeStops[routeId];
    if (pairs == null) return const [];
    final out = <BusStop>[];
    for (final (seq, stopId) in pairs) {
      final st = stations[stopId];
      if (st != null) out.add(st.withSequence(seq));
    }
    return out;
  }

  RouteDirections getRouteDirections(int routeId) =>
      GeoUtils.computeRouteDirections(getRouteStations(routeId));

  List<NearbyStopResult> findNearbyStops(
    double lat,
    double lon, {
    double radiusMeters = 600,
    int limit = 15,
  }) {
    final hits = <(double dist, BusStop stop)>[];
    for (final st in stations.values) {
      if (st.latitude == 0 || st.longitude == 0) continue;
      final d = GeoUtils.haversineMeters(lat, lon, st.latitude, st.longitude);
      if (d <= radiusMeters) {
        hits.add((d, st));
      }
    }
    hits.sort((a, b) => a.$1.compareTo(b.$1));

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
