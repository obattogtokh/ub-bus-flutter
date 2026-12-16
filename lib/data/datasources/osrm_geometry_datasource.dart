import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/constants/transit_constants.dart';
import '../../core/utils/geo_utils.dart';
import '../../domain/entities/bus_route.dart';
import '../../domain/entities/bus_stop.dart';
import '../../domain/entities/route_geometry.dart';

/// Fetches road-following OSRM polylines off the main isolate, applies
/// Douglas-Peucker simplification (5m tolerance -> ~65% fewer GPU vertices),
/// and caches persistently on-device.
class OsrmGeometryDataSource {
  static const int _maxWaypoints = 60;
  static const String _cacheSchemaVersion = 'v3';

  final Map<int, RouteGeometry> _memCache = {};

  Future<File> _cacheFile(int routeId) async {
    final dir = await getApplicationDocumentsDirectory();
    final cacheDir = Directory('${dir.path}/geometry_cache_$_cacheSchemaVersion');
    if (!await cacheDir.exists()) {
      await cacheDir.create(recursive: true);
    }
    return File('${cacheDir.path}/$routeId.json');
  }

  Future<RouteGeometry?> getCached(int routeId) async {
    final mem = _memCache[routeId];
    if (mem != null) return mem;
    try {
      final file = await _cacheFile(routeId);
      if (await file.exists()) {
        final content = await file.readAsString();
        final geom = await Isolate.run(() => _decodeCachedJson(routeId, content));
        _memCache[routeId] = geom;
        return geom;
      }
    } catch (_) {}
    return null;
  }

  Future<RouteGeometry> getOrFetch({
    required int routeId,
    required List<BusStop> stations,
    required RouteDirections directions,
  }) async {
    final existing = await getCached(routeId);
    if (existing != null) return existing;

    final tSeq = directions.turnaroundSeq;
    final outStops = stations.where((s) => s.sequence <= tSeq).toList();
    final retStops = stations
        .where((s) => s.sequence >= directions.returnDir.startSeq)
        .toList();

    try {
      // Fetch both halves concurrently!
      final results = await Future.wait([
        _fetchOsrmHalf(outStops),
        _fetchOsrmHalf(retStops),
      ]);
      final outRes = results[0];
      final retRes = results[1];

      final mergedSegments = <int, List<LatLng>>{}
        ..addAll(outRes.segments)
        ..addAll(retRes.segments);

      final geom = RouteGeometry(
        routeId: routeId,
        source: 'osrm',
        outbound: GeoUtils.simplifyPolyline(outRes.polyline, toleranceMeters: 5.0),
        returnDir: GeoUtils.simplifyPolyline(retRes.polyline, toleranceMeters: 5.0),
        segments: mergedSegments,
        outboundKm: double.parse((outRes.distanceMeters / 1000.0).toStringAsFixed(2)),
        returnKm: double.parse((retRes.distanceMeters / 1000.0).toStringAsFixed(2)),
      );
      _memCache[routeId] = geom;

      // Persist asynchronously without blocking UI
      _persistAsync(routeId, geom);
      return geom;
    } catch (_) {
      return RouteGeometry(
        routeId: routeId,
        source: 'straight_fallback',
        outbound: outStops.map((s) => s.latLng).toList(),
        returnDir: retStops.map((s) => s.latLng).toList(),
        segments: const {},
        outboundKm: 0,
        returnKm: 0,
      );
    }
  }

  Future<void> _persistAsync(int routeId, RouteGeometry geom) async {
    try {
      final file = await _cacheFile(routeId);
      final encoded = await Isolate.run(() => _encodeCacheJson(geom));
      await file.writeAsString(encoded);
    } catch (_) {}
  }

  Future<({List<LatLng> polyline, Map<int, List<LatLng>> segments, double distanceMeters})>
      _fetchOsrmHalf(List<BusStop> stops) async {
    if (stops.length < 2) {
      return (
        polyline: stops.map((s) => s.latLng).toList(),
        segments: <int, List<LatLng>>{},
        distanceMeters: 0.0,
      );
    }

    final fullPts = <LatLng>[];
    final segments = <int, List<LatLng>>{};
    var totalDist = 0.0;

    var start = 0;
    while (start < stops.length - 1) {
      final end = (start + _maxWaypoints).clamp(0, stops.length);
      final chunk = stops.sublist(start, end);
      final coordStr = chunk
          .map((s) => '${s.longitude.toStringAsFixed(6)},${s.latitude.toStringAsFixed(6)}')
          .join(';');
      final uri = Uri.parse(
        '${TransitConstants.osrmDrivingBaseUrl}/$coordStr'
        '?overview=full&geometries=geojson&steps=true&continue_straight=true',
      );

      final resp = await http.get(
        uri,
        headers: const {'User-Agent': 'UBBusFlutterPersonal/1.0'},
      ).timeout(const Duration(seconds: 10));

      if (resp.statusCode != 200) {
        throw HttpException('OSRM HTTP ${resp.statusCode}');
      }

      final rawBody = resp.body;
      final chunkSeqs = chunk.map((s) => s.sequence).toList();
      final chunkFallbacks = chunk.map((s) => (s.latitude, s.longitude)).toList();

      final parsed = await Isolate.run(
        () => _parseOsrmChunkInIsolate(rawBody, chunkSeqs, chunkFallbacks),
      );

      totalDist += parsed.distance;
      fullPts.addAll(parsed.polyline);
      segments.addAll(parsed.segments);

      if (end >= stops.length) break;
      start = end - 1;
    }

    return (
      polyline: _dedupe(fullPts),
      segments: segments,
      distanceMeters: totalDist,
    );
  }

