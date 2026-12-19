import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../core/config/app_config.dart';
import '../core/utils/formatters.dart';

/// A driving route: road geometry, distance and duration.
class RoadRoute {
  const RoadRoute({
    required this.points,
    required this.meters,
    required this.seconds,
    this.encoded,
    this.estimated = false,
  });

  final List<LatLng> points;
  final int meters;
  final int seconds;

  /// Encoded polyline (stored on rides so riders don't re-request it).
  final String? encoded;

  /// True when this is a straight-line estimate (routing unavailable).
  final bool estimated;

  Duration get duration => Duration(seconds: seconds);

  factory RoadRoute.straight(LatLng a, LatLng b) => RoadRoute(
        points: [a, b],
        meters: (metersBetween(a, b) * 1.35).round(),
        seconds: estimateEta(a, b).inSeconds,
        estimated: true,
      );

  factory RoadRoute.fromEncoded(String encoded, {int? meters, int? seconds}) {
    final pts = decodePolyline(encoded);
    final m = meters ??
        (() {
          var sum = 0.0;
          for (var i = 1; i < pts.length; i++) {
            sum += metersBetween(pts[i - 1], pts[i]);
          }
          return sum.round();
        })();
    return RoadRoute(
      points: pts,
      meters: m,
      seconds: seconds ?? (m / (24 / 3.6)).round(),
      encoded: encoded,
    );
  }
}

/// Free road routing via the public OSRM server (OpenStreetMap data, no API
/// key). Results are cached in memory; on any failure it falls back to a
/// straight-line estimate so the UI never breaks.
class RouteService {
  RouteService({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;
  final _cache = <String, RoadRoute>{};

  static String _key(LatLng a, LatLng b) =>
      '${a.latitude.toStringAsFixed(4)},${a.longitude.toStringAsFixed(4)}>'
      '${b.latitude.toStringAsFixed(4)},${b.longitude.toStringAsFixed(4)}';

  Future<RoadRoute> route(LatLng from, LatLng to, {List<LatLng> via = const []}) async {
    final key = _key(from, to) + via.map((v) => _key(v, v)).join();
    final hit = _cache[key];
    if (hit != null) return hit;
    try {
      final coords = [from, ...via, to]
          .map((p) => '${p.longitude.toStringAsFixed(6)},${p.latitude.toStringAsFixed(6)}')
          .join(';');
      final uri = Uri.parse(
          'https://router.project-osrm.org/route/v1/driving/$coords?overview=full&geometries=polyline');
      final res = await _client
          .get(uri, headers: {'User-Agent': AppConfig.tileUserAgent})
          .timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) throw Exception('OSRM ${res.statusCode}');
      final j = jsonDecode(res.body) as Map<String, dynamic>;
      final routes = j['routes'] as List?;
      if (routes == null || routes.isEmpty) throw Exception('no route');
      final r = routes.first as Map<String, dynamic>;
      final encoded = r['geometry'] as String;
      final route = RoadRoute(
        points: decodePolyline(encoded),
        meters: (r['distance'] as num).round(),
        seconds: (r['duration'] as num).round(),
        encoded: encoded,
      );
      _cache[key] = route;
      return route;
    } catch (e) {
      debugPrint('Routing fell back to straight line: $e');
      return RoadRoute.straight(from, to);
    }
  }
}

/// Decodes a Google encoded polyline (precision 1e5).
List<LatLng> decodePolyline(String s) {
  final out = <LatLng>[];
  var index = 0, lat = 0, lng = 0;
  while (index < s.length) {
    var shift = 0, result = 0, b = 0;
    do {
      b = s.codeUnitAt(index++) - 63;
      result |= (b & 0x1f) << shift;
      shift += 5;
    } while (b >= 0x20 && index < s.length);
    lat += (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
    shift = 0;
    result = 0;
    do {
      if (index >= s.length) break;
      b = s.codeUnitAt(index++) - 63;
      result |= (b & 0x1f) << shift;
      shift += 5;
    } while (b >= 0x20);
    lng += (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
    out.add(LatLng(lat / 1e5, lng / 1e5));
  }
  return out;
}

/// Shortest distance (m) from [p] to the polyline [line] — used to show the
/// driver how far a rider's pickup is from their route (detour).
double distanceToRoute(LatLng p, List<LatLng> line) {
  if (line.isEmpty) return double.infinity;
  var best = double.infinity;
  for (final q in line) {
    final d = metersBetween(p, q);
    if (d < best) best = d;
  }
  return best;
}
