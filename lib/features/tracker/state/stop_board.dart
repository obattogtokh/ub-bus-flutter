import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/utils/geo_utils.dart';
import '../../../data/repositories/transit_repository.dart';
import '../../../domain/entities/bus_route.dart';
import '../../../domain/entities/bus_stop.dart';
import '../../../domain/entities/live_bus.dart';
import '../../../domain/entities/route_geometry.dart';
import 'tracked_route_state.dart';

class StopArrival {
  final LiveBus bus;
  final BusRoute route;
  final int seconds;
  final double distance;
  final int stops;
  final String destination;
  final bool atStop;
  final bool awaitingDeparture;
  const StopArrival(
    this.bus,
    this.route,
    this.seconds,
    this.distance,
    this.stops,
    this.destination,
    this.atStop,
    this.awaitingDeparture,
  );

  String get key => '${route.routeId}:${bus.id}';
  String get eta => atStop
      ? 'Буудал дээр'
      : awaitingDeparture
      ? 'Эцэст байна'
      : seconds < 60
      ? '<1 мин'
      : '~${(seconds / 60).ceil()} мин';
  String get distanceText => distance < 1000
      ? '${distance.round()} м'
      : '${(distance / 1000).toStringAsFixed(1)} км';

  /// Walk forward through a single trip, never assuming a bus will turn around.
  /// For a shared turn stop only a departure or a stationary bus starts the return.
  static List<StopArrival> estimate({
    required int stationId,
    required BusRoute route,
    required List<BusStop> stops,
    required RouteDirections directions,
    required List<LiveBus> buses,
    RouteGeometry? geometry,
    Map<int, double> speeds = const {},
  }) {
    final targets = stops.where((s) => s.stationId == stationId);
    final turn = directions.turnaroundSeq;
    final result = <StopArrival>[];
    for (final bus in buses) {
      if (bus.segmentFlag < 1 || bus.segmentFlag > 3) continue;
      final index = stops.indexWhere((s) => s.sequence == bus.stationSeq);
      if (index < 0) continue;
      for (final target in targets) {
        final seq = target.sequence;
        if (seq < bus.stationSeq ||
            (seq == bus.stationSeq && bus.segmentFlag == 3)) {
          continue;
        }
        if (seq > turn &&
            (bus.stationSeq < directions.returnDir.startSeq ||
                (bus.stationSeq == turn && bus.segmentFlag == 1))) {
          continue;
        }
        final atStop = seq == bus.stationSeq && bus.segmentFlag == 2;
        final destination = seq > turn
            ? directions.returnDir.to
            : directions.outbound.to;
        final remaining = seq - bus.stationSeq;
        double seconds = 0;
        // Use recent segment measurements where available. Otherwise assume
        // 18 km/h in motion and 20 s per intermediate stop.
        void addSegment(int i, double portion) {
          final from = stops[i];
          final path =
              geometry?.segments[from.sequence] ??
              [from.latLng, stops[i + 1].latLng];
          for (var j = 1; j < path.length; j++) {
            seconds +=
                _metres(path[j - 1], path[j]) *
                portion *
                3.6 /
                (speeds[from.sequence] ?? 18);
          }
        }

        if (bus.segmentFlag == 1) {
          if (index > 0) {
            addSegment(index - 1, .2);
          } else {
            seconds += 20;
          }
          if (remaining > 0) seconds += 20;
        }
        for (
          var i = index;
          i + 1 < stops.length && stops[i].sequence < seq;
          i++
        ) {
          addSegment(i, i == index && bus.segmentFlag == 3 ? .45 : 1);
          if (i != index) seconds += 20;
        }
        result.add(
          StopArrival(
            bus,
            route,
            seconds.ceil(),
            _metres(bus.latLng, target.latLng),
            remaining,
            destination,
            atStop,
            !atStop &&
                bus.segmentFlag == 2 &&
                directions.isTerminus(bus.stationSeq),
          ),
        );
        break;
      }
    }
    return result;
  }

  static double _metres(LatLng a, LatLng b) => GeoUtils.haversineMeters(
    a.latitude,
    a.longitude,
    b.latitude,
    b.longitude,
  );
}

/// Independent, short-lived view of all routes serving one platform. The
/// user's active routes, template and direction choices are left untouched.
class StopBoard extends ChangeNotifier {
  StopBoard(this.stop, this._repo, this._active)
    : routes = _repo.routesAt(stop.stationId);
  final BusStop stop;
  final TransitRepository _repo;
  final Map<int, TrackedRouteState> _active;
  final List<BusRoute> routes;
  final _byRoute = <int, List<StopArrival>>{};
  final _failed = <int>{};
  int get failures => _failed.length;
  bool busy = false;
  bool nearest = false;
  List<StopArrival> arrivals = const [];
  Timer? _timer;
  bool _paused = false, _disposed = false;
  int _generation = 0;
  void sortByDistance(bool value) {
    nearest = value;
    _publish();
  }

  void _publish() {
    arrivals = _byRoute.values.expand((list) => list).toList()
      ..sort((a, b) {
        if (a.atStop != b.atStop) return a.atStop ? -1 : 1;
        if (!nearest && a.awaitingDeparture != b.awaitingDeparture) {
          return a.awaitingDeparture ? 1 : -1;
        }
        final first = nearest
            ? a.distance.compareTo(b.distance)
            : a.seconds.compareTo(b.seconds);
        return first != 0 ? first : a.key.compareTo(b.key);
      });
    notifyListeners();
  }

  void pause(bool paused) {
    if (_paused == paused) return;
    _paused = paused;
    _generation++;
    _timer?.cancel();
    busy = false;
    if (!paused) {
      _byRoute.clear();
      _publish();
      refresh();
    }
  }

  Future<void> refresh() async {
    if (_disposed || _paused || busy) return;
    _timer?.cancel();
    final generation = ++_generation;
    busy = true;
    notifyListeners();
    var consecutiveFailures = 0;
    // TCP requests are serialized. Do not queue the entire station at once.
    for (final route in routes) {
      final id = route.routeId;
      final active = _active[id];
      final stops = _repo.getRouteStations(id);
      final directions = _repo.getRouteDirections(id);
      try {
        final geometry = active?.geometry ?? await _repo.getCachedGeometry(id);
        if (generation != _generation) return;
        final buses = await _repo.fetchLiveBuses(
          routeId: id,
          stations: stops,
          directions: directions,
          segmentGeometries: geometry?.segments,
        );
        if (generation != _generation) return;
        _byRoute[id] = StopArrival.estimate(
          stationId: stop.stationId,
          route: route,
          stops: stops,
          directions: directions,
          buses: buses,
          geometry: geometry,
          speeds: active?.speeds.recent(DateTime.now()) ?? const {},
        );
        _failed.remove(id);
        consecutiveFailures = 0;
      } catch (_) {
        if (generation != _generation) return;
        _byRoute.remove(id);
        _failed.add(id);
        if (++consecutiveFailures >= 2) {
          for (final rest in routes.skipWhile((r) => r != route)) {
            _byRoute.remove(rest.routeId);
            _failed.add(rest.routeId);
          }
          break;
        }
      }
      _publish();
      if (generation != _generation) return;
    }
    busy = false;
    _publish();
    if (routes.isNotEmpty && generation == _generation) {
      _timer = Timer(const Duration(seconds: 10), refresh);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _timer?.cancel();
    super.dispose();
  }
}
