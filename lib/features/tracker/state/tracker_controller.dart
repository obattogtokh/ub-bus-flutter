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

/// Lightweight manual notifier for fine-grained layer invalidation.
class LayerSignal extends ChangeNotifier {
  void emit() => notifyListeners();
}

/// High-performance ViewModel managing tracked routes, 2s live polling,
/// granular layer invalidation, smart bus movement diffing, and lifecycle pause.
class TrackerController extends ChangeNotifier {
  final TransitRepository _transitRepo;
  final PreferencesRepository _prefsRepo;

  final Map<int, TrackedRouteState> _activeRoutes = {};
  final Map<String, AnimatedBusState> _animatedBuses = {};
  final Set<int> _favoriteRouteIds = {};

  /// Fires once per second for ONLY the tiny countdown text (zero map rebuilds!).
  final ValueNotifier<int> countdownNotifier =
      ValueNotifier<int>(TransitConstants.liveRefreshInterval.inSeconds);

  /// Fires ONLY when route polylines, stop circles, direction filters, or nearby pins change.
  final LayerSignal mapStaticLayerSignal = LayerSignal();

  /// Fires ONLY when live bus positions/counts change.
  final LayerSignal busLayerSignal = LayerSignal();

  /// Fires ONLY when traffic overlay toggles, key changes, or 2-min epoch ticks.
  final LayerSignal trafficLayerSignal = LayerSignal();

  Timer? _ticker;
  Timer? _trafficRefreshTimer;
  bool _disposed = false;
  bool _appPaused = false;

  bool _loadingCatalog = true;
  bool _refreshInFlight = false;
  DateTime? _lastUpdated;
  String? _errorMessage;
  int? _focusedRouteId;

  bool _trafficEnabled = false;
  String _tomTomApiKey = TransitConstants.defaultTomTomApiKey;
  int _trafficEpoch = 0;

  LatLng? _nearbyCenter;
  double _nearbyRadiusMeters = TransitConstants.defaultNearbyRadiusMeters;
  List<NearbyStopResult> _nearbyStops = const [];
  LatLng? _userGpsLocation;

  VoidCallback? onAnimationRequested;
  double Function()? readAnimationProgress;
  void Function(TrackedRouteState routeState)? onFocusRouteRequested;
  void Function(List<LatLng> points)? onFitBoundsRequested;

  TrackerController({
    required TransitRepository transitRepository,
    required PreferencesRepository preferencesRepository,
  })  : _transitRepo = transitRepository,
        _prefsRepo = preferencesRepository;

  // ---- Read-only state getters ----

  bool get loadingCatalog => _loadingCatalog;
  bool get refreshInFlight => _refreshInFlight;
  int get secondsToRefresh => countdownNotifier.value;
  DateTime? get lastUpdated => _lastUpdated;
  String? get errorMessage => _errorMessage;
  int? get focusedRouteId => _focusedRouteId;
  int get catalogRouteCount => _transitRepo.routeCount;

  bool get trafficEnabled => _trafficEnabled && hasTrafficApiKey;
  bool get hasTrafficApiKey => _tomTomApiKey.isNotEmpty;
  String get tomTomApiKey => _tomTomApiKey;
  int get trafficEpoch => _trafficEpoch;
  String? get trafficTileUrl => trafficEnabled
      ? TransitConstants.tomTomTrafficTileUrl(_tomTomApiKey, _trafficEpoch)
      : null;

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

  // ---- Lifecycle ----

