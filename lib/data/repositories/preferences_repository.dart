import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/constants/transit_constants.dart';
import '../../domain/entities/bus_route.dart';

class SavedRouteEntry {
  final int routeId;
  final RouteDirectionFilter filter;

  const SavedRouteEntry({required this.routeId, required this.filter});
}

/// Persists user's active tracked routes & direction preferences across launches.
class PreferencesRepository {
  Future<void> saveActiveRoutes(List<SavedRouteEntry> entries) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = entries
          .map((e) => {'route_id': e.routeId, 'filter': e.filter.name})
          .toList();
      await prefs.setString(
        TransitConstants.savedRoutesPrefKey,
        jsonEncode(payload),
      );
    } catch (_) {}
  }

  Future<List<SavedRouteEntry>> loadSavedRoutes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(TransitConstants.savedRoutesPrefKey);
      if (raw == null || raw.isEmpty) return const [];
      final list = jsonDecode(raw) as List;
      final out = <SavedRouteEntry>[];
      for (final item in list) {
        final m = item as Map<String, dynamic>;
        final rid = (m['route_id'] as num?)?.toInt();
        if (rid == null) continue;
        final filterName = m['filter'] as String? ?? 'all';
        final filter = RouteDirectionFilter.values.firstWhere(
          (f) => f.name == filterName,
          orElse: () => RouteDirectionFilter.all,
        );
        out.add(SavedRouteEntry(routeId: rid, filter: filter));
      }
      return out;
    } catch (_) {
      return const [];
    }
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

  Future<String> loadTomTomApiKey() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getString(TransitConstants.tomtomApiKeyPrefKey) ?? '').trim();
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
