import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../../app/app_theme.dart';
import '../../../domain/entities/bus_route.dart';
import '../../../domain/entities/bus_stop.dart';

Future<void> showNearbyStopsSheet({
  required BuildContext context,
  required Listenable changes,
  required List<NearbyStopResult> Function() getStops,
  required double Function() getRadiusMeters,
  required bool Function(int routeId) isTracked,
  required int Function() getActiveCount,
  required Future<void> Function() onUseGps,
  required VoidCallback onUseMapCenter,
  required void Function(double radius) onRadiusChanged,
  required void Function(LatLng point) onPanToStop,
  required ValueChanged<BusStop> onArrivals,
  required Future<void> Function(BusRoute route) onToggleRoute,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppTheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (ctx) => ListenableBuilder(
      listenable: changes,
      builder: (ctx, _) {
        final stops = getStops();
        final radius = getRadiusMeters();
        final activeCount = getActiveCount();
        return DraggableScrollableSheet(
          initialChildSize: 0.65,
          minChildSize: 0.35,
          maxChildSize: 0.9,
          expand: false,
          builder: (_, scrollCtrl) => SafeArea(
            top: false,
            child: Column(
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
                  padding: const EdgeInsets.fromLTRB(16, 10, 12, 8),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Ойролцоох буудлууд',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: 'Миний GPS',
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(
                          minWidth: 36,
                          minHeight: 36,
                        ),
                        padding: EdgeInsets.zero,
                        icon: const Icon(
                          Icons.my_location,
                          color: AppTheme.accent,
                          size: 20,
                        ),
                        onPressed: () {
                          onUseGps();
                        },
                      ),
                      IconButton(
                        tooltip: 'Зургийн төвөөр',
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(
                          minWidth: 36,
                          minHeight: 36,
                        ),
                        padding: EdgeInsets.zero,
                        icon: const Icon(
                          Icons.center_focus_strong,
                          color: AppTheme.success,
                          size: 20,
                        ),
                        onPressed: onUseMapCenter,
                      ),
                      const SizedBox(width: 4),
                      DropdownButton<double>(
                        value: radius,
                        isDense: true,
                        dropdownColor: AppTheme.bgDark,
                        underline: const SizedBox.shrink(),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textPrimary,
                        ),
                        items: const [
                          DropdownMenuItem(value: 300, child: Text('300м')),
                          DropdownMenuItem(value: 600, child: Text('600м')),
                          DropdownMenuItem(value: 1000, child: Text('1км')),
                        ],
                        onChanged: (v) {
                          if (v == null) return;
                          onRadiusChanged(v);
                        },
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: AppTheme.border),
                Expanded(
                  child: stops.isEmpty
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Text(
                              'Энэ радиуст буудал олдсонгүй.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AppTheme.textMuted),
                            ),
                          ),
                        )
                      : ListView.builder(
                          controller: scrollCtrl,
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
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
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 13.5,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0x2222C55E),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: Text(
                                              '${item.distanceMeters}м · ~${item.walkMinutes} мин',
                                              maxLines: 1,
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
                                    TextButton.icon(
                                      style: TextButton.styleFrom(
                                        visualDensity: VisualDensity.compact,
                                        padding: EdgeInsets.zero,
                                      ),
                                      onPressed: () {
                                        Navigator.pop(ctx);
                                        onArrivals(item.stop);
                                      },
                                      icon: const Icon(
                                        Icons.schedule,
                                        size: 16,
                                      ),
                                      label: const Text('Ирэх автобуснууд →'),
                                    ),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: item.servingRoutes.map((r) {
                                        final tracked = isTracked(r.routeId);
                                        return ActionChip(
                                          label: Text(
                                            r.name,
                                            maxLines: 1,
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
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                          ),
                                          visualDensity: VisualDensity.compact,
                                          onPressed: () {
                                            onToggleRoute(r);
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
                if (activeCount > 0) ...[
                  const Divider(height: 1, color: AppTheme.border),
                  Container(
                    color: AppTheme.bgDark,
                    padding: const EdgeInsets.fromLTRB(14, 8, 12, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '$activeCount чиглэл сонгогдсон',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: () => Navigator.of(ctx).pop(),
                          icon: const Icon(Icons.map_rounded, size: 16),
                          label: const Text('Газрын зурагт харах'),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.accentDark,
                            foregroundColor: Colors.white,
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    ),
  );
}
