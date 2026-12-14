import 'dart:async';
import 'dart:collection';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../../app/app_theme.dart';
import '../../../core/constants/transit_constants.dart';
import '../../../core/utils/geo_utils.dart';
import '../../../data/repositories/preferences_repository.dart';
import '../../../data/repositories/transit_repository.dart';
import '../../../domain/entities/bus_route.dart';
import '../../../domain/entities/bus_stop.dart';
import 'tracked_route_state.dart';

/// Feature ViewModel / Controller managing tracked routes, 5-second auto-refresh,
/// bus position interpolation state, GPS location, and nearby stops search.
class TrackerController extends ChangeNotifier {
  final TransitRepository _transitRepo;
  final PreferencesRepository _prefsRepo;

  final Map<int, TrackedRouteState> _activeRoutes = {};
  final Map<String, AnimatedBusState> _animatedBuses = {};
  final Set<int> _favoriteRouteIds = {};

  Timer? _ticker;
  bool _disposed = false;

  bool _loadingCatalog = true;
  bool _refreshInFlight = false;
  int _secondsToRefresh = TransitConstants.liveRefreshInterval.inSeconds;
  DateTime? _lastUpdated;
  String? _errorMessage;

  LatLng? _nearbyCenter;
  double _nearbyRadiusMeters = TransitConstants.defaultNearbyRadiusMeters;
  List<NearbyStopResult> _nearbyStops = const [];
  LatLng? _userGpsLocation;

  /// Callback invoked by the View when a new bus batch requires starting animation.
  VoidCallback? onAnimationRequested;

  /// Callback invoked when the controller wants to read current animation progress (0..1).
  double Function()? readAnimationProgress;

  /// Callback invoked when a route should be fitted in the map camera.
  void Function(TrackedRouteState routeState)? onFocusRouteRequested;

  TrackerController({
    required TransitRepository transitRepository,
    required PreferencesRepository preferencesRepository,
  })  : _transitRepo = transitRepository,
        _prefsRepo = preferencesRepository;

  // ---- Read-only state getters ----

  bool get loadingCatalog => _loadingCatalog;
  bool get refreshInFlight => _refreshInFlight;
  int get secondsToRefresh => _secondsToRefresh;
  DateTime? get lastUpdated => _lastUpdated;
  String? get errorMessage => _errorMessage;
  int get catalogRouteCount => _transitRepo.routeCount;

  UnmodifiableMapView<int, TrackedRouteState> get activeRoutes =>
      UnmodifiableMapView(_activeRoutes);

  UnmodifiableMapView<String, AnimatedBusState> get animatedBuses =>
      UnmodifiableMapView(_animatedBuses);

  LatLng? get nearbyCenter => _nearbyCenter;
  double get nearbyRadiusMeters => _nearbyRadiusMeters;
  List<NearbyStopResult> get nearbyStops => _nearbyStops;
  LatLng? get userGpsLocation => _userGpsLocation;

  int get totalVisibleBuses =>
      _activeRoutes.values.fold(0, (sum, st) => sum + st.visibleBuses.length);

  String get formattedLastUpdated {
    final ts = _lastUpdated;
    if (ts == null) return '—';
    return '${ts.hour.toString().padLeft(2, '0')}:'
        '${ts.minute.toString().padLeft(2, '0')}:'
        '${ts.second.toString().padLeft(2, '0')}';
  }

  List<BusRoute> searchCatalog(String query) => _transitRepo.searchRoutes(query);

  bool isRouteTracked(int routeId) => _activeRoutes.containsKey(routeId);

  bool isFavorite(int routeId) => _favoriteRouteIds.contains(routeId);

  int get favoriteCount => _favoriteRouteIds.length;

  List<BusRoute> get favoriteRoutes {
    final list = _favoriteRouteIds
        .map(_transitRepo.getRouteById)
        .whereType<BusRoute>()
        .toList();
    list.sort((a, b) => a.routeId.compareTo(b.routeId));
    return list;
  }

  Future<void> toggleFavorite(int routeId) async {
    if (_favoriteRouteIds.contains(routeId)) {
      _favoriteRouteIds.remove(routeId);
    } else {
      _favoriteRouteIds.add(routeId);
    }
    _notify();
    await _prefsRepo.saveFavoriteRouteIds(_favoriteRouteIds.toList()..sort());
  }

  Future<String?> showAllFavoritesOnMap() async {
    String? warning;
    for (final route in favoriteRoutes) {
      if (_activeRoutes.containsKey(route.routeId)) continue;
      if (_activeRoutes.length >= TransitConstants.maxActiveRoutes) {
        warning =
            'Хамгийн ихдээ ${TransitConstants.maxActiveRoutes} чиглэл зэрэг харах боломжтой.';
        break;
      }
      await addRoute(route, focusCamera: false);
    }
    if (_activeRoutes.isNotEmpty) {
      onFocusRouteRequested?.call(_activeRoutes.values.first);
    }
    return warning;
  }

