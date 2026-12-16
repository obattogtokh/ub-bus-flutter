import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../../domain/entities/bus_route.dart';
import '../../domain/entities/bus_stop.dart';

/// Pure geographic & geometric utilities (Haversine, bearings, polyline interpolation).
abstract final class GeoUtils {
  static const double _earthRadiusMeters = 6371000.0;

  static double haversineMeters(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    final p1 = lat1 * math.pi / 180.0;
    final p2 = lat2 * math.pi / 180.0;
    final dp = (lat2 - lat1) * math.pi / 180.0;
    final dl = (lon2 - lon1) * math.pi / 180.0;
    final a = math.sin(dp / 2) * math.sin(dp / 2) +
        math.cos(p1) * math.cos(p2) * math.sin(dl / 2) * math.sin(dl / 2);
    return 2.0 * _earthRadiusMeters * math.asin(math.min(1.0, math.sqrt(a)));
  }

  static int? compassBearing(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    if ((lat2 - lat1).abs() < 1e-7 && (lon2 - lon1).abs() < 1e-7) return null;
    final p1 = lat1 * math.pi / 180.0;
    final p2 = lat2 * math.pi / 180.0;
    final dl = (lon2 - lon1) * math.pi / 180.0;
    final y = math.sin(dl) * math.cos(p2);
    final x = math.cos(p1) * math.sin(p2) -
        math.sin(p1) * math.cos(p2) * math.cos(dl);
    return ((math.atan2(y, x) * 180.0 / math.pi) + 360.0).round() % 360;
  }

  static double shortestAngleTarget(double fromDegrees, double toDegrees) {
    final diff = ((toDegrees - fromDegrees + 540.0) % 360.0) - 180.0;
    return fromDegrees + diff;
  }

  static ({double lat, double lon, int? heading}) interpolateAlongPolyline(
    List<LatLng> points,
    double fraction,
  ) {
    if (points.length == 1) {
      return (lat: points[0].latitude, lon: points[0].longitude, heading: null);
    }
    final clamped = fraction.clamp(0.0, 1.0);
    final lengths = <double>[];
    var total = 0.0;
    for (var i = 0; i < points.length - 1; i++) {
      final d = haversineMeters(
        points[i].latitude,
        points[i].longitude,
        points[i + 1].latitude,
        points[i + 1].longitude,
      );
      lengths.add(d);
      total += d;
    }

    if (total < 1e-3) {
      return (
        lat: points.first.latitude,
        lon: points.first.longitude,
        heading: compassBearing(
          points.first.latitude,
          points.first.longitude,
          points.last.latitude,
          points.last.longitude,
        ),
      );
    }

    final target = total * clamped;
    var acc = 0.0;
    for (var i = 0; i < lengths.length; i++) {
      final d = lengths[i];
      if (acc + d >= target || i == lengths.length - 1) {
        final t = d > 1e-6 ? ((target - acc) / d).clamp(0.0, 1.0) : 0.0;
        final a = points[i];
        final b = points[i + 1];
        return (
          lat: a.latitude + (b.latitude - a.latitude) * t,
          lon: a.longitude + (b.longitude - a.longitude) * t,
          heading: compassBearing(a.latitude, a.longitude, b.latitude, b.longitude),
        );
      }
      acc += d;
    }

    final last = points.last;
    final prev = points[points.length - 2];
    return (
      lat: last.latitude,
      lon: last.longitude,
      heading: compassBearing(prev.latitude, prev.longitude, last.latitude, last.longitude),
    );
  }

