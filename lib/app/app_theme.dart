import 'package:flutter/material.dart';

/// Centralized dark design tokens & Material ThemeData for UB Smart Bus.
abstract final class AppTheme {
  static const Color bgDark = Color(0xFF0F172A);
  static const Color surface = Color(0xFF1E293B);
  static const Color border = Color(0xFF334155);
  static const Color textPrimary = Color(0xFFF1F5F9);
  static const Color textMuted = Color(0xFF94A3B8);
  static const Color accent = Color(0xFF38BDF8);
  static const Color accentDark = Color(0xFF0284C7);
  static const Color success = Color(0xFF22C55E);
  static const Color danger = Color(0xFFEF4444);

  static const List<Color> routePalette = [
    Color(0xFF38BDF8), // Sky Blue
    Color(0xFF22C55E), // Emerald
    Color(0xFFF97316), // Orange
    Color(0xFFA855F7), // Violet
    Color(0xFFEC4899), // Pink
    Color(0xFFEAB308), // Gold
    Color(0xFF14B8A6), // Teal
    Color(0xFFEF4444), // Red
    Color(0xFF6366F1), // Indigo
    Color(0xFF84CC16), // Lime
    Color(0xFF06B6D4), // Cyan
    Color(0xFFF43F5E), // Rose
    Color(0xFFF59E0B), // Amber
    Color(0xFF8B5CF6), // Purple
    Color(0xFF10B981), // Green
    Color(0xFF3B82F6), // Blue
  ];

  static ThemeData dark() => ThemeData.dark().copyWith(
        scaffoldBackgroundColor: bgDark,
        colorScheme: const ColorScheme.dark(
          primary: accent,
          secondary: success,
          surface: surface,
        ),
      );
}
