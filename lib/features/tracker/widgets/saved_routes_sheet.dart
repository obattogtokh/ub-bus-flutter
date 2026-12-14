import 'package:flutter/material.dart';

import '../../../app/app_theme.dart';
import '../../../domain/entities/bus_route.dart';

Future<void> showSavedRoutesSheet({
  required BuildContext context,
  required Listenable changes,
  required List<BusRoute> Function() getFavorites,
  required bool Function(int routeId) isTracked,
  required Future<void> Function(BusRoute route) onToggleRoute,
  required Future<void> Function(int routeId) onToggleFavorite,
  required Future<void> Function() onShowAllOnMap,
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
        final favorites = getFavorites();
        return DraggableScrollableSheet(
          initialChildSize: 0.62,
          minChildSize: 0.35,
          maxChildSize: 0.88,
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
                  padding: const EdgeInsets.fromLTRB(16, 12, 12, 10),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.bookmark_rounded,
                        color: Color(0xFFF59E0B),
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Хадгалсан (${favorites.length})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (favorites.isNotEmpty)
                        TextButton.icon(
                          onPressed: () async {
                            Navigator.of(ctx).pop();
                            await onShowAllOnMap();
                          },
                          icon: const Icon(Icons.map_rounded, size: 16),
                          label: const Text('Бүгдийг харах'),
                          style: TextButton.styleFrom(
                            foregroundColor: AppTheme.accent,
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                        ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: AppTheme.border),
                Expanded(
                  child: favorites.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(28),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.star_border_rounded,
                                size: 44,
                                color: AppTheme.textMuted,
                              ),
                              SizedBox(height: 10),
                              Text(
                                'Хадгалсан автобус одоогоор алга',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14.5,
                                ),
                              ),
                              SizedBox(height: 6),
                              Text(
                                'Чиглэл хайх цэс эсвэл сонгосон чиглэлийн ★ товчийг дарж байнга суудаг автобуснуудаа хадгалаарай.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AppTheme.textMuted,
                                  fontSize: 12.5,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        )
                      : ListView.separated(
                          controller: scrollCtrl,
                          itemCount: favorites.length,
                          separatorBuilder: (_, _) =>
                              const Divider(height: 1, color: AppTheme.border),
                          itemBuilder: (_, i) {
                            final r = favorites[i];
                            final tracked = isTracked(r.routeId);
                            return ListTile(
                              contentPadding:
                                  const EdgeInsets.fromLTRB(14, 4, 8, 4),
                              onTap: () {
                                onToggleRoute(r);
                              },
                              leading: Container(
                                constraints: const BoxConstraints(minWidth: 54),
                                height: 36,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 6),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: tracked
                                      ? const Color(0x3322C55E)
                                      : const Color(0x2238BDF8),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: tracked
                                        ? AppTheme.success
                                        : AppTheme.accent,
                                  ),
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    r.name,
                                    maxLines: 1,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ),
                              ),
                              title: Text(
                                '${r.startStation} ↔ ${r.endStation}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13.5,
                                ),
                              ),
                              subtitle: Text(
                                tracked
                                    ? 'Газрын зурагт идэвхтэй · ${r.stopCount} буудал'
                                    : '${r.stopCount} буудал · Дарж нэмэх',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: tracked
                                      ? const Color(0xFF4ADE80)
                                      : AppTheme.textMuted,
                                  fontSize: 11.5,
                                ),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    tracked
                                        ? Icons.check_circle_rounded
                                        : Icons.add_circle_outline_rounded,
                                    size: 20,
                                    color: tracked
                                        ? AppTheme.success
                                        : AppTheme.textMuted,
                                  ),
                                  IconButton(
                                    tooltip: 'Хадгалснаас хасах',
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(
                                      Icons.star_rounded,
                                      color: Color(0xFFF59E0B),
                                    ),
                                    onPressed: () {
                                      onToggleFavorite(r.routeId);
                                    },
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