  /// Geometrically splits an ordered Ulaanbaatar bus route into Outbound (A -> B)
  /// and Return (B -> A) halves by finding the farthest stop from stop #1.
  static RouteDirections computeRouteDirections(List<BusStop> stations) {
    if (stations.isEmpty) {
      const empty = DirectionHalf(from: '', to: '', startSeq: 0, endSeq: 0, stopCount: 0);
      return const RouteDirections(turnaroundSeq: 0, outbound: empty, returnDir: empty);
    }
    if (stations.length < 3) {
      final first = stations.first;
      final last = stations.last;
      return RouteDirections(
        turnaroundSeq: last.sequence,
        outbound: DirectionHalf(
          from: first.name,
          to: last.name,
          startSeq: first.sequence,
          endSeq: last.sequence,
          stopCount: stations.length,
        ),
        returnDir: DirectionHalf(
          from: last.name,
          to: first.name,
          startSeq: last.sequence,
          endSeq: last.sequence,
          stopCount: 0,
        ),
      );
    }

    final origin = stations.first;
    final lo = math.max(1, (stations.length * 0.15).floor());
    final hi = math.min(
      stations.length - 1,
      math.max(lo + 1, (stations.length * 0.85).floor()),
    );
    var bestIdx = lo;
    var bestDist = -1.0;
    for (var i = lo; i < hi; i++) {
      final d = haversineMeters(
        origin.latitude,
        origin.longitude,
        stations[i].latitude,
        stations[i].longitude,
      );
      if (d > bestDist) {
        bestDist = d;
        bestIdx = i;
      }
    }

    final first = stations.first;
    // Some lines have distinct arrival and boarding platforms at the turn
    // (e.g. Ч:61, sequences 15 and 16). Either can be farther from the origin.
    final farthest = stations[bestIdx];
    var arrival = bestIdx;
    var departure = bestIdx;
    for (final i in [bestIdx - 1, bestIdx + 1]) {
      if (i <= 0 || i >= stations.length - 1) continue;
      final other = stations[i];
      if (other.stationId == farthest.stationId ||
          other.name.isEmpty ||
          other.name != farthest.name) {
        continue;
      }
      final gap = haversineMeters(
        farthest.latitude, farthest.longitude, other.latitude, other.longitude,
      );
      if (gap <= 200) {
        arrival = math.min(bestIdx, i);
        departure = math.max(bestIdx, i);
        break;
      }
    }
    final turn = stations[arrival];
    final back = stations[departure];
    final last = stations.last;

    return RouteDirections(
      turnaroundSeq: turn.sequence,
      outbound: DirectionHalf(
        from: first.name,
        to: turn.name,
        startSeq: first.sequence,
        endSeq: turn.sequence,
        stopCount: arrival + 1,
      ),
      returnDir: DirectionHalf(
        from: back.name,
        to: last.name,
        startSeq: back.sequence,
        endSeq: last.sequence,
        stopCount: stations.length - departure,
      ),
    );
  }

  /// Ramer-Douglas-Peucker polyline simplification (in meters).
  /// Preserves exact road shape while cutting vertex count by ~65%.
  static List<LatLng> simplifyPolyline(
    List<LatLng> points, {
    double toleranceMeters = 5.0,
  }) {
    if (points.length <= 2) return points;
    // Fast planar approximation in meters around Ulaanbaatar (~47.9° N)
    const double metersPerDegLat = 111320.0;
    const double metersPerDegLon = 74600.0; // 111320 * cos(47.9°)

    final keep = List<bool>.filled(points.length, false);
    keep[0] = true;
    keep[points.length - 1] = true;

    final stack = <(int, int)>[(0, points.length - 1)];
    final tolSq = toleranceMeters * toleranceMeters;

    while (stack.isNotEmpty) {
      final (start, end) = stack.removeLast();
      if (end - start <= 1) continue;

      final a = points[start];
      final b = points[end];
      final ax = a.longitude * metersPerDegLon;
      final ay = a.latitude * metersPerDegLat;
      final bx = b.longitude * metersPerDegLon;
      final by = b.latitude * metersPerDegLat;
      final dx = bx - ax;
      final dy = by - ay;
      final lenSq = dx * dx + dy * dy;

      var maxDistSq = -1.0;
      var maxIdx = start;

      for (var i = start + 1; i < end; i++) {
        final p = points[i];
        final px = p.longitude * metersPerDegLon;
        final py = p.latitude * metersPerDegLat;

        double distSq;
        if (lenSq < 1e-6) {
          final ex = px - ax;
          final ey = py - ay;
          distSq = ex * ex + ey * ey;
        } else {
          final t = (((px - ax) * dx + (py - ay) * dy) / lenSq).clamp(0.0, 1.0);
          final projX = ax + t * dx;
          final projY = ay + t * dy;
          final ex = px - projX;
          final ey = py - projY;
          distSq = ex * ex + ey * ey;
        }

        if (distSq > maxDistSq) {
          maxDistSq = distSq;
          maxIdx = i;
        }
      }

      if (maxDistSq > tolSq) {
        keep[maxIdx] = true;
        stack.add((start, maxIdx));
        stack.add((maxIdx, end));
      }
    }

    final result = <LatLng>[];
    for (var i = 0; i < points.length; i++) {
      if (keep[i]) result.add(points[i]);
    }
    return result;
  }
}
