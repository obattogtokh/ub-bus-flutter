import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';

import 'package:latlong2/latlong.dart';

import '../../core/constants/transit_constants.dart';
import '../../domain/entities/bus_route.dart';
import '../../domain/entities/bus_stop.dart';
import '../../domain/entities/live_bus.dart';
import '../protocol/ub_packet.dart';
import '../protocol/ub_payload_decoder.dart';

/// Direct raw-TCP datasource connecting straight to `app.uscc.mn:63002`.
///
/// Features a persistent keep-alive socket, serialized async request queue,
/// automatic reconnect on EOF/timeout, and per-route TTL caching.
class UbTcpClient {
  final String host;
  final int port;
  final Duration timeout;

  Socket? _socket;
  StreamSubscription<Uint8List>? _sub;
  final List<int> _buffer = <int>[];
  Completer<void>? _dataAvailable;
  Object? _socketError;
  bool _closed = true;
  int _sequence = 0;

  Future<void> _serialTail = Future.value();

  final Map<int, ({DateTime ts, List<LiveBus> buses})> _liveCache = {};
  final Map<int, ({DateTime ts, RouteSchedule schedule})> _scheduleCache = {};

  UbTcpClient({
    this.host = TransitConstants.tcpHost,
    this.port = TransitConstants.tcpPort,
    this.timeout = TransitConstants.tcpTimeout,
  });

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _serialTail = _serialTail.then((_) async {
      try {
        final result = await action();
        if (!completer.isCompleted) completer.complete(result);
      } catch (e, st) {
        if (!completer.isCompleted) completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  int _nextSequence() {
    _sequence = (_sequence % 255) + 1;
    return _sequence;
  }

  Future<void> _disconnect() async {
    _closed = true;
    final sub = _sub;
    _sub = null;
    if (sub != null) {
      try {
        await sub.cancel();
      } catch (_) {}
    }
    final sock = _socket;
    _socket = null;
    if (sock != null) {
      try {
        sock.destroy();
      } catch (_) {}
    }
    _buffer.clear();
    _socketError = null;
  }

  void _wakeReader() {
    final c = _dataAvailable;
    if (c != null && !c.isCompleted) {
      _dataAvailable = null;
      c.complete();
    }
  }

  Future<Uint8List> _readExact(int length) async {
    final deadline = DateTime.now().add(timeout);
    while (_buffer.length < length) {
      if (_socketError != null) {
        throw SocketException('TCP stream error: $_socketError');
      }
      if (_closed) {
        throw const SocketException('Server closed TCP connection');
      }
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        throw TimeoutException(
          'Timed out reading $length bytes from $host:$port',
          timeout,
        );
      }
      _dataAvailable ??= Completer<void>();
      await _dataAvailable!.future.timeout(remaining);
    }
    final out = Uint8List.fromList(_buffer.sublist(0, length));
    _buffer.removeRange(0, length);
    return out;
  }

  Future<UbPacket> _exchangeOnce({
    required int cmdMajor,
    required int cmdMinor,
    Uint8List? body,
    required int expectedMajor,
    required int expectedMinor,
    int version = 2,
  }) async {
    final sock = _socket;
    if (sock == null || _closed) {
      throw const SocketException('Not connected');
    }

    final seq = _nextSequence();
    final frame = buildPacket(
      cmdMajor: cmdMajor,
      cmdMinor: cmdMinor,
      body: body,
      sequence: seq,
      version: version,
    );
    sock.add(frame);
    await sock.flush();

    final header = await _readExact(kHeaderSize);
    final bodyLen = ByteData.sublistView(header).getUint16(5, Endian.little);
    final tail = await _readExact(bodyLen + kTrailerSize);

    final full = Uint8List(header.length + tail.length);
    full.setRange(0, header.length, header);
    full.setRange(header.length, full.length, tail);

    final parsed = parsePacket(full);
    if (parsed.cmdMajor != expectedMajor || parsed.cmdMinor != expectedMinor) {
      throw UbProtocolException(
        'Unexpected response ${parsed.cmdHex} (wanted '
        '${expectedMajor.toRadixString(16).padLeft(2, '0')}/'
        '${expectedMinor.toRadixString(16).padLeft(2, '0')})',
      );
    }
    return parsed;
  }

  Future<void> _connectAndHandshake() async {
    await _disconnect();
    final sock = await Socket.connect(host, port, timeout: timeout);
    sock.setOption(SocketOption.tcpNoDelay, true);
    _socket = sock;
    _closed = false;
    _socketError = null;
    _buffer.clear();
    _sequence = 0;

    _sub = sock.listen(
      (chunk) {
        _buffer.addAll(chunk);
        _wakeReader();
      },
      onError: (Object err) {
        _socketError = err;
        _closed = true;
        _wakeReader();
      },
      onDone: () {
        _closed = true;
        _wakeReader();
      },
      cancelOnError: true,
    );

    final initBody = Uint8List(52);
    const deviceLabel = 'UBBusFlutterPersonal';
    for (var i = 0; i < deviceLabel.length && i < 50; i++) {
      initBody[i] = deviceLabel.codeUnitAt(i);
    }
    initBody[50] = 0x30; // '0'
    initBody[51] = 0x34; // '4'

    await _exchangeOnce(
      cmdMajor: 0x01,
      cmdMinor: 0x01,
      body: initBody,
      expectedMajor: 0x01,
      expectedMinor: 0x02,
      version: 2,
    );
    await _exchangeOnce(
      cmdMajor: 0x01,
      cmdMinor: 0x05,
      body: Uint8List(0),
      expectedMajor: 0x01,
      expectedMinor: 0x06,
      version: 2,
    );
  }

  Future<UbPacket> _requestWithRetry({
    required int cmdMajor,
    required int cmdMinor,
    Uint8List? body,
    required int expectedMajor,
    required int expectedMinor,
    int version = 2,
  }) {
    return _enqueue(() async {
      Object? lastErr;
      for (var attempt = 0; attempt < 2; attempt++) {
        try {
          if (_socket == null || _closed) {
            await _connectAndHandshake();
          }
          return await _exchangeOnce(
            cmdMajor: cmdMajor,
            cmdMinor: cmdMinor,
            body: body,
            expectedMajor: expectedMajor,
            expectedMinor: expectedMinor,
            version: version,
          );
        } catch (e) {
          lastErr = e;
          await _disconnect();
        }
      }
      throw lastErr ?? const SocketException('UB Smart Bus request failed');
    });
  }

  Future<List<LiveBus>> fetchLiveBuses({
    required int routeId,
    required List<BusStop> stations,
    required RouteDirections directions,
    Map<int, List<LatLng>>? segmentGeometries,
    bool forceRefresh = false,
  }) async {
    final cached = _liveCache[routeId];
    if (!forceRefresh &&
        cached != null &&
        DateTime.now().difference(cached.ts) < TransitConstants.liveRefreshInterval) {
      return cached.buses;
    }

    final packet = await _requestWithRetry(
      cmdMajor: 0x05,
      cmdMinor: 0x17,
      body: UbPayloadCodec.encodeLiveBusRequest(routeId),
      expectedMajor: 0x05,
      expectedMinor: 0x18,
      version: 4,
    );

    final buses = UbPayloadCodec.decodeLiveBuses0518(
      body: packet.body,
      stations: stations,
      directions: directions,
      segmentGeometries: segmentGeometries,
    );
    _liveCache[routeId] = (ts: DateTime.now(), buses: UnmodifiableListView(buses));
    return buses;
  }

  Future<RouteSchedule?> fetchRouteSchedule(int routeId) async {
    final cached = _scheduleCache[routeId];
    if (cached != null &&
        DateTime.now().difference(cached.ts) < TransitConstants.scheduleCacheTtl) {
      return cached.schedule;
    }
    try {
      final packet = await _requestWithRetry(
        cmdMajor: 0x05,
        cmdMinor: 0x25,
        body: UbPayloadCodec.encodeRouteScheduleRequest(routeId),
        expectedMajor: 0x05,
        expectedMinor: 0x26,
        version: 1,
      );
      final sched = UbPayloadCodec.decodeRouteSchedule0526(packet.body);
      _scheduleCache[routeId] = (ts: DateTime.now(), schedule: sched);
      return sched;
    } catch (_) {
      return null;
    }
  }

  Future<void> dispose() => _disconnect();
}
