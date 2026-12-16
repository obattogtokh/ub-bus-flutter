import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import "package:latlong2/latlong.dart";

import '../../../domain/entities/bus_route.dart';
import '../../../data/datasources/dock_traffic.dart';
import '../state/tracker_controller.dart';

Iterable<({List<LatLng> points, double speed})> _visibleSpeeds(
  TrackerController controller,
) sync* {
  final now = DateTime.now();
  for (final route in controller.activeRoutes.values) {
    for (final sample in route.speeds.recent(now).entries) {
      final seq = sample.key;
      final returning = seq >= route.directions.turnaroundSeq;
      if (returning && route.filter == RouteDirectionFilter.outbound ||
          !returning && route.filter == RouteDirectionFilter.returnDir) {
        continue;
      }
      final a = route.stopBySeq[seq], b = route.stopBySeq[seq + 1];
      if (a == null || b == null) continue;
      yield (
        points: route.geometry?.segments[seq] ?? [a.latLng, b.latLng],
        speed: sample.value,
      );
    }
  }
}

class SpeedLayer extends StatelessWidget {
  const SpeedLayer({super.key, required this.controller});
  final TrackerController controller;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (_, _) {
      if (controller.trafficEnabled && controller.dockKey.isNotEmpty) {
        return ListenableBuilder(
          listenable: controller.trafficLayerSignal,
          builder: (_, _) => IgnorePointer(
            child: PolylineLayer(
              polylines: [
                for (final road in controller.trafficRoads)
                  Polyline(
                    points: road.points,
                    strokeWidth: 5,
                    color:
                        (switch (road.level) {
                          TrafficLevel.free => Colors.green,
                          TrafficLevel.slow => Colors.amber,
                          TrafficLevel.jam => Colors.red,
                        }).withValues(
                          alpha:
                              DateTime.now()
                                      .difference(road.measuredAt)
                                      .inMinutes >=
                                  5
                              ? .35
                              : road.highConfidence
                              ? 1
                              : .65,
                        ),
                  ),
              ],
            ),
          ),
        );
      }
      if (!controller.trafficEnabled || controller.hasTrafficApiKey) {
        return const SizedBox.shrink();
      }
      return IgnorePointer(
        child: PolylineLayer(
          polylines: [
            for (final seg in _visibleSpeeds(controller))
              Polyline(
                points: seg.points,
                strokeWidth: 6,
                color: seg.speed < 10
                    ? Colors.red
                    : seg.speed < 20
                    ? Colors.amber
                    : Colors.greenAccent,
              ),
          ],
        ),
      );
    },
  );
}

class SpeedLegend extends StatelessWidget {
  const SpeedLegend({super.key, required this.controller});
  final TrackerController controller;
  @override
  Widget build(BuildContext context) {
    final speeds = _visibleSpeeds(controller);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xF20F172A),
        borderRadius: BorderRadius.circular(10),
      ),
      child: DefaultTextStyle(
        style: const TextStyle(fontSize: 11, color: Colors.white),
        child: controller.dockKey.isNotEmpty
            ? Text(
                controller.trafficNotice ??
                    'Dock · 🟢 Хэвийн   🟡 Удаан   🔴 Түгжрэл',
              )
            : controller.hasTrafficApiKey
            ? const Text('© TomTom · Замын хөдөлгөөн')
            : controller.activeRoutes.isEmpty
            ? const Text('Хурд харахын тулд чиглэл сонгоно уу')
            : speeds.isEmpty
            ? const Text('Буудал хоорондын хурдыг хэмжиж байна…')
            : const Wrap(
                spacing: 6,
                children: [
                  Text('Автобус · км/ц'),
                  Text('● <10', style: TextStyle(color: Colors.redAccent)),
                  Text('● 10–20', style: TextStyle(color: Colors.amber)),
                  Text('● ≥20', style: TextStyle(color: Colors.greenAccent)),
                ],
              ),
      ),
    );
  }
}
