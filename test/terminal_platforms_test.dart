import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ub_bus_flutter/data/datasources/csv_transit_datasource.dart';
import 'package:ub_bus_flutter/data/protocol/ub_payload_decoder.dart';
import 'package:ub_bus_flutter/domain/entities/bus_route.dart';
import 'package:ub_bus_flutter/features/tracker/state/stop_board.dart';
import 'package:ub_bus_flutter/features/tracker/state/tracked_route_state.dart';

void main() {
  final csv = CsvTransitDataSource()
    ..loadFromStrings(
      stationsCsv: File('assets/data/ulaanbaatar.csv').readAsStringSync(),
      lineStopsCsv: File('assets/data/line-stops.csv').readAsStringSync(),
      linesCsv: File('assets/data/lines.csv').readAsStringSync(),
    );
  const id = 11100612;
  final stops = csv.getRouteStations(id);
  final directions = csv.getRouteDirections(id);
  final route = csv.routes[id]!;
  TrackedRouteState tracked() => TrackedRouteState(
    route: route,
    color: Colors.blue,
    stations: stops,
    directions: directions,
  );
  // Sequence and status pairs from the first Ч:61 snapshot, anonymous vehicle IDs.
  final buses = UbPayloadCodec.decodeLiveBuses0518(
    body: Uint8List.fromList([
      9,
      for (final (i, seq) in [3, 4, 11, 14, 15, 16, 19, 22, 23].indexed) ...[
        seq,
        0,
        i >= 4 && i <= 7 ? 2 : 3,
        65 + i,
        ...List.filled(7, 0),
      ],
    ]),
    stations: stops,
    directions: directions,
  );
  test(
    'Ч:61 keeps both Офицеруудын ордон platforms and distinguishes arrivals',
    () {
      expect(directions.outbound.endSeq, 15);
      expect(directions.returnDir.startSeq, 16);
      final state = tracked()..allBuses = buses;
      expect(state.allBuses.where(state.atTerminus).map((b) => b.stationSeq), [
        15,
        16,
      ]);
      for (final filter in RouteDirectionFilter.values) {
        state.manualFilter = filter;
        expect(
          state.visibleBuses.map((b) => b.stationSeq),
          containsAll([15, 16]),
        );
      }
      for (final seq in [15, 16]) {
        expect(buses[seq - 11].movementStatus, 'Эцсийн буудал дээр');
        final rows = StopArrival.estimate(
          stationId: stops[seq - 1].stationId,
          route: route,
          stops: stops,
          directions: directions,
          buses: buses,
        );
        expect(rows.where((a) => a.atStop).single.bus.stationSeq, seq);
        if (seq == 16) expect(rows, hasLength(1));
      }
    },
  );
  test('reordered identical records update the response clock only', () {
    final state = tracked();
    final t = DateTime(2026, 12, 16, 7, 50, 1);
    state.acceptSnapshot(buses, t);
    state.acceptSnapshot(
      buses.reversed.toList(),
      t.add(const Duration(seconds: 2)),
    );
    expect(TrackedRouteState.clock(state.receivedAt), '07:50:03');
    expect(state.changedAt, t);
    state.acceptSnapshot(
      buses.skip(1).toList(),
      t.add(const Duration(seconds: 4)),
    );
    expect(TrackedRouteState.clock(state.changedAt), '07:50:05');
  });
}
