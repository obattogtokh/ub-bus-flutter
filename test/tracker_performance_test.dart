import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:ub_bus_flutter/core/utils/geo_utils.dart';
import 'package:ub_bus_flutter/features/tracker/widgets/tracker_map_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:ub_bus_flutter/data/datasources/csv_transit_datasource.dart';
import 'package:ub_bus_flutter/data/protocol/ub_payload_decoder.dart';
import 'package:ub_bus_flutter/data/repositories/preferences_repository.dart';
import 'package:ub_bus_flutter/data/repositories/transit_repository.dart';
import 'package:ub_bus_flutter/domain/entities/bus_route.dart';
import 'package:ub_bus_flutter/domain/entities/bus_stop.dart';
import 'package:ub_bus_flutter/domain/entities/live_bus.dart';
import 'package:ub_bus_flutter/domain/entities/route_geometry.dart';
import 'package:ub_bus_flutter/features/tracker/state/tracker_controller.dart';

class _Replay extends TransitRepository {
  _Replay(CsvTransitDataSource csv) : super(csv: csv);
  int offset = 0;
  @override
  Future<RouteGeometry?> getCachedGeometry(int routeId) async => RouteGeometry(
    routeId: routeId,
    source: 'straight_fallback',
    outbound: const [],
    returnDir: const [],
    segments: const {},
    outboundKm: 0,
    returnKm: 0,
  );
  @override
  Future<RouteSchedule?> fetchRouteSchedule(int routeId) async => null;
  @override
  Future<List<LiveBus>> fetchLiveBuses({
    required int routeId,
    required List<BusStop> stations,
    required RouteDirections directions,
    Map<int, List<LatLng>>? segmentGeometries,
    bool forceRefresh = false,
  }) async => UbPayloadCodec.decodeLiveBuses0518(
    body: Uint8List.fromList([
      20,
      for (var i = 0; i < 20; i++) ...[
        1 + (i + (i == 0 ? offset : 0)) % stations.length,
        0,
        2,
        65 + i,
        ...List.filled(7, 0),
      ],
    ]),
    stations: stations,
    directions: directions,
  );
}

void main() {
  final csv = CsvTransitDataSource()
    ..loadFromStrings(
      stationsCsv: File('assets/data/ulaanbaatar.csv').readAsStringSync(),
      lineStopsCsv: File('assets/data/line-stops.csv').readAsStringSync(),
      linesCsv: File('assets/data/lines.csv').readAsStringSync(),
    );
  test('nearest three match a full distance sort', () {
    for (final (lat, lon) in [
      (47.91, 106.91),
      (47.83, 106.65),
      (48.2, 107.4),
      (46.0, 100.0),
    ]) {
      double distance(BusStop s) =>
          GeoUtils.haversineMeters(lat, lon, s.latitude, s.longitude);
      final sorted = csv.stations.values.toList()
        ..sort((a, b) => distance(a).compareTo(distance(b)));
      final nearest = csv.findNearbyStops(
        lat,
        lon,
        radiusMeters: double.infinity,
        limit: 3,
      );
      expect(
        nearest.map((n) => distance(n.stop)),
        sorted.take(3).map(distance),
      );
    }
  });

  testWidgets('animation ticks reuse stationary bus layers', (tester) async {
    final repo = _Replay(csv);
    final ctrl = TrackerController(
      transitRepository: repo,
      preferencesRepository: PreferencesRepository(),
    );
    addTearDown(ctrl.dispose);
    final animation = AnimationController(vsync: tester);
    addTearDown(animation.dispose);
    await ctrl.addRoute(
      csv.searchRoutes('').first,
      persist: false,
      focusCamera: false,
    );
    repo.offset = 2;
    await ctrl.refreshAllActiveRoutes();
    await tester.pumpWidget(
      MaterialApp(
        home: FlutterMap(
          options: MapOptions(
            initialCenter: ctrl.animatedBuses.values.first.to,
            initialZoom: 15,
          ),
          children: [
            AnimatedBusesLayer(
              controller: ctrl,
              busAnimation: animation,
              onBusTap: (_) {},
            ),
          ],
        ),
      ),
    );
    List<MarkerLayer> layers() =>
        tester.widgetList<MarkerLayer>(find.byType(MarkerLayer)).toList();
    final before = layers();
    expect(before, hasLength(2));
    animation.value = .5;
    await tester.pump();
    final after = layers();
    expect(after.first, same(before.first));
    expect(
      after.last.markers.first.point,
      isNot(before.last.markers.first.point),
    );
    await tester.pumpWidget(const SizedBox());
  });

  test('replay twenty routes and local GPS queries without network', () async {
    final repo = _Replay(csv);
    final ctrl = TrackerController(
      transitRepository: repo,
      preferencesRepository: PreferencesRepository(),
    );
    addTearDown(ctrl.dispose);
    for (final route in csv.searchRoutes('').take(20)) {
      await ctrl.addRoute(route, persist: false, focusCamera: false);
    }
    expect(ctrl.animatedBuses.length, 400);
    var hudSignals = 0, statusSignals = 0;
    ctrl.addListener(() => hudSignals++);
    ctrl.statusSignal.addListener(() => statusSignals++);
    var busSignals = 0;
    ctrl.busLayerSignal.addListener(() => busSignals++);
    for (var i = 0; i < 5; i++) {
      await ctrl.refreshAllActiveRoutes();
    }
    final timer = Stopwatch()..start();
    for (var i = 0; i < 100; i++) {
      await ctrl.refreshAllActiveRoutes();
    }
    final refresh = timer.elapsedMicroseconds;
    expect(busSignals, 0);
    expect(hudSignals, 0);
    expect(statusSignals, greaterThan(0));
    timer.reset();
    for (var i = 0; i < 500; i++) {
      csv.findNearbyStops(
        47.91 + i * .00001,
        106.91 + i * .00002,
        radiusMeters: double.infinity,
        limit: 3,
      );
    }
    final gps = timer.elapsedMicroseconds;
    // ignore: avoid_print
    print('100 cycles: $refresh us; 500 nearest queries: $gps us');
    repo.offset = 2;
    await ctrl.refreshAllActiveRoutes();
    expect(busSignals, greaterThan(0));
    expect(
      ctrl.animatedBuses.values.where((a) => a.bus.id == "A"),
      hasLength(20),
    );
    expect(
      ctrl.animatedBuses.values
          .where((a) => a.bus.id == 'A')
          .every((a) => a.bus.stationSeq == 3),
      isTrue,
    );
  });
}
