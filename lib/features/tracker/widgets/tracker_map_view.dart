import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../app/app_theme.dart';
import '../../../core/constants/transit_constants.dart';
import '../../../domain/entities/bus_route.dart';
import '../../../domain/entities/bus_stop.dart';
import '../state/tracked_route_state.dart';
import '../state/tracker_controller.dart';
import 'bus_marker_widget.dart';
import 'detail_sheets.dart';
import 'speed_layer.dart';

/// High-FPS map view with strict layer isolation:
/// - TileLayer never rebuilds.
/// - Polylines & single-pass Canvas CircleLayer stops rebuild ONLY when routes/filters/nearby change.
/// - Animated bus MarkerLayer rebuilds ONLY when buses move.
class TrackerMapView extends StatelessWidget {
  final MapController mapController;
  final TrackerController controller;
  final Animation<double> busAnimation;
  final void Function(LatLng latLng) onLongPressMap;
  final ValueChanged<BusStop> onStopTap;
  final void Function(AnimatedBusState busState) onBusTap;

  const TrackerMapView({
    super.key,
    required this.mapController,
    required this.controller,
    required this.busAnimation,
    required this.onLongPressMap,
    required this.onStopTap,
    required this.onBusTap,
  });

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: FlutterMap(
        mapController: mapController,
        options: MapOptions(
          initialCenter: TransitConstants.ulaanbaatarCenter,
          initialZoom: TransitConstants.defaultMapZoom,
          minZoom: 10,
          maxZoom: 18.5,
          onTap: (_, latLng) {
            // Zoom-adaptive hit radius (~22 screen px converted to meters)
            final zoom = mapController.camera.zoom;
            final maxDistMeters =
                (1600.0 / (1 << (zoom - 10).round().clamp(0, 8))).clamp(
                  25.0,
                  220.0,
                );
            final hit = controller.hitTestStop(
              latLng,
              maxDistanceMeters: maxDistMeters,
            );
            if (hit != null) {
              onStopTap(hit);
            }
          },
          onLongPress: (_, latLng) => onLongPressMap(latLng),
        ),
        children: [
          TileLayer(
            urlTemplate: TransitConstants.osmTileUrl,
            userAgentPackageName: TransitConstants.userAgentPackage,
            keepBuffer: 2,
            panBuffer: 1,
            maxNativeZoom: 19,
            evictErrorTileStrategy:
                EvictErrorTileStrategy.notVisibleRespectMargin,
          ),

          // Isolated optional TomTom traffic flow raster overlay (0 cost when OFF)
          _TrafficOverlayLayer(controller: controller),

          // Isolated static layers: cached polylines + single-pass Canvas stops!
          _StaticTransitLayers(controller: controller),
          ListenableBuilder(
            listenable: controller.nearbySignal,
            builder: (_, _) => IgnorePointer(
              child: CircleLayer(
                circles: [
                  if (controller.nearbyCenter case final center?)
                    CircleMarker(
                      point: center,
                      radius: controller.nearbyRadiusMeters,
                      useRadiusInMeter: true,
                      color: const Color(0x1822C55E),
                      borderColor: const Color(0xAA22C55E),
                      borderStrokeWidth: 1.5,
                    ),
                  for (final nearby in controller.nearbyStops)
                    CircleMarker(
                      point: nearby.stop.latLng,
                      radius: 6.5,
                      color: AppTheme.success,
                      borderColor: Colors.white,
                      borderStrokeWidth: 2,
                    ),
                ],
              ),
            ),
          ),
          SpeedLayer(controller: controller),
          ListenableBuilder(
            listenable: controller.locationLayerSignal,
            builder: (_, _) => IgnorePointer(
              child: CircleLayer(
                circles: [
                  for (final stop in controller.closestStops)
                    CircleMarker(
                      point: stop.latLng,
                      radius: 9,
                      color: AppTheme.success,
                      borderColor: Colors.white,
                      borderStrokeWidth: 2,
                    ),
                  if (controller.userGpsLocation case final point?) ...[
                    CircleMarker(
                      point: point,
                      radius: controller.gpsAccuracy!,
                      useRadiusInMeter: true,
                      color: const Color(0x3338BDF8),
                      borderColor: AppTheme.accent,
                      borderStrokeWidth: 1,
                    ),
                    CircleMarker(
                      point: point,
                      radius: 8.5,
                      color: AppTheme.accent,
                      borderColor: Colors.white,
                      borderStrokeWidth: 3,
                    ),
                  ],
                ],
              ),
            ),
          ),

          // Isolated animated bus layer: ONLY this layer ticks during 900ms glide!
          AnimatedBusesLayer(
            controller: controller,
            busAnimation: busAnimation,
            onBusTap: onBusTap,
          ),
          const Align(
            alignment: Alignment.bottomLeft,
            child: IgnorePointer(
              child: ColoredBox(
                color: Color(0xDB0F172A),
                child: Text(
                  ' © OpenStreetMap contributors ',
                  style: TextStyle(fontSize: 10, color: Colors.white),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Isolated TomTom traffic flow tile overlay.
/// Renders nothing (0 CPU, 0 RAM, 0 network) when disabled.
class _TrafficOverlayLayer extends StatelessWidget {
  final TrackerController controller;
  const _TrafficOverlayLayer({required this.controller});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller.trafficLayerSignal,
      builder: (_, _) {
        final url = controller.trafficTileUrl;
        if (url == null) return const SizedBox.shrink();
        return IgnorePointer(
          child: Opacity(
            opacity: 0.72,
            child: TileLayer(
              key: ValueKey(url),
              urlTemplate: url,
              userAgentPackageName: TransitConstants.userAgentPackage,
              keepBuffer: 1,
              panBuffer: 0,
              maxNativeZoom: 20,
              evictErrorTileStrategy:
                  EvictErrorTileStrategy.notVisibleRespectMargin,
            ),
          ),
        );
      },
    );
  }
}

/// Renders roads and route stops independently of changes to GPS and search radius.
/// Rebuilds ONLY when `controller.mapStaticLayerSignal` fires (never on 1s ticks or bus moves!).
class _StaticTransitLayers extends StatefulWidget {
  final TrackerController controller;
  const _StaticTransitLayers({required this.controller});

  @override
  State<_StaticTransitLayers> createState() => _StaticTransitLayersState();
}

class _StaticTransitLayersState extends State<_StaticTransitLayers> {
  List<Polyline> _cachedPolylines = const [];
  List<CircleMarker> _cachedCircles = const [];

  @override
  void initState() {
    super.initState();
    _rebuildStaticCaches();
    widget.controller.mapStaticLayerSignal.addListener(_onStaticChanged);
  }

  @override
  void didUpdateWidget(covariant _StaticTransitLayers oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.mapStaticLayerSignal.removeListener(
        _onStaticChanged,
      );
      widget.controller.mapStaticLayerSignal.addListener(_onStaticChanged);
      _rebuildStaticCaches();
    }
  }

  @override
  void dispose() {
    widget.controller.mapStaticLayerSignal.removeListener(_onStaticChanged);
    super.dispose();
  }

  void _onStaticChanged() {
    _rebuildStaticCaches();
    if (mounted) setState(() {});
  }

  void _rebuildStaticCaches() {
    final ctrl = widget.controller;
    final lines = <Polyline>[];
    final circles = <CircleMarker>[];

    // 2. Route road polylines + stop dots (single GPU Canvas pass!)
    // Draw focused route LAST so it renders cleanly on top when many routes overlap.
    final activeList = ctrl.activeRoutes.values.toList();
    final focusedId = ctrl.focusedRouteId;
    final manyRoutes = activeList.length >= 4;
    if (focusedId != null && activeList.length > 1) {
      activeList.sort((a, b) {
        if (a.route.routeId == focusedId) return 1;
        if (b.route.routeId == focusedId) return -1;
        return 0;
      });
    }

    // Deduplicate overlapping stop circles at identical coordinates (latest/focused wins)
    final dedupStops = <int, CircleMarker>{};

    for (final st in activeList) {
      final isFocused = focusedId == null || st.route.routeId == focusedId;
      final tSeq = st.directions.turnaroundSeq;
      final outFallback = st.stations
          .where((s) => s.sequence <= tSeq)
          .map((s) => s.latLng)
          .toList();
      final retFallback = st.stations
          .where((s) => s.sequence >= st.directions.returnDir.startSeq)
          .map((s) => s.latLng)
          .toList();

      final outPts = (st.geometry?.outbound.length ?? 0) >= 2
          ? st.geometry!.outbound
          : outFallback;
      final retPts = (st.geometry?.returnDir.length ?? 0) >= 2
          ? st.geometry!.returnDir
          : retFallback;

      void addRoadLine(List<LatLng> pts, {required bool isReturn}) {
        if (pts.length < 2) return;
        final isBothAndReturn =
            isReturn && st.filter == RouteDirectionFilter.all;
        final slim = manyRoutes && !isFocused;
        final casingWidth = slim
            ? (isBothAndReturn ? 4.2 : 4.8)
            : (isBothAndReturn ? 5.6 : 6.8);
        final lineWidth = slim
            ? (isBothAndReturn ? 2.4 : 2.9)
            : (isBothAndReturn ? 3.4 : 4.3);
        final alpha = slim
            ? (isBothAndReturn ? 0.55 : 0.72)
            : (isBothAndReturn ? 0.75 : 0.96);

        lines.add(
          Polyline(
            points: pts,
            color: slim ? const Color(0x440F172A) : const Color(0x770F172A),
            strokeWidth: casingWidth,
          ),
        );
        lines.add(
          Polyline(
            points: pts,
            color: st.color.withValues(alpha: alpha),
            strokeWidth: lineWidth,
            pattern: isBothAndReturn
                ? const StrokePattern.dotted(spacingFactor: 1.8)
                : const StrokePattern.solid(),
          ),
        );
      }

      if (st.filter == RouteDirectionFilter.all ||
          st.filter == RouteDirectionFilter.outbound) {
        addRoadLine(outPts, isReturn: false);
      }
      if (st.filter == RouteDirectionFilter.all ||
          st.filter == RouteDirectionFilter.returnDir) {
        addRoadLine(retPts, isReturn: true);
      }

      final dotRadius = (manyRoutes && !isFocused) ? 2.3 : 3.2;
      final dotStroke = (manyRoutes && !isFocused) ? 1.0 : 1.3;
      for (final stop in st.stations) {
        final isReturn = stop.sequence > tSeq;
        if (st.filter == RouteDirectionFilter.outbound && isReturn) continue;
        if (st.filter == RouteDirectionFilter.returnDir &&
            stop.sequence < tSeq) {
          continue;
        }
        // Spatial bucket (~11m resolution) prevents stacking 10 dots on shared stops
        final latKey = (stop.latitude * 10000).round();
        final lonKey = (stop.longitude * 10000).round();
        final coordKey = latKey * 10000000 + lonKey;
        dedupStops[coordKey] = CircleMarker(
          point: stop.latLng,
          radius: dotRadius,
          color: isReturn ? AppTheme.bgDark : st.color,
          borderColor: isReturn ? st.color : AppTheme.bgDark,
          borderStrokeWidth: dotStroke,
        );
      }
    }
    circles.addAll(dedupStops.values);

    _cachedPolylines = lines;
    _cachedCircles = circles;
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        if (_cachedPolylines.isNotEmpty)
          PolylineLayer(
            polylines: _cachedPolylines,
            simplificationTolerance: 0.5,
          ),
        if (_cachedCircles.isNotEmpty) CircleLayer(circles: _cachedCircles),
      ],
    );
  }
}

/// Renders ONLY the live moving bus markers — completely isolated from static map layers & HUD!
class AnimatedBusesLayer extends StatelessWidget {
  final TrackerController controller;
  final Animation<double> busAnimation;
  final void Function(AnimatedBusState busState) onBusTap;

  const AnimatedBusesLayer({
    super.key,
    required this.controller,
    required this.busAnimation,
    required this.onBusTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller.busLayerSignal,
      builder: (context, _) {
        final entries = controller.animatedBuses.values;
        if (entries.isEmpty) return const SizedBox.shrink();

        // Compact labels when many buses are simultaneously visible on map
        final compactLabels = entries.length >= 25;
        final markerWidth = compactLabels ? 64.0 : 104.0;
        final camera = MapCamera.of(context);
        final groups = <String, List<List<AnimatedBusState>>>{};
        final singles = <List<AnimatedBusState>>[];
        for (final entry in entries) {
          if (entry.bus.segmentFlag == 2 && entry.stationId != null) {
            // Nearby platforms at a terminus overlap at city zoom. Split
            // them again once both markers can be tapped independently.
            final name = entry.bus.currentStop ?? '#${entry.stationId}';
            final platforms = groups[name] ??= [];
            final matching = platforms.where((cluster) {
              final first = cluster.first;
              if (first.stationId == entry.stationId) return true;
              if (controller.isHighlighted(first) !=
                  controller.isHighlighted(entry)) {
                return false;
              }
              final delta =
                  camera.projectAtZoom(first.to) -
                  camera.projectAtZoom(entry.to);
              return delta.distance < 35;
            }).firstOrNull;
            if (matching == null) {
              platforms.add([entry]);
            } else {
              matching.add(entry);
            }
          } else {
            singles.add([entry]);
          }
        }
        // Group platforms once per camera/data change, outside the frame loop.
        final dim = <Marker>[], bright = <Marker>[];
        final movingDim = <Marker Function(double)>[];
        final movingBright = <Marker Function(double)>[];
        for (final group in [
          ...singles,
          ...groups.values.expand((list) => list),
        ]) {
          final anim = group.first;
          final highlighted = controller.isHighlighted(anim);
          final multiple = group.length > 1;
          final quiet = !highlighted && !multiple && camera.zoom < 14.5;
          final label = multiple
              ? '${group.length} автобус'
              : compactLabels
              ? anim.routeName
              : '${anim.routeName} · ${anim.bus.id}';
          Marker buildMarker(double t) => Marker(
            point: LatLng(
              anim.from.latitude + (anim.to.latitude - anim.from.latitude) * t,
              anim.from.longitude +
                  (anim.to.longitude - anim.from.longitude) * t,
            ),
            width: quiet
                ? 32
                : multiple
                ? 78
                : markerWidth,
            height: quiet ? 32 : 58,
            alignment: highlighted && controller.closestStops.isNotEmpty
                ? Alignment.topCenter
                : Alignment.center,
            child: Opacity(
              opacity: highlighted
                  ? 1
                  : quiet
                  ? .50
                  : .32,
              child: DirectionalBusMarker(
                color: anim.color,
                label: label,
                iconOnly: quiet,
                headingDegrees: !multiple && anim.bus.heading != null
                    ? anim.fromHeading + (anim.toHeading - anim.fromHeading) * t
                    : null,
                onTap: () {
                  if (multiple) {
                    showStationBuses(context, group, onBusTap);
                  } else {
                    onBusTap(anim);
                  }
                },
              ),
            ),
          );
          if (anim.from == anim.to && anim.fromHeading == anim.toHeading) {
            (highlighted ? bright : dim).add(buildMarker(1));
          } else {
            (highlighted ? movingBright : movingDim).add(buildMarker);
          }
        }
        if (movingDim.isEmpty && movingBright.isEmpty) {
          return MarkerLayer(markers: [...dim, ...bright]);
        }
        Widget movingLayer(List<Marker Function(double)> builders) =>
            AnimatedBuilder(
              animation: busAnimation,
              builder: (_, _) {
                final t = Curves.easeInOut.transform(busAnimation.value);
                return MarkerLayer(
                  markers: [for (final build in builders) build(t)],
                );
              },
            );
        return Stack(
          children: [
            if (dim.isNotEmpty) MarkerLayer(markers: dim),
            if (movingDim.isNotEmpty) movingLayer(movingDim),
            if (bright.isNotEmpty) MarkerLayer(markers: bright),
            if (movingBright.isNotEmpty) movingLayer(movingBright),
          ],
        );
      },
    );
  }
}
