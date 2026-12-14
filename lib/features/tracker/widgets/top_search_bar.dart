import 'package:flutter/material.dart';

import '../../../app/app_theme.dart';

class TopSearchBar extends StatelessWidget {
  final bool loading;
  final int totalRoutes;
  final int favoriteCount;
  final VoidCallback onSearchTap;
  final VoidCallback onSavedTap;
  final VoidCallback onNearbyTap;

  const TopSearchBar({
    super.key,
    required this.loading,
    required this.totalRoutes,
    required this.favoriteCount,
    required this.onSearchTap,
    required this.onSavedTap,
    required this.onNearbyTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: loading ? null : onSearchTap,
              child: Container(
                height: 46,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: const Color(0xF21E293B),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppTheme.border),
                  boxShadow: const [
                    BoxShadow(color: Color(0x55000000), blurRadius: 8),
                  ],
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.directions_bus_rounded,
                      color: AppTheme.accent,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        loading
                            ? 'Чиглэлүүд ачаалж байна...'
                            : 'Чиглэл нэмэх ($totalRoutes)...',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFCBD5E1),
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                    const Icon(Icons.search, color: AppTheme.textMuted, size: 20),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Material(
            color: const Color(0xF21E293B),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onSavedTap,
              child: Container(
                height: 46,
                padding: const EdgeInsets.symmetric(horizontal: 11),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: favoriteCount > 0
                        ? const Color(0xFFF59E0B)
                        : AppTheme.border,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.bookmark_rounded,
                      color: Color(0xFFF59E0B),
                      size: 21,
                    ),
                    if (favoriteCount > 0) ...[
                      const SizedBox(width: 4),
                      Text(
                        '$favoriteCount',
                        style: const TextStyle(
                          color: Color(0xFFFDE68A),
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Material(
            color: const Color(0xF21E293B),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onNearbyTap,
              child: Container(
                height: 46,
                padding: const EdgeInsets.symmetric(horizontal: 11),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppTheme.border),
                ),
                child: const Icon(
                  Icons.near_me_rounded,
                  color: AppTheme.success,
                  size: 21,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
