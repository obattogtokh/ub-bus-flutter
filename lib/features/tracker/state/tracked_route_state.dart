import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../../domain/entities/bus_route.dart';
import '../../../domain/entities/bus_stop.dart';
import '../../../domain/entities/live_bus.dart';
import '../../../domain/entities/route_geometry.dart';

/// Live state for a single route pinned onto the tracker map.
class TrackedRouteState {
  final BusRoute route;
  final Color color;
  final List<BusStop> stations;
  final RouteDirections directions;
  RouteGeometry? geometry;
  RouteSchedule? schedule;
  List<LiveBus> allBuses = const [];
  RouteDirectionFilter filter = RouteDirectionFilter.all;

  TrackedRouteState({
    required this.route,
    required this.color,
    required this.stations,
    required this.directions,
  });

  List<LiveBus> get visibleBuses => switch (filter) {
        RouteDirectionFilter.all => allBuses,
        RouteDirectionFilter.outbound =>
          allBuses.where((b) => b.direction == 'outbound').toList(),
        RouteDirectionFilter.returnDir =>
          allBuses.where((b) => b.direction == 'return').toList(),
      };

  int get outboundCount =>
      allBuses.where((b) => b.direction == 'outbound').length;

  int get returnCount => allBuses.where((b) => b.direction == 'return').length;

  List<LatLng> get fitBoundsPoints {
    final pts = <LatLng>[];
    if (geometry != null) {
      if (filter != RouteDirectionFilter.returnDir) pts.addAll(geometry!.outbound);
      if (filter != RouteDirectionFilter.outbound) pts.addAll(geometry!.returnDir);
    }
    if (pts.isEmpty) {
      pts.addAll(stations.map((s) => s.latLng));
    }
    return pts;
  }
}

/// Interpolation endpoints for smooth animated bus marker transitions.
class AnimatedBusState {
  final LatLng from;
  final LatLng to;
  final double fromHeading;
  final double toHeading;
  final LiveBus bus;
  final Color color;
  final String routeName;

  const AnimatedBusState({
    required this.from,
    required this.to,
    required this.fromHeading,
    required this.toHeading,
    required this.bus,
    required this.color,
    required this.routeName,
  });
}
