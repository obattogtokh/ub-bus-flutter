import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:latlong2/latlong.dart';

import '../../core/utils/geo_utils.dart';
import '../../domain/entities/bus_route.dart';
import '../../domain/entities/bus_stop.dart';
import '../../domain/entities/live_bus.dart';
import 'ub_packet.dart';

/// Request body encoders & response body decoders for UB Smart Bus commands.
abstract final class UbPayloadCodec {
  /// `05/17` (ver=4) request body: `<iB` (`route_id`, `0x01`).
  static Uint8List encodeLiveBusRequest(int routeId) {
    final out = Uint8List(5);
    ByteData.sublistView(out).setInt32(0, routeId, Endian.little);
    out[4] = 1;
    return out;
  }

  /// `05/25` (ver=1) request body: `<i` (`route_id`).
  static Uint8List encodeRouteScheduleRequest(int routeId) {
    final out = Uint8List(4);
    ByteData.sublistView(out).setInt32(0, routeId, Endian.little);
    return out;
  }

  /// `05/26` (23 bytes) operating hours & headway decoder.
  static RouteSchedule decodeRouteSchedule0526(Uint8List body) {
    if (body.length < 23) {
      throw UbProtocolException('Schedule 05/26 too short: ${body.length} bytes');
    }
    String sliceAscii(int start, int end) => ascii
        .decode(body.sublist(start, end), allowInvalid: true)
        .replaceAll('\x00', '')
        .trim();
    return RouteSchedule(
      firstBusOutbound: sliceAscii(0, 5),
      lastBusOutbound: sliceAscii(5, 10),
      firstBusReturn: sliceAscii(10, 15),
      lastBusReturn: sliceAscii(15, 20),
      fleetCount: body[20],
      intervalMin: body[21],
      intervalMax: body[22],
    );
  }

  /// `05/18` live vehicle decoder (`u8 count + count * [u16 seq, u8 flag, 8B bus_no]`).
  static List<LiveBus> decodeLiveBuses0518({
    required Uint8List body,
    required List<BusStop> stations,
    required RouteDirections directions,
    Map<int, List<LatLng>>? segmentGeometries,
  }) {
    if (body.isEmpty) return const [];
    final count = body[0];
    if (body.length != 1 + count * 11) {
      throw UbProtocolException(
        'Unexpected 05/18 body length: ${body.length} bytes for count=$count',
      );
    }
    if (count == 0) return const [];

    final seqMap = <int, BusStop>{};
    for (var i = 0; i < stations.length; i++) {
      final s = stations[i];
      seqMap[s.sequence > 0 ? s.sequence : i + 1] = s;
    }

    final view = ByteData.sublistView(body);
    final slotCounts = <String, int>{};
    final now = DateTime.now();
    final buses = <LiveBus>[];

    for (var i = 0; i < count; i++) {
      final base = 1 + i * 11;
      final stopSeq = view.getUint16(base, Endian.little);
      final segFlag = body[base + 2];
      final nameSlice = body.sublist(base + 3, base + 11);
      final nulIdx = nameSlice.indexOf(0);
      final cleanBytes = nulIdx >= 0 ? nameSlice.sublist(0, nulIdx) : nameSlice;
      final busNo = utf8.decode(cleanBytes, allowMalformed: true).trim();
      if (busNo.isEmpty) continue;

      final slotKey = '$stopSeq:$segFlag';
      final dupIdx = slotCounts[slotKey] ?? 0;
      slotCounts[slotKey] = dupIdx + 1;

      var curStop = seqMap[stopSeq];
      if (curStop == null && stations.isNotEmpty) {
        curStop = stations[(stopSeq - 1).clamp(0, stations.length - 1)];
      }
      if (curStop == null) continue;

      final nxtStop = seqMap[stopSeq + 1];
      final prevStop = seqMap[stopSeq - 1];
      final segPts = segmentGeometries?[stopSeq];
      final prevSegPts = segmentGeometries?[stopSeq - 1];

      final pos = _resolvePosition(
        curStop: curStop,
        nxtStop: nxtStop,
        prevStop: prevStop,
        segFlag: segFlag,
        dupIdx: dupIdx,
        segPts: segPts,
        prevSegPts: prevSegPts,
      );

      final isReturn = directions.turnaroundSeq > 0 &&
          (stopSeq > directions.turnaroundSeq ||
              (stopSeq == directions.turnaroundSeq && segFlag == 3));

      final statusLabel = switch (segFlag) {
        1 => 'Буудалд дөхөж байна',
        2 => 'Буудал дээр',
        3 => 'Замдаа явж байна',
        _ => 'Төлөв $segFlag',
      };

      buses.add(
        LiveBus(
          id: busNo,
          latitude: pos.lat,
          longitude: pos.lon,
          heading: pos.heading,
          stationSeq: stopSeq,
          segmentFlag: segFlag,
          movementStatus: statusLabel,
          direction: isReturn ? 'return' : 'outbound',
          directionLabel:
              isReturn ? directions.returnDir.label : directions.outbound.label,
          currentStop: curStop.name,
          nextStop: segFlag == 1 ? curStop.name : (nxtStop?.name ?? curStop.name),
          updatedAt: now,
        ),
      );
    }

    return buses;
  }

