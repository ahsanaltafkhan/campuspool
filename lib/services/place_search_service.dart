import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/config/app_config.dart';
import '../models/ride.dart';

/// A search result from Photon (OpenStreetMap geocoder, free, no key).
class PlaceResult {
  const PlaceResult({required this.title, required this.subtitle, required this.place});
  final String title;
  final String subtitle;
  final Place place;
}

/// Type-ahead place search biased to Islamabad/Rawalpindi.
class PlaceSearchService {
  PlaceSearchService({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;
  final _cache = <String, List<PlaceResult>>{};

  // Islamabad / Rawalpindi bounding box (minLon, minLat, maxLon, maxLat).
  static const _bbox = '72.75,33.35,73.40,33.90';

  Future<List<PlaceResult>> search(String query) async {
    final q = query.trim();
    if (q.length < 2) return const [];
    final cached = _cache[q.toLowerCase()];
    if (cached != null) return cached;
    final uri = Uri.https('photon.komoot.io', '/api/', {
      'q': q,
      'lat': '33.6844',
      'lon': '73.0479',
      'limit': '10',
      'lang': 'en',
      'bbox': _bbox,
    });
    final res = await _client
        .get(uri, headers: {'User-Agent': AppConfig.tileUserAgent})
        .timeout(const Duration(seconds: 8));
    if (res.statusCode != 200) {
      throw Exception('Place search is unavailable right now (${res.statusCode}).');
    }
    final j = jsonDecode(res.body) as Map<String, dynamic>;
    final out = <PlaceResult>[];
    final seen = <String>{};
    for (final f in (j['features'] as List? ?? const [])) {
      final m = f as Map<String, dynamic>;
      final coords = (m['geometry'] as Map?)?['coordinates'] as List?;
      final p = Map<String, dynamic>.from(m['properties'] as Map? ?? const {});
      if (coords == null || coords.length < 2) continue;
      final name = (p['name'] as String?) ??
          [p['street'], p['housenumber']].whereType<String>().join(' ');
      if (name.isEmpty) continue;
      final area = [p['district'], p['locality'], p['city'] ?? p['county']]
          .whereType<String>()
          .where((x) => x != name)
          .toSet()
          .join(', ');
      final key = '$name|$area';
      if (!seen.add(key)) continue;
      out.add(PlaceResult(
        title: name,
        subtitle: area.isEmpty ? (p['osm_value'] as String? ?? '') : area,
        place: Place(
          label: name.length > 40 ? '${name.substring(0, 40)}…' : name,
          lat: (coords[1] as num).toDouble(),
          lng: (coords[0] as num).toDouble(),
        ),
      ));
    }
    _cache[q.toLowerCase()] = out;
    return out;
  }
}
