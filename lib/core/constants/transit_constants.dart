import 'package:latlong2/latlong.dart';

/// App-wide transit & networking constants.
abstract final class TransitConstants {
  static const String tcpHost = 'app.uscc.mn';
  static const int tcpPort = 63002;
  static const Duration tcpTimeout = Duration(seconds: 6);

  static const Duration liveRefreshInterval = Duration(seconds: 2);
  static const Duration scheduleCacheTtl = Duration(minutes: 10);
  static const Duration busAnimationDuration = Duration(milliseconds: 900);

  static const double defaultNearbyRadiusMeters = 600.0;

  static const LatLng ulaanbaatarCenter = LatLng(47.9184, 106.9177);
  static const double defaultMapZoom = 12.2;

  static const String osmTileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
  static const String userAgentPackage = 'mn.personal.ubbustracker';

  static const String osrmDrivingBaseUrl =
      'https://router.project-osrm.org/route/v1/driving';

  static const String savedRoutesPrefKey = 'ub_bus_saved_routes_v1';
  static const String favoriteRoutesPrefKey = 'ub_bus_favorite_routes_v1';
  static const String trafficEnabledPrefKey = 'ub_bus_traffic_enabled_v1';
  static const String tomtomApiKeyPrefKey = 'ub_bus_tomtom_api_key_v1';

  /// Optional compile-time TomTom key (`--dart-define=TOMTOM_API_KEY=...`).
  static const String defaultTomTomApiKey = String.fromEnvironment(
    'TOMTOM_API_KEY',
    defaultValue: '',
  );

  static const Duration trafficRefreshInterval = Duration(minutes: 2);

  /// TomTom Traffic Flow Raster Tile API (`relative0` transparent overlay).
  static String tomTomTrafficTileUrl(String apiKey, int epoch) =>
      'https://api.tomtom.com/traffic/map/4/tile/flow/relative0/{z}/{x}/{y}.png'
      '?key=${Uri.encodeQueryComponent(apiKey)}&tileSize=256&v=$epoch';
}
