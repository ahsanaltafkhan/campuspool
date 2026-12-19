import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../core/constants/islamabad_institutes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/apple.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/states.dart';
import '../../models/extras.dart';
import '../../models/ride.dart';
import '../../providers/feature_providers.dart';
import '../../providers/providers.dart';
import '../../services/place_search_service.dart';
import 'map_picker_screen.dart';

/// Apple Maps-style place picker: type-ahead search (Photon / OSM),
/// saved places, current location, campuses, sectors, or drop a pin.
class PlaceSearchScreen extends ConsumerStatefulWidget {
  const PlaceSearchScreen({super.key, required this.title, this.showCampuses = true});
  final String title;
  final bool showCampuses;

  static Future<Place?> pick(BuildContext context,
          {String title = 'Choose a place', bool showCampuses = true}) =>
      Navigator.of(context).push<Place>(CupertinoPageRoute(
        fullscreenDialog: true,
        builder: (_) => PlaceSearchScreen(title: title, showCampuses: showCampuses),
      ));

  @override
  ConsumerState<PlaceSearchScreen> createState() => _PlaceSearchScreenState();
}

class _PlaceSearchScreenState extends ConsumerState<PlaceSearchScreen> {
  final _q = TextEditingController();
  Timer? _debounce;
  List<PlaceResult>? _results;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    if (v.trim().length < 2) {
      setState(() {
        _results = null;
        _loading = false;
        _error = null;
      });
      return;
    }
    setState(() => _loading = true);
    // Photon asks for gentle use — wait until typing pauses.
    _debounce = Timer(const Duration(milliseconds: 450), () async {
      try {
        final r = await ref.read(placeSearchProvider).search(v);
        if (!mounted || _q.text != v) return;
        setState(() {
          _results = r;
          _error = null;
          _loading = false;
        });
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _error = friendlyError(e);
          _loading = false;
        });
      }
    });
  }

  void _done(Place p) {
    HapticFeedback.selectionClick();
    Navigator.pop(context, p);
  }

  Future<void> _currentLocation() async {
    final p = await ref.read(locationServiceProvider).currentLatLng();
    if (!mounted) return;
    if (p == null) {
      showSnack(context, 'Couldn\'t get your location. Check permission and GPS.');
      return;
    }
    _done(Place(label: _nearestLabel(p), lat: p.latitude, lng: p.longitude));
  }

  Future<void> _pin() async {
    final p = await MapPickerScreen.pick(context, title: widget.title);
    if (p == null || !mounted) return;
    _done(Place(label: _nearestLabel(p), lat: p.latitude, lng: p.longitude));
  }

  static String _nearestLabel(LatLng p) {
    PlacePreset? best;
    var bestD = double.infinity;
    for (final s in pickupPresets) {
      final d = metersBetween(p, s.latLng);
      if (d < bestD) {
        bestD = d;
        best = s;
      }
    }
    return bestD < 2500 ? 'Near ${best!.label}' : 'Pinned location';
  }

  @override
  Widget build(BuildContext context) {
    final saved = ref.watch(savedPlacesProvider).value ?? const <SavedPlace>[];
    final institutes = ref.watch(institutesProvider).value ?? islamabadInstitutes;
    final searching = _q.text.trim().length >= 2;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        leading: TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        leadingWidth: 84,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: CupertinoSearchTextField(
              controller: _q,
              autofocus: true,
              placeholder: 'Search places, e.g. Centaurus',
              onChanged: _onChanged,
              style: TextStyle(color: context.isDark ? Colors.white : Colors.black),
            ),
          ),
          Expanded(
            child: searching ? _buildResults() : _buildSuggestions(saved, institutes),
          ),
        ],
      ),
    );
  }

  Widget _buildResults() {
    if (_loading && _results == null) return const RowsSkeleton(count: 6);
    if (_error != null) {
      return EmptyView(
        icon: Icons.wifi_off_rounded,
        title: 'Search unavailable',
        message: _error,
        action: OutlinedButton(onPressed: _pin, child: const Text('Drop a pin instead')),
      );
    }
    final r = _results ?? const [];
    if (r.isEmpty) {
      return EmptyView(
        icon: Icons.search_off_rounded,
        title: 'No places found',
        message: 'Try a sector (G-11), a landmark, or drop a pin.',
        action: OutlinedButton(onPressed: _pin, child: const Text('Drop a pin')),
      );
    }
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        InsetGroup(
          children: [
            for (final x in r)
              AppleRow(
                icon: Icons.place_rounded,
                iconColor: AppColors.red,
                title: x.title,
                subtitle: x.subtitle.isEmpty ? null : x.subtitle,
                onTap: () => _done(x.place),
                chevron: false,
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text('Search by Photon · © OpenStreetMap contributors',
              textAlign: TextAlign.center,
              style: TextStyle(color: context.secondaryLabel, fontSize: 11)),
        ),
      ],
    );
  }

  Widget _buildSuggestions(List<SavedPlace> saved, List institutes) {
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        InsetGroup(
          children: [
            AppleRow(
              icon: Icons.near_me_rounded,
              title: 'Current location',
              onTap: _currentLocation,
              chevron: false,
            ),
            AppleRow(
              icon: Icons.pin_drop_rounded,
              iconColor: AppColors.red,
              title: 'Drop a pin on the map',
              onTap: _pin,
              chevron: false,
            ),
          ],
        ),
        if (saved.isNotEmpty)
          InsetGroup(
            header: 'Saved places',
            children: [
              for (final s in saved)
                AppleRow(
                  icon: switch (s.kind) {
                    PlaceKind.home => Icons.home_rounded,
                    PlaceKind.campus => Icons.school_rounded,
                    PlaceKind.hostel => Icons.apartment_rounded,
                    PlaceKind.other => Icons.star_rounded,
                  },
                  iconColor: switch (s.kind) {
                    PlaceKind.home => AppColors.blue,
                    PlaceKind.campus => AppColors.indigo,
                    PlaceKind.hostel => AppColors.orange,
                    PlaceKind.other => AppColors.yellow,
                  },
                  title: s.title,
                  subtitle: s.place.label,
                  onTap: () => _done(Place(
                    label: s.kind == PlaceKind.other ? s.title : '${s.title} · ${s.place.label}',
                    lat: s.place.lat,
                    lng: s.place.lng,
                    instituteId: s.place.instituteId,
                  )),
                  chevron: false,
                ),
            ],
          ),
        InsetGroup(
          header: 'Sectors',
          children: [
            for (final p in pickupPresets)
              AppleRow(
                icon: Icons.location_city_rounded,
                iconColor: AppColors.teal,
                title: p.label,
                onTap: () => _done(Place(label: p.label, lat: p.lat, lng: p.lng)),
                chevron: false,
              ),
          ],
        ),
        if (widget.showCampuses)
          InsetGroup(
            header: 'Campuses',
            children: [
              for (final i in institutes)
                AppleRow(
                  icon: Icons.school_rounded,
                  iconColor: AppColors.indigo,
                  title: i.shortName,
                  subtitle: i.campus,
                  onTap: () => _done(Place(
                    label: '${i.shortName} · ${i.campus}',
                    lat: i.lat,
                    lng: i.lng,
                    instituteId: i.id,
                  )),
                  chevron: false,
                ),
            ],
          ),
        const SizedBox(height: 24),
      ],
    );
  }
}
