import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../../domain/entities/bus_route.dart';
import '../../domain/entities/bus_stop.dart';
import '../../domain/entities/route_geometry.dart';
import 'geo_utils.dart';

/// Compare opposite carriageways in local metres. The sign of the cross
/// product distinguishes sides even when routing returns one shared centreline.
RouteDirectionFilter? inferRoadSide({
  required LatLng user,
  required double accuracy,
  required List<BusStop> stops,
  required int turnaround,
  RouteGeometry? geometry,
}) {
  if (accuracy <= 0 || accuracy > 25 || stops.length < 3) return null;
  final margin = math.max(4.0, accuracy);
  if (geometry != null && geometry.isRoadSnapped) {
    final out = _project(user, geometry.outbound);
    final back = _project(user, geometry.returnDir);
    if (out != null &&
        back != null &&
        math.min(out.distance, back.distance) <= 65) {
      if (out.distance + margin < back.distance) {
        return RouteDirectionFilter.outbound;
      }
      if (back.distance + margin < out.distance) {
        return RouteDirectionFilter.returnDir;
      }
      if (out.right > margin && back.right < -margin) {
        return RouteDirectionFilter.outbound;
      }
      if (back.right > margin && out.right < -margin) {
        return RouteDirectionFilter.returnDir;
      }
      return null;
    }
  }
  // Without road geometry only trust a clearly closer, directional platform.
  double out = double.infinity, back = double.infinity;
  for (final stop in stops) {
    if (stop.sequence == turnaround) continue;
    final d = GeoUtils.haversineMeters(
      user.latitude,
      user.longitude,
      stop.latitude,
      stop.longitude,
    );
    if (stop.sequence < turnaround) {
      out = math.min(out, d);
    } else {
      back = math.min(back, d);
    }
  }
  if (!out.isFinite ||
      !back.isFinite ||
      math.min(out, back) > 90 ||
      (out - back).abs() <= 2 * margin) {
    return null;
  }
  return out < back
      ? RouteDirectionFilter.outbound
      : RouteDirectionFilter.returnDir;
}

({double distance, double right})? _project(LatLng user, List<LatLng> path) {
  final scale = 111320 * math.cos(user.latitude * math.pi / 180);
  double best = double.infinity, right = 0;
  for (var i = 1; i < path.length; i++) {
    final a = path[i - 1], b = path[i];
    final x = (user.longitude - a.longitude) * scale;
    final y = (user.latitude - a.latitude) * 111320;
    final dx = (b.longitude - a.longitude) * scale;
    final dy = (b.latitude - a.latitude) * 111320;
    final length2 = dx * dx + dy * dy;
    if (length2 < 0.01) continue;
    final t = ((x * dx + y * dy) / length2).clamp(0, 1);
    final ex = x - t * dx, ey = y - t * dy;
    final d2 = ex * ex + ey * ey;
    if (d2 < best) {
      best = d2;
      right = (dy * x - dx * y) / math.sqrt(length2);
    }
  }
  return best.isFinite ? (distance: math.sqrt(best), right: right) : null;
}
