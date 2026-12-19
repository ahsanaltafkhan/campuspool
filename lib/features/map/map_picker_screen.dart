import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/constants/islamabad_institutes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/liquid_glass.dart';
import 'osm_map.dart';

/// Full-screen "drop a pin" picker with a fixed centre crosshair.
class MapPickerScreen extends StatefulWidget {
  const MapPickerScreen({super.key, this.initial, this.title = 'Choose pickup point'});
  final LatLng? initial;
  final String title;

  static Future<LatLng?> pick(BuildContext context, {LatLng? initial, String? title}) =>
      Navigator.of(context).push<LatLng>(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => MapPickerScreen(initial: initial, title: title ?? 'Choose pickup point'),
      ));

  @override
  State<MapPickerScreen> createState() => _MapPickerScreenState();
}

class _MapPickerScreenState extends State<MapPickerScreen> {
  late LatLng _center = widget.initial ?? islamabadCenter;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(title: Text(widget.title)),
      body: Stack(
        children: [
          FlutterMap(
            options: MapOptions(
              initialCenter: _center,
              initialZoom: 14,
              onPositionChanged: (camera, _) => _center = camera.center,
            ),
            children: [const AppTileLayer(), const OsmAttribution()],
          ),
          const IgnorePointer(
            child: Center(
              child: Padding(
                padding: EdgeInsets.only(bottom: 36),
                child: Icon(Icons.location_on_rounded, size: 44, color: AppColors.red),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: MediaQuery.paddingOf(context).bottom + 20,
            child: LiquidGlass(
              onTap: () {
                HapticFeedback.mediumImpact();
                Navigator.pop(context, _center);
              },
              semanticLabel: 'Use this point',
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: const Center(
                child: Text('Use this point',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
