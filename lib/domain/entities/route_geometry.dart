import 'package:latlong2/latlong.dart';

class RouteGeometry {
  final int routeId;
  final String source; // 'osrm' | 'straight_fallback'
  final List<LatLng> outbound;
  final List<LatLng> returnDir;
  final Map<int, List<LatLng>> segments;
  final double outboundKm;
  final double returnKm;

  const RouteGeometry({
    required this.routeId,
    required this.source,
    required this.outbound,
    required this.returnDir,
    required this.segments,
    required this.outboundKm,
    required this.returnKm,
  });

  bool get isRoadSnapped => source == 'osrm';
}
