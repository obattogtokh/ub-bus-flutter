import 'package:flutter/material.dart';

import '../../../app/app_theme.dart';
import '../../../domain/entities/bus_route.dart';
import '../state/tracked_route_state.dart';
import '../state/tracker_controller.dart';

/// Full-featured manager sheet for viewing & configuring any number of active routes.
Future<void> showActiveRoutesSheet({
  required BuildContext context,
  required TrackerController controller,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppTheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (ctx) => ListenableBuilder(
      listenable: Listenable.merge([controller, controller.statusSignal]),
      builder: (ctx, _) {
        final routes = controller.activeRoutes.values.toList();
        return DraggableScrollableSheet(
          initialChildSize: routes.length <= 3 ? 0.52 : 0.74,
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
                  padding: const EdgeInsets.fromLTRB(16, 12, 12, 10),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.layers_rounded,
                        color: AppTheme.accent,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Сонгосон чиглэлүүд (${routes.length})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (routes.length > 1)
                        IconButton(
                          tooltip: 'Бүгдийг газрын зурагт багтаах',
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(
                            Icons.fit_screen_rounded,
                            color: AppTheme.accent,
                            size: 20,
                          ),
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            controller.fitAllActiveRoutes();
                          },
                        ),
                      if (routes.isNotEmpty)
                        TextButton(
                          onPressed: () {
                            controller.clearAllRoutes();
                            Navigator.of(ctx).pop();
                          },
                          style: TextButton.styleFrom(
                            foregroundColor: AppTheme.danger,
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          child: const Text(
                            'Цэвэрлэх',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: AppTheme.border),
                Expanded(
                  child: routes.isEmpty
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Text(
                              'Сонгосон чиглэл байхгүй байна.',
                              style: TextStyle(color: AppTheme.textMuted),
                            ),
                          ),
                        )
                      : ListView.separated(
                          controller: scrollCtrl,
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
                          itemCount: routes.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (_, i) => _ActiveRouteCard(
                            state: routes[i],
                            isFocused:
                                controller.focusedRouteId ==
                                routes[i].route.routeId,
                            isFavorite: controller.isFavorite(
                              routes[i].route.routeId,
                            ),
                            onFocus: () {
                              Navigator.of(ctx).pop();
                              controller.focusRoute(routes[i].route.routeId);
                            },
                            onFilterChanged: (f) => controller.setRouteFilter(
                              routes[i].route.routeId,
                              f,
                            ),
                            onToggleFavorite: () => controller.toggleFavorite(
                              routes[i].route.routeId,
                            ),
                            onRemove: () =>
                                controller.removeRoute(routes[i].route.routeId),
                          ),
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

class _ActiveRouteCard extends StatelessWidget {
  final TrackedRouteState state;
  final bool isFocused;
  final bool isFavorite;
  final VoidCallback onFocus;
  final void Function(RouteDirectionFilter filter) onFilterChanged;
  final VoidCallback onToggleFavorite;
  final VoidCallback onRemove;

  const _ActiveRouteCard({
    required this.state,
    required this.isFocused,
    required this.isFavorite,
    required this.onFocus,
    required this.onFilterChanged,
    required this.onToggleFavorite,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final sched = state.schedule?.shortSummary;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: AppTheme.bgDark,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isFocused ? state.color : AppTheme.border,
          width: isFocused ? 1.6 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: onFocus,
                child: Container(
                  constraints: const BoxConstraints(minWidth: 52),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: state.color.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: state.color, width: 1.3),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      state.route.name,
                      maxLines: 1,
                      style: TextStyle(
                        color: state.color,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GestureDetector(
                  onTap: onFocus,
                  child: Text(
                    sched != null
                        ? '$sched · ${state.visibleBuses.length} автобус'
                        : '${state.route.stopCount} буудал · ${state.visibleBuses.length} автобус',
                    style: const TextStyle(
                      color: AppTheme.textMuted,
                      fontSize: 11,
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Газрын зурагт төвлөрүүлэх',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                padding: EdgeInsets.zero,
                icon: const Icon(
                  Icons.my_location_rounded,
                  size: 18,
                  color: AppTheme.accent,
                ),
                onPressed: onFocus,
              ),
              IconButton(
                tooltip: isFavorite ? 'Хадгалснаас хасах' : 'Чиглэл хадгалах',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                padding: EdgeInsets.zero,
                icon: Icon(
                  isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
                  size: 19,
                  color: isFavorite
                      ? const Color(0xFFF59E0B)
                      : AppTheme.textMuted,
                ),
                onPressed: onToggleFavorite,
              ),
              IconButton(
                tooltip: 'Хасах',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                padding: EdgeInsets.zero,
                icon: const Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: AppTheme.textMuted,
                ),
                onPressed: onRemove,
              ),
            ],
          ),
          const SizedBox(height: 4),
          GestureDetector(
            onTap: onFocus,
            child: Text(
              state.directionLabel,
              softWrap: true,
              style: const TextStyle(
                fontSize: 11,
                height: 1.25,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (state.receivedAt != null || state.failed)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                '${state.failed ? "Холболт тасарсан · " : ""}Хариу ${TrackedRouteState.clock(state.receivedAt)}  ·  Өөрчлөлт ${TrackedRouteState.clock(state.changedAt)}',
                style: TextStyle(
                  fontSize: 11,
                  color: state.failed ? Colors.amber : AppTheme.textMuted,
                ),
              ),
            ),
          if (state.automaticFilter != null)
            const Padding(
              padding: EdgeInsets.only(bottom: 5),
              child: Text(
                'Замын талаар автоматаар сонгосон',
                style: TextStyle(color: AppTheme.accent, fontSize: 11),
              ),
            ),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _dirSegment(
                    label: '⇄ Бүгд (${state.allBuses.length})',
                    active: state.filter == RouteDirectionFilter.all,
                    onTap: () => onFilterChanged(RouteDirectionFilter.all),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _dirSegment(
                    label:
                        '→ ${state.directions.outbound.to} (${state.outboundCount})',
                    active: state.filter == RouteDirectionFilter.outbound,
                    onTap: () => onFilterChanged(RouteDirectionFilter.outbound),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _dirSegment(
                    label:
                        '← ${state.directions.returnDir.to} (${state.returnCount})',
                    active: state.filter == RouteDirectionFilter.returnDir,
                    onTap: () =>
                        onFilterChanged(RouteDirectionFilter.returnDir),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _dirSegment({
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 38),
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? state.color : AppTheme.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: active ? state.color : AppTheme.border),
        ),
        child: Text(
          label,
          softWrap: true,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 10.5,
            height: 1.15,
            fontWeight: FontWeight.w700,
            color: active ? AppTheme.bgDark : const Color(0xFFCBD5E1),
          ),
        ),
      ),
    );
  }
}
