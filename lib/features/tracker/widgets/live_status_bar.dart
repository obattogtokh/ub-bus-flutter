import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../app/app_theme.dart';

class LiveStatusBar extends StatelessWidget {
  final bool hasActiveRoutes;
  final int totalVisibleBuses;
  final String lastUpdatedText;
  final bool refreshInFlight;
  final ValueListenable<int> countdownListenable;
  final bool hasError;
  final VoidCallback onLocateTap;
  final VoidCallback onRefreshTap;

  const LiveStatusBar({
    super.key,
    required this.hasActiveRoutes,
    required this.totalVisibleBuses,
    required this.lastUpdatedText,
    required this.refreshInFlight,
    required this.countdownListenable,
    required this.hasError,
    required this.onLocateTap,
    required this.onRefreshTap,
  });

  @override
  Widget build(BuildContext context) {
    final dotColor = hasError
        ? AppTheme.danger
        : hasActiveRoutes
            ? AppTheme.success
            : AppTheme.textMuted;

    return Row(
      children: [
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xF20F172A),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.border),
              boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 8)],
            ),
            child: Row(
              children: [
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    hasActiveRoutes
                        ? '$totalVisibleBuses автобус · $lastUpdatedText'
                        : 'Чиглэл сонгоно уу',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
                if (hasActiveRoutes) ...[
                  const SizedBox(width: 8),
                  refreshInFlight
                      ? const Text(
                          '•••',
                          style: TextStyle(
                            color: AppTheme.accent,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            fontFamily: 'monospace',
                          ),
                        )
                      : ValueListenableBuilder<int>(
                          valueListenable: countdownListenable,
                          builder: (_, sec, _) => Text(
                            '${sec}s',
                            style: const TextStyle(
                              color: AppTheme.accent,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              fontFamily: 'monospace',
                            ),
                          ),
                        ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        FloatingActionButton.small(
          heroTag: 'gps',
          backgroundColor: AppTheme.surface,
          foregroundColor: AppTheme.accent,
          onPressed: onLocateTap,
          child: const Icon(Icons.my_location),
        ),
        const SizedBox(width: 6),
        FloatingActionButton.small(
          heroTag: 'refresh',
          backgroundColor: AppTheme.accentDark,
          foregroundColor: Colors.white,
          onPressed: (!hasActiveRoutes || refreshInFlight) ? null : onRefreshTap,
          child: refreshInFlight
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.refresh),
        ),
      ],
    );
  }
}
