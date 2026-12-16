import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

/// Owns one location stream while the tracker is on screen.
class ForegroundLocation {
  ForegroundLocation(this.onFix, {GeolocatorPlatform? platform})
    : _gps = platform ?? GeolocatorPlatform.instance;

  final GeolocatorPlatform _gps;
  final void Function(Position?) onFix;
  StreamSubscription<Position>? _positions;
  StreamSubscription<ServiceStatus>? _service;
  Timer? _expiry;
  Timer? _retry;
  Future<void>? _starting;
  Position? _last;
  bool _active = false;
  int _generation = 0;
  String? notice;

  LocationSettings get _settings => switch (defaultTargetPlatform) {
    TargetPlatform.android => AndroidSettings(
      accuracy: LocationAccuracy.best,
      intervalDuration: const Duration(seconds: 2),
      maxUpdateAge: Duration.zero,
    ),
    TargetPlatform.iOS || TargetPlatform.macOS => AppleSettings(
      accuracy: LocationAccuracy.best,
      allowBackgroundLocationUpdates: false,
    ),
    _ => const LocationSettings(accuracy: LocationAccuracy.best),
  };

  Future<void> start({bool ask = false}) {
    _active = true;
    if (_positions != null) return Future.value();
    return _starting ??= _open(ask, _generation).whenComplete(() {
      _starting = null;
      // A permission dialog can pause and resume the app during _open.
      if (_active && _positions == null && notice == null) start();
    });
  }

  Future<void> _open(bool ask, int generation) async {
    try {
      notice = null;
      try {
        _service ??= _gps.getServiceStatusStream().listen((status) {
          if (!_active) return;
          if (status == ServiceStatus.disabled) {
            _stopPositions();
            notice = 'Байршлын үйлчилгээ унтарсан байна.';
          } else {
            start();
          }
        }, onError: (Object _) {});
      } on UnsupportedError {
        // Platforms without service events still support position updates.
      }
      if (!await _gps.isLocationServiceEnabled()) {
        notice = 'Байршлын үйлчилгээ унтарсан байна.';
        return;
      }
      var permission = await _gps.checkPermission();
      if (ask && _active && permission == LocationPermission.denied) {
        permission = await _gps.requestPermission();
      }
      if (!_active || generation != _generation) return;
      if (permission != LocationPermission.always &&
          permission != LocationPermission.whileInUse) {
        notice = 'Төхөөрөмжийн тохиргооноос байршлын зөвшөөрөл өгнө үү.';
        return;
      }
      void disconnected() {
        if (!_active || generation != _generation) return;
        _stopPositions();
        notice = 'Байршил шинэчлэх боломжгүй байна.';
        _retry = Timer(const Duration(seconds: 8), () => start());
      }

      _positions = _gps
          .getPositionStream(locationSettings: _settings)
          .listen(
            (p) {
              if (_active && generation == _generation) _accept(p);
            },
            onError: (Object _) => disconnected(),
            onDone: disconnected,
            cancelOnError: true,
          );
    } catch (_) {
      notice = 'Байршил авах боломжгүй байна.';
    }
  }

  void _accept(Position p) {
    final age = DateTime.now().difference(p.timestamp);
    if (age.abs() > const Duration(seconds: 30) ||
        !p.accuracy.isFinite ||
        p.accuracy <= 0 ||
        !(p.latitude.abs() <= 90 && p.longitude.abs() <= 180)) {
      return;
    }
    final previous = _last;
    if (previous != null) {
      final gap = p.timestamp.difference(previous.timestamp);
      if (gap.isNegative ||
          (gap.inSeconds < 8 &&
              p.accuracy > previous.accuracy * 2 &&
              p.accuracy > 20)) {
        return;
      }
    }
    notice = null;
    _last = p;
    onFix(p);
    _expiry?.cancel();
    _expiry = Timer(const Duration(seconds: 45) - age, () {
      _last = null;
      onFix(null);
      // Some devices suppress stationary updates. Request a fresh fix.
      locate(userInitiated: false);
    });
  }

  Future<Position?> locate({bool userInitiated = true}) async {
    await start(ask: userInitiated);
    if (!_active || _positions == null) return null;
    if (userInitiated && defaultTargetPlatform == TargetPlatform.iOS) {
      try {
        final status = await _gps.getLocationAccuracy();
        if (_active && status == LocationAccuracyStatus.reduced) {
          await _gps.requestTemporaryFullAccuracy(purposeKey: 'NearbyBusStops');
        }
      } catch (_) {
        // A declined upgrade still allows ordinary foreground location.
      }
      if (!_active || _positions == null) return null;
    }
    final previous = _last;
    if (previous != null &&
        previous.accuracy <= 25 &&
        DateTime.now().difference(previous.timestamp).inSeconds < 5) {
      return previous;
    }
    final generation = _generation;
    try {
      final p = await _gps
          .getCurrentPosition(locationSettings: _settings)
          .timeout(const Duration(seconds: 10));
      if (_active && generation == _generation) _accept(p);
    } catch (_) {
      if (_last == null) notice = 'GPS дохио хүлээж байна.';
    }
    return _last;
  }

  void _stopPositions() {
    _generation++;
    _positions?.cancel();
    _positions = null;
    _retry?.cancel();
    _expiry?.cancel();
    if (_last != null) onFix(null);
    _last = null;
  }

  void stop() {
    _active = false;
    _service?.cancel();
    _service = null;
    _stopPositions();
  }
}
