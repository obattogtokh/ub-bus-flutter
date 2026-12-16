import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../app/app_theme.dart';
import '../../../core/constants/transit_constants.dart';
import '../state/stop_board.dart';

class StopBoardScreen extends StatefulWidget {
  final StopBoard board;
  final Widget? baseLayer;
  const StopBoardScreen({super.key, required this.board, this.baseLayer});
  @override
  State<StopBoardScreen> createState() => _StopBoardScreenState();
}

class _StopBoardScreenState extends State<StopBoardScreen>
    with WidgetsBindingObserver {
  StopBoard get board => widget.board;
  final _map = MapController();
  bool _showMap = false;
  String? _selected;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    board.refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      board.pause(state != AppLifecycleState.resumed);

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    board.dispose();
    _map.dispose();
    super.dispose();
  }

  CameraFit _bounds(Iterable<StopArrival> rows) => CameraFit.bounds(
    bounds: LatLngBounds.fromPoints([
      board.stop.latLng,
      for (final row in rows) row.bus.latLng,
    ]),
    maxZoom: 16,
    padding: const EdgeInsets.all(48),
  );

  void _select(StopArrival? row) {
    setState(() {
      _selected = row?.key;
      _showMap = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _showMap) {
        _map.fitCamera(_bounds(row == null ? board.arrivals : [row]));
      }
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: board,
    builder: (_, _) {
      final rows = board.arrivals;
      final selected = rows.where((a) => a.key == _selected).firstOrNull;
      return Scaffold(
        appBar: AppBar(
          backgroundColor: AppTheme.surface,
          toolbarHeight: 72,
          titleSpacing: 0,
          title: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(
                child: Text(
                  board.stop.name,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 2,
                ),
              ),
              Text(
                '№ ${board.stop.stationId}  ·  ${board.routes.length} чиглэл  ·  ${rows.length} автобус',
                style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Шинэчлэх',
              onPressed: board.busy ? null : board.refresh,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              SizedBox(
                height: 2,
                child: board.busy ? const LinearProgressIndicator() : null,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                child: Row(
                  children: [
                    for (final nearest in [false, true])
                      Expanded(
                        child: TextButton(
                          style: TextButton.styleFrom(
                            backgroundColor: nearest == board.nearest
                                ? AppTheme.surface
                                : Colors.transparent,
                            foregroundColor: nearest == board.nearest
                                ? AppTheme.accent
                                : AppTheme.textMuted,
                          ),
                          onPressed: () => board.sortByDistance(nearest),
                          child: Text(nearest ? 'Ойр' : 'Хурдан'),
                        ),
                      ),
                    const SizedBox(width: 6),
                    IconButton.filledTonal(
                      tooltip: _showMap ? 'Жагсаалт' : 'Газрын зураг',
                      onPressed: () => _showMap
                          ? setState(() => _showMap = false)
                          : _select(null),
                      icon: Icon(
                        _showMap ? Icons.list_rounded : Icons.map_outlined,
                      ),
                    ),
                  ],
                ),
              ),
              if (board.failures > 0)
                Text(
                  '${board.failures} чиглэлийн мэдээлэл авч чадсангүй.',
                  style: const TextStyle(color: Colors.amber, fontSize: 12),
                ),
              if (!_showMap)
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(
                    'Ирэх хугацаа ойролцоо. Зайг буудал хүртэл шулуунаар хэмжив. Эцсээс хөдлөх цаг тодорхойгүй.',
                    style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
                  ),
                ),
              Expanded(
                child: _showMap
                    ? _mapView(rows, selected)
                    : rows.isEmpty
                    ? Center(
                        child: Text(
                          board.busy
                              ? 'Автобус хайж байна…'
                              : board.failures > 0
                              ? 'Дахин шинэчилнэ үү.'
                              : 'Ирж буй автобус алга.',
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: board.refresh,
                        child: ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          itemCount: rows.length,
                          itemBuilder: (_, i) => _row(rows[i], i + 1),
                          separatorBuilder: (_, _) =>
                              const Divider(height: 1, color: AppTheme.border),
                        ),
                      ),
              ),
              if (_showMap && rows.isNotEmpty)
                _row(
                  selected ?? rows.first,
                  selected == null ? 1 : rows.indexOf(selected) + 1,
                ),
            ],
          ),
        ),
      );
    },
  );

  Widget _row(StopArrival item, int rank) => InkWell(
    onTap: () => _select(item),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: Text(
              '#$rank',
              style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${item.route.name}  →  ${item.destination}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${item.bus.id} · ${item.bus.currentStop ?? item.bus.movementStatus}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppTheme.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                item.eta,
                style: TextStyle(
                  color: rank == 1 ? AppTheme.success : AppTheme.accent,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              if (!item.atStop)
                Text(
                  '${item.distanceText} · ${item.stops} буудал',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppTheme.textMuted,
                  ),
                ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _mapView(List<StopArrival> rows, StopArrival? selected) {
    final groups = <LatLng, List<int>>{};
    for (var i = 0; i < rows.length; i++) {
      (groups[rows[i].bus.latLng] ??= []).add(i);
    }
    final foreground = selected ?? rows.firstOrNull;
    final ordered = groups.entries.toList().reversed.toList();
    if (foreground != null) {
      final point = foreground.bus.latLng;
      ordered.removeWhere((e) => e.key == point);
      ordered.add(MapEntry(point, groups[point]!));
    }
    return Stack(
      children: [
        FlutterMap(
          mapController: _map,
          options: MapOptions(
            initialCenter: board.stop.latLng,
            initialZoom: 15,
            minZoom: 8,
            maxZoom: 18,
            onTap: (_, _) => setState(() => _selected = null),
          ),
          children: [
            widget.baseLayer ??
                TileLayer(
                  urlTemplate: TransitConstants.osmTileUrl,
                  userAgentPackageName: TransitConstants.userAgentPackage,
                ),
            MarkerLayer(
              markers: [
                Marker(
                  point: board.stop.latLng,
                  width: 40,
                  height: 40,
                  child: const Icon(
                    Icons.location_on,
                    color: Colors.red,
                    size: 40,
                  ),
                ),
                for (final group in ordered)
                  _marker(rows, group.key, group.value, selected),
              ],
            ),
            const Align(
              alignment: Alignment.bottomRight,
              child: ColoredBox(
                color: AppTheme.bgDark,
                child: Text(
                  ' © OpenStreetMap contributors ',
                  style: TextStyle(fontSize: 10),
                ),
              ),
            ),
          ],
        ),
        Positioned(
          right: 8,
          top: 8,
          child: IconButton.filled(
            tooltip: 'Бүгдийг багтаах',
            onPressed: () => _select(null),
            icon: const Icon(Icons.fit_screen),
          ),
        ),
      ],
    );
  }

  Marker _marker(
    List<StopArrival> rows,
    LatLng point,
    List<int> indices,
    StopArrival? selected,
  ) {
    final index =
        indices.where((i) => rows[i] == selected).firstOrNull ?? indices.first;
    final item = rows[index];
    final active = item == (selected ?? rows.first);
    return Marker(
      point: point,
      width: 94,
      height: 36,
      alignment: Alignment.topCenter,
      child: Center(
        child: Material(
          color: active ? AppTheme.accent : AppTheme.bgDark,
          borderRadius: BorderRadius.circular(9),
          elevation: 3,
          child: InkWell(
            onTap: () {
              final next = selected == item
                  ? indices[(indices.indexOf(index) + 1) % indices.length]
                  : index;
              setState(() => _selected = rows[next].key);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '#${index + 1} ${item.route.name}${indices.length > 1 ? " +${indices.length - 1}" : ""}',
                  style: TextStyle(
                    color: active ? AppTheme.bgDark : Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
