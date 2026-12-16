import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/constants/transit_constants.dart';
import '../../domain/entities/bus_route.dart';

class SavedRouteEntry {
  final int routeId;
  final RouteDirectionFilter filter;

  final bool pinned;
  const SavedRouteEntry({
    required this.routeId,
    required this.filter,
    this.pinned = false,
  });

  Map<String, dynamic> toJson() => {
    'route_id': routeId,
    'filter': filter.name,
    'pinned': pinned,
  };

  static List<SavedRouteEntry> decode(List entries) => [
    for (final item in entries)
      if (item is Map && item['route_id'] is int)
        SavedRouteEntry(
          routeId: item['route_id'],
          filter: RouteDirectionFilter.values.firstWhere(
            (f) => f.name == item['filter'],
            orElse: () => RouteDirectionFilter.all,
          ),
          pinned: item['pinned'] == true,
        ),
  ];
}

/// Persists user's active tracked routes & direction preferences across launches.
class PreferencesRepository {
  Future<void> saveActiveRoutes(List<SavedRouteEntry> entries) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        TransitConstants.savedRoutesPrefKey,
        jsonEncode(entries),
      );
    } catch (_) {}
  }

  Future<List<SavedRouteEntry>> loadSavedRoutes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(TransitConstants.savedRoutesPrefKey);
      if (raw == null || raw.isEmpty) return const [];
      final list = jsonDecode(raw) as List;
      return SavedRouteEntry.decode(list);
    } catch (_) {
      return const [];
    }
  }

  static const _templatesKey = 'ub_bus_templates_v1';
  static const _autoKey = 'ub_bus_auto_side_v1';

  Future<Map<String, List<SavedRouteEntry>>> loadTemplates() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final raw = jsonDecode(prefs.getString(_templatesKey) ?? '{}') as Map;
      return {
        for (final entry in raw.entries)
          if (entry.value is List && entry.value.isNotEmpty)
            entry.key: SavedRouteEntry.decode(entry.value),
      };
    } catch (_) {
      return {};
    }
  }

  Future<bool> saveTemplates(
    Map<String, List<SavedRouteEntry>> templates,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.setString(_templatesKey, jsonEncode(templates));
  }

  Future<bool> loadAutoSide() async =>
      (await SharedPreferences.getInstance()).getBool(_autoKey) ?? false;

  Future<void> saveAutoSide(bool value) async {
    await (await SharedPreferences.getInstance()).setBool(_autoKey, value);
  }

  Future<void> saveFavoriteRouteIds(List<int> routeIds) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        TransitConstants.favoriteRoutesPrefKey,
        jsonEncode(routeIds),
      );
    } catch (_) {}
  }

  Future<List<int>> loadFavoriteRouteIds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(TransitConstants.favoriteRoutesPrefKey);
      if (raw == null || raw.isEmpty) return const [];
      final list = jsonDecode(raw) as List;
      return list.whereType<num>().map((e) => e.toInt()).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<bool> loadTrafficEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(TransitConstants.trafficEnabledPrefKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> saveTrafficEnabled(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(TransitConstants.trafficEnabledPrefKey, enabled);
    } catch (_) {}
  }

  Future<String> loadDockKey() async =>
      (await SharedPreferences.getInstance()).getString('ub_bus_dock_key_v1') ??
      const String.fromEnvironment('DOCK_API_KEY');

  Future<void> saveDockKey(String key) async {
    await (await SharedPreferences.getInstance()).setString(
      'ub_bus_dock_key_v1',
      key,
    );
  }

  Future<String> loadTomTomApiKey() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getString(TransitConstants.tomtomApiKeyPrefKey) ?? '')
          .trim();
    } catch (_) {
      return '';
    }
  }

  Future<void> saveTomTomApiKey(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cleaned = key.trim();
      if (cleaned.isEmpty) {
        await prefs.remove(TransitConstants.tomtomApiKeyPrefKey);
      } else {
        await prefs.setString(TransitConstants.tomtomApiKeyPrefKey, cleaned);
      }
    } catch (_) {}
  }
}
