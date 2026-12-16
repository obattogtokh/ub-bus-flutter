import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:ub_bus_flutter/core/utils/road_side.dart';
import 'package:ub_bus_flutter/data/datasources/csv_transit_datasource.dart';
import 'package:ub_bus_flutter/data/datasources/dock_traffic.dart';
import 'package:ub_bus_flutter/data/protocol/ub_payload_decoder.dart';
import 'package:ub_bus_flutter/data/repositories/preferences_repository.dart';
import 'package:ub_bus_flutter/data/repositories/transit_repository.dart';
import 'package:ub_bus_flutter/domain/entities/bus_route.dart';
import 'package:ub_bus_flutter/domain/entities/bus_stop.dart';
import 'package:ub_bus_flutter/domain/entities/live_bus.dart';
import 'package:ub_bus_flutter/domain/entities/route_geometry.dart';
import 'package:ub_bus_flutter/features/tracker/state/tracker_controller.dart';
import 'package:ub_bus_flutter/features/tracker/widgets/active_routes_sheet.dart';
import 'package:ub_bus_flutter/features/tracker/widgets/saved_routes_sheet.dart';
import 'package:ub_bus_flutter/features/tracker/widgets/template_strip.dart';
import 'package:ub_bus_flutter/features/tracker/widgets/traffic_settings_sheet.dart';

import 'device_preferences.dart';

const a = LatLng(47.9, 106.9);
const b = LatLng(47.9, 106.91);
const geometry = RouteGeometry(
  routeId: 1,
  source: 'osrm',
  outbound: [a, b],
  returnDir: [b, a],
  segments: {},
  outboundKm: 1,
  returnKm: 1,
);

class _Gps extends GeolocatorPlatform {
  final stream = StreamController<Position>.broadcast(sync: true);
  final status = StreamController<ServiceStatus>.broadcast(sync: true);
  @override
  Future<bool> isLocationServiceEnabled() async => true;
  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;
  @override
  Stream<ServiceStatus> getServiceStatusStream() => status.stream;
  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    expect(locationSettings!.accuracy, LocationAccuracy.best);
    return stream.stream;
  }

  void fix(double lat, {int age = 0, double accuracy = 4}) {
    stream.add(
      Position(
        latitude: lat,
        longitude: 106.905,
        accuracy: accuracy,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
        timestamp: DateTime.now().subtract(Duration(seconds: age)),
      ),
    );
  }
}

class _Repo extends TransitRepository {
  final requests = <(int, bool)>[];
  Completer<void>? slowSecond;
  bool failFirst = false;
  int firstSequence = 1;

