import 'package:flutter/material.dart';

import '../../../app/app_theme.dart';
import '../state/tracked_route_state.dart';

Future<void> showBusDetailsSheet(
  BuildContext context,
  AnimatedBusState anim, {
  DateTime? receivedAt,
  VoidCallback? onArrivals,
}) {
  final bus = anim.bus;
  final dirText = bus.direction == 'outbound' ? '→ Явах' : '← Буцах';

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppTheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (_) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: anim.color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${anim.routeName} · Автобус ${bus.id}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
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
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    TrackedRouteState.clock(receivedAt ?? bus.updatedAt),
                    style: const TextStyle(
                      color: Color(0xFF4ADE80),
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _infoRow('Чиглэл', '$dirText (${bus.directionLabel})'),
            _infoRow(
              'Төлөв',
              '${bus.movementStatus} (буудал #${bus.stationSeq})',
            ),
            if (bus.currentStop != null)
              _infoRow('Одоогийн буудал', bus.currentStop!),
            if (bus.nextStop != null)
              _infoRow('Дараагийн буудал', bus.nextStop!),
            _infoRow(
              'Чиг өнцөг',
              bus.heading != null ? '${bus.heading}°' : '—',
            ),
            const Text(
              'Цаг нь хариу авсан мөчийг заана. Буудал хоорондын байрлалыг ойролцоогоор тооцсон.',
              style: TextStyle(color: AppTheme.textMuted, fontSize: 12),
            ),
            if (onArrivals != null)
              TextButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  onArrivals();
                },
                icon: const Icon(Icons.schedule),
                label: Text('${bus.currentStop} · Ирэх автобуснууд'),
              ),
          ],
        ),
      ),
    ),
  );
}

Widget _infoRow(String label, String value) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 118,
          child: Text(
            label,
            style: const TextStyle(color: AppTheme.textMuted, fontSize: 12.5),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
        ),
      ],
    ),
  );
}

Future<void> showStationBuses(
  BuildContext context,
  List<AnimatedBusState> buses,
  ValueChanged<AnimatedBusState> onSelect,
) async {
  final selected = await showModalBottomSheet<AnimatedBusState>(
    context: context,
    backgroundColor: AppTheme.surface,
    showDragHandle: true,
    builder: (_) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            title: Text(
              '${buses.first.bus.currentStop} · ${buses.length} автобус',
            ),
          ),
          for (final entry in buses)
            ListTile(
              leading: Icon(Icons.directions_bus, color: entry.color),
              title: Text('${entry.routeName} · ${entry.bus.id}'),
              subtitle: Text(
                '№ ${entry.stationId} · ${entry.bus.directionLabel}',
              ),
              onTap: () => Navigator.pop(context, entry),
            ),
        ],
      ),
    ),
  );
  if (selected != null && context.mounted) onSelect(selected);
}
