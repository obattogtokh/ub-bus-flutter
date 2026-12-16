import 'package:flutter/material.dart';

import '../../../app/app_theme.dart';
import '../../../domain/entities/bus_route.dart';
import '../state/tracked_route_state.dart';

/// Clean, compact, overflow-proof strip of active routes with a pinned manager
/// pill (`≡ N`) on the left so selecting 1 or 15+ routes stays tidy and easy.
class ActiveRouteChips extends StatelessWidget {
  final Iterable<TrackedRouteState> routes;
  final int? focusedRouteId;
  final void Function(int routeId) onFocusRoute;
  final void Function(int routeId) onCycleFilter;
  final void Function(int routeId) onRemoveRoute;
  final VoidCallback onOpenManager;

  const ActiveRouteChips({
    super.key,
    required this.routes,
    required this.focusedRouteId,
    required this.onFocusRoute,
    required this.onCycleFilter,
    required this.onRemoveRoute,
    required this.onOpenManager,
  });

  @override
  Widget build(BuildContext context) {
    final list = routes.toList(growable: false);
    if (list.isEmpty) return const SizedBox.shrink();

    return MediaQuery.withClampedTextScaling(
      minScaleFactor: 0.9,
      maxScaleFactor: 1.12,
      child: SizedBox(
        height: 42,
        child: Row(
          children: [
            const SizedBox(width: 10),
            // Pinned summary/manager button (always accessible even with 10+ routes)
            Material(
              color: const Color(0xF20F172A),
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: onOpenManager,
                child: Container(
                  height: 38,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: list.length >= 2 ? AppTheme.accent : AppTheme.border,
                      width: 1.2,
                    ),
                    boxShadow: const [
                      BoxShadow(color: Color(0x55000000), blurRadius: 6),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.tune_rounded,
                        size: 15,
                        color: AppTheme.accent,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '${list.length}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            // Horizontally scrollable compact route pills
            Expanded(
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(right: 10),
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (_, i) => _buildCompactChip(list[i]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCompactChip(TrackedRouteState st) {
    final isFocused = focusedRouteId == st.route.routeId;
    final dirSymbol = switch (st.filter) {
      RouteDirectionFilter.all => '⇄',
      RouteDirectionFilter.outbound => '→',
      RouteDirectionFilter.returnDir => '←',
    };
    final visibleCount = st.visibleBuses.length;
    final isFiltered = st.filter != RouteDirectionFilter.all;

    return Center(
      child: GestureDetector(
        onLongPress: onOpenManager,
        child: Container(
          height: 38,
          padding: const EdgeInsets.fromLTRB(9, 0, 5, 0),
          decoration: BoxDecoration(
            color: isFocused
                ? const Color(0xFA1E293B)
                : const Color(0xE81E293B),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: st.color,
              width: isFocused ? 2.0 : 1.2,
            ),
            boxShadow: const [
              BoxShadow(color: Color(0x55000000), blurRadius: 5),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Tap route label -> focus & highlight on map
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onFocusRoute(st.route.routeId),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: st.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      st.route.name,
                      maxLines: 1,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              if (st.automaticFilter != null)
                const Icon(Icons.auto_mode, size: 14, color: AppTheme.accent),
              // Tap direction pill -> quick cycle ⇄ -> → -> ←
              GestureDetector(
                onTap: () => onCycleFilter(st.route.routeId),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  decoration: BoxDecoration(
                    color: isFiltered ? st.color : AppTheme.bgDark,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$dirSymbol $visibleCount',
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: isFiltered
                          ? AppTheme.bgDark
                          : const Color(0xFFCBD5E1),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 2),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => onRemoveRoute(st.route.routeId),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(
                    Icons.close_rounded,
                    size: 15,
                    color: AppTheme.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