  static ({double lat, double lon, int? heading}) _resolvePosition({
    required BusStop curStop,
    required BusStop? nxtStop,
    required BusStop? prevStop,
    required int segFlag,
    required int dupIdx,
    required List<LatLng>? segPts,
    required List<LatLng>? prevSegPts,
  }) {
    var lat = curStop.latitude;
    var lon = curStop.longitude;
    int? heading;

    if (segFlag == 3 && nxtStop != null) {
      final frac = math.min(0.85, 0.55 + dupIdx * 0.12);
      if (segPts != null && segPts.length >= 2) {
        return GeoUtils.interpolateAlongPolyline(segPts, frac);
      }
      lat = curStop.latitude + (nxtStop.latitude - curStop.latitude) * frac;
      lon = curStop.longitude + (nxtStop.longitude - curStop.longitude) * frac;
      heading = GeoUtils.compassBearing(
        curStop.latitude,
        curStop.longitude,
        nxtStop.latitude,
        nxtStop.longitude,
      );
    } else if (segFlag == 1 && prevStop != null) {
      final frac = math.max(0.2, 0.80 - dupIdx * 0.12);
      if (prevSegPts != null && prevSegPts.length >= 2) {
        return GeoUtils.interpolateAlongPolyline(prevSegPts, frac);
      }
      lat = prevStop.latitude + (curStop.latitude - prevStop.latitude) * frac;
      lon = prevStop.longitude + (curStop.longitude - prevStop.longitude) * frac;
      heading = GeoUtils.compassBearing(
        prevStop.latitude,
        prevStop.longitude,
        curStop.latitude,
        curStop.longitude,
      );
    } else if (segPts != null && segPts.length >= 2) {
      if (dupIdx > 0) {
        return GeoUtils.interpolateAlongPolyline(segPts, math.min(0.25, dupIdx * 0.08));
      }
      heading = GeoUtils.interpolateAlongPolyline(segPts, 0.05).heading;
    } else if (nxtStop != null) {
      heading = GeoUtils.compassBearing(
        curStop.latitude,
        curStop.longitude,
        nxtStop.latitude,
        nxtStop.longitude,
      );
      if (dupIdx > 0) {
        final frac = math.min(0.25, dupIdx * 0.08);
        lat = curStop.latitude + (nxtStop.latitude - curStop.latitude) * frac;
        lon = curStop.longitude + (nxtStop.longitude - curStop.longitude) * frac;
      }
    } else if (prevStop != null) {
      heading = GeoUtils.compassBearing(
        prevStop.latitude,
        prevStop.longitude,
        curStop.latitude,
        curStop.longitude,
      );
    }

    return (lat: lat, lon: lon, heading: heading);
  }
}
