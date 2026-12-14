import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:ub_bus_flutter/app/app_theme.dart';
import 'package:ub_bus_flutter/core/utils/geo_utils.dart';
import 'package:ub_bus_flutter/data/datasources/csv_transit_datasource.dart';
import 'package:ub_bus_flutter/data/datasources/ub_tcp_client.dart';
import 'package:ub_bus_flutter/data/protocol/ub_packet.dart';
import 'package:ub_bus_flutter/data/protocol/ub_payload_decoder.dart';
import 'package:ub_bus_flutter/features/tracker/state/tracked_route_state.dart';
import 'package:ub_bus_flutter/features/tracker/widgets/active_route_chips.dart';
import 'package:ub_bus_flutter/features/tracker/widgets/live_status_bar.dart';
import 'package:ub_bus_flutter/features/tracker/widgets/top_search_bar.dart';

void main() {
  test('CRC16/MODBUS standard check vector', () {
    expect(crc16Modbus(Uint8List.fromList(utf8.encode('123456789'))), 0x4B37);
  });

  test('Packet build & parse roundtrip + zero-CRC handling', () {
    final pkt = buildPacket(
      cmdMajor: 0x05,
      cmdMinor: 0x17,
      body: UbPayloadCodec.encodeLiveBusRequest(11100020),
      sequence: 3,
      version: 4,
    );
    final parsed = parsePacket(pkt);
    expect(parsed.cmdHex, '05/17');
    expect(parsed.version, 4);
    expect(parsed.crcStatus, 'valid');

    final zeroCrc = Uint8List.fromList(pkt);
    zeroCrc[zeroCrc.length - 3] = 0;
    zeroCrc[zeroCrc.length - 2] = 0;
    expect(parsePacket(zeroCrc).crcStatus, 'omitted_zero');
  });

  test('CSV datasource + turnaround direction detection + nearby stops', () {
    final ds = CsvTransitDataSource();
    ds.loadFromStrings(
      stationsCsv: File('assets/data/ulaanbaatar.csv').readAsStringSync(),
      lineStopsCsv: File('assets/data/line-stops.csv').readAsStringSync(),
      linesCsv: File('assets/data/lines.csv').readAsStringSync(),
    );

    expect(ds.routes.length, greaterThanOrEqualTo(135));
    expect(ds.stations.length, greaterThanOrEqualTo(1400));

    final dirs = ds.getRouteDirections(11100020);
    expect(dirs.turnaroundSeq, 22);
    expect(dirs.outbound.from, 'ШАР ХАДНЫ ЭЦЭС');
    expect(dirs.outbound.to, '3,4-р хороололын эцэс');

    final nearby = ds.findNearbyStops(47.9184, 106.9177, radiusMeters: 500);
    expect(nearby.length, greaterThanOrEqualTo(3));
  });

  test('Douglas-Peucker simplification reduces collinear road vertices while preserving bends', () {
    final pts = <LatLng>[
      const LatLng(47.91800, 106.90000),
      const LatLng(47.91800, 106.90200),
      const LatLng(47.91800, 106.90400),
      const LatLng(47.91800, 106.90600),
      const LatLng(47.91800, 106.90800),
      // Sharp corner north
      const LatLng(47.92100, 106.90800),
      const LatLng(47.92400, 106.90800),
    ];
    final simplified = GeoUtils.simplifyPolyline(pts, toleranceMeters: 5.0);
    // Should reduce 7 points down to just the 3 key vertices: start, corner, end!
    expect(simplified.length, 3);
    expect(simplified[0], pts.first);
    expect(simplified[1], const LatLng(47.91800, 106.90800));
    expect(simplified[2], pts.last);
  });

  test('Live Dart TCP connection directly to app.uscc.mn:63002 (05/17 + 05/25)', () async {
    final ds = CsvTransitDataSource();
    ds.loadFromStrings(
      stationsCsv: File('assets/data/ulaanbaatar.csv').readAsStringSync(),
      lineStopsCsv: File('assets/data/line-stops.csv').readAsStringSync(),
      linesCsv: File('assets/data/lines.csv').readAsStringSync(),
    );

    final client = UbTcpClient();
    try {
      final stations = ds.getRouteStations(11100020);
      final dirs = ds.getRouteDirections(11100020);

      final buses = await client.fetchLiveBuses(
        routeId: 11100020,
        stations: stations,
        directions: dirs,
        forceRefresh: true,
      );
      final sched = await client.fetchRouteSchedule(11100020);

      // ignore: avoid_print
      print('LIVE Dart TCP Ч:2 -> ${buses.length} buses, schedule=${sched?.shortSummary}');
      expect(buses, isNotEmpty);
      expect(sched, isNotNull);
      expect(sched!.firstBusOutbound, '06:30');
    } finally {
      await client.dispose();
    }
  });

  test('Smart route search handles numbers, Cyrillic/Latin, diacritics, and intermediate stops', () {
    final ds = CsvTransitDataSource();
    ds.loadFromStrings(
      stationsCsv: File('assets/data/ulaanbaatar.csv').readAsStringSync(),
      lineStopsCsv: File('assets/data/line-stops.csv').readAsStringSync(),
      linesCsv: File('assets/data/lines.csv').readAsStringSync(),
    );

    // 1. Searching "10" must put Ч:10, Х:10, Д:10 first and NOT match all 140 routes via routeId 11100xxx!
    final r10 = ds.searchRoutes('10');
    expect(r10.take(3).map((r) => r.name).toList(), ['Ч:10', 'Х:10', 'Д:10']);
    expect(r10.length, lessThan(40));

    // 1b. Searching "120" matches routes passing through "120 мянгат"
    expect(ds.searchRoutes('120'), isNotEmpty);

    // 2. Searching "2" must put Ч:2 first, then М:2 / Х:2 / Д:2 / ШҮ:2 / ЗҮ:2
    final r2 = ds.searchRoutes('2');
    expect(r2.first.name, 'Ч:2');

    // 3. Searching without colon in Cyrillic or Latin works identically
    expect(ds.searchRoutes('ч2').first.name, 'Ч:2');
    expect(ds.searchRoutes('ch2').first.name, 'Ч:2');
    expect(ds.searchRoutes('ч:16а').first.name, 'Ч:16А');
    expect(ds.searchRoutes('ch16a').first.name, 'Ч:16А');

    // 4. Diacritics / umlaut routes (ШҮ:1 / ShÜ:1, ЗҮ:2 / ZÜ:2, Х:7 / Kh:7)
    expect(ds.searchRoutes('шу1').first.name, 'ШҮ:1');
    expect(ds.searchRoutes('shu1').first.name, 'ШҮ:1');
    expect(ds.searchRoutes('зу2').first.name, 'ЗҮ:2');
    expect(ds.searchRoutes('zu2').first.name, 'ЗҮ:2');
    expect(ds.searchRoutes('h7').first.name, 'Х:7');
    expect(ds.searchRoutes('kh7').first.name, 'Х:7');

    // 5. Intermediate stops (e.g. МУБИС / mubis, Зайсан / zaisan) return serving routes
    expect(ds.searchRoutes('мубис'), isNotEmpty);
    expect(ds.searchRoutes('mubis'), isNotEmpty);
    expect(ds.searchRoutes('зайсан'), isNotEmpty);
    expect(ds.searchRoutes('zaisan'), isNotEmpty);
  });

  testWidgets('HUD widgets render cleanly without overflow on narrow 320px screen with 10 routes',
      (tester) async {
    final ds = CsvTransitDataSource();
    ds.loadFromStrings(
      stationsCsv: File('assets/data/ulaanbaatar.csv').readAsStringSync(),
      lineStopsCsv: File('assets/data/line-stops.csv').readAsStringSync(),
      linesCsv: File('assets/data/lines.csv').readAsStringSync(),
    );

    final tenRoutes = ds.searchRoutes('').take(10).toList();
    final trackedStates = [
      for (var i = 0; i < tenRoutes.length; i++)
        TrackedRouteState(
          route: tenRoutes[i],
          color: AppTheme.routePalette[i % AppTheme.routePalette.length],
          stations: ds.getRouteStations(tenRoutes[i].routeId),
          directions: ds.getRouteDirections(tenRoutes[i].routeId),
        ),
    ];

    final countdown = ValueNotifier<int>(2);
    addTearDown(countdown.dispose);

    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 640),
            textScaler: TextScaler.linear(1.2),
          ),
          child: Scaffold(
            body: Column(
              children: [
                TopSearchBar(
                  loading: false,
                  totalRoutes: 140,
                  favoriteCount: 18,
                  onSearchTap: () {},
                  onSavedTap: () {},
                  onNearbyTap: () {},
                ),
                ActiveRouteChips(
                  routes: trackedStates,
                  focusedRouteId: trackedStates.first.route.routeId,
                  onFocusRoute: (_) {},
                  onCycleFilter: (_) {},
                  onRemoveRoute: (_) {},
                  onOpenManager: () {},
                ),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: LiveStatusBar(
                    activeRouteCount: 10,
                    totalVisibleBuses: 94,
                    lastUpdatedText: '07:35:22',
                    refreshInFlight: false,
                    countdownListenable: countdown,
                    hasError: false,
                    onLocateTap: () {},
                    onRefreshTap: () {},
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('10'), findsOneWidget);
  });
}
