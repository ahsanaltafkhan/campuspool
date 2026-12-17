import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';

/// Shared OpenStreetMap tile layer.
///
/// * Identifies the app with a proper User-Agent (OSM tile usage policy).
/// * flutter_map's built-in caching provider stores tiles on disk (honouring
///   HTTP cache headers) and keeps decoded tiles in the image memory cache,
///   so revisiting campuses costs no extra tile requests.
TileLayer osmTileLayer() => TileLayer(
      urlTemplate: AppConfig.osmTileUrl,
      userAgentPackageName: AppConfig.androidPackageName,
      maxNativeZoom: 19,
      tileProvider: _tileProvider,
    );

final _tileProvider = NetworkTileProvider(
  headers: {'User-Agent': AppConfig.tileUserAgent},
  cachingProvider: BuiltInMapCachingProvider.getOrCreateInstance(
    maxCacheSize: 200 * 1024 * 1024, // 200 MB disk cache
  ),
);

/// Required OSM attribution.
class OsmAttribution extends StatelessWidget {
  const OsmAttribution({super.key});

  @override
  Widget build(BuildContext context) => SimpleAttributionLayer.singleLink(
        text: '© OpenStreetMap contributors',
        onTap: () => launchUrl(Uri.parse('https://www.openstreetmap.org/copyright')),
      );
}

class PinMarker extends StatelessWidget {
  const PinMarker({super.key, required this.color, required this.icon, this.label});
  final Color color;
  final IconData icon;
  final String? label;

  @override
  Widget build(BuildContext context) => Semantics(
        label: label,
        child: Container(
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2.5),
            boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 8)],
          ),
          child: Icon(icon, color: Colors.white, size: 18),
        ),
      );
}
