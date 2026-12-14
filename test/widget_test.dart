import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:ub_bus_flutter/core/utils/geo_utils.dart';
import 'package:ub_bus_flutter/data/datasources/csv_transit_datasource.dart';
import 'package:ub_bus_flutter/data/datasources/ub_tcp_client.dart';
import 'package:ub_bus_flutter/data/protocol/ub_packet.dart';
import 'package:ub_bus_flutter/data/protocol/ub_payload_decoder.dart';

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
}
