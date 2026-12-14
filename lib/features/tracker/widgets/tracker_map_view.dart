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

/// High-FPS map view with strict layer isolation:
/// - TileLayer never rebuilds.
/// - Polylines & single-pass Canvas CircleLayer stops rebuild ONLY when routes/filters/nearby change.
/// - Animated bus MarkerLayer rebuilds ONLY when buses move.
class TrackerMapView extends StatelessWidget {
  final MapController mapController;
  final TrackerController controller;
  final Animation<double> busAnimation;
  final void Function(LatLng latLng) onLongPressMap;
  final void Function(BusStop stop, String routeName, bool isReturn) onStopTap;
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
            final maxDistMeters = (1600.0 / (1 << (zoom - 10).round().clamp(0, 8)))
                .clamp(25.0, 220.0);
            final hit = controller.hitTestStop(
              latLng,
              maxDistanceMeters: maxDistMeters,
            );
            if (hit != null) {
              onStopTap(hit.stop, hit.routeName, hit.isReturn);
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

          // Isolated static layers: cached polylines + single-pass Canvas stops!
          _StaticTransitLayers(controller: controller),

          // Isolated animated bus layer: ONLY this layer ticks during 900ms glide!
          _AnimatedBusesLayer(
            controller: controller,
            busAnimation: busAnimation,
            onBusTap: onBusTap,
          ),
        ],
      ),
    );
  }
}

/// Renders nearby search radius, route road polylines, bus stops, and GPS dot.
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
      oldWidget.controller.mapStaticLayerSignal.removeListener(_onStaticChanged);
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

    // 1. Nearby radius circle (meter-based)
    if (ctrl.nearbyCenter != null) {
      circles.add(
        CircleMarker(
          point: ctrl.nearbyCenter!,
          radius: ctrl.nearbyRadiusMeters,
          useRadiusInMeter: true,
          color: const Color(0x1822C55E),
          borderColor: const Color(0xAA22C55E),
          borderStrokeWidth: 1.5,
        ),
      );
    }

    // 2. Route road polylines + stop dots (single GPU Canvas pass!)
    for (final st in ctrl.activeRoutes.values) {
      final tSeq = st.directions.turnaroundSeq;
      final outFallback =
          st.stations.where((s) => s.sequence <= tSeq).map((s) => s.latLng).toList();
      final retFallback =
          st.stations.where((s) => s.sequence >= tSeq).map((s) => s.latLng).toList();

      final outPts =
          (st.geometry?.outbound.length ?? 0) >= 2 ? st.geometry!.outbound : outFallback;
      final retPts =
          (st.geometry?.returnDir.length ?? 0) >= 2 ? st.geometry!.returnDir : retFallback;

      void addRoadLine(List<LatLng> pts, {required bool isReturn}) {
        if (pts.length < 2) return;
        final isBothAndReturn = isReturn && st.filter == RouteDirectionFilter.all;
        lines.add(
          Polyline(
            points: pts,
            color: const Color(0x770F172A),
            strokeWidth: isBothAndReturn ? 6.0 : 7.0,
          ),
        );
        lines.add(
          Polyline(
            points: pts,
            color: st.color.withValues(alpha: isBothAndReturn ? 0.72 : 0.95),
            strokeWidth: isBothAndReturn ? 3.5 : 4.2,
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

      for (final stop in st.stations) {
        final isReturn = stop.sequence > tSeq;
        if (st.filter == RouteDirectionFilter.outbound && isReturn) continue;
        if (st.filter == RouteDirectionFilter.returnDir && stop.sequence < tSeq) {
          continue;
        }
        circles.add(
          CircleMarker(
            point: stop.latLng,
            radius: 5.0,
            color: isReturn ? AppTheme.bgDark : st.color,
            borderColor: isReturn ? st.color : AppTheme.bgDark,
            borderStrokeWidth: 2.0,
          ),
        );
      }
    }

    // 3. Nearby stop highlights
    for (final nb in ctrl.nearbyStops) {
      circles.add(
        CircleMarker(
          point: nb.stop.latLng,
          radius: 6.5,
          color: AppTheme.success,
          borderColor: Colors.white,
          borderStrokeWidth: 2.0,
        ),
      );
    }

    // 4. User GPS dot
    if (ctrl.userGpsLocation != null) {
      circles.add(
        CircleMarker(
          point: ctrl.userGpsLocation!,
          radius: 8.5,
          color: AppTheme.accent,
          borderColor: Colors.white,
          borderStrokeWidth: 3.0,
        ),
      );
    }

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
        if (_cachedCircles.isNotEmpty)
          CircleLayer(circles: _cachedCircles),
      ],
    );
  }
}

/// Renders ONLY the live moving bus markers — completely isolated from static map layers & HUD!
class _AnimatedBusesLayer extends StatelessWidget {
  final TrackerController controller;
  final Animation<double> busAnimation;
  final void Function(AnimatedBusState busState) onBusTap;

  const _AnimatedBusesLayer({
    required this.controller,
    required this.busAnimation,
    required this.onBusTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([controller.busLayerSignal, busAnimation]),
      builder: (_, _) {
        final entries = controller.animatedBuses.values;
        if (entries.isEmpty) return const SizedBox.shrink();

        final t = Curves.easeInOut.transform(busAnimation.value);
        final markers = <Marker>[
          for (final anim in entries)
            Marker(
              point: LatLng(
                anim.from.latitude + (anim.to.latitude - anim.from.latitude) * t,
                anim.from.longitude + (anim.to.longitude - anim.from.longitude) * t,
              ),
              width: 96,
              height: 54,
              alignment: Alignment.center,
              child: DirectionalBusMarker(
                color: anim.color,
                label: '${anim.routeName} · ${anim.bus.id}',
                headingDegrees: anim.bus.heading != null
                    ? anim.fromHeading + (anim.toHeading - anim.fromHeading) * t
                    : null,
                onTap: () => onBusTap(anim),
              ),
            ),
        ];

        return MarkerLayer(markers: markers);
      },
    );
  }
}
