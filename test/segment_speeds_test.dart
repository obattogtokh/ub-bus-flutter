import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ub_bus_flutter/core/utils/geo_utils.dart';
import 'package:ub_bus_flutter/data/repositories/preferences_repository.dart';
import 'package:ub_bus_flutter/data/repositories/transit_repository.dart';
import 'package:ub_bus_flutter/domain/entities/bus_route.dart';
import 'package:ub_bus_flutter/domain/entities/bus_stop.dart';
import 'package:ub_bus_flutter/domain/entities/live_bus.dart';
import 'package:ub_bus_flutter/features/tracker/state/tracked_route_state.dart';
import 'package:ub_bus_flutter/features/tracker/state/tracker_controller.dart';

void main() {
  const stops = [
    BusStop(
      stationId: 1,
      name: 'A',
      nameEn: 'A',
      latitude: 47.9,
      longitude: 106.9,
      sequence: 1,
    ),
    BusStop(
      stationId: 2,
      name: 'B',
      nameEn: 'B',
      latitude: 47.901,
      longitude: 106.9,
      sequence: 2,
    ),
    BusStop(
      stationId: 3,
      name: 'C',
      nameEn: 'C',
      latitude: 47.902,
      longitude: 106.9,
      sequence: 3,
    ),
  ];
  final start = DateTime.utc(2026);
  LiveBus fix(int seconds, int seq, int flag) => LiveBus(
    id: '1',
    latitude: 0,
    longitude: 0,
    heading: null,
    stationSeq: seq,
    segmentFlag: flag,
    movementStatus: '',
    direction: 'outbound',
    directionLabel: '',
    currentStop: null,
    nextStop: null,
    updatedAt: start.add(Duration(seconds: seconds)),
  );

  late TrackedRouteState route;
  setUp(() {
    route = TrackedRouteState(
      route: BusRoute(
        routeId: 1,
        name: 'Ч:1',
        nameEn: '',
        stopCount: 3,
        startStation: 'A',
        endStation: 'C',
      ),
      stations: stops,
      directions: GeoUtils.computeRouteDirections(stops),
      color: Colors.amber,
    );
  });
  test('observed segment speed excludes dwell time and expires', () {
    for (final bus in [
      fix(0, 1, 2),
      fix(10, 1, 2),
      fix(15, 1, 3),
      fix(25, 1, 3),
      fix(35, 2, 2),
    ]) {
      route.speeds.observe(route, [bus]);
    }
    expect(
      route.speeds.recent(start.add(const Duration(minutes: 1)))[1],
      closeTo(20, 0.1),
    );
    expect(route.speeds.recent(start.add(const Duration(minutes: 9))), isEmpty);
  });
  test(
    'partial trips, lost updates and skipped stops do not invent speeds',
    () {
      for (final bus in [
        fix(0, 1, 3),
        fix(10, 2, 2),
        fix(15, 2, 3),
        fix(120, 3, 2),
        fix(125, 1, 2),
        fix(130, 1, 3),
        fix(140, 3, 2),
      ]) {
        route.speeds.observe(route, [bus]);
      }
      expect(
        route.speeds.recent(start.add(const Duration(minutes: 3))),
        isEmpty,
      );
    },
  );
  test(
    'traffic toggle works locally, loads tiles only with key, and persists',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = PreferencesRepository();
      final controller = TrackerController(
        transitRepository: TransitRepository(),
        preferencesRepository: prefs,
      );
      addTearDown(controller.dispose);
      await controller.toggleTraffic();
      expect(controller.trafficEnabled, isTrue);
      expect(controller.trafficTileUrl, isNull);
      expect(await prefs.loadTrafficEnabled(), isTrue);
      await controller.setTomTomApiKey('test key');
      expect(controller.trafficTileUrl, contains('key=test+key'));
      await controller.toggleTraffic();
      expect(controller.trafficTileUrl, isNull);
      expect(await prefs.loadTrafficEnabled(), isFalse);
    },
  );
}