  // ---- Lifecycle ----

  Future<void> initialize() async {
    await _transitRepo.initCatalog();
    if (_disposed) return;

    final savedFavs = await _prefsRepo.loadFavoriteRouteIds();
    if (_disposed) return;
    _favoriteRouteIds
      ..clear()
      ..addAll(savedFavs);

    _loadingCatalog = false;
    _notify();

    await _restoreSavedRoutes();

    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_disposed || _activeRoutes.isEmpty || _refreshInFlight) return;
      if (_secondsToRefresh > 0) {
        _secondsToRefresh--;
        _notify();
      }
      if (_secondsToRefresh <= 0) {
        refreshAllActiveRoutes();
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    _transitRepo.dispose();
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  // ---- Route Management ----

  Color _pickNextColor() {
    final used = _activeRoutes.values.map((s) => s.color).toSet();
    for (final c in AppTheme.routePalette) {
      if (!used.contains(c)) return c;
    }
    return AppTheme.routePalette[_activeRoutes.length % AppTheme.routePalette.length];
  }

  /// Adds a route to the map. Returns an optional warning string if max limit reached.
  Future<String?> addRoute(
    BusRoute route, {
    RouteDirectionFilter initialFilter = RouteDirectionFilter.all,
    bool persist = true,
    bool focusCamera = true,
  }) async {
    if (_activeRoutes.containsKey(route.routeId)) {
      if (focusCamera) onFocusRouteRequested?.call(_activeRoutes[route.routeId]!);
      return null;
    }
    if (_activeRoutes.length >= TransitConstants.maxActiveRoutes) {
      return 'Хамгийн ихдээ ${TransitConstants.maxActiveRoutes} чиглэл зэрэг харах боломжтой.';
    }

    final stations = _transitRepo.getRouteStations(route.routeId);
    final directions = _transitRepo.getRouteDirections(route.routeId);
    final state = TrackedRouteState(
      route: route,
      color: _pickNextColor(),
      stations: stations,
      directions: directions,
    )..filter = initialFilter;

    state.geometry = await _transitRepo.getCachedGeometry(route.routeId);
    if (_disposed) return null;

    _activeRoutes[route.routeId] = state;
    _errorMessage = null;
    _notify();

    if (focusCamera) onFocusRouteRequested?.call(state);
    if (persist) _persistActiveRoutes();

    // Load road geometry & schedule asynchronously without blocking live bus markers
    if (state.geometry == null) {
      _transitRepo
          .fetchRoadGeometry(
            routeId: route.routeId,
            stations: stations,
            directions: directions,
          )
          .then((geom) {
        if (_disposed || !_activeRoutes.containsKey(route.routeId)) return;
        state.geometry = geom;
        _notify();
      });
    }

    _transitRepo.fetchRouteSchedule(route.routeId).then((sched) {
      if (_disposed || !_activeRoutes.containsKey(route.routeId)) return;
      if (sched != null) {
        state.schedule = sched;
        _notify();
      }
    });

    await _pollSingleRoute(state, forceRefresh: true);
    _secondsToRefresh = TransitConstants.liveRefreshInterval.inSeconds;
    _notify();
    return null;
  }

  void removeRoute(int routeId) {
    _activeRoutes.remove(routeId);
    _animatedBuses.removeWhere((k, _) => k.startsWith('$routeId:'));
    if (_activeRoutes.isEmpty) _errorMessage = null;
    _notify();
    _persistActiveRoutes();
  }

  void setRouteFilter(int routeId, RouteDirectionFilter filter) {
    final st = _activeRoutes[routeId];
    if (st == null) return;
    st.filter = filter;
    _syncAnimatedBuses(animate: false);
    _notify();
    _persistActiveRoutes();
  }

  void focusRoute(int routeId) {
    final st = _activeRoutes[routeId];
    if (st != null) onFocusRouteRequested?.call(st);
  }

  // ---- Live Polling & Animation Sync ----

  Future<void> refreshAllActiveRoutes({bool forceRefresh = true}) async {
    if (_refreshInFlight || _activeRoutes.isEmpty) return;
    _refreshInFlight = true;
    _notify();

    try {
      for (final st in _activeRoutes.values.toList()) {
        await _pollSingleRoute(st, forceRefresh: forceRefresh);
      }
    } finally {
      if (!_disposed) {
        _refreshInFlight = false;
        _secondsToRefresh = TransitConstants.liveRefreshInterval.inSeconds;
        _notify();
      }
    }
  }

  Future<void> _pollSingleRoute(
    TrackedRouteState st, {
    bool forceRefresh = false,
  }) async {
    try {
      final buses = await _transitRepo.fetchLiveBuses(
        routeId: st.route.routeId,
        stations: st.stations,
        directions: st.directions,
        segmentGeometries: st.geometry?.segments,
        forceRefresh: forceRefresh,
      );
      if (_disposed) return;
      st.allBuses = buses;
      _lastUpdated = DateTime.now();
      _errorMessage = null;
      _syncAnimatedBuses(animate: true);
      _notify();
    } catch (e) {
      if (_disposed) return;
      _errorMessage = 'app.uscc.mn:63002 холболтын алдаа: $e';
      _notify();
    }
  }

  void _syncAnimatedBuses({required bool animate}) {
    final nextKeys = <String>{};
    final t = Curves.easeInOut.transform(readAnimationProgress?.call() ?? 1.0);

    for (final st in _activeRoutes.values) {
      for (final bus in st.visibleBuses) {
        final key = '${st.route.routeId}:${bus.id}';
        nextKeys.add(key);
        final target = bus.latLng;
        final targetHeading = (bus.heading ?? 0).toDouble();

        final prev = _animatedBuses[key];
        if (prev == null || !animate) {
          _animatedBuses[key] = AnimatedBusState(
            from: target,
            to: target,
            fromHeading: targetHeading,
            toHeading: targetHeading,
            bus: bus,
            color: st.color,
            routeName: st.route.name,
          );
        } else {
          final curLat =
              prev.from.latitude + (prev.to.latitude - prev.from.latitude) * t;
          final curLon =
              prev.from.longitude + (prev.to.longitude - prev.from.longitude) * t;
          final curHeading =
              prev.fromHeading + (prev.toHeading - prev.fromHeading) * t;

          _animatedBuses[key] = AnimatedBusState(
            from: LatLng(curLat, curLon),
            to: target,
            fromHeading: curHeading,
            toHeading: GeoUtils.shortestAngleTarget(curHeading, targetHeading),
            bus: bus,
            color: st.color,
            routeName: st.route.name,
          );
        }
      }
    }

    _animatedBuses.removeWhere((k, _) => !nextKeys.contains(k));
    if (animate) {
      onAnimationRequested?.call();
    }
  }

  // ---- Nearby Stops & GPS ----

  void updateNearbySearch(LatLng center) {
    _nearbyCenter = center;
    _nearbyStops = _transitRepo.findNearbyStops(
      center.latitude,
      center.longitude,
      radiusMeters: _nearbyRadiusMeters,
      limit: 15,
    );
    _notify();
  }

  void setNearbyRadius(double radiusMeters, LatLng fallbackCenter) {
    _nearbyRadiusMeters = radiusMeters;
    updateNearbySearch(_nearbyCenter ?? fallbackCenter);
  }

  /// Resolves user GPS coordinates and updates nearby stops.
  /// Returns `(targetLocation, optionalStatusNotice)`.
  Future<({LatLng target, String? notice})> locateAndSearchNearby(
    LatLng fallbackCenter,
  ) async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        updateNearbySearch(fallbackCenter);
        return (
          target: fallbackCenter,
          notice: 'Утасны GPS унтарсан байна. Газрын зургийн төвөөр хайлаа.',
        );
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        updateNearbySearch(fallbackCenter);
        return (
          target: fallbackCenter,
          notice: 'Байршлын зөвшөөрөл өгөөгүй тул газрын зургийн төвөөр хайлаа.',
        );
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );
      final gpsTarget = LatLng(pos.latitude, pos.longitude);
      _userGpsLocation = gpsTarget;
      updateNearbySearch(gpsTarget);
      return (target: gpsTarget, notice: null);
    } catch (_) {
      updateNearbySearch(fallbackCenter);
      return (
        target: fallbackCenter,
        notice: 'GPS авах боломжгүй байсан тул газрын зургийн төвөөр хайлаа.',
      );
    }
  }

  // ---- Persistence ----

  Future<void> _persistActiveRoutes() {
    final entries = _activeRoutes.values
        .map((st) => SavedRouteEntry(routeId: st.route.routeId, filter: st.filter))
        .toList();
    return _prefsRepo.saveActiveRoutes(entries);
  }

  Future<void> _restoreSavedRoutes() async {
    final saved = await _prefsRepo.loadSavedRoutes();
    if (_disposed || saved.isEmpty) return;
    for (final entry in saved) {
      final route = _transitRepo.getRouteById(entry.routeId);
      if (route != null) {
        await addRoute(
          route,
          initialFilter: entry.filter,
          persist: false,
          focusCamera: false,
        );
      }
    }
    if (_activeRoutes.isNotEmpty) {
      onFocusRouteRequested?.call(_activeRoutes.values.first);
    }
  }
}
