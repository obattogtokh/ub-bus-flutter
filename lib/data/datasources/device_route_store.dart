import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/constants/transit_constants.dart';

/// One SQLite file per app installation. A selection is replaced atomically,
/// preserving route order, direction and pin state together.
class DeviceRouteStore {
  static const templates = 'ub_bus_templates_v1';
  static const history = 'recent_routes';
  static const _legacy = [
    TransitConstants.savedRoutesPrefKey,
    TransitConstants.favoriteRoutesPrefKey,
    templates,
  ];

  final DatabaseFactory? factory;
  final String? file;
  DeviceRouteStore({this.factory, this.file});

  late final Future<Database> _db = _open();

  Future<String> _location() async {
    final root = Platform.isAndroid
        ? await getDatabasesPath()
        : (await getApplicationSupportDirectory()).path;
    final directory = Directory(path.join(root, 'DeviceRoutes'));
    await directory.create(recursive: true);
    return path.join(directory.path, 'routes.db');
  }

  Future<Database> _open() async {
    final prefs = await SharedPreferences.getInstance();
    final db = await (factory ?? databaseFactory).openDatabase(
      file ?? await _location(),
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE route_data (name TEXT PRIMARY KEY, payload TEXT NOT NULL)',
          );
          // sqflite wraps onCreate in a transaction. Never reimport on restart.
          for (final key in _legacy) {
            final raw = prefs.getString(key);
            if (raw == null) continue;
            try {
              final value = jsonDecode(raw);
              if (key == templates ? value is! Map : value is! List) continue;
            } on FormatException {
              continue;
            }
            await db.insert('route_data', {'name': key, 'payload': raw});
          }
        },
      ),
    );
    // Only remove a legacy value after verifying its committed copy.
    for (final key in _legacy) {
      final raw = prefs.getString(key);
      if (raw != null && await _read(db, key) == raw) {
        await prefs.remove(key);
      }
    }
    return db;
  }

  Future<String?> _read(Database db, String key) async {
    final rows = await db.query(
      'route_data',
      columns: ['payload'],
      where: 'name = ?',
      whereArgs: [key],
    );
    return rows.isEmpty ? null : rows.single['payload'] as String;
  }

  Future<String?> read(String key) async => _read(await _db, key);

  Future<void> write(String key, Object value) async {
    final payload = jsonEncode(value);
    await (await _db).insert('route_data', {
      'name': key,
      'payload': payload,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> close() async => (await _db).close();
}
