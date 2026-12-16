import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ub_bus_flutter/core/constants/transit_constants.dart';
import 'package:ub_bus_flutter/data/datasources/device_route_store.dart';
import 'package:ub_bus_flutter/data/repositories/preferences_repository.dart';
import 'package:ub_bus_flutter/domain/entities/bus_route.dart';

void main() {
  late Directory root;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    root = await Directory.systemTemp.createTemp('bus_store_');
    addTearDown(() => root.delete(recursive: true));
  });
  DeviceRouteStore device(String name) {
    final store = DeviceRouteStore(
      factory: databaseFactoryFfi,
      file: '${root.path}/$name.db',
    );
    addTearDown(store.close);
    return store;
  }

  const a = SavedRouteEntry(
    routeId: 1,
    filter: RouteDirectionFilter.outbound,
    pinned: true,
  );
  const b = SavedRouteEntry(routeId: 2, filter: RouteDirectionFilter.returnDir);
  test(
    'same template name and independent histories survive device restarts',
    () async {
      final left = device('left'), right = device('right');
      final one = PreferencesRepository(routes: left),
          two = PreferencesRepository(routes: right);
      await Future.wait([
        one.saveTemplates({
          'Гэр': [a],
        }),
        two.saveTemplates({
          'Гэр': [b],
        }),
        one.saveRecentRoutes([1, 3]),
        two.saveRecentRoutes([2]),
        one.saveFavoriteRouteIds([1]),
        two.saveActiveRoutes([b]),
      ]);
      await left.close();
      await right.close();
      final x = PreferencesRepository(routes: device('left'));
      final y = PreferencesRepository(routes: device('right'));
      expect((await x.loadTemplates())['Гэр']!.single.toJson(), a.toJson());
      expect((await y.loadTemplates())['Гэр']!.single.toJson(), b.toJson());
      expect(await x.loadRecentRoutes(), [1, 3]);
      expect(await y.loadRecentRoutes(), [2]);
      expect(await x.loadSavedRoutes(), isEmpty);
      expect((await y.loadSavedRoutes()).single.toJson(), b.toJson());
      expect(await y.loadFavoriteRouteIds(), isEmpty);
      expect(await x.loadFavoriteRouteIds(), [1]);
      await x.saveTemplates({});
      expect((await y.loadTemplates()).keys, ['Гэр']);
    },
  );
  test(
    'migrates old selections once and preserves unrelated settings',
    () async {
      SharedPreferences.setMockInitialValues({
        TransitConstants.savedRoutesPrefKey: jsonEncode([b, a]),
        TransitConstants.favoriteRoutesPrefKey: '[2,1]',
        DeviceRouteStore.templates: jsonEncode({
          'Ажил': [a, b],
        }),
        'ub_bus_auto_side_v1': true,
      });
      final db = device('legacy');
      final repo = PreferencesRepository(routes: db);
      expect((await repo.loadSavedRoutes()).map((e) => e.toJson()), [
        b.toJson(),
        a.toJson(),
      ]);
      expect(await repo.loadFavoriteRouteIds(), [2, 1]);
      expect((await repo.loadTemplates())['Ажил']!.first.pinned, isTrue);
      expect(await repo.loadAutoSide(), isTrue);
      expect(
        (await SharedPreferences.getInstance()).containsKey(
          DeviceRouteStore.templates,
        ),
        isFalse,
      );
      await repo.saveTemplates({});
      await db.close();
      expect(
        await PreferencesRepository(routes: device('legacy')).loadTemplates(),
        isEmpty,
      );
    },
  );
}
