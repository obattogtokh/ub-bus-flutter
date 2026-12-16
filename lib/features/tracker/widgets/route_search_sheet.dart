import 'package:flutter/material.dart';

import '../../../app/app_theme.dart';
import '../../../domain/entities/bus_route.dart';

Future<void> showRouteSearchSheet({
  required BuildContext context,
  required Listenable changes,
  required List<BusRoute> Function() getRecent,
  required VoidCallback onClearRecent,
  required List<BusRoute> Function(String query) onSearch,
  required bool Function(int routeId) isTracked,
  required int Function() getActiveCount,
  required bool Function(int routeId) isFavorite,
  required Future<void> Function(int routeId) onToggleFavorite,
  required Future<void> Function(BusRoute route) onToggleRoute,
  required VoidCallback onClearAll,
  required VoidCallback onViewOnMap,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppTheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (ctx) => _RouteSearchSheetBody(
      changes: changes,
      getRecent: getRecent,
      onClearRecent: onClearRecent,
      onSearch: onSearch,
      isTracked: isTracked,
      getActiveCount: getActiveCount,
      isFavorite: isFavorite,
      onToggleFavorite: onToggleFavorite,
      onToggleRoute: onToggleRoute,
      onClearAll: onClearAll,
      onViewOnMap: onViewOnMap,
    ),
  );
}

class _RouteSearchSheetBody extends StatefulWidget {
  final Listenable changes;
  final List<BusRoute> Function() getRecent;
  final VoidCallback onClearRecent;
  final List<BusRoute> Function(String query) onSearch;
  final bool Function(int routeId) isTracked;
  final int Function() getActiveCount;
  final bool Function(int routeId) isFavorite;
  final Future<void> Function(int routeId) onToggleFavorite;
  final Future<void> Function(BusRoute route) onToggleRoute;
  final VoidCallback onClearAll;
  final VoidCallback onViewOnMap;

  const _RouteSearchSheetBody({
    required this.changes,
    required this.getRecent,
    required this.onClearRecent,
    required this.onSearch,
    required this.isTracked,
    required this.getActiveCount,
    required this.isFavorite,
    required this.onToggleFavorite,
    required this.onToggleRoute,
    required this.onClearAll,
    required this.onViewOnMap,
  });

  @override
  State<_RouteSearchSheetBody> createState() => _RouteSearchSheetBodyState();
}

class _RouteSearchSheetBodyState extends State<_RouteSearchSheetBody> {
  final TextEditingController _textController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final results = widget.onSearch(_query);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: DraggableScrollableSheet(
        initialChildSize: 0.82,
        minChildSize: 0.45,
        maxChildSize: 0.94,
        expand: false,
        builder: (_, scrollCtrl) => ListenableBuilder(
          listenable: widget.changes,
          builder: (context, _) {
            final recent = _query.trim().isEmpty
                ? widget.getRecent()
                : const <BusRoute>[];
            final activeCount = widget.getActiveCount();
            return SafeArea(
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
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: TextField(
                      controller: _textController,
                      autofocus: true,
                      textInputAction: TextInputAction.search,
                      onChanged: (v) => setState(() => _query = v),
                      decoration: InputDecoration(
                        hintText: 'Чиглэл, дугаар эсвэл буудал хайх...',
                        hintStyle: const TextStyle(
                          color: AppTheme.textMuted,
                          fontSize: 13.5,
                        ),
                        prefixIcon: const Icon(Icons.search, size: 20),
                        suffixIcon: _query.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close_rounded, size: 18),
                                onPressed: () {
                                  _textController.clear();
                                  setState(() => _query = '');
                                },
                              )
                            : null,
                        filled: true,
                        fillColor: AppTheme.bgDark,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  if (recent.isNotEmpty)
                    SizedBox(
                      height: 44,
                      child: Row(
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(left: 16, right: 8),
                            child: Text(
                              'Сүүлд',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppTheme.textMuted,
                              ),
                            ),
                          ),
                          Expanded(
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: recent.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(width: 6),
                              itemBuilder: (_, i) {
                                final route = recent[i];
                                return FilterChip(
                                  label: Text(
                                    route.name,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  selected: widget.isTracked(route.routeId),
                                  onSelected: (_) =>
                                      widget.onToggleRoute(route),
                                );
                              },
                            ),
                          ),
                          IconButton(
                            tooltip: 'Хайлтын түүх цэвэрлэх',
                            onPressed: widget.onClearRecent,
                            icon: const Icon(Icons.clear_all, size: 20),
                          ),
                        ],
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _query.trim().isEmpty
                                ? 'Бүх чиглэл (${results.length}) · Олныг зэрэг сонгож болно'
                                : 'Олдсон чиглэл: ${results.length}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppTheme.textMuted,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: AppTheme.border),
                  Expanded(
                    child: results.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.search_off_rounded,
                                    size: 40,
                                    color: AppTheme.textMuted,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    '“${_query.trim()}” хайлтаар чиглэл олдсонгүй',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: AppTheme.textMuted,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : ListView.separated(
                            controller: scrollCtrl,
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                            itemCount: results.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, i) {
                              final route = results[i];
                              return _SearchRouteCard(
                                route: route,
                                selected: widget.isTracked(route.routeId),
                                favorite: widget.isFavorite(route.routeId),
                                onToggle: () => widget.onToggleRoute(route),
                                onFavorite: () =>
                                    widget.onToggleFavorite(route.routeId),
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
                                color: AppTheme.textPrimary,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () {
                              widget.onClearAll();
                              setState(() {});
                            },
                            style: TextButton.styleFrom(
                              foregroundColor: AppTheme.textMuted,
                              visualDensity: VisualDensity.compact,
                            ),
                            child: const Text('Цэвэрлэх'),
                          ),
                          const SizedBox(width: 4),
                          FilledButton.icon(
                            onPressed: () {
                              Navigator.of(context).pop();
                              widget.onViewOnMap();
                            },
                            icon: const Icon(Icons.map_rounded, size: 16),
                            label: const Text('Харах'),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppTheme.accentDark,
                              foregroundColor: Colors.white,
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SearchRouteCard extends StatelessWidget {
  const _SearchRouteCard({
    required this.route,
    required this.selected,
    required this.favorite,
    required this.onToggle,
    required this.onFavorite,
  });

  final BusRoute route;
  final bool selected;
  final bool favorite;
  final VoidCallback onToggle;
  final VoidCallback onFavorite;

  @override
  Widget build(BuildContext context) {
    final accent = selected ? const Color(0xFF4ADE80) : AppTheme.accent;
    return Material(
      color: selected ? const Color(0xFF142F30) : AppTheme.bgDark,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: selected ? AppTheme.success : AppTheme.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        selected: selected,
        child: InkWell(
          onTap: onToggle,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 4, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      selected
                          ? Icons.check_circle_rounded
                          : Icons.directions_bus_rounded,
                      size: 20,
                      color: accent,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        route.name,
                        style: TextStyle(
                          color: accent,
                          fontWeight: FontWeight.w800,
                          fontSize: 17,
                        ),
                      ),
                    ),
                    Text(
                      '${route.stopCount} буудал',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textMuted,
                      ),
                    ),
                    IconButton(
                      tooltip: favorite
                          ? 'Хадгалснаас хасах'
                          : 'Чиглэл хадгалах',
                      onPressed: onFavorite,
                      icon: Icon(
                        favorite
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        color: favorite
                            ? const Color(0xFFFBBF24)
                            : AppTheme.textMuted,
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(
                    '${route.startStation} ↔ ${route.endStation}',
                    softWrap: true,
                    style: const TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 14,
                      height: 1.35,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
