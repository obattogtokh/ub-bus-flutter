import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

enum TrafficLevel { free, slow, jam }

class TrafficRoad {
  final List<LatLng> points;
  final TrafficLevel level;
  final DateTime measuredAt;
  final bool highConfidence;
  const TrafficRoad(
    this.points,
    this.level,
    this.measuredAt,
    this.highConfidence,
  );
}

/// Only request the UB area. No device location is sent to the traffic service.
class DockTraffic {
  static Future<List<TrafficRoad>> fetch(String key) async {
    final response = await http
        .get(
          Uri.https('geo.dock.mn', '/v1/traffic/map', {
            'bbox': '106.55,47.70,107.45,48.15',
          }),
          headers: {'Authorization': 'Bearer $key'},
        )
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      throw http.ClientException('HTTP ${response.statusCode}');
    }
    return decode(jsonDecode(utf8.decode(response.bodyBytes)));
  }

  static List<TrafficRoad> decode(Map<String, dynamic> data) {
    final roads = <TrafficRoad>[];
    // Historical ("usual") and interpolated observations are never shown as live.
    for (final feature in data['features'] as List) {
      final p = feature['properties'];
      final geometry = feature['geometry'];
      if (p is! Map ||
          p['state'] != 'live' ||
          p['basis'] != 'measured' ||
          (p['confidence'] != 'high' && p['confidence'] != 'medium') ||
          geometry is! Map ||
          geometry['type'] != 'LineString') {
        continue;
      }
      final level = TrafficLevel.values.asNameMap()[p['level']];
      final time = DateTime.tryParse('${p['to']}');
      if (time == null || level == null) continue;
      final points = <LatLng>[
        for (final pair in geometry['coordinates'] as List)
          if (pair is List &&
              pair.length >= 2 &&
              pair[0] is num &&
              pair[1] is num)
            LatLng((pair[1] as num).toDouble(), (pair[0] as num).toDouble()),
      ];
      if (points.length >= 2) {
        roads.add(TrafficRoad(points, level, time, p['confidence'] == 'high'));
      }
    }
    return roads;
  }
}
