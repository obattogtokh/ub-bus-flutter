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
                      : GridView.builder(
                          controller: scrollCtrl,
                          padding: const EdgeInsets.all(10),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount:
                                    (MediaQuery.sizeOf(ctx).width / 168)
                                        .floor()
                                        .clamp(2, 4),
                                mainAxisExtent:
                                    46 +
                                    MediaQuery.textScalerOf(ctx).scale(11) * 4,
                                crossAxisSpacing: 8,
                                mainAxisSpacing: 8,
                              ),
                          itemCount: favorites.length,
                          itemBuilder: (_, i) {
                            final r = favorites[i];
                            final tracked = isTracked(r.routeId);
                            final color = tracked
                                ? AppTheme.success
                                : AppTheme.accent;
                            return Material(
                              color: tracked
                                  ? const Color(0xff103832)
                                  : AppTheme.bgDark,
                              shape: RoundedRectangleBorder(
                                side: BorderSide(
                                  color: tracked ? color : AppTheme.border,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () => onToggleRoute(r),
                                child: Padding(
                                  padding: const EdgeInsets.only(
                                    left: 9,
                                    right: 4,
                                    bottom: 5,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Icon(
                                            tracked
                                                ? Icons.check_circle
                                                : Icons.add_circle_outline,
                                            size: 16,
                                            color: color,
                                          ),
                                          const SizedBox(width: 5),
                                          Expanded(
                                            child: Align(
                                              alignment: Alignment.centerLeft,
                                              child: FittedBox(
                                                fit: BoxFit.scaleDown,
                                                child: Text(
                                                  r.name,
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                    color: color,
                                                    fontSize: 14,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                          IconButton(
                                            constraints:
                                                const BoxConstraints.tightFor(
                                                  width: 34,
                                                  height: 34,
                                                ),
                                            padding: EdgeInsets.zero,
                                            style: IconButton.styleFrom(
                                              tapTargetSize:
                                                  MaterialTapTargetSize
                                                      .shrinkWrap,
                                            ),
                                            tooltip: 'Хадгалснаас хасах',
                                            icon: const Icon(
                                              Icons.star_rounded,
                                              size: 20,
                                              color: Color(0xfffbbf24),
                                            ),
                                            onPressed: () =>
                                                onToggleFavorite(r.routeId),
                                          ),
                                        ],
                                      ),
                                      Expanded(
                                        child: Text(
                                          '${r.startStation} ↔ ${r.endStation}',
                                          maxLines: 3,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            height: 1.2,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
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
