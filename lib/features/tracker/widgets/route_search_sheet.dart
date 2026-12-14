import 'package:flutter/material.dart';

import '../../../app/app_theme.dart';
import '../../../domain/entities/bus_route.dart';

Future<void> showRouteSearchSheet({
  required BuildContext context,
  required List<BusRoute> Function(String query) onSearch,
  required bool Function(int routeId) isTracked,
  required bool Function(int routeId) isFavorite,
  required Future<void> Function(int routeId) onToggleFavorite,
  required void Function(BusRoute route) onSelectRoute,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppTheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (ctx) {
      var query = '';
      return StatefulBuilder(
        builder: (ctx, setSheetState) {
          final results = onSearch(query);
          return DraggableScrollableSheet(
            initialChildSize: 0.78,
            minChildSize: 0.45,
            maxChildSize: 0.92,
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
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                  child: TextField(
                    autofocus: true,
                    onChanged: (v) => setSheetState(() => query = v),
                    decoration: InputDecoration(
                      hintText: 'Чиглэл хайх (Ч:2, Ч:61, Ch:7, Сүхбаатар)...',
                      prefixIcon: const Icon(Icons.search),
                      filled: true,
                      fillColor: AppTheme.bgDark,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: ListView.separated(
                    controller: scrollCtrl,
                    itemCount: results.length,
                    separatorBuilder: (_, _) =>
                        const Divider(height: 1, color: AppTheme.border),
                    itemBuilder: (_, i) {
                      final r = results[i];
                      final added = isTracked(r.routeId);
                      final fav = isFavorite(r.routeId);
                      return ListTile(
                        onTap: () {
                          Navigator.of(ctx).pop();
                          onSelectRoute(r);
                        },
                        title: Text(
                          r.nameEn.isNotEmpty && r.nameEn != r.name
                              ? '${r.name} (${r.nameEn})'
                              : r.name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${r.startStation} ↔ ${r.endStation} · ${r.stopCount} буудал',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppTheme.textMuted,
                            fontSize: 12,
                          ),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (added)
                              const Padding(
                                padding: EdgeInsets.only(right: 4),
                                child: Chip(
                                  label: Text('НЭМСЭН', style: TextStyle(fontSize: 10)),
                                  backgroundColor: Color(0x3322C55E),
                                  side: BorderSide(color: AppTheme.success),
                                  visualDensity: VisualDensity.compact,
                                ),
                              ),
                            IconButton(
                              tooltip: fav ? 'Хадгалснаас хасах' : 'Чиглэл хадгалах',
                              icon: Icon(
                                fav ? Icons.star_rounded : Icons.star_border_rounded,
                                color: fav
                                    ? const Color(0xFFF59E0B)
                                    : AppTheme.textMuted,
                              ),
                              onPressed: () async {
                                await onToggleFavorite(r.routeId);
                                setSheetState(() {});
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
          );
        },
      );
    },
  );
}
