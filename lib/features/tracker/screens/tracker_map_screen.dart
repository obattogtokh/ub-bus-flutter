import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/constants/transit_constants.dart';
import '../../../domain/entities/bus_route.dart';
import '../../../domain/entities/bus_stop.dart';
import 'stop_board_screen.dart';
import '../state/tracked_route_state.dart';
import '../state/tracker_controller.dart';
import '../widgets/active_route_chips.dart';
import '../widgets/active_routes_sheet.dart';
import '../widgets/detail_sheets.dart';
import '../widgets/live_status_bar.dart';
import '../widgets/nearby_stops_sheet.dart';
import '../widgets/route_search_sheet.dart';
import '../widgets/saved_routes_sheet.dart';
import '../widgets/speed_layer.dart';
import '../widgets/top_search_bar.dart';
import '../widgets/template_strip.dart';
import '../widgets/tracker_map_view.dart';
import '../widgets/traffic_settings_sheet.dart';

/// Main tracker screen with strict rebuild isolation & app lifecycle management.
/// - Map stays mounted and NEVER rebuilds when HUD or countdown updates.
/// - HUD rebuilds ONLY on discrete controller state changes (never at 60 FPS!).
/// - Polling automatically pauses when backgrounded to preserve battery & network.
class TrackerMapScreen extends StatefulWidget {
  final TrackerController controller;

  const TrackerMapScreen({super.key, required this.controller});

  @override
  State<TrackerMapScreen> createState() => _TrackerMapScreenState();
}

