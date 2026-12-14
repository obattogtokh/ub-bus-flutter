import 'package:flutter/material.dart';

import '../../../app/app_theme.dart';
import '../../../domain/entities/bus_route.dart';
import '../state/tracked_route_state.dart';

class ActiveRouteChips extends StatelessWidget {
  final Iterable<TrackedRouteState> routes;
  final bool Function(int routeId) isFavorite;
  final void Function(int routeId) onToggleFavorite;
  final void Function(int routeId) onFocusRoute;
  final void Function(int routeId, RouteDirectionFilter filter) onFilterChanged;
  final void Function(int routeId) onRemoveRoute;

  const ActiveRouteChips({
    super.key,
    required this.routes,
    required this.isFavorite,
    required this.onToggleFavorite,
    required this.onFocusRoute,
    required this.onFilterChanged,
    required this.onRemoveRoute,
  });

  @override
  Widget build(BuildContext context) {
    if (routes.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 54,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        children: routes.map(_buildChip).toList(),
      ),
    );
  }

  Widget _buildChip(TrackedRouteState st) {
    final schedText = st.schedule?.shortSummary;
    return Container(
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xF01E293B),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: st.color, width: 1.5),
        boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 6)],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: () => onFocusRoute(st.route.routeId),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(color: st.color, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      st.route.name,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                    ),
                  ],
                ),
                if (schedText != null)
                  Text(
                    schedText,
                    style: const TextStyle(color: AppTheme.textMuted, fontSize: 10),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _dirPill(st, RouteDirectionFilter.all, '⇄ ${st.allBuses.length}'),
          const SizedBox(width: 3),
          _dirPill(st, RouteDirectionFilter.outbound, '→ ${st.outboundCount}'),
          const SizedBox(width: 3),
          _dirPill(st, RouteDirectionFilter.returnDir, '← ${st.returnCount}'),
          const SizedBox(width: 4),
          InkWell(
            onTap: () => onToggleFavorite(st.route.routeId),
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: Icon(
                isFavorite(st.route.routeId)
                    ? Icons.star_rounded
                    : Icons.star_border_rounded,
                size: 18,
                color: isFavorite(st.route.routeId)
                    ? const Color(0xFFF59E0B)
                    : AppTheme.textMuted,
              ),
            ),
          ),
          const SizedBox(width: 2),
          InkWell(
            onTap: () => onRemoveRoute(st.route.routeId),
            child: const Padding(
              padding: EdgeInsets.all(2),
              child: Icon(Icons.close, size: 16, color: AppTheme.textMuted),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dirPill(TrackedRouteState st, RouteDirectionFilter value, String label) {
    final active = st.filter == value;
    return GestureDetector(
      onTap: () => onFilterChanged(st.route.routeId, value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(
          color: active ? st.color : AppTheme.bgDark,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: active ? AppTheme.bgDark : const Color(0xFFCBD5E1),
          ),
        ),
      ),
    );
  }
}
