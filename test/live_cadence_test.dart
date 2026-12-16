import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ub_bus_flutter/data/datasources/csv_transit_datasource.dart';
import 'package:ub_bus_flutter/data/datasources/ub_tcp_client.dart';

/// Opt-in field check. No device identifiers, vehicle numbers or GPS fixes logged.
void main() {
  test(
    'compare uncached live snapshots for one route',
    () async {
      final catalog = CsvTransitDataSource()
        ..loadFromStrings(
          stationsCsv: File('assets/data/ulaanbaatar.csv').readAsStringSync(),
          lineStopsCsv: File('assets/data/line-stops.csv').readAsStringSync(),
          linesCsv: File('assets/data/lines.csv').readAsStringSync(),
        );
      const id = int.fromEnvironment('ROUTE_ID', defaultValue: 11100020);
      final stops = catalog.getRouteStations(id);
      expect(stops, isNotEmpty);
      final directions = catalog.getRouteDirections(id);
      final terminals = {
        stops.first.sequence,
        directions.turnaroundSeq,
        directions.returnDir.startSeq,
        stops.last.sequence,
      };
      final client = UbTcpClient();
      addTearDown(client.dispose);
      final clock = Stopwatch()..start();
      Map<String, (int, int)>? previous;
      var changes = 0;
      const samples = 16;
      for (var i = 0; i < samples; i++) {
        final start = clock.elapsed;
        final buses = await client.fetchLiveBuses(
          routeId: id,
          stations: stops,
          directions: directions,
          forceRefresh: true,
        );
        final now = {
          for (final bus in buses) bus.id: (bus.stationSeq, bus.segmentFlag),
        };
        final changed = previous == null
            ? 0
            : {
                ...previous.keys,
                ...now.keys,
              }.where((key) => previous![key] != now[key]).length;
        if (changed > 0) changes++;
        final atEnds = now.values
            .where((p) => terminals.contains(p.$1))
            .toList();
        final unmatched = now.values
            .where((p) => !stops.any((s) => s.sequence == p.$1))
            .length;
        printOnFailure(
          'sample $i, elapsed ${clock.elapsed}, unmatched $unmatched',
        );
        // ignore: avoid_print
        print(
          '${catalog.routes[id]!.name} t=${start.inMilliseconds}ms RTT=${(clock.elapsed - start).inMilliseconds}ms buses=${buses.length} changed=$changed ends=$atEnds unmatched=$unmatched',
        );
        previous = now;
        if (i + 1 < samples) {
          await Future<void>.delayed(
            const Duration(seconds: 2) - (clock.elapsed - start),
          );
        }
      }
      // ignore: avoid_print
      print(
        '$changes / ${samples - 1} comparisons changed (termini $terminals)',
      );
    },
    skip: !const bool.fromEnvironment('CHECK_CADENCE'),
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
