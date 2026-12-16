import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../../domain/entities/bus_route.dart';
import '../../../domain/entities/bus_stop.dart';
import '../../../domain/entities/live_bus.dart';
import '../../../domain/entities/route_geometry.dart';
import 'segment_speeds.dart';

/// Live state for a single route pinned onto the tracker map.
class TrackedRouteState {
  final BusRoute route;
  final Color color;
  final List<BusStop> stations;
  final RouteDirections directions;
  RouteGeometry? geometry;
  RouteSchedule? schedule;
  final speeds = SegmentSpeeds();
  List<LiveBus> allBuses = const [];
  bool polling = false;
  bool failed = false;
  DateTime? receivedAt;
  DateTime? changedAt;

  /// Compare the reported records, ignoring arrival time, order and road snapping.
  void acceptSnapshot(List<LiveBus> buses, DateTime received) {
    final previous = {
      for (final b in allBuses) b.id: (b.stationSeq, b.segmentFlag),
    };
    if (receivedAt == null ||
        previous.length != buses.length ||
        buses.any((b) => previous[b.id] != (b.stationSeq, b.segmentFlag))) {
      changedAt = received;
    }
    failed = false;
    receivedAt = received;
    speeds.observe(this, buses);
    allBuses = buses;
  }

  static String clock(DateTime? time) => time == null
      ? '—'
      : [
          time.hour,
          time.minute,
          time.second,
        ].map((value) => value.toString().padLeft(2, '0')).join(':');

  RouteDirectionFilter manualFilter = RouteDirectionFilter.all;
  RouteDirectionFilter? automaticFilter;
  bool pinned = false;
  RouteDirectionFilter get filter => automaticFilter ?? manualFilter;
  String get directionLabel => switch (filter) {
    RouteDirectionFilter.all => '${route.startStation} ↔ ${route.endStation}',
    RouteDirectionFilter.outbound => directions.outbound.label,
    RouteDirectionFilter.returnDir => directions.returnDir.label,
  };

  late final stopBySeq = {for (final stop in stations) stop.sequence: stop};

  // A bus standing at a terminus is useful on either side of the turn.
  bool atTerminus(LiveBus b) =>
      stations.isNotEmpty &&
      b.segmentFlag == 2 &&
      directions.isTerminus(b.stationSeq);
  bool _out(LiveBus b) => b.direction == 'outbound' || atTerminus(b);
  bool _back(LiveBus b) => b.direction == 'return' || atTerminus(b);

  TrackedRouteState({
    required this.route,
    required this.color,
    required this.stations,
    required this.directions,
  });

  List<LiveBus> get visibleBuses => switch (filter) {
    RouteDirectionFilter.all => allBuses,
    RouteDirectionFilter.outbound => allBuses.where(_out).toList(),
    RouteDirectionFilter.returnDir => allBuses.where(_back).toList(),
  };

  int get outboundCount => allBuses.where(_out).length;

  int get returnCount => allBuses.where(_back).length;

  List<LatLng> get fitBoundsPoints {
    final pts = <LatLng>[];
    if (geometry != null) {
      if (filter != RouteDirectionFilter.returnDir) {
        pts.addAll(geometry!.outbound);
      }
      if (filter != RouteDirectionFilter.outbound) {
        pts.addAll(geometry!.returnDir);
      }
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
  final String key;
  final int? stationId;

  const AnimatedBusState({
    required this.from,
    required this.to,
    required this.fromHeading,
    required this.toHeading,
    required this.bus,
    required this.color,
    required this.routeName,
    required this.key,
    this.stationId,
  });
}
