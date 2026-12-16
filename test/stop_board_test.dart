import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:ub_bus_flutter/data/datasources/csv_transit_datasource.dart';
import 'package:ub_bus_flutter/data/protocol/ub_payload_decoder.dart';
import 'package:ub_bus_flutter/data/repositories/transit_repository.dart';
import 'package:ub_bus_flutter/domain/entities/bus_route.dart';
import 'package:ub_bus_flutter/domain/entities/bus_stop.dart';
import 'package:ub_bus_flutter/domain/entities/live_bus.dart';
import 'package:ub_bus_flutter/domain/entities/route_geometry.dart';
import 'package:ub_bus_flutter/features/tracker/screens/stop_board_screen.dart';
import 'package:ub_bus_flutter/features/tracker/state/stop_board.dart';

class _Feed extends TransitRepository {
  _Feed()
    : super(
        csv: CsvTransitDataSource()
          ..loadFromStrings(
            stationsCsv: '''id,name,en,routes,lat,lng
1,Эхлэл,A,1,47.9,106.901
2,Зогсоол,B,1,47.9,106.89
3,Сонгосон буудал,C,1,47.9,106.9
4,Эцэс,D,1,47.9,106.93
5,Буцах,E,1,47.91,106.9
6,Сүүл,F,1,47.9,106.901''',
            linesCsv: 'id,name,en\n1,Ч:1,Ch:1',
            lineStopsCsv:
                'id,stop,seq\n${[for (var i = 1; i <= 6; i++) "1,$i,$i"].join("\n")}',
          ),
      );
  bool fail = false;
  @override
  Future<RouteGeometry?> getCachedGeometry(int routeId) async => null;
  @override
  Future<List<LiveBus>> fetchLiveBuses({
    required int routeId,
    required List<BusStop> stations,
    required RouteDirections directions,
    Map<int, List<LatLng>>? segmentGeometries,
    bool forceRefresh = false,
  }) async {
    if (fail) throw StateError('offline');
    const records = [
      (1, 2),
      (2, 3),
      (3, 2),
      (3, 3),
      (4, 1),
      (4, 2),
      (4, 3),
      (5, 2),
    ];
    return UbPayloadCodec.decodeLiveBuses0518(
      body: Uint8List.fromList([
        records.length,
        for (final (i, r) in records.indexed) ...[
          r.$1,
          0,
          r.$2,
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
  test(
    'boarding side, passed buses, distance vs time, offline refresh',
    () async {
      final repo = _Feed();
      final b = StopBoard(repo.station(3)!, repo, {});
      addTearDown(b.dispose);
      await b.refresh();
      expect(b.arrivals.map((a) => a.bus.id), ['C', 'B', 'A']);
      expect(b.arrivals.first.atStop, isTrue);
      expect(b.arrivals.last.eta, 'Эцэст байна');
      b.sortByDistance(true);
      expect(b.arrivals.map((a) => a.bus.id), ['C', 'A', 'B']);
      repo.fail = true;
      await b.refresh();
      expect(b.arrivals, isEmpty);
      expect(b.failures, 1);
    },
  );
  test(
    'a return stop excludes outbound vehicles still before the turn',
    () async {
      final repo = _Feed();
      final b = StopBoard(repo.station(5)!, repo, {});
      addTearDown(b.dispose);
      await b.refresh();
      expect(b.arrivals.map((a) => a.bus.id), ['H', 'G', 'F']);
    },
  );
  testWidgets('tap arrival, switch to list, then fit all markers', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _Feed();
    final board = StopBoard(repo.station(3)!, repo, {});
    await tester.pumpWidget(
      MaterialApp(
        home: StopBoardScreen(board: board, baseLayer: const SizedBox.shrink()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ойр'));
    await tester.pumpAndSettle();
    expect(board.nearest, isTrue);
    await tester.tap(find.text('Буудал дээр'));
    await tester.pumpAndSettle();
    expect(find.byType(FlutterMap), findsOneWidget);
    await tester.tap(find.byTooltip('Жагсаалт'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Газрын зураг'));
    await tester.pumpAndSettle();
    expect(find.byType(MarkerLayer), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
