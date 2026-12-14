import 'package:latlong2/latlong.dart';

class RouteSchedule {
  final String firstBusOutbound;
  final String lastBusOutbound;
  final String firstBusReturn;
  final String lastBusReturn;
  final int fleetCount;
  final int intervalMin;
  final int intervalMax;

  const RouteSchedule({
    required this.firstBusOutbound,
    required this.lastBusOutbound,
    required this.firstBusReturn,
    required this.lastBusReturn,
    required this.fleetCount,
    required this.intervalMin,
    required this.intervalMax,
  });

  String get shortSummary {
    final iv = intervalMin == intervalMax
        ? '$intervalMin мин'
        : '$intervalMin–$intervalMax мин';
    return '$firstBusOutbound–$lastBusOutbound · $iv';
  }
}

class LiveBus {
  final String id;
  final double latitude;
  final double longitude;
  final int? heading;
  final int stationSeq;
  final int segmentFlag;
  final String movementStatus;
  final String direction; // 'outbound' | 'return'
  final String directionLabel;
  final String? currentStop;
  final String? nextStop;
  final DateTime updatedAt;

  const LiveBus({
    required this.id,
    required this.latitude,
    required this.longitude,
    required this.heading,
    required this.stationSeq,
    required this.segmentFlag,
    required this.movementStatus,
    required this.direction,
    required this.directionLabel,
    required this.currentStop,
    required this.nextStop,
    required this.updatedAt,
  });

  LatLng get latLng => LatLng(latitude, longitude);
}
