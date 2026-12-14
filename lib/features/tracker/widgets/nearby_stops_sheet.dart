import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../../app/app_theme.dart';
import '../../../domain/entities/bus_route.dart';
import '../../../domain/entities/bus_stop.dart';

Future<void> showNearbyStopsSheet({
  required BuildContext context,
  required List<NearbyStopResult> Function() getStops,
  required double Function() getRadiusMeters,
  required bool Function(int routeId) isTracked,
  required Future<void> Function() onUseGps,
  required VoidCallback onUseMapCenter,
  required void Function(double radius) onRadiusChanged,
  required void Function(LatLng point) onPanToStop,
  required void Function(BusRoute route) onSelectRoute,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppTheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) {
        final stops = getStops();
        final radius = getRadiusMeters();
        return DraggableScrollableSheet(
          initialChildSize: 0.62,
          minChildSize: 0.35,
          maxChildSize: 0.88,
          expand: false,
          builder: (_, scrollCtrl) => Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                child: Row(
                  children: [
                    const Text(
                      'Ойролцоох буудлууд',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Миний GPS',
                      icon: const Icon(Icons.my_location, color: AppTheme.accent),
                      onPressed: () async {
                        await onUseGps();
                        setSheetState(() {});
                      },
                    ),
                    IconButton(
                      tooltip: 'Зургийн төвөөр',
                      icon: const Icon(
                        Icons.center_focus_strong,
                        color: AppTheme.success,
                      ),
                      onPressed: () {
                        onUseMapCenter();
                        setSheetState(() {});
                      },
                    ),
                    DropdownButton<double>(
                      value: radius,
                      dropdownColor: AppTheme.bgDark,
                      underline: const SizedBox.shrink(),
                      items: const [
                        DropdownMenuItem(value: 300, child: Text('300м')),
                        DropdownMenuItem(value: 600, child: Text('600м')),
                        DropdownMenuItem(value: 1000, child: Text('1км')),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        onRadiusChanged(v);
                        setSheetState(() {});
                      },
                    ),
                  ],
                ),
              ),
              Expanded(
                child: stops.isEmpty
                    ? const Center(
                        child: Text(
                          'Энэ радиуст буудал олдсонгүй.',
                          style: TextStyle(color: AppTheme.textMuted),
                        ),
                      )
                    : ListView.builder(
                        controller: scrollCtrl,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        itemCount: stops.length,
                        itemBuilder: (_, i) {
                          final item = stops[i];
                          return Card(
                            color: AppTheme.bgDark,
                            margin: const EdgeInsets.only(bottom: 8),
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  InkWell(
                                    onTap: () {
                                      Navigator.of(ctx).pop();
                                      onPanToStop(item.stop.latLng);
                                    },
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            item.stop.name,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 13.5,
                                            ),
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0x2222C55E),
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                          child: Text(
                                            '${item.distanceMeters}м · ~${item.walkMinutes} мин',
                                            style: const TextStyle(
                                              color: Color(0xFF4ADE80),
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: item.servingRoutes.map((r) {
                                      final tracked = isTracked(r.routeId);
                                      return ActionChip(
                                        label: Text(
                                          r.name,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                            color: tracked
                                                ? Colors.white
                                                : const Color(0xFF7DD3FC),
                                          ),
                                        ),
                                        backgroundColor: tracked
                                            ? const Color(0xFF16A34A)
                                            : AppTheme.surface,
                                        side: BorderSide(
                                          color: tracked
                                              ? AppTheme.success
                                              : AppTheme.accent,
                                        ),
                                        padding: const EdgeInsets.symmetric(horizontal: 4),
                                        visualDensity: VisualDensity.compact,
                                        onPressed: () {
                                          Navigator.of(ctx).pop();
                                          onSelectRoute(r);
                                        },
                                      );
                                    }).toList(),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    ),
  );
}
