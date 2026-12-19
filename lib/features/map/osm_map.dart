import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';
import '../../services/settings_service.dart';

/// Light tiles: OpenStreetMap. Dark tiles: CARTO "Dark Matter" (OSM data),
/// so the map doesn't glare in dark mode.
const _cartoDark = 'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png';

final _tileProvider = NetworkTileProvider(
  headers: {'User-Agent': AppConfig.tileUserAgent},
  cachingProvider: BuiltInMapCachingProvider.getOrCreateInstance(
    maxCacheSize: 200 * 1024 * 1024, // 200 MB disk cache
  ),
);

/// Shared base-map layer.
///
/// * Identifies the app with a proper User-Agent (OSM tile usage policy).
/// * Tiles are cached on disk (200 MB) and in memory.
/// * Dark mode → dark tiles. Low-data mode → no high-DPI tiles and no
///   preloading around the viewport (roughly 4× fewer bytes).
class AppTileLayer extends ConsumerWidget {
  const AppTileLayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lowData = ref.watch(settingsProvider.select((s) => s.lowData));
    final dark = context.isDark;
    return TileLayer(
      key: ValueKey('tiles-$dark-$lowData'),
      urlTemplate: dark ? _cartoDark : AppConfig.osmTileUrl,
      subdomains: const ['a', 'b', 'c', 'd'],
      retinaMode: dark && !lowData && RetinaMode.isHighDensity(context),
      maxNativeZoom: dark ? 20 : 19,
      panBuffer: lowData ? 0 : 1,
      keepBuffer: lowData ? 1 : 2,
      tileProvider: _tileProvider,
    );
  }
}

/// Required attribution (OSM, plus CARTO for dark tiles).
class OsmAttribution extends StatelessWidget {
  const OsmAttribution({super.key});

  @override
  Widget build(BuildContext context) => SimpleAttributionLayer.singleLink(
        text: context.isDark
            ? '© OpenStreetMap contributors © CARTO'
            : '© OpenStreetMap contributors',
        onTap: () => launchUrl(Uri.parse('https://www.openstreetmap.org/copyright')),
      );
}

class PinMarker extends StatelessWidget {
  const PinMarker({super.key, required this.color, required this.icon, this.label, this.selected = false});
  final Color color;
  final IconData icon;
  final String? label;
  final bool selected;

  @override
  Widget build(BuildContext context) => Semantics(
        label: label,
        child: AnimatedScale(
          scale: selected ? 1.25 : 1,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutBack,
          child: Container(
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2.5),
              boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 8)],
            ),
            child: Icon(icon, color: Colors.white, size: 18),
          ),
        ),
      );
}

/// One item for [ClusterLayer].
class ClusterItem<T> {
  const ClusterItem({required this.point, required this.data});
  final LatLng point;
  final T data;
}

/// Groups nearby markers into a count bubble ("12") that zooms in on tap —
/// computed on screen pixels, so it adapts to every zoom level.
class ClusterLayer<T> extends StatelessWidget {
  const ClusterLayer({
    super.key,
    required this.items,
    required this.markerBuilder,
    this.cellSize = 64,
    this.markerSize = 36,
    this.color = AppColors.blue,
  });

  final List<ClusterItem<T>> items;
  final Widget Function(BuildContext context, T data) markerBuilder;
  final double cellSize;
  final double markerSize;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final controller = MapController.maybeOf(context);
    final cells = <(int, int), List<ClusterItem<T>>>{};
    for (final item in items) {
      final o = camera.latLngToScreenOffset(item.point);
      final key = ((o.dx / cellSize).floor(), (o.dy / cellSize).floor());
      (cells[key] ??= []).add(item);
    }
    final markers = <Marker>[];
    for (final group in cells.values) {
      if (group.length == 1 || camera.zoom >= 17) {
        for (final g in group) {
          markers.add(Marker(
            point: g.point,
            width: markerSize,
            height: markerSize,
            child: markerBuilder(context, g.data),
          ));
        }
        continue;
      }
      var lat = 0.0, lng = 0.0;
      for (final g in group) {
        lat += g.point.latitude;
        lng += g.point.longitude;
      }
      final center = LatLng(lat / group.length, lng / group.length);
      final size = math.min(56.0, 34 + group.length * 2.0);
      markers.add(Marker(
        point: center,
        width: size,
        height: size,
        child: Semantics(
          button: true,
          label: '${group.length} rides here. Tap to zoom in.',
          child: GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              final bounds = LatLngBounds.fromPoints([for (final g in group) g.point]);
              controller?.fitCamera(CameraFit.bounds(
                bounds: bounds,
                padding: const EdgeInsets.all(80),
                maxZoom: 17,
              ));
            },
            child: Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 3),
                boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 10)],
              ),
              child: Text(
                '${group.length}',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ).tabularFigures,
              ),
            ),
          ),
        ),
      ));
    }
    return MarkerLayer(markers: markers);
  }
}

/// Route line with a white casing, Apple Maps style.
Polyline routePolyline(List<LatLng> points, {Color color = AppColors.blue, bool dashed = false, double width = 5}) =>
    Polyline(
      points: points,
      color: color,
      strokeWidth: width,
      borderColor: Colors.white,
      borderStrokeWidth: dashed ? 0 : 2,
      pattern: dashed ? StrokePattern.dashed(segments: const [10, 8]) : const StrokePattern.solid(),
    );
