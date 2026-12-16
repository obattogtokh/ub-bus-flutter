import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ub_bus_flutter/data/datasources/device_route_store.dart';
import 'package:ub_bus_flutter/data/repositories/preferences_repository.dart';

// Widget tests use a simulated clock. Exercise native SQLite separately.
class _MemoryStore extends DeviceRouteStore {
  final data = <String, String>{};
  @override
  Future<String?> read(String key) async => data[key];
  @override
  Future<void> write(String key, Object value) async {
    data[key] = jsonEncode(value);
  }
}

PreferencesRepository devicePreferences() {
  SharedPreferences.setMockInitialValues({});
  return PreferencesRepository(routes: _MemoryStore());
}