  _Repo()
    : super(
        csv: CsvTransitDataSource()
          ..loadFromStrings(
            stationsCsv: '''id,name,en,lines,lat,lng
1,Эхлэх буудал,A,1|2,47.9,106.9
2,Төв,B,1|2,47.8999,106.905
3,Хамгийн урт нэртэй эцсийн автобусны буудал,C,1|2,47.9,106.91
4,Хойд,D,1|2,47.9001,106.905
5,Эцэс,E,1|2,47.9,106.899''',
            lineStopsCsv:
                'id,stop,seq\n${[
                  for (final r in [1, 2])
                    for (var i = 1; i <= 5; i++) "$r,$i,$i",
                ].join("\n")}',
            linesCsv: 'id,name,en\n1,Ч:1,Ch1\n2,Ч:2,Ch2',
          ),
      );
  @override
  Future<RouteGeometry?> getCachedGeometry(int routeId) async => geometry;
  @override
  Future<RouteSchedule?> fetchRouteSchedule(int routeId) async => null;
  @override
  Future<List<LiveBus>> fetchLiveBuses({
    required int routeId,
    required List<BusStop> stations,
    required RouteDirections directions,
    Map<int, List<LatLng>>? segmentGeometries,
    bool forceRefresh = false,
  }) async {
    requests.add((routeId, forceRefresh));
    if (routeId == 2 && slowSecond != null) await slowSecond!.future;
    if (routeId == 1 && failFirst) throw StateError('offline');
    return UbPayloadCodec.decodeLiveBuses0518(
      body: Uint8List.fromList([
        6,
        for (var i = 0; i < 6; i++) ...[
          [firstSequence, 2, 3, 3, 4, 5][i],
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
}

void main() {
  late PreferencesRepository prefs;
  late _Repo repo;
  late _Gps gps;
  late TrackerController ctrl;
  setUp(() {
    prefs = devicePreferences();
    repo = _Repo();
    gps = _Gps();
    ctrl = TrackerController(
      transitRepository: repo,
      preferencesRepository: prefs,
      gps: gps,
    );
  });
  tearDown(() {
    ctrl.dispose();
    gps.stream.close();
    gps.status.close();
  });

  test(
    'GPS follows the road side, ignores stale fixes and detaches on pause',
    () async {
      await ctrl.initialize();
      await ctrl.addRoute(repo.getRouteById(1)!);
      final route = ctrl.activeRoutes[1]!;
      gps.fix(47.8999);
      expect(ctrl.closestStops, hasLength(3));
      expect(ctrl.closestStops.first.stationId, 2);
      expect(ctrl.isHighlighted(ctrl.animatedBuses['1:B']!), isTrue);
      expect(ctrl.isHighlighted(ctrl.animatedBuses['1:F']!), isFalse);
      ctrl.updateNearbySearch(a);
      expect(ctrl.closestStops.first.stationId, 2);
      expect(route.filter, RouteDirectionFilter.all);
      await ctrl.setAutoSide(true);
      expect(route.filter, RouteDirectionFilter.outbound);
      gps.fix(47.9001, age: 120);
      expect(route.filter, RouteDirectionFilter.outbound);
      gps.fix(47.9001);
      expect(route.filter, RouteDirectionFilter.returnDir);
      expect(ctrl.nearbyCenter, a);
      gps.fix(47.90);
      expect(route.filter, RouteDirectionFilter.all);
      ctrl.setAppPaused(true);
      expect(gps.stream.hasListener, isFalse);
      expect(ctrl.userGpsLocation, isNull);
      ctrl.setAppPaused(false);
      await Future<void>.delayed(Duration.zero);
      expect(gps.stream.hasListener, isTrue);
      gps.fix(47.8999, accuracy: 80);
      expect(route.filter, RouteDirectionFilter.all);
      gps.status.add(ServiceStatus.disabled);
      expect(ctrl.userGpsLocation, isNull);
      expect(ctrl.closestStops, isEmpty);
    },
  );

  test(
    'fresh markers publish before slower routes and errors stay per line',
    () async {
      await ctrl.initialize();
      for (final id in [1, 2]) {
        await ctrl.addRoute(repo.getRouteById(id)!);
      }
      repo.requests.clear();
      repo.firstSequence = 2;
      repo.slowSecond = Completer<void>();
      final refresh = ctrl.refreshAllActiveRoutes();
      await Future<void>.delayed(Duration.zero);
      expect(ctrl.refreshInFlight, isTrue);
      expect(ctrl.animatedBuses['1:A']!.bus.stationSeq, 2);
      await ctrl.refreshAllActiveRoutes();
      expect(repo.requests, [(1, true), (2, true)]);
      repo.slowSecond!.complete();
      await refresh;
      repo.failFirst = true;
      await ctrl.refreshAllActiveRoutes();
      expect(ctrl.errorMessage, contains('Ч:1'));
      expect(ctrl.activeRoutes[2]!.failed, isFalse);
      repo.failFirst = false;
      await ctrl.refreshAllActiveRoutes();
      expect(ctrl.errorMessage, isNull);
      ctrl.clearAllRoutes();
      expect(ctrl.formattedLastUpdated, '—');
    },
  );

  testWidgets('a slow cycle does not add a second two-second wait', (
    tester,
  ) async {
    final polling = TrackerController(
      transitRepository: repo,
      preferencesRepository: prefs,
      gps: gps,
    );
    try {
      await polling.initialize();
      await polling.addRoute(repo.getRouteById(2)!);
      repo.requests.clear();
      repo.slowSecond = Completer<void>();
      await tester.pump(const Duration(seconds: 2));
      expect(repo.requests, [(2, true)]);
      await tester.pump(const Duration(milliseconds: 1500));
      repo.slowSecond!.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(repo.requests, [(2, true), (2, true)]);
      polling.setAppPaused(true);
      await tester.pump(const Duration(seconds: 5));
      expect(repo.requests, hasLength(2));
    } finally {
      polling.dispose();
    }
  });

  test('north/south road side and low accuracy rejection', () {
    const north = LatLng(47.91, 106.9);
    RouteDirectionFilter? side(double lon, double accuracy) => inferRoadSide(
      user: LatLng(47.905, lon),
      accuracy: accuracy,
      stops: repo.getRouteStations(1),
      turnaround: 3,
      geometry: const RouteGeometry(
        routeId: 1,
        source: 'osrm',
        outbound: [a, north],
        returnDir: [north, a],
        segments: {},
        outboundKm: 1,
        returnKm: 1,
      ),
    );
    expect(side(106.9002, 4), RouteDirectionFilter.outbound);
    expect(side(106.8998, 4), RouteDirectionFilter.returnDir);
    expect(side(106.9002, 40), isNull);
  });

  test(
    'terminal buses keep exact station coordinates and appear on both sides',
    () async {
      await ctrl.addRoute(repo.getRouteById(1)!);
      final state = ctrl.activeRoutes[1]!;
      expect(state.allBuses[2].latLng, state.allBuses[3].latLng);
      for (final side in RouteDirectionFilter.values) {
        ctrl.setRouteFilter(1, side);
        expect(
          state.visibleBuses.map((b) => b.id),
          containsAll(['A', 'C', 'D', 'F']),
        );
        expect(
          ctrl.animatedBuses.length,
          side == RouteDirectionFilter.all ? 6 : 5,
        );
      }
    },
  );

  test(
    'template switches replace routes, pin sides and survive restart',
    () async {
      await ctrl.initialize();
      await ctrl.setAutoSide(true);
      for (final id in [1, 2]) {
        await ctrl.addRoute(repo.getRouteById(id)!);
      }
      ctrl.setRouteFilter(1, RouteDirectionFilter.returnDir);
      expect(await ctrl.saveTemplate('Ажил'), isTrue);
      ctrl.removeRoute(2);
      ctrl.setRouteFilter(1, RouteDirectionFilter.outbound);
      expect(await ctrl.saveTemplate('Гэр'), isTrue);
      ctrl.applyTemplate('Ажил');
      ctrl.applyTemplate('Гэр');
      expect(ctrl.activeRoutes.keys, [1]);
      ctrl.applyTemplate('Ажил');
      gps.fix(47.8999);
      expect(ctrl.matchesTemplate('Ажил'), isTrue);
      expect(ctrl.activeRoutes[1]!.filter, RouteDirectionFilter.returnDir);
      expect(ctrl.activeRoutes[2]!.filter, RouteDirectionFilter.all);
      await Future<void>.delayed(Duration.zero);
      ctrl.dispose();
      ctrl = TrackerController(
        transitRepository: repo,
        preferencesRepository: prefs,
        gps: gps,
      );
      await ctrl.initialize();
      expect(ctrl.autoSide, isTrue);
      expect(ctrl.templateNames, ['Ажил', 'Гэр']);
      expect(ctrl.matchesTemplate('Ажил'), isTrue);
      await ctrl.deleteTemplate('Ажил');
      expect(ctrl.templateNames, ['Гэр']);
    },
  );

  test('traffic layer only consumes measured, live data with confidence', () {
    final roads = DockTraffic.decode({
      'features': [
        for (final kind in ['usual', 'between', 'measured'])
          {
            'properties': {
              'state': kind == 'usual' ? 'usual' : 'live',
              'level': 'jam',
              'basis': kind,
              'confidence': 'high',
              'to': '2026-12-16T01:30:00Z',
            },
            'geometry': {
              'type': 'LineString',
              'coordinates': [
                [106.9, 47.9],
                [106.91, 47.9],
              ],
            },
          },
      ],
    });
    expect(roads.single.level, TrafficLevel.jam);
    expect(roads.single.points, [a, b]);
  });

  testWidgets('narrow screen grid, templates, direction text and settings', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await ctrl.addRoute(repo.getRouteById(1)!);
    await ctrl.saveTemplate('Ажил');
    ctrl.setRouteFilter(1, RouteDirectionFilter.outbound);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TemplateStrip(controller: ctrl, onSettings: () {}),
        ),
      ),
    );
    await tester.tap(find.text('Ажил'));
    expect(ctrl.matchesTemplate('Ажил'), isTrue);
    final ctx = tester.element(find.byType(TemplateStrip));
    showSavedRoutesSheet(
      context: ctx,
      changes: ctrl,
      getFavorites: () => repo.searchRoutes(''),
      isTracked: ctrl.isRouteTracked,
      onToggleRoute: ctrl.toggleRoute,
      onToggleFavorite: ctrl.toggleFavorite,
      onShowAllOnMap: ctrl.showAllFavoritesOnMap,
    );
    await tester.pumpAndSettle();
    expect(find.byType(GridView), findsOneWidget);
    expect(tester.takeException(), isNull);
    Navigator.pop(ctx);
    await tester.pumpAndSettle();
    showActiveRoutesSheet(context: ctx, controller: ctrl);
    await tester.pumpAndSettle();
    expect(find.text(ctrl.activeRoutes[1]!.directionLabel), findsOneWidget);
    expect(tester.takeException(), isNull);
    Navigator.pop(ctx);
    await tester.pumpAndSettle();
    showTrafficSettingsSheet(context: ctx, controller: ctrl);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Замын талд тааруулж чиглэл сонгох'));
    await tester.pumpAndSettle();
    expect(ctrl.autoSide, isTrue);
    final close = find.byTooltip('Тохиргоог хаах');
    final originalY = tester.getCenter(close).dy;
    await tester.ensureVisible(find.byType(TextField).last);
    await tester.tap(find.byType(TextField).last);
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pumpAndSettle();
    expect(tester.getCenter(close).dy, originalY);
    await tester.tap(close);
    await tester.pumpAndSettle();
    tester.view.resetViewInsets();
    expect(find.text('Тохиргоо'), findsNothing);
    expect(find.byType(TemplateStrip), findsOneWidget);
    expect(ctrl.autoSide, isTrue);
    showTrafficSettingsSheet(context: ctx, controller: ctrl);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(close, findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
