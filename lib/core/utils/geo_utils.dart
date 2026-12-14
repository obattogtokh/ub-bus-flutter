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
    final turn = stations[bestIdx];
    final last = stations.last;

    return RouteDirections(
      turnaroundSeq: turn.sequence,
      outbound: DirectionHalf(
        from: first.name,
        to: turn.name,
        startSeq: first.sequence,
        endSeq: turn.sequence,
        stopCount: bestIdx + 1,
      ),
      returnDir: DirectionHalf(
        from: turn.name,
        to: last.name,
        startSeq: turn.sequence,
        endSeq: last.sequence,
        stopCount: stations.length - bestIdx,
      ),
    );
  }
}
