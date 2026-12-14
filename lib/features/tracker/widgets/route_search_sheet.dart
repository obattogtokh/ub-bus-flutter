import 'package:flutter/material.dart';

import '../../../app/app_theme.dart';
import '../../../domain/entities/bus_route.dart';

Future<void> showRouteSearchSheet({
  required BuildContext context,
  required Listenable changes,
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
                        itemCount: results.length,
                        separatorBuilder: (_, _) =>
                            const Divider(height: 1, color: AppTheme.border),
                        itemBuilder: (_, i) {
                          final r = results[i];
                          final added = widget.isTracked(r.routeId);
                          final fav = widget.isFavorite(r.routeId);
                          return ListTile(
                            dense: true,
                            contentPadding:
                                const EdgeInsets.fromLTRB(14, 4, 8, 4),
                            onTap: () {
                              widget.onToggleRoute(r);
                            },
                            leading: Container(
                              constraints: const BoxConstraints(minWidth: 54),
                              height: 36,
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: added
                                    ? const Color(0x3322C55E)
                                    : const Color(0x1A38BDF8),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: added
                                      ? AppTheme.success
                                      : AppTheme.border,
                                  width: added ? 1.4 : 1.0,
                                ),
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  r.name,
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12.5,
                                    color: added
                                        ? const Color(0xFF4ADE80)
                                        : AppTheme.textPrimary,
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
                              r.nameEn.isNotEmpty && r.nameEn != r.name
                                  ? '${r.nameEn} · ${r.stopCount} буудал'
                                  : '${r.stopCount} буудал',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppTheme.textMuted,
                                fontSize: 11.5,
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  added
                                      ? Icons.check_circle_rounded
                                      : Icons.add_circle_outline_rounded,
                                  size: 22,
                                  color: added
                                      ? AppTheme.success
                                      : AppTheme.textMuted,
                                ),
                                IconButton(
                                  tooltip: fav
                                      ? 'Хадгалснаас хасах'
                                      : 'Чиглэл хадгалах',
                                  visualDensity: VisualDensity.compact,
                                  icon: Icon(
                                    fav
                                        ? Icons.star_rounded
                                        : Icons.star_border_rounded,
                                    size: 21,
                                    color: fav
                                        ? const Color(0xFFF59E0B)
                                        : AppTheme.textMuted,
                                  ),
                                  onPressed: () async {
                                    await widget.onToggleFavorite(r.routeId);
                                    if (mounted) setState(() {});
                                  },
                                ),
                              ],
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
