import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../app/app_theme.dart';

class LiveStatusBar extends StatelessWidget {
  final int activeRouteCount;
  final int totalVisibleBuses;
  final String lastUpdatedText;
  final bool refreshInFlight;
  final ValueListenable<int> countdownListenable;
  final bool hasError;
  final VoidCallback? onStatusTap;
  final VoidCallback onLocateTap;
  final VoidCallback onRefreshTap;

  const LiveStatusBar({
    super.key,
    required this.activeRouteCount,
    required this.totalVisibleBuses,
    required this.lastUpdatedText,
    required this.refreshInFlight,
    required this.countdownListenable,
    required this.hasError,
    this.onStatusTap,
    required this.onLocateTap,
    required this.onRefreshTap,
  });

  bool get _hasActiveRoutes => activeRouteCount > 0;

  @override
  Widget build(BuildContext context) {
    final dotColor = hasError
        ? AppTheme.danger
        : _hasActiveRoutes
        ? AppTheme.success
        : AppTheme.textMuted;

    final statusText = !_hasActiveRoutes
        ? 'Чиглэл сонгоно уу'
        : 'Ч: $activeRouteCount  ·  bus: $totalVisibleBuses  ·  $lastUpdatedText';

    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            onTap: _hasActiveRoutes ? onStatusTap : null,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xF20F172A),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.border),
                boxShadow: const [
                  BoxShadow(color: Color(0x66000000), blurRadius: 8),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: dotColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        statusText,
                        maxLines: 1,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                  if (_hasActiveRoutes) ...[
                    const SizedBox(width: 5),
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
        ),
        const SizedBox(width: 5),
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
          onPressed: (!_hasActiveRoutes || refreshInFlight)
              ? null
              : onRefreshTap,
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
