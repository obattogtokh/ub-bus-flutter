import 'package:flutter/material.dart';

import '../../../app/app_theme.dart';
import '../../../domain/entities/bus_stop.dart';
import '../state/tracked_route_state.dart';

Future<void> showBusDetailsSheet(BuildContext context, AnimatedBusState anim) {
  final bus = anim.bus;
  final ageSec = DateTime.now().difference(bus.updatedAt).inSeconds;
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
                  decoration:
                      BoxDecoration(color: anim.color, shape: BoxShape.circle),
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
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0x2222C55E),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'LIVE',
                    style: TextStyle(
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
            _infoRow('Төлөв', '${bus.movementStatus} (буудал #${bus.stationSeq})'),
            if (bus.currentStop != null) _infoRow('Одоогийн буудал', bus.currentStop!),
            if (bus.nextStop != null) _infoRow('Дараагийн буудал', bus.nextStop!),
            _infoRow('Чиг өнцөг', bus.heading != null ? '${bus.heading}°' : '—'),
            _infoRow('Шинэчлэгдсэн', '$ageSec секундийн өмнө'),
          ],
        ),
      ),
    ),
  );
}

Future<void> showStopDetailsSheet(
  BuildContext context, {
  required BusStop stop,
  required String routeName,
  required bool isReturn,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppTheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$routeName · #${stop.sequence} ${stop.name}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            if (stop.nameEn.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  stop.nameEn,
                  style: const TextStyle(color: AppTheme.textMuted),
                ),
              ),
            const SizedBox(height: 8),
            Text(
              '${isReturn ? "← Буцах чиглэл" : "→ Явах чиглэл"} · '
              '${stop.latitude.toStringAsFixed(5)}, ${stop.longitude.toStringAsFixed(5)}',
              style: const TextStyle(color: AppTheme.accent, fontSize: 12.5),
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
