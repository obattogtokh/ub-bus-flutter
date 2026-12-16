import 'package:latlong2/latlong.dart';

import '../../domain/entities/bus_route.dart';
import '../../domain/entities/bus_stop.dart';
import '../../domain/entities/live_bus.dart';
import '../../domain/entities/route_geometry.dart';
import '../datasources/csv_transit_datasource.dart';
import '../datasources/osrm_geometry_datasource.dart';
import '../datasources/ub_tcp_client.dart';

/// Unified transit repository coordinating static CSV catalog, direct TCP feeds,
/// and road-snapped OSRM geometry.
class TransitRepository {
  final CsvTransitDataSource _csv;
  final UbTcpClient _tcp;
  final OsrmGeometryDataSource _geometry;

  TransitRepository({
    CsvTransitDataSource? csv,
    UbTcpClient? tcp,
    OsrmGeometryDataSource? geometry,
  }) : _csv = csv ?? CsvTransitDataSource(),
       _tcp = tcp ?? UbTcpClient(),
       _geometry = geometry ?? OsrmGeometryDataSource();

  int get routeCount => _csv.routes.length;
  bool get isCatalogLoaded => _csv.isLoaded;

  Future<void> initCatalog() => _csv.loadFromAssets();

  BusRoute? getRouteById(int routeId) => _csv.routes[routeId];

  List<BusRoute> searchRoutes(String query) => _csv.searchRoutes(query);

  BusStop? station(int id) => _csv.stations[id];

  List<BusRoute> routesAt(int stationId) => [
    for (final id in _csv.stationRoutes[stationId] ?? const <int>{})
      if (_csv.routes[id] case final route?)
        if (getRouteStations(id).any((s) => s.stationId == stationId)) route,
  ];

  List<BusStop> getRouteStations(int routeId) => _csv.getRouteStations(routeId);

  RouteDirections getRouteDirections(int routeId) =>
      _csv.getRouteDirections(routeId);

  List<NearbyStopResult> findNearbyStops(
    double lat,
    double lon, {
    double radiusMeters = 600,
    int limit = 15,
  }) =>
      _csv.findNearbyStops(lat, lon, radiusMeters: radiusMeters, limit: limit);

  Future<RouteGeometry?> getCachedGeometry(int routeId) =>
      _geometry.getCached(routeId);

  Future<RouteGeometry> fetchRoadGeometry({
    required int routeId,
    required List<BusStop> stations,
    required RouteDirections directions,
  }) => _geometry.getOrFetch(
    routeId: routeId,
    stations: stations,
    directions: directions,
  );

  Future<List<LiveBus>> fetchLiveBuses({
    required int routeId,
    required List<BusStop> stations,
    required RouteDirections directions,
    Map<int, List<LatLng>>? segmentGeometries,
    bool forceRefresh = false,
  }) => _tcp.fetchLiveBuses(
    routeId: routeId,
    stations: stations,
    directions: directions,
    segmentGeometries: segmentGeometries,
    forceRefresh: forceRefresh,
  );

  Future<RouteSchedule?> fetchRouteSchedule(int routeId) =>
      _tcp.fetchRouteSchedule(routeId);

  Future<void> dispose() => _tcp.dispose();
}
