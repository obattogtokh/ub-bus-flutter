import 'package:flutter/material.dart';

import '../data/repositories/preferences_repository.dart';
import '../data/repositories/transit_repository.dart';
import '../features/tracker/screens/tracker_map_screen.dart';
import '../features/tracker/state/tracker_controller.dart';
import 'app_theme.dart';

/// Root application widget owning dependency lifecycle.
class UbBusTrackerApp extends StatefulWidget {
  const UbBusTrackerApp({super.key});

  @override
  State<UbBusTrackerApp> createState() => _UbBusTrackerAppState();
}

class _UbBusTrackerAppState extends State<UbBusTrackerApp> {
  late final TrackerController _trackerController;

  @override
  void initState() {
    super.initState();
    _trackerController = TrackerController(
      transitRepository: TransitRepository(),
      preferencesRepository: PreferencesRepository(),
    );
  }

  @override
  void dispose() {
    _trackerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'UB Smart Bus',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      home: TrackerMapScreen(controller: _trackerController),
    );
  }
}
