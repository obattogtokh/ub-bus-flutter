import 'dart:async';
import 'dart:collection';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../../app/app_theme.dart';
import '../../../core/constants/transit_constants.dart';
import '../../../core/utils/geo_utils.dart';
import '../../../core/utils/road_side.dart';
import '../../../data/datasources/foreground_location.dart';
import '../../../data/datasources/dock_traffic.dart';
import '../../../data/repositories/preferences_repository.dart';
import '../../../data/repositories/transit_repository.dart';
import '../../../domain/entities/bus_route.dart';
import '../../../domain/entities/bus_stop.dart';
import 'tracked_route_state.dart';
import 'stop_board.dart';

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
  final _recentIds = <int>[];
  List<BusRoute> get recentRoutes =>
      _recentIds.map(_transitRepo.getRouteById).whereType<BusRoute>().toList();

  Future<void> toggleSearchRoute(BusRoute route) async {
    if (!isRouteTracked(route.routeId) &&
        _recentIds.firstOrNull != route.routeId) {
      _recentIds.remove(route.routeId);
      _recentIds.insert(0, route.routeId);
      if (_recentIds.length > 10) _recentIds.removeLast();
      unawaited(_saveHistory());
    }
    await toggleRoute(route);
  }

  void clearRecentRoutes() {
    _recentIds.clear();
    _notifyHud();
    unawaited(_saveHistory());
  }

  Future<void> _saveHistory() async {
    try {
      await _prefsRepo.saveRecentRoutes(_recentIds.toList());
    } catch (error) {
      debugPrint('Could not save local route history: $error');
    }
  }

  final Set<int> _favoriteRouteIds = {};

  /// Fires once per second for ONLY the tiny countdown text (zero map rebuilds!).
  final ValueNotifier<int> countdownNotifier = ValueNotifier<int>(
    TransitConstants.liveRefreshInterval.inSeconds,
  );

  /// Fires ONLY when route polylines, stop circles, direction filters, or nearby pins change.
  final LayerSignal mapStaticLayerSignal = LayerSignal();

  final LayerSignal statusSignal = LayerSignal();
  final LayerSignal nearbySignal = LayerSignal();
  final LayerSignal locationLayerSignal = LayerSignal();

  /// Live positions and GPS-based highlighting.

  final LayerSignal busLayerSignal = LayerSignal();

  /// Fires ONLY when traffic overlay toggles, key changes, or 2-min epoch ticks.
  final LayerSignal trafficLayerSignal = LayerSignal();

  Timer? _ticker;
  Timer? _trafficRefreshTimer;
  bool _disposed = false;
  bool _appPaused = false;

  bool _loadingCatalog = true;
  bool _refreshInFlight = false;
  int? _focusedRouteId;

  bool _trafficEnabled = false;
  String _tomTomApiKey = TransitConstants.defaultTomTomApiKey;
  int _trafficEpoch = 0;

  LatLng? _nearbyCenter;
  double _nearbyRadiusMeters = TransitConstants.defaultNearbyRadiusMeters;
  List<NearbyStopResult> _nearbyStops = const [];
  LatLng? _userGpsLocation;
  double? _accuracy;
  bool _followNearby = false;
  List<BusStop> _closest = const [];
  bool _autoSide = false;
  final _templates = <String, List<SavedRouteEntry>>{};
  late final ForegroundLocation _location;
  bool get autoSide => _autoSide;
  double? get gpsAccuracy => _accuracy;
  List<BusStop> get closestStops => _closest;
  Iterable<String> get templateNames => _templates.keys;
  bool isHighlighted(AnimatedBusState state) =>
      _closest.isEmpty ||
      ((state.bus.segmentFlag == 1 || state.bus.segmentFlag == 2) &&
          _closest.any((s) => s.stationId == state.stationId));

  VoidCallback? onAnimationRequested;
  double Function()? readAnimationProgress;
  void Function(TrackedRouteState routeState)? onFocusRouteRequested;
  void Function(List<LatLng> points)? onFitBoundsRequested;

  TrackerController({
    required TransitRepository transitRepository,
    required PreferencesRepository preferencesRepository,
    GeolocatorPlatform? gps,
  }) : _transitRepo = transitRepository,
       _prefsRepo = preferencesRepository {
    _location = ForegroundLocation(_onPosition, platform: gps);
  }

  // ---- Read-only state getters ----

  bool get loadingCatalog => _loadingCatalog;
  bool get refreshInFlight => _refreshInFlight;
  int get secondsToRefresh => countdownNotifier.value;
  DateTime? get lastUpdated {
    DateTime? latest;
    for (final st in _activeRoutes.values) {
      final time = st.receivedAt;
      if (time != null && (latest == null || time.isAfter(latest))) {
        latest = time;
      }
    }
    return latest;
  }

  String? get errorMessage {
    final failed = _activeRoutes.values
        .where((s) => s.failed)
        .map((s) => s.route.name);
    return failed.isEmpty
        ? null
        : '${failed.join(", ")} · Мэдээлэл шинэчлэгдсэнгүй. Дахин холбогдож байна…';
  }

  int? get focusedRouteId => _focusedRouteId;
  int get catalogRouteCount => _transitRepo.routeCount;

  bool get trafficEnabled => _trafficEnabled;
  String _dockKey = '';
  String get dockKey => _dockKey;
  List<TrafficRoad> trafficRoads = const [];
  String? trafficNotice;
  bool get hasTrafficApiKey => _tomTomApiKey.isNotEmpty || _dockKey.isNotEmpty;
  String get tomTomApiKey => _tomTomApiKey;
  int get trafficEpoch => _trafficEpoch;
  String? get trafficTileUrl =>
      trafficEnabled && _dockKey.isEmpty && _tomTomApiKey.isNotEmpty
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

  String get formattedLastUpdated => TrackedRouteState.clock(lastUpdated);

  List<BusRoute> searchCatalog(String query) =>
      _transitRepo.searchRoutes(query);

  StopBoard boardFor(BusStop stop) =>
      StopBoard(stop, _transitRepo, activeRoutes);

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

    _autoSide = await _prefsRepo.loadAutoSide();
    _templates.addAll(await _prefsRepo.loadTemplates());
    final saved = await _prefsRepo.loadSavedRoutes();
    _recentIds
      ..clear()
      ..addAll((await _prefsRepo.loadRecentRoutes()).take(10));
    final savedFavs = await _prefsRepo.loadFavoriteRouteIds();
    final savedKey = await _prefsRepo.loadTomTomApiKey();
    _dockKey = await _prefsRepo.loadDockKey();
    final savedTraffic = await _prefsRepo.loadTrafficEnabled();
    if (_disposed) return;
    _favoriteRouteIds
      ..clear()
      ..addAll(savedFavs);
    if (savedKey.isNotEmpty) {
      _tomTomApiKey = savedKey;
    }
    _trafficEnabled = savedTraffic;

    _loadingCatalog = false;
    _notifyTrafficLayer();
    _notifyHud();

    if (!_appPaused) unawaited(_location.start(ask: true));
    _replaceRoutes(saved);

    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_disposed || _appPaused || _activeRoutes.isEmpty) {
        return;
      }
      final next = countdownNotifier.value - 1;
      countdownNotifier.value = next < 0 ? 0 : next;
      if (countdownNotifier.value <= 0 && !_refreshInFlight) {
        refreshAllActiveRoutes();
      }
    });

    _trafficRefreshTimer = Timer.periodic(
      TransitConstants.trafficRefreshInterval,
      (_) {
        if (_disposed || _appPaused || !trafficEnabled) return;
        _notifyTrafficLayer();
      },
    );
  }

  /// Pause TCP polling when the app moves to background; resume & refresh on foreground.
  void setAppPaused(bool paused) {
    if (_appPaused == paused) return;
    _appPaused = paused;
    if (paused) {
      _location.stop();
    } else if (!_loadingCatalog) {
      unawaited(_location.start());
      if (trafficEnabled) _notifyTrafficLayer();
    }
    if (!paused && _activeRoutes.isNotEmpty && !_refreshInFlight) {
      countdownNotifier.value = TransitConstants.liveRefreshInterval.inSeconds;
      refreshAllActiveRoutes(forceRefresh: true);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _location.stop();
    _ticker?.cancel();
    _trafficRefreshTimer?.cancel();
    countdownNotifier.dispose();
    mapStaticLayerSignal.dispose();
    busLayerSignal.dispose();
    statusSignal.dispose();
    nearbySignal.dispose();
    locationLayerSignal.dispose();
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
    if (_disposed) return;
    _trafficEpoch++;
    if (!trafficEnabled || _dockKey.isEmpty) {
      trafficRoads = const [];
      trafficNotice = null;
    } else if (!_appPaused) {
      unawaited(_refreshDock(_trafficEpoch));
    }
    trafficLayerSignal.emit();
  }

  Future<void> _refreshDock(int epoch) async {
    if (trafficRoads.isEmpty) trafficNotice = 'Замын мэдээлэл татаж байна…';
    try {
      final roads = await DockTraffic.fetch(_dockKey);
      if (_disposed || epoch != _trafficEpoch) return;
      trafficRoads = roads;
      trafficNotice = roads.isEmpty ? 'Dock · Замын шинэ хэмжилт алга' : null;
    } catch (_) {
      if (_disposed || epoch != _trafficEpoch) return;
      trafficRoads = const [];
      trafficNotice = 'Dock · Түлхүүр эсвэл холболтоо шалгана уу';
    }
    trafficLayerSignal.emit();
    _notifyHud();
  }

  Future<void> setDockKey(String key) async {
    _dockKey = key.trim();
    if (_dockKey.isNotEmpty) _trafficEnabled = true;
    _notifyTrafficLayer();
    _notifyHud();
    await _prefsRepo.saveDockKey(_dockKey);
    await _prefsRepo.saveTrafficEnabled(_trafficEnabled);
  }

  // ---- Traffic Overlay ----

  /// Without a provider key, show measured bus segment speeds.
  Future<void> toggleTraffic() async {
    _trafficEnabled = !_trafficEnabled;
    _notifyTrafficLayer();
    _notifyHud();
    await _prefsRepo.saveTrafficEnabled(_trafficEnabled);
  }

  Future<void> setTomTomApiKey(String key, {bool enableTraffic = true}) async {
    final cleaned = key.trim();
    _tomTomApiKey = cleaned.isNotEmpty
        ? cleaned
        : TransitConstants.defaultTomTomApiKey;
    _trafficEnabled = enableTraffic && hasTrafficApiKey;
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
      unawaited(addRoute(route, focusCamera: false));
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
    return AppTheme.routePalette[_activeRoutes.length %
        AppTheme.routePalette.length];
  }

  Future<String?> addRoute(
    BusRoute route, {
    RouteDirectionFilter initialFilter = RouteDirectionFilter.all,
    bool persist = true,
    bool pinned = false,
    bool focusCamera = true,
  }) async {
    if (_activeRoutes.containsKey(route.routeId)) {
      if (focusCamera) focusRoute(route.routeId);
      return null;
    }

    final stations = _transitRepo.getRouteStations(route.routeId);
    final directions = _transitRepo.getRouteDirections(route.routeId);
    final state =
        TrackedRouteState(
            route: route,
            color: _pickNextColor(),
            stations: stations,
            directions: directions,
          )
          ..manualFilter = initialFilter
          ..pinned = pinned;
    _applySide(state);
    _activeRoutes[route.routeId] = state;
    if (focusCamera || _activeRoutes.length == 1) {
      _focusedRouteId = route.routeId;
    }
    // A template publishes the entire selection together in _replaceRoutes.
    if (persist || focusCamera) {
      _notifyStaticMap();
      _notifyHud();
    }

    if (focusCamera) onFocusRouteRequested?.call(state);
    if (persist) _persistActiveRoutes();

    unawaited(_loadGeometry(state));
    if (!_appPaused) {
      await _pollSingleRoute(state, forceRefresh: true);
      if (!_current(state)) return null;
      if (_appPaused || state.failed) return null;
      final schedule = await _transitRepo.fetchRouteSchedule(route.routeId);
      if (_current(state) && schedule != null) {
        state.schedule = schedule;
        _notifyHud();
      }
    }
    return null;
  }

  bool _current(TrackedRouteState st) =>
      !_disposed && identical(_activeRoutes[st.route.routeId], st);

  Future<void> _loadGeometry(TrackedRouteState st) async {
    final id = st.route.routeId;
    final cached = await _transitRepo.getCachedGeometry(id);
    if (!_current(st)) return;
    final geometry =
        cached ??
        await _transitRepo.fetchRoadGeometry(
          routeId: id,
          stations: st.stations,
          directions: st.directions,
        );
    if (!_current(st)) return;
    st.geometry = geometry;
    if (_applySide(st)) {
      _filtersChanged();
    } else {
      _notifyStaticMap();
    }
  }

  void removeRoute(int routeId) {
    _activeRoutes.remove(routeId);
    _animatedBuses.removeWhere((k, _) => k.startsWith('$routeId:'));
    if (_focusedRouteId == routeId) {
      _focusedRouteId = _activeRoutes.isNotEmpty
          ? _activeRoutes.keys.last
          : null;
    }
    _notifyStaticMap();
    _notifyBusLayer();
    _notifyHud();
    _persistActiveRoutes();
  }

  void setRouteFilter(int routeId, RouteDirectionFilter filter) {
    final st = _activeRoutes[routeId];
    if (st == null) return;
    st.manualFilter = filter;
    st.automaticFilter = null;
    st.pinned = _autoSide;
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

  BusStop? station(int? id) => id == null ? null : _transitRepo.station(id);

  BusStop? hitTestStop(LatLng tapPoint, {double maxDistanceMeters = 90.0}) {
    BusStop? best;
    var bestDist = maxDistanceMeters;
    void consider(BusStop stop) {
      final d = GeoUtils.haversineMeters(
        tapPoint.latitude,
        tapPoint.longitude,
        stop.latitude,
        stop.longitude,
      );
      if (d < bestDist) {
        bestDist = d;
        best = stop;
      }
    }

    for (final stop in _closest) {
      consider(stop);
    }
    for (final nearby in _nearbyStops) {
      consider(nearby.stop);
    }
    for (final st in _activeRoutes.values) {
      final turn = st.directions.turnaroundSeq;
      for (final stop in st.stations) {
        if (st.filter == RouteDirectionFilter.outbound &&
            stop.sequence > turn) {
          continue;
        }
        if (st.filter == RouteDirectionFilter.returnDir &&
            stop.sequence < turn) {
          continue;
        }
        consider(stop);
      }
    }
    return best;
  }

  // ---- Live Polling & Smart Diff Animation ----

  Future<void> refreshAllActiveRoutes({bool forceRefresh = true}) async {
    if (_disposed || _appPaused || _refreshInFlight || _activeRoutes.isEmpty) {
      return;
    }
    _refreshInFlight = true;
    // Count from the start, so network latency is not added to every cycle.
    countdownNotifier.value = TransitConstants.liveRefreshInterval.inSeconds;
    if (!_disposed) statusSignal.emit();
    try {
      for (final st in _activeRoutes.values.toList()) {
        if (_disposed || _appPaused) break;
        if (!_current(st) || st.polling) continue;
        await _pollSingleRoute(st, forceRefresh: forceRefresh);
      }
    } finally {
      _refreshInFlight = false;
      if (!_disposed) statusSignal.emit();
    }
  }

  Future<void> _pollSingleRoute(
    TrackedRouteState st, {
    required bool forceRefresh,
  }) async {
    st.polling = true;
    final wasFailed = st.failed;
    final bool changed;
    try {
      final buses = await _transitRepo.fetchLiveBuses(
        routeId: st.route.routeId,
        stations: st.stations,
        directions: st.directions,
        segmentGeometries: st.geometry?.segments,
        forceRefresh: forceRefresh,
      );
      if (!_current(st) || _appPaused) return;
      changed = st.acceptSnapshot(buses, DateTime.now());
    } catch (_) {
      if (!_current(st) || _appPaused) return;
      st.failed = true;
      _notifyHud();
      return;
    } finally {
      st.polling = false;
    }
    // Publish immediately. A timeout on another line must not hide this reply.
    if (changed && _syncAnimatedBuses(animate: true)) _notifyBusLayer();
    if (changed || wasFailed) _notifyHud();
    if (!_disposed) statusSignal.emit();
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
            key: key,
            from: target,
            to: target,
            fromHeading: targetHeading,
            toHeading: targetHeading,
            bus: bus,
            color: st.color,
            routeId: st.route.routeId,
            routeName: st.route.name,
            stationId: st.stopBySeq[bus.stationSeq]?.stationId,
          );
        } else {
          if (prev.from == prev.to &&
              prev.to == target &&
              prev.fromHeading == prev.toHeading &&
              prev.toHeading == targetHeading &&
              prev.bus.heading == bus.heading &&
              prev.bus.segmentFlag == bus.segmentFlag &&
              prev.bus.stationSeq == bus.stationSeq) {
            continue;
          }
          final curLat =
              prev.from.latitude + (prev.to.latitude - prev.from.latitude) * t;
          final curLon =
              prev.from.longitude +
              (prev.to.longitude - prev.from.longitude) * t;
          final curHeading =
              prev.fromHeading + (prev.toHeading - prev.fromHeading) * t;

          final moved =
              (target.latitude - curLat).abs() > 1e-6 ||
              (target.longitude - curLon).abs() > 1e-6 ||
              (targetHeading - (curHeading % 360)).abs() > 1.5;

          if (prev.bus.segmentFlag != bus.segmentFlag ||
              prev.bus.stationSeq != bus.stationSeq) {
            structureChanged = true;
          }
          if (moved) anyMoved = true;

          _animatedBuses[key] = AnimatedBusState(
            key: key,
            from: moved ? LatLng(curLat, curLon) : target,
            to: target,
            fromHeading: moved ? curHeading : targetHeading,
            toHeading: moved
                ? GeoUtils.shortestAngleTarget(curHeading, targetHeading)
                : targetHeading,
            bus: bus,
            color: st.color,
            routeId: st.route.routeId,
            routeName: st.route.name,
            stationId: st.stopBySeq[bus.stationSeq]?.stationId,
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

  void updateNearbySearch(LatLng center, {bool followGps = false}) {
    if (_disposed) return;
    _followNearby = followGps;
    _nearbyCenter = center;
    _nearbyStops = _transitRepo.findNearbyStops(
      center.latitude,
      center.longitude,
      radiusMeters: _nearbyRadiusMeters,
      limit: 15,
    );
    nearbySignal.emit();
  }

  void setNearbyRadius(double radiusMeters, LatLng fallbackCenter) {
    _nearbyRadiusMeters = radiusMeters;
    updateNearbySearch(
      _nearbyCenter ?? fallbackCenter,
      followGps: _followNearby,
    );
  }

  Future<({LatLng target, String? notice})> locateAndSearchNearby(
    LatLng fallbackCenter,
  ) async {
    final pos = await _location.locate();
    if (pos == null) {
      updateNearbySearch(fallbackCenter);
      return (
        target: fallbackCenter,
        notice: _location.notice ?? 'GPS дохио хүлээж байна.',
      );
    }
    final target = LatLng(pos.latitude, pos.longitude);
    updateNearbySearch(target, followGps: true);
    return (target: target, notice: null);
  }

  void _onPosition(Position? pos) {
    if (_disposed) return;
    _accuracy = pos?.accuracy;
    final point = _userGpsLocation = pos == null
        ? null
        : LatLng(pos.latitude, pos.longitude);
    final previousStops = _closest;
    _closest = point == null || pos!.accuracy > 100
        ? const []
        : _transitRepo
              .findNearbyStops(
                point.latitude,
                point.longitude,
                radiusMeters: double.infinity,
                limit: 3,
              )
              .map((n) => n.stop)
              .toList();
    var changed = false;
    for (final state in _activeRoutes.values) {
      if (_applySide(state)) changed = true;
    }
    locationLayerSignal.emit();
    if (changed) {
      _syncAnimatedBuses(animate: false);
      _notifyStaticMap();
    }
    if (changed ||
        previousStops.length != _closest.length ||
        !_closest.every(previousStops.contains)) {
      _notifyBusLayer();
    }
    if (_followNearby && point != null) {
      updateNearbySearch(point, followGps: true);
    } else {
      if (_followNearby && point == null) {
        _nearbyCenter = null;
        _nearbyStops = const [];
        nearbySignal.emit();
      }
    }
    if (changed) _notifyHud();
  }

  bool _applySide(TrackedRouteState state) {
    final before = state.filter;
    final point = _userGpsLocation;
    state.automaticFilter = !_autoSide || state.pinned || point == null
        ? null
        : inferRoadSide(
            user: point,
            accuracy: _accuracy!,
            stops: state.stations,
            turnaround: state.directions.turnaroundSeq,
            geometry: state.geometry,
          );
    return state.filter != before;
  }

  void _filtersChanged() {
    _syncAnimatedBuses(animate: false);
    _notifyStaticMap();
    _notifyBusLayer();
    _notifyHud();
  }

  Future<void> setAutoSide(bool enabled) async {
    _autoSide = enabled;
    for (final state in _activeRoutes.values) {
      state.pinned = false;
      _applySide(state);
    }
    _filtersChanged();
    await _prefsRepo.saveAutoSide(enabled);
    await _persistActiveRoutes();
  }

  // ---- Templates and last selection ----

  List<SavedRouteEntry> _selection({bool snapshot = false}) => [
    for (final st in _activeRoutes.values)
      SavedRouteEntry(
        routeId: st.route.routeId,
        filter: snapshot ? st.filter : st.manualFilter,
        pinned: snapshot || st.pinned,
      ),
  ];

  Future<void> _persistActiveRoutes() =>
      _prefsRepo.saveActiveRoutes(_selection());

  bool matchesTemplate(String name) {
    final entries = _templates[name];
    return entries != null &&
        entries.length == _activeRoutes.length &&
        entries.every((e) => _activeRoutes[e.routeId]?.filter == e.filter);
  }

  Future<bool> saveTemplate(String name) async {
    name = name.trim();
    if (name.isEmpty || _activeRoutes.isEmpty) return false;
    return _writeTemplates({..._templates, name: _selection(snapshot: true)});
  }

  Map<int, RouteDirectionFilter> templateDraft(String name) => {
    for (final entry in _templates[name] ?? const <SavedRouteEntry>[])
      entry.routeId: entry.filter,
  };

  BusRoute? catalogRoute(int id) => _transitRepo.getRouteById(id);
  RouteDirections catalogDirections(int id) =>
      _transitRepo.getRouteDirections(id);

  Future<bool> updateTemplate(
    String original,
    String name,
    Map<int, RouteDirectionFilter> routes,
  ) async {
    name = name.trim();
    if (!_templates.containsKey(original) ||
        name.isEmpty ||
        routes.isEmpty ||
        (original != name && _templates.containsKey(name))) {
      return false;
    }
    final updated = [
      for (final e in routes.entries)
        SavedRouteEntry(routeId: e.key, filter: e.value, pinned: true),
    ];
    // Rename and replace the selection in one write, keeping its strip position.
    return _writeTemplates({
      for (final e in _templates.entries)
        if (e.key == original) name: updated else e.key: e.value,
    });
  }

  Future<bool> deleteTemplate(String name) =>
      _writeTemplates({..._templates}..remove(name));

  Future<bool> _writeTemplates(Map<String, List<SavedRouteEntry>> next) async {
    try {
      if (!await _prefsRepo.saveTemplates(next)) return false;
      _templates
        ..clear()
        ..addAll(next);
      _notifyHud();
      return true;
    } catch (_) {
      return false;
    }
  }

  void applyTemplate(String name) {
    final entries = _templates[name];
    if (entries == null || entries.isEmpty) return;
    _replaceRoutes(entries);
    _persistActiveRoutes();
  }

  void _replaceRoutes(List<SavedRouteEntry> entries) {
    final valid = entries
        .where((e) => _transitRepo.getRouteById(e.routeId) != null)
        .toList();
    if (valid.isEmpty) return;
    // Keep existing routes and their palette slots while allocating new ones.
    final wanted = valid.map((e) => e.routeId).toSet();
    _activeRoutes.removeWhere((id, _) => !wanted.contains(id));
    _focusedRouteId = null;
    for (final e in valid) {
      final existing = _activeRoutes[e.routeId];
      if (existing != null) {
        existing.manualFilter = e.filter;
        existing.pinned = e.pinned;
        _applySide(existing);
      } else {
        unawaited(
          addRoute(
            _transitRepo.getRouteById(e.routeId)!,
            initialFilter: e.filter,
            pinned: e.pinned,
            persist: false,
            focusCamera: false,
          ),
        );
      }
    }
    final ordered = {for (final id in wanted) id: _activeRoutes[id]!};
    _activeRoutes
      ..clear()
      ..addAll(ordered);
    _focusedRouteId = wanted.length == 1 ? wanted.first : null;
    _filtersChanged();
    fitAllActiveRoutes();
  }
}
