import '../../../core/utils/geo_utils.dart';
import '../../../domain/entities/live_bus.dart';
import 'tracked_route_state.dart';

/// Only time trips from an observed departure to the next observed arrival.
/// Interpolated map coordinates are not GPS fixes and cannot measure speed.
class SegmentSpeeds {
  final _previous = <String, LiveBus>{};
  final _departures = <String, LiveBus>{};
  final _samples = <int, ({DateTime time, double kmh})>{};

  Map<int, double> recent(DateTime now) => {
    for (final entry in _samples.entries)
      if (now.difference(entry.value.time) < const Duration(minutes: 8))
        entry.key: entry.value.kmh,
  };

  void observe(TrackedRouteState route, List<LiveBus> buses) {
    final ids = buses.map((b) => b.id).toSet();
    _previous.removeWhere((id, _) => !ids.contains(id));
    _departures.removeWhere((id, _) => !ids.contains(id));
    for (final bus in buses) {
      final prev = _previous[bus.id];
      _previous[bus.id] = bus;
      if (prev == null ||
          bus.updatedAt.difference(prev.updatedAt).inSeconds > 15) {
        _departures.remove(bus.id);
        continue;
      }
      if (bus.segmentFlag == 3 &&
          prev.segmentFlag == 2 &&
          prev.stationSeq == bus.stationSeq) {
        _departures[bus.id] = bus;
      } else if (bus.segmentFlag == 2) {
        final start = _departures.remove(bus.id);
        if (start == null || bus.stationSeq != start.stationSeq + 1) continue;
        final elapsed = bus.updatedAt.difference(start.updatedAt).inSeconds;
        if (elapsed < 10 || elapsed > 900) continue;
        final path =
            route.geometry?.segments[start.stationSeq] ??
            route.stations
                .where(
                  (s) =>
                      s.sequence == start.stationSeq ||
                      s.sequence == bus.stationSeq,
                )
                .map((s) => s.latLng)
                .toList();
        var metres = 0.0;
        for (var i = 1; i < path.length; i++) {
          final a = path[i - 1], b = path[i];
          metres += GeoUtils.haversineMeters(
            a.latitude,
            a.longitude,
            b.latitude,
            b.longitude,
          );
        }
        final speed = metres * 3.6 / elapsed;
        if (metres >= 60 && speed <= 85) {
          _samples[start.stationSeq] = (time: bus.updatedAt, kmh: speed);
        }
      }
    }
  }
}