class _TrackerMapScreenState extends State<TrackerMapScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final MapController _mapController = MapController();
  late final AnimationController _busAnimController;

  TrackerController get _ctrl => widget.controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _busAnimController = AnimationController(
      vsync: this,
      duration: TransitConstants.busAnimationDuration,
    );

    _ctrl.readAnimationProgress = () => _busAnimController.value;
    _ctrl.onAnimationRequested = () => _busAnimController.forward(from: 0);
    _ctrl.onFocusRouteRequested = _fitRoute;
    _ctrl.onFitBoundsRequested = _fitPoints;
    _ctrl.initialize();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final paused =
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden;
    _ctrl.setAppPaused(paused);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ctrl.onAnimationRequested = null;
    _ctrl.readAnimationProgress = null;
    _ctrl.onFocusRouteRequested = null;
    _ctrl.onFitBoundsRequested = null;
    _busAnimController.dispose();
    super.dispose();
  }

  void _fitRoute(TrackedRouteState st) => _fitPoints(st.fitBoundsPoints);

  void _fitPoints(List<LatLng> pts) {
    if (pts.length >= 2) {
      _mapController.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(pts),
          padding: EdgeInsets.fromLTRB(
            32,
            (MediaQuery.sizeOf(context).height * .32).clamp(95, 210),
            32,
            98,
          ),
        ),
      );
    } else if (pts.length == 1) {
      _mapController.move(pts.first, 14);
    }
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 3)),
    );
  }

  Future<void> _handleToggleRoute(BusRoute route) async {
    await _ctrl.toggleRoute(route, focusCamera: false);
  }

  Future<void> _handleLocateUser() async {
    final res = await _ctrl.locateAndSearchNearby(_mapController.camera.center);
    if (!mounted) return;
    if (res.notice != null) {
      _showSnack(res.notice!);
    } else {
      _mapController.move(res.target, 15);
    }
  }

  void _openSearchSheet() {
    showRouteSearchSheet(
      context: context,
      changes: _ctrl,
      onSearch: _ctrl.searchCatalog,
      isTracked: _ctrl.isRouteTracked,
      getActiveCount: () => _ctrl.activeRoutes.length,
      isFavorite: _ctrl.isFavorite,
      onToggleFavorite: _ctrl.toggleFavorite,
      onToggleRoute: _ctrl.toggleSearchRoute,
      getRecent: () => _ctrl.recentRoutes,
      onClearRecent: _ctrl.clearRecentRoutes,
      onClearAll: _ctrl.clearAllRoutes,
      onViewOnMap: _ctrl.fitAllActiveRoutes,
    );
  }

  void _openSavedSheet() {
    showSavedRoutesSheet(
      context: context,
      changes: _ctrl,
      getFavorites: () => _ctrl.favoriteRoutes,
      isTracked: _ctrl.isRouteTracked,
      onToggleRoute: _handleToggleRoute,
      onToggleFavorite: _ctrl.toggleFavorite,
      onShowAllOnMap: _ctrl.showAllFavoritesOnMap,
    );
  }

  void _openArrivals(BusStop stop) {
    final board = _ctrl.boardFor(stop);
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => StopBoardScreen(board: board)),
    );
  }

  void _openNearbySheet() {
    if (_ctrl.nearbyCenter == null) {
      final gps = _ctrl.userGpsLocation;
      _ctrl.updateNearbySearch(
        gps ?? _mapController.camera.center,
        followGps: gps != null,
      );
    }
    showNearbyStopsSheet(
      context: context,
      changes: Listenable.merge([_ctrl, _ctrl.nearbySignal]),
      getStops: () => _ctrl.nearbyStops,
      getRadiusMeters: () => _ctrl.nearbyRadiusMeters,
      isTracked: _ctrl.isRouteTracked,
      getActiveCount: () => _ctrl.activeRoutes.length,
      onUseGps: _handleLocateUser,
      onUseMapCenter: () =>
          _ctrl.updateNearbySearch(_mapController.camera.center),
      onRadiusChanged: (r) =>
          _ctrl.setNearbyRadius(r, _mapController.camera.center),
      onArrivals: _openArrivals,
      onPanToStop: (pt) => _mapController.move(pt, 15.5),
      onToggleRoute: _handleToggleRoute,
    );
  }

  void _openActiveRoutesManager() {
    showActiveRoutesSheet(context: context, controller: _ctrl);
  }

  void _openTrafficSettings() {
    showTrafficSettingsSheet(context: context, controller: _ctrl);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // Map widget NEVER rebuilds from HUD or 1-second timer notifications
          TrackerMapView(
            mapController: _mapController,
            controller: _ctrl,
            busAnimation: _busAnimController,
            onLongPressMap: (latLng) {
              _ctrl.updateNearbySearch(latLng);
              _openNearbySheet();
            },
            onStopTap: _openArrivals,
            onBusTap: (marker) {
              // The marker can be unchanged across multiple fresh responses.
              final state = _ctrl.animatedBuses[marker.key] ?? marker;
              final stop = _ctrl.station(state.stationId);
              showBusDetailsSheet(
                context,
                state,
                receivedAt: _ctrl.activeRoutes[state.routeId]?.receivedAt,
                onArrivals: stop == null ? null : () => _openArrivals(stop),
              );
            },
          ),

          // Top HUD: listens ONLY to discrete HUD changes (zero 60fps animation rebuilds!)
          SafeArea(
            child: ListenableBuilder(
              listenable: _ctrl,
              builder: (_, _) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TopSearchBar(
                    loading: _ctrl.loadingCatalog,
                    totalRoutes: _ctrl.catalogRouteCount,
                    favoriteCount: _ctrl.favoriteCount,
                    onSearchTap: _openSearchSheet,
                    onSavedTap: _openSavedSheet,
                    onNearbyTap: _openNearbySheet,
                  ),
                  ActiveRouteChips(
                    routes: _ctrl.activeRoutes.values,
                    focusedRouteId: _ctrl.focusedRouteId,
                    onFocusRoute: _ctrl.focusRoute,
                    onCycleFilter: _ctrl.cycleRouteFilter,
                    onRemoveRoute: _ctrl.removeRoute,
                    onOpenManager: _openActiveRoutesManager,
                  ),
                  if (!_ctrl.loadingCatalog)
                    TemplateStrip(
                      controller: _ctrl,
                      onSettings: _openTrafficSettings,
                    ),
                  if (_ctrl.errorMessage != null)
                    _ErrorBanner(message: _ctrl.errorMessage!),
                ],
              ),
            ),
          ),

          Positioned(
            left: 12,
            right: 66,
            bottom: 80,
            child: SafeArea(
              top: false,
              child: ListenableBuilder(
                listenable: Listenable.merge([_ctrl, _ctrl.trafficLayerSignal]),
                builder: (_, _) => _ctrl.trafficEnabled
                    ? Align(
                        alignment: Alignment.centerLeft,
                        child: SpeedLegend(controller: _ctrl),
                      )
                    : const SizedBox.shrink(),
              ),
            ),
          ),
          // Floating Traffic Toggle Button (right above GPS/Refresh FABs)
          Positioned(
            right: 12,
            bottom: 72,
            child: SafeArea(
              top: false,
              child: ListenableBuilder(
                listenable: _ctrl,
                builder: (_, _) => _TrafficToggleButton(
                  enabled: _ctrl.trafficEnabled,
                  onTap: _ctrl.toggleTraffic,
                  onLongPress: _openTrafficSettings,
                ),
              ),
            ),
          ),

          // Bottom Live Status Bar: countdown ticks inside its own ValueListenableBuilder!
          Positioned(
            left: 12,
            right: 12,
            bottom: 14,
            child: SafeArea(
              top: false,
              child: ListenableBuilder(
                listenable: Listenable.merge([_ctrl, _ctrl.statusSignal]),
                builder: (_, _) => LiveStatusBar(
                  activeRouteCount: _ctrl.activeRoutes.length,
                  totalVisibleBuses: _ctrl.totalVisibleBuses,
                  lastUpdatedText: _ctrl.formattedLastUpdated,
                  refreshInFlight: _ctrl.refreshInFlight,
                  countdownListenable: _ctrl.countdownNotifier,
                  hasError: _ctrl.errorMessage != null,
                  onStatusTap: _openActiveRoutesManager,
                  onLocateTap: _handleLocateUser,
                  onRefreshTap: () =>
                      _ctrl.refreshAllActiveRoutes(forceRefresh: true),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TrafficToggleButton extends StatelessWidget {
  final bool enabled;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _TrafficToggleButton({
    required this.enabled,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: enabled
          ? 'Түгжрэл унтраах (удаан дарвал тохиргоо)'
          : 'Замын түгжрэл харах',
      child: Material(
        color: enabled ? const Color(0xF51E293B) : const Color(0xE81E293B),
        borderRadius: BorderRadius.circular(13),
        elevation: 4,
        child: InkWell(
          borderRadius: BorderRadius.circular(13),
          onTap: onTap,
          onLongPress: onLongPress,
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: enabled
                    ? const Color(0xFFF59E0B)
                    : const Color(0xFF334155),
                width: enabled ? 1.8 : 1.0,
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(
                  Icons.traffic_rounded,
                  size: 21,
                  color: enabled
                      ? const Color(0xFFF59E0B)
                      : const Color(0xFF94A3B8),
                ),
                if (enabled)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(
                        color: Color(0xFF22C55E),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final String message;
  const _ErrorBanner({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 6, 10, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xEE7F1D1D),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          const Icon(Icons.wifi_off, size: 16, color: Color(0xFFFECACA)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontSize: 11.5, color: Color(0xFFFECACA)),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