  static ({List<LatLng> polyline, Map<int, List<LatLng>> segments, double distance})
      _parseOsrmChunkInIsolate(
    String rawBody,
    List<int> chunkSeqs,
    List<(double, double)> chunkFallbacks,
  ) {
    final data = jsonDecode(rawBody) as Map<String, dynamic>;
    if (data['code'] != 'Ok' || (data['routes'] as List?)?.isEmpty != false) {
      throw const FormatException('OSRM non-Ok response');
    }

    final route = (data['routes'] as List).first as Map<String, dynamic>;
    final dist = (route['distance'] as num? ?? 0).toDouble();

    final segments = <int, List<LatLng>>{};
    final legs = (route['legs'] as List?) ?? const [];
    for (var i = 0; i < legs.length && i < chunkSeqs.length - 1; i++) {
      final leg = legs[i] as Map<String, dynamic>;
      final legPts = <LatLng>[];
      for (final step in (leg['steps'] as List?) ?? const []) {
        final coords = ((step as Map)['geometry']?['coordinates'] as List?) ?? const [];
        for (final c in coords) {
          final pair = c as List;
          legPts.add(LatLng((pair[1] as num).toDouble(), (pair[0] as num).toDouble()));
        }
      }
      final deduped = _dedupe(legPts);
      segments[chunkSeqs[i]] = deduped.length >= 2
          ? GeoUtils.simplifyPolyline(deduped, toleranceMeters: 5.0)
          : [
              LatLng(chunkFallbacks[i].$1, chunkFallbacks[i].$2),
              LatLng(chunkFallbacks[i + 1].$1, chunkFallbacks[i + 1].$2),
            ];
    }

    final geomCoords = (route['geometry']?['coordinates'] as List?) ?? const [];
    final poly = <LatLng>[
      for (final c in geomCoords)
        LatLng(((c as List)[1] as num).toDouble(), (c[0] as num).toDouble()),
    ];

    return (polyline: poly, segments: segments, distance: dist);
  }

  static List<LatLng> _dedupe(List<LatLng> pts) {
    final out = <LatLng>[];
    for (final p in pts) {
      if (out.isEmpty ||
          (out.last.latitude - p.latitude).abs() > 1e-6 ||
          (out.last.longitude - p.longitude).abs() > 1e-6) {
        out.add(p);
      }
    }
    return out;
  }

  static String _encodeCacheJson(RouteGeometry g) => jsonEncode({
        'source': g.source,
        'outbound': g.outbound.map((p) => [p.latitude, p.longitude]).toList(),
        'return': g.returnDir.map((p) => [p.latitude, p.longitude]).toList(),
        'segments': g.segments.map(
          (k, v) => MapEntry(k.toString(), v.map((p) => [p.latitude, p.longitude]).toList()),
        ),
        'outbound_km': g.outboundKm,
        'return_km': g.returnKm,
      });

  static RouteGeometry _decodeCachedJson(int routeId, String content) {
    final m = jsonDecode(content) as Map<String, dynamic>;
    List<LatLng> parsePts(dynamic list) => ((list as List?) ?? const [])
        .map((e) => LatLng(((e as List)[0] as num).toDouble(), (e[1] as num).toDouble()))
        .toList();

    final segRaw = (m['segments'] as Map?) ?? const {};
    final segs = <int, List<LatLng>>{};
    for (final entry in segRaw.entries) {
      final k = int.tryParse(entry.key.toString());
      if (k != null) segs[k] = parsePts(entry.value);
    }

    return RouteGeometry(
      routeId: routeId,
      source: (m['source'] as String?) ?? 'osrm',
      outbound: parsePts(m['outbound']),
      returnDir: parsePts(m['return']),
      segments: segs,
      outboundKm: (m['outbound_km'] as num? ?? 0).toDouble(),
      returnKm: (m['return_km'] as num? ?? 0).toDouble(),
    );
  }
}
