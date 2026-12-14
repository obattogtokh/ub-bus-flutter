import 'package:latlong2/latlong.dart';

import 'bus_route.dart';

class BusStop {
  final int stationId;
  final String name;
  final String nameEn;
  final double latitude;
  final double longitude;
  final int sequence;
  final List<int> lineCodes;

  const BusStop({
    required this.stationId,
    required this.name,
    required this.nameEn,
    required this.latitude,
    required this.longitude,
    this.sequence = 0,
    this.lineCodes = const [],
  });

  LatLng get latLng => LatLng(latitude, longitude);

  BusStop withSequence(int seq) => BusStop(
        stationId: stationId,
        name: name,
        nameEn: nameEn,
        latitude: latitude,
        longitude: longitude,
        sequence: seq,
        lineCodes: lineCodes,
      );
}

class NearbyStopResult {
  final BusStop stop;
  final int distanceMeters;
  final int walkMinutes;
  final List<BusRoute> servingRoutes;

  const NearbyStopResult({
    required this.stop,
    required this.distanceMeters,
    required this.walkMinutes,
    required this.servingRoutes,
  });
}