  Future<void> initialize() async {
    await _transitRepo.initCatalog();
    if (_disposed) return;

    final savedFavs = await _prefsRepo.loadFavoriteRouteIds();
    final savedKey = await _prefsRepo.loadTomTomApiKey();
    final savedTraffic = await _prefsRepo.loadTrafficEnabled();
    if (_disposed) return;
    _favoriteRouteIds
      ..clear()
      ..addAll(savedFavs);
    if (savedKey.isNotEmpty) {
      _tomTomApiKey = savedKey;
    }
    _trafficEnabled = savedTraffic && _tomTomApiKey.isNotEmpty;

    _loadingCatalog = false;
    _notifyTrafficLayer();
    _notifyHud();

    await _restoreSavedRoutes();

    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_disposed || _appPaused || _activeRoutes.isEmpty || _refreshInFlight) {
        return;
      }
      final next = countdownNotifier.value - 1;
      countdownNotifier.value = next < 0 ? 0 : next;
      if (countdownNotifier.value <= 0) {
        refreshAllActiveRoutes();
      }
    });

    _trafficRefreshTimer = Timer.periodic(
      TransitConstants.trafficRefreshInterval,
      (_) {
        if (_disposed || _appPaused || !trafficEnabled) return;
        _trafficEpoch++;
        _notifyTrafficLayer();
      },
    );
  }

  /// Pause TCP polling when the app moves to background; resume & refresh on foreground.
  void setAppPaused(bool paused) {
    if (_appPaused == paused) return;
    _appPaused = paused;
    if (!paused && _activeRoutes.isNotEmpty && !_refreshInFlight) {
      countdownNotifier.value = TransitConstants.liveRefreshInterval.inSeconds;
      refreshAllActiveRoutes(forceRefresh: true);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    _trafficRefreshTimer?.cancel();
    countdownNotifier.dispose();
    mapStaticLayerSignal.dispose();
    busLayerSignal.dispose();
    trafficLayerSignal.dispose();
    _transitRepo.dispose();
    super.dispose();
  }

  void _notifyHud() {
    if (!_disposed) notifyListeners();
  }

  void _notifyStaticMap() {
    if (!_disposed) mapStaticLayerSignal.emit();
  }

  void _notifyBusLayer() {
    if (!_disposed) busLayerSignal.emit();
  }

  void _notifyTrafficLayer() {
    if (!_disposed) trafficLayerSignal.emit();
  }

  // ---- Traffic Overlay ----

  /// Toggles traffic overlay; returns `false` if no TomTom API key is set yet.
  Future<bool> toggleTraffic() async {
    if (!hasTrafficApiKey) return false;
    _trafficEnabled = !_trafficEnabled;
    if (_trafficEnabled) _trafficEpoch++;
    _notifyTrafficLayer();
    _notifyHud();
    await _prefsRepo.saveTrafficEnabled(_trafficEnabled);
    return true;
  }

  Future<void> setTomTomApiKey(String key, {bool enableTraffic = true}) async {
    final cleaned = key.trim();
    _tomTomApiKey = cleaned.isNotEmpty
        ? cleaned
        : TransitConstants.defaultTomTomApiKey;
    _trafficEnabled = enableTraffic && hasTrafficApiKey;
    if (_trafficEnabled) _trafficEpoch++;
    _notifyTrafficLayer();
    _notifyHud();
    await _prefsRepo.saveTomTomApiKey(cleaned);
    await _prefsRepo.saveTrafficEnabled(_trafficEnabled);
  }

  // ---- Favorites ----

  Future<void> toggleFavorite(int routeId) async {
    if (_favoriteRouteIds.contains(routeId)) {
      _favoriteRouteIds.remove(routeId);
    } else {
      _favoriteRouteIds.add(routeId);
    }
    _notifyHud();
    await _prefsRepo.saveFavoriteRouteIds(_favoriteRouteIds.toList()..sort());
  }

  Future<void> showAllFavoritesOnMap() async {
    for (final route in favoriteRoutes) {
      if (_activeRoutes.containsKey(route.routeId)) continue;
      await addRoute(route, focusCamera: false);
    }
    fitAllActiveRoutes();
  }

  Future<void> toggleRoute(BusRoute route, {bool focusCamera = false}) async {
    if (_activeRoutes.containsKey(route.routeId)) {
      removeRoute(route.routeId);
    } else {
      await addRoute(route, focusCamera: focusCamera);
    }
  }

  void clearAllRoutes() {
    if (_activeRoutes.isEmpty) return;
    _activeRoutes.clear();
    _animatedBuses.clear();
    _focusedRouteId = null;
    _errorMessage = null;
    _notifyStaticMap();
    _notifyBusLayer();
    _notifyHud();
    _persistActiveRoutes();
  }

  void fitAllActiveRoutes() {
    if (_activeRoutes.isEmpty) return;
    if (_activeRoutes.length == 1) {
      onFocusRouteRequested?.call(_activeRoutes.values.first);
      return;
    }
    final allPts = <LatLng>[];
    for (final st in _activeRoutes.values) {
      allPts.addAll(st.fitBoundsPoints);
    }
    if (allPts.isNotEmpty) {
      _focusedRouteId = null;
      _notifyStaticMap();
      _notifyHud();
      onFitBoundsRequested?.call(allPts);
    }
  }

  // ---- Route Management ----

  Color _pickNextColor() {
    final used = _activeRoutes.values.map((s) => s.color).toSet();
    for (final c in AppTheme.routePalette) {
      if (!used.contains(c)) return c;
    }
    return AppTheme.routePalette[_activeRoutes.length % AppTheme.routePalette.length];
  }

  Future<String?> addRoute(
    BusRoute route, {
    RouteDirectionFilter initialFilter = RouteDirectionFilter.all,
    bool persist = true,
    bool focusCamera = true,
  }) async {
    if (_activeRoutes.containsKey(route.routeId)) {
      if (focusCamera) focusRoute(route.routeId);
      return null;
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
    if (focusCamera || _activeRoutes.length == 1) {
      _focusedRouteId = route.routeId;
    }
    _errorMessage = null;
    _notifyStaticMap();
    _notifyHud();

    if (focusCamera) onFocusRouteRequested?.call(state);
    if (persist) _persistActiveRoutes();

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
        _notifyStaticMap();
      });
    }

    _transitRepo.fetchRouteSchedule(route.routeId).then((sched) {
      if (_disposed || !_activeRoutes.containsKey(route.routeId)) return;
      if (sched != null) {
        state.schedule = sched;
        _notifyHud();
      }
    });

    await _pollSingleRoute(state, forceRefresh: true, syncImmediately: true);
    countdownNotifier.value = TransitConstants.liveRefreshInterval.inSeconds;
    return null;
  }

  void removeRoute(int routeId) {
    _activeRoutes.remove(routeId);
    _animatedBuses.removeWhere((k, _) => k.startsWith('$routeId:'));
    if (_focusedRouteId == routeId) {
      _focusedRouteId = _activeRoutes.isNotEmpty ? _activeRoutes.keys.last : null;
    }
    if (_activeRoutes.isEmpty) _errorMessage = null;
    _notifyStaticMap();
    _notifyBusLayer();
    _notifyHud();
    _persistActiveRoutes();
  }

  void setRouteFilter(int routeId, RouteDirectionFilter filter) {
    final st = _activeRoutes[routeId];
    if (st == null || st.filter == filter) return;
    st.filter = filter;
    _syncAnimatedBuses(animate: false);
    _notifyStaticMap();
    _notifyBusLayer();
    _notifyHud();
    _persistActiveRoutes();
  }

  void cycleRouteFilter(int routeId) {
    final st = _activeRoutes[routeId];
    if (st == null) return;
    final next = switch (st.filter) {
      RouteDirectionFilter.all => RouteDirectionFilter.outbound,
      RouteDirectionFilter.outbound => RouteDirectionFilter.returnDir,
      RouteDirectionFilter.returnDir => RouteDirectionFilter.all,
    };
    setRouteFilter(routeId, next);
  }

  void focusRoute(int routeId) {
    final st = _activeRoutes[routeId];
    if (st == null) return;
    if (_focusedRouteId != routeId) {
      _focusedRouteId = routeId;
      _notifyStaticMap();
      _notifyHud();
    }
    onFocusRouteRequested?.call(st);
  }

  /// Fast O(N) spatial hit-test to find the nearest visible bus stop to a tap point.
  ({BusStop stop, String routeName, bool isReturn})? hitTestStop(
    LatLng tapPoint, {
    double maxDistanceMeters = 90.0,
  }) {
    ({BusStop stop, String routeName, bool isReturn})? best;
    var bestDist = maxDistanceMeters;

    for (final st in _activeRoutes.values) {
      final tSeq = st.directions.turnaroundSeq;
      for (final stop in st.stations) {
        final isReturn = stop.sequence > tSeq;
        if (st.filter == RouteDirectionFilter.outbound && isReturn) continue;
        if (st.filter == RouteDirectionFilter.returnDir && stop.sequence < tSeq) {
          continue;
        }
        final d = GeoUtils.haversineMeters(
          tapPoint.latitude,
          tapPoint.longitude,
          stop.latitude,
          stop.longitude,
        );
        if (d < bestDist) {
          bestDist = d;
          best = (stop: stop, routeName: st.route.name, isReturn: isReturn);
        }
      }
    }
    return best;
  }

  // ---- Live Polling & Smart Diff Animation ----

  Future<void> refreshAllActiveRoutes({bool forceRefresh = true}) async {
    if (_refreshInFlight || _activeRoutes.isEmpty) return;
    _refreshInFlight = true;
    _notifyHud();

    var anyCountChanged = false;
    try {
      for (final st in _activeRoutes.values.toList()) {
        if (_disposed || _appPaused) break;
        if (!_activeRoutes.containsKey(st.route.routeId)) continue;
        final changed = await _pollSingleRoute(
          st,
          forceRefresh: forceRefresh,
          syncImmediately: false,
        );
        if (changed) anyCountChanged = true;
      }
      if (!_disposed && _activeRoutes.isNotEmpty) {
        final anyMoved = _syncAnimatedBuses(animate: true);
        if (anyMoved || anyCountChanged) {
          _notifyBusLayer();
        }
      }
    } finally {
      if (!_disposed) {
        _refreshInFlight = false;
        countdownNotifier.value = TransitConstants.liveRefreshInterval.inSeconds;
        _notifyHud();
      }
    }
  }

  Future<bool> _pollSingleRoute(
    TrackedRouteState st, {
    bool forceRefresh = false,
    bool syncImmediately = true,
  }) async {
    try {
      final buses = await _transitRepo.fetchLiveBuses(
        routeId: st.route.routeId,
        stations: st.stations,
        directions: st.directions,
        segmentGeometries: st.geometry?.segments,
        forceRefresh: forceRefresh,
      );
      if (_disposed) return false;

      final countChanged = st.allBuses.length != buses.length;
      st.allBuses = buses;
      _lastUpdated = DateTime.now();
      _errorMessage = null;

      if (syncImmediately) {
        final anyMoved = _syncAnimatedBuses(animate: true);
        if (anyMoved || countChanged) {
          _notifyBusLayer();
        }
        _notifyHud();
      }
      return countChanged;
    } catch (e) {
      if (_disposed) return false;
      _errorMessage = 'app.uscc.mn:63002 холболтын алдаа: $e';
      if (syncImmediately) _notifyHud();
      return false;
    }
  }

  /// Syncs animated bus states and returns `true` ONLY if any bus appeared,
  /// disappeared, or moved — avoiding pointless 60 FPS animation ticks when buses are stationary!
  bool _syncAnimatedBuses({required bool animate}) {
    final nextKeys = <String>{};
    final t = Curves.easeInOut.transform(readAnimationProgress?.call() ?? 1.0);
    var anyMoved = false;
    var structureChanged = false;

    for (final st in _activeRoutes.values) {
      for (final bus in st.visibleBuses) {
        final key = '${st.route.routeId}:${bus.id}';
        nextKeys.add(key);
        final target = bus.latLng;
        final targetHeading = (bus.heading ?? 0).toDouble();

        final prev = _animatedBuses[key];
        if (prev == null || !animate) {
          structureChanged = true;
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

          final moved = (target.latitude - curLat).abs() > 1e-6 ||
              (target.longitude - curLon).abs() > 1e-6 ||
              (targetHeading - (curHeading % 360)).abs() > 1.5;

          if (moved) anyMoved = true;

          _animatedBuses[key] = AnimatedBusState(
            from: moved ? LatLng(curLat, curLon) : target,
            to: target,
            fromHeading: moved ? curHeading : targetHeading,
            toHeading: moved
                ? GeoUtils.shortestAngleTarget(curHeading, targetHeading)
                : targetHeading,
            bus: bus,
            color: st.color,
            routeName: st.route.name,
          );
        }
      }
    }

    final prevLen = _animatedBuses.length;
    _animatedBuses.removeWhere((k, _) => !nextKeys.contains(k));
    if (_animatedBuses.length != prevLen) structureChanged = true;

    if (animate && anyMoved) {
      onAnimationRequested?.call();
    }
    return anyMoved || structureChanged;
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
    _notifyStaticMap();
    _notifyHud();
  }

  void setNearbyRadius(double radiusMeters, LatLng fallbackCenter) {
    _nearbyRadiusMeters = radiusMeters;
    updateNearbySearch(_nearbyCenter ?? fallbackCenter);
  }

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
