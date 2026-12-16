import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ub_bus_flutter/app/app_theme.dart';
import 'package:ub_bus_flutter/data/datasources/csv_transit_datasource.dart';
import 'package:ub_bus_flutter/data/repositories/preferences_repository.dart';
import 'package:ub_bus_flutter/data/repositories/transit_repository.dart';
import 'package:ub_bus_flutter/domain/entities/bus_route.dart';
import 'package:ub_bus_flutter/domain/entities/route_geometry.dart';
import 'package:ub_bus_flutter/features/tracker/state/tracker_controller.dart';
import 'package:ub_bus_flutter/features/tracker/widgets/active_route_chips.dart';
import 'package:ub_bus_flutter/features/tracker/widgets/active_routes_sheet.dart';
import 'package:ub_bus_flutter/features/tracker/widgets/live_status_bar.dart';
import 'package:ub_bus_flutter/features/tracker/widgets/saved_routes_sheet.dart';
import 'package:ub_bus_flutter/features/tracker/widgets/template_strip.dart';

class _LocalCatalog extends TransitRepository {
  _LocalCatalog(CsvTransitDataSource csv) : super(csv: csv);
  @override
  Future<RouteGeometry?> getCachedGeometry(int routeId) async => RouteGeometry(
    routeId: routeId,
    source: 'straight_fallback',
    outbound: const <LatLng>[],
    returnDir: const <LatLng>[],
    segments: const {},
    outboundKm: 0,
    returnKm: 0,
  );
}

void main() {
  final catalog = CsvTransitDataSource()
    ..loadFromStrings(
      stationsCsv: File('assets/data/ulaanbaatar.csv').readAsStringSync(),
      lineStopsCsv: File('assets/data/line-stops.csv').readAsStringSync(),
      linesCsv: File('assets/data/lines.csv').readAsStringSync(),
    );
  final route = catalog.routes[11100020]!;
  final other = catalog.routes[11100060]!;
  Future<TrackerController> create() async {
    final c = TrackerController(
      transitRepository: _LocalCatalog(catalog),
      preferencesRepository: PreferencesRepository(),
    );
    c.setAppPaused(true);
    await c.initialize();
    return c;
  }

  setUp(() => SharedPreferences.setMockInitialValues({}));
  test(
    'switching saved journeys after restart restores routes and exact directions',
    () async {
      final c = await create();
      await c.setAutoSide(true);
      await c.addRoute(route);
      c.setRouteFilter(route.routeId, RouteDirectionFilter.returnDir);
      await c.addRoute(other);
      expect(await c.saveTemplate('Гэр'), isTrue);
      c.removeRoute(other.routeId);
      c.setRouteFilter(route.routeId, RouteDirectionFilter.outbound);
      expect(await c.saveTemplate('Ажил'), isTrue);
      c.dispose();
      final restored = await create();
      addTearDown(restored.dispose);
      expect(restored.autoSide, isTrue);
      expect(restored.matchesTemplate('Ажил'), isTrue);
      restored.applyTemplate('Гэр');
      expect(restored.activeRoutes.keys, [route.routeId, other.routeId]);
      expect(
        restored.activeRoutes[route.routeId]!.filter,
        RouteDirectionFilter.returnDir,
      );
      expect(restored.activeRoutes.values.every((s) => s.pinned), isTrue);
      restored.applyTemplate('Ажил');
      expect(restored.activeRoutes.keys, [route.routeId]);
      expect(
        restored.activeRoutes[route.routeId]!.filter,
        RouteDirectionFilter.outbound,
      );
      await restored.deleteTemplate('Гэр');
      expect((await PreferencesRepository().loadTemplates()).keys, ['Ажил']);
    },
  );

  testWidgets('save and reapply a journey from the map strip at 320px', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final c = await create();
    await c.addRoute(route);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: ListenableBuilder(
            listenable: c,
            builder: (_, _) => TemplateStrip(controller: c, onSettings: () {}),
          ),
        ),
      ),
    );
    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Төв');
    await tester.pump();
    await tester.tap(find.text('Хадгалах'));
    await tester.pumpAndSettle();
    c.clearAllRoutes();
    await tester.pump();
    await tester.tap(find.text('Төв'));
    await tester.pumpAndSettle();
    expect(c.activeRoutes.keys, [route.routeId]);
    expect(tester.takeException(), isNull);
    c.dispose();
  });

  testWidgets(
    'two compact favorites fit side by side and selected direction wraps',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final c = await create();
      await c.toggleFavorite(route.routeId);
      await c.toggleFavorite(other.routeId);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Column(
                children: [
                  TextButton(
                    onPressed: () => showSavedRoutesSheet(
                      context: ctx,
                      changes: c,
                      getFavorites: () => c.favoriteRoutes,
                      isTracked: c.isRouteTracked,
                      onToggleRoute: c.toggleRoute,
                      onToggleFavorite: c.toggleFavorite,
                      onShowAllOnMap: c.showAllFavoritesOnMap,
                    ),
                    child: const Text('saved'),
                  ),
                  ListenableBuilder(
                    listenable: c,
                    builder: (_, _) => ActiveRouteChips(
                      routes: c.activeRoutes.values,
                      focusedRouteId: c.focusedRouteId,
                      onFocusRoute: c.focusRoute,
                      onCycleFilter: c.cycleRouteFilter,
                      onRemoveRoute: c.removeRoute,
                      onOpenManager: () =>
                          showActiveRoutesSheet(context: ctx, controller: c),
                    ),
                  ),
                  const Spacer(),
                  ListenableBuilder(
                    listenable: c,
                    builder: (_, _) => LiveStatusBar(
                      activeRouteCount: c.activeRoutes.length,
                      totalVisibleBuses: c.totalVisibleBuses,
                      lastUpdatedText: '07:35:22',
                      refreshInFlight: false,
                      countdownListenable: c.countdownNotifier,
                      hasError: false,
                      onLocateTap: () {},
                      onRefreshTap: () {},
                      onStatusTap: () =>
                          showActiveRoutesSheet(context: ctx, controller: c),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('saved'));
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(find.text(route.name)).dy,
        tester.getCenter(find.text(other.name)).dy,
      );
      await tester.tap(find.text(route.name));
      await tester.pumpAndSettle();
      Navigator.pop(tester.element(find.byType(GridView)));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(ActiveRouteChips)).height, 42);
      final state = c.activeRoutes[route.routeId]!;
      expect(find.text(state.directionLabel), findsNothing);
      await tester.tap(find.text('⇄ 0'));
      await tester.pump();
      await tester.tap(find.text('→ 0'));
      await tester.pump();
      expect(state.filter, RouteDirectionFilter.returnDir);
      expect(find.text('← 0'), findsOneWidget);
      expect(find.text(state.directionLabel), findsNothing);
      await tester.tap(find.textContaining('07:35:22'));
      await tester.pumpAndSettle();
      final label = tester.widget<Text>(
        find.text(c.activeRoutes[route.routeId]!.directions.returnDir.label),
      );
      expect(label.style!.fontSize, 11);
      expect(label.softWrap, isTrue);
      expect(
        tester.getSize(find.text(state.directionLabel)).width,
        greaterThan(250),
      );
      expect(label.maxLines, isNull);
      expect(label.overflow, isNot(TextOverflow.ellipsis));
      expect(tester.takeException(), isNull);
      c.dispose();
    },
  );
}
