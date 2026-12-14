import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../app/app_theme.dart';
import '../../../core/constants/transit_constants.dart';
import '../../../domain/entities/bus_route.dart';
import '../../../domain/entities/bus_stop.dart';
import '../state/tracked_route_state.dart';
import 'bus_marker_widget.dart';

class TrackerMapView extends StatelessWidget {
  final MapController mapController;
  final Iterable<TrackedRouteState> activeRoutes;
  final Iterable<AnimatedBusState> animatedBuses;
  final double animationProgress;
  final LatLng? nearbyCenter;
  final double nearbyRadiusMeters;
  final List<NearbyStopResult> nearbyStops;
  final LatLng? userGpsLocation;
  final void Function(LatLng latLng) onLongPressMap;
  final void Function(BusStop stop, String routeName, bool isReturn) onStopTap;
  final void Function(AnimatedBusState busState) onBusTap;

  const TrackerMapView({
    super.key,
    required this.mapController,
    required this.activeRoutes,
    required this.animatedBuses,
    required this.animationProgress,
    required this.nearbyCenter,
    required this.nearbyRadiusMeters,
    required this.nearbyStops,
    required this.userGpsLocation,
    required this.onLongPressMap,
    required this.onStopTap,
    required this.onBusTap,
  });

  @override
  Widget build(BuildContext context) {
    return FlutterMap(
      mapController: mapController,
      options: MapOptions(
        initialCenter: TransitConstants.ulaanbaatarCenter,
        initialZoom: TransitConstants.defaultMapZoom,
        minZoom: 10,
        maxZoom: 18.5,
        onLongPress: (_, latLng) => onLongPressMap(latLng),
      ),
      children: [
        TileLayer(
          urlTemplate: TransitConstants.osmTileUrl,
          userAgentPackageName: TransitConstants.userAgentPackage,
        ),
        if (nearbyCenter != null)
          CircleLayer(
            circles: [
              CircleMarker(
                point: nearbyCenter!,
                radius: nearbyRadiusMeters,
                useRadiusInMeter: true,
                color: const Color(0x1822C55E),
                borderColor: const Color(0xAA22C55E),
                borderStrokeWidth: 1.5,
              ),
            ],
          ),
        PolylineLayer(polylines: _buildRoutePolylines()),
        MarkerLayer(markers: _buildStopAndGpsMarkers()),
        MarkerLayer(markers: _buildBusMarkers()),
      ],
    );
  }

  List<Polyline> _buildRoutePolylines() {
    final lines = <Polyline>[];
    for (final st in activeRoutes) {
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
    }
    return lines;
  }

  List<Marker> _buildStopAndGpsMarkers() {
    final markers = <Marker>[];
    for (final st in activeRoutes) {
      final tSeq = st.directions.turnaroundSeq;
      for (final stop in st.stations) {
        final isReturn = stop.sequence > tSeq;
        if (st.filter == RouteDirectionFilter.outbound && isReturn) continue;
        if (st.filter == RouteDirectionFilter.returnDir && stop.sequence < tSeq) continue;

        markers.add(
          Marker(
            point: stop.latLng,
            width: 14,
            height: 14,
            child: GestureDetector(
              onTap: () => onStopTap(stop, st.route.name, isReturn),
              child: Container(
                decoration: BoxDecoration(
                  color: isReturn ? AppTheme.bgDark : st.color,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isReturn ? st.color : AppTheme.bgDark,
                    width: 2,
                  ),
                ),
              ),
            ),
          ),
        );
      }
    }

    for (final nb in nearbyStops) {
      markers.add(
        Marker(
          point: nb.stop.latLng,
          width: 16,
          height: 16,
          child: Container(
            decoration: BoxDecoration(
              color: AppTheme.success,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
            ),
          ),
        ),
      );
    }

    if (userGpsLocation != null) {
      markers.add(
        Marker(
          point: userGpsLocation!,
          width: 20,
          height: 20,
          child: Container(
            decoration: BoxDecoration(
              color: AppTheme.accent,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: const [BoxShadow(color: Color(0x9938BDF8), blurRadius: 10)],
            ),
          ),
        ),
      );
    }
    return markers;
  }

  List<Marker> _buildBusMarkers() {
    final t = Curves.easeInOut.transform(animationProgress);
    final markers = <Marker>[];
    for (final anim in animatedBuses) {
      final lat = anim.from.latitude + (anim.to.latitude - anim.from.latitude) * t;
      final lon = anim.from.longitude + (anim.to.longitude - anim.from.longitude) * t;
      final heading = anim.fromHeading + (anim.toHeading - anim.fromHeading) * t;

      markers.add(
        Marker(
          point: LatLng(lat, lon),
          width: 96,
          height: 56,
          alignment: Alignment.center,
          child: DirectionalBusMarker(
            color: anim.color,
            label: '${anim.routeName} · ${anim.bus.id}',
            headingDegrees: anim.bus.heading != null ? heading : null,
            onTap: () => onBusTap(anim),
          ),
        ),
      );
    }
    return markers;
  }
}
