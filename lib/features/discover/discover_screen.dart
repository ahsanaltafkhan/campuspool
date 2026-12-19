import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import '../../core/constants/islamabad_institutes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/apple.dart';
import '../../core/widgets/liquid_glass.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/spring_sheet.dart';
import '../../core/widgets/states.dart';
import '../../models/institute.dart';
import '../../models/ride.dart';
import '../../providers/feature_providers.dart';
import '../../providers/providers.dart';
import '../home/today_card.dart';
import '../map/osm_map.dart';
import '../map/place_search_screen.dart';
import 'ride_card.dart';

class DiscoverScreen extends ConsumerStatefulWidget {
  const DiscoverScreen({super.key});

  @override
  ConsumerState<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends ConsumerState<DiscoverScreen> {
  final _map = MapController();

  void _flyTo(LatLng p, {double zoom = 14}) {
    try {
      _map.move(p, zoom);
    } catch (_) {/* map not ready yet */}
  }

  void _fit(List<LatLng> pts) {
    try {
      _map.fitCamera(CameraFit.coordinates(
        coordinates: pts,
        padding: EdgeInsets.fromLTRB(50, 190, 50, MediaQuery.sizeOf(context).height * 0.52),
        maxZoom: 15.5,
      ));
    } catch (_) {}
  }

  Future<void> _locateMe() async {
    HapticFeedback.lightImpact();
    final p = await ref.read(locationServiceProvider).currentLatLng();
    if (!mounted) return;
    if (p == null) {
      showSnack(context, 'Location unavailable. Check permission & GPS.');
      return;
    }
    _flyTo(p, zoom: 15);
  }

  void _select(Ride r) {
    final sel = ref.read(selectedRideProvider);
    if (sel == r.id) {
      ref.read(selectedRideProvider.notifier).select(null);
      return;
    }
    HapticFeedback.selectionClick();
    ref.read(selectedRideProvider.notifier).select(r.id);
    _fit([r.origin.latLng, r.destination.latLng]);
  }

  Future<void> _searchPickup() async {
    final p = await PlaceSearchScreen.pick(context, title: 'Pickup near…', showCampuses: false);
    if (p == null || !mounted) return;
    ref.read(rideFilterProvider.notifier)
        .change((f) => f.copyWith(pickup: PlacePreset(p.label, p.lat, p.lng)));
    _flyTo(p.latLng, zoom: 13.5);
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(rideFilterProvider);
    final rides = ref.watch(filteredRidesProvider);
    final institutes = ref.watch(institutesProvider).value ?? islamabadInstitutes;
    final me = ref.watch(profileProvider).value;
    final selectedId = ref.watch(selectedRideProvider);
    final list = rides.value ?? const <Ride>[];
    Ride? selected;
    for (final r in list) {
      if (r.id == selectedId) selected = r;
    }
    final route = selected == null ? null : ref.watch(rideRouteProvider(selected)).value;
    final topPad = MediaQuery.paddingOf(context).top;
    final tint = context.tint;

    return Stack(
      children: [
        Positioned.fill(
          child: FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: islamabadCenter,
              initialZoom: 11.6,
              minZoom: 9,
              maxZoom: 18,
              onTap: (_, _) => ref.read(selectedRideProvider.notifier).select(null),
            ),
            children: [
              const AppTileLayer(),
              if (filter.pickup != null)
                CircleLayer(circles: [
                  CircleMarker(
                    point: filter.pickup!.latLng,
                    radius: filter.radiusKm * 1000,
                    useRadiusInMeter: true,
                    color: tint.withValues(alpha: 0.10),
                    borderColor: tint.withValues(alpha: 0.6),
                    borderStrokeWidth: 1.5,
                  ),
                ]),
              if (selected != null)
                PolylineLayer(polylines: [
                  routePolyline(
                    route?.points ?? [selected.origin.latLng, selected.destination.latLng],
                    color: selected.womenOnly ? AppColors.pink : tint,
                    dashed: route == null || route.estimated,
                  ),
                ]),
              MarkerLayer(markers: [
                for (final i in institutes)
                  Marker(
                    point: i.latLng,
                    width: 26,
                    height: 26,
                    child: Tooltip(
                      message: i.name,
                      child: const PinMarker(color: AppColors.indigo, icon: Icons.school_rounded),
                    ),
                  ),
                if (selected != null)
                  Marker(
                    point: selected.destination.latLng,
                    width: 34,
                    height: 34,
                    child: const PinMarker(color: AppColors.red, icon: Icons.flag_rounded),
                  ),
              ]),
              ClusterLayer<Ride>(
                color: tint,
                items: [for (final r in list) ClusterItem(point: r.origin.latLng, data: r)],
                markerBuilder: (context, r) => GestureDetector(
                  onTap: () => _select(r),
                  child: PinMarker(
                    color: r.womenOnly ? AppColors.pink : tint,
                    icon: Icons.directions_car_rounded,
                    label: 'Ride from ${r.origin.label}',
                    selected: r.id == selectedId,
                  ),
                ),
              ),
              const OsmAttribution(),
            ],
          ),
        ),

        // ---- floating Liquid Glass controls
        Positioned(
          top: topPad + 8,
          left: 12,
          right: 12,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: LiquidGlass(
                      onTap: _searchPickup,
                      semanticLabel: 'Search pickup area',
                      borderRadius: BorderRadius.circular(16),
                      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
                      child: Row(
                        children: [
                          Icon(CupertinoIcons.search, size: 19, color: context.secondaryLabel),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              filter.pickup == null ? 'Where from?' : 'Near ${filter.pickup!.label}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 17,
                                color: filter.pickup == null ? context.secondaryLabel : null,
                                fontWeight: filter.pickup == null ? FontWeight.w400 : FontWeight.w600,
                              ),
                            ),
                          ),
                          if (filter.pickup != null)
                            GestureDetector(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                ref.read(rideFilterProvider.notifier)
                                    .change((f) => f.copyWith(clearPickup: true));
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 6),
                                child: Icon(CupertinoIcons.xmark_circle_fill,
                                    size: 19, color: context.secondaryLabel),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GlassIconButton(
                    icon: CupertinoIcons.bell,
                    tooltip: 'Ride alerts',
                    onTap: () {
                      HapticFeedback.lightImpact();
                      context.push('/alerts');
                    },
                  ),
                  const SizedBox(width: 8),
                  GlassIconButton(
                    icon: CupertinoIcons.add,
                    tooltip: 'Offer a ride',
                    color: tint,
                    onTap: () {
                      HapticFeedback.lightImpact();
                      context.push('/offer');
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),
              LiquidGlass(
                padding: const EdgeInsets.all(3),
                borderRadius: BorderRadius.circular(12),
                child: CupertinoSlidingSegmentedControl<InstituteScope>(
                  backgroundColor: Colors.transparent,
                  groupValue: filter.scope,
                  children: const {
                    InstituteScope.mine: Text('My Institute'),
                    InstituteScope.all: Text('All Verified'),
                    InstituteScope.women: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.woman_rounded, size: 16, color: AppColors.pink),
                        Text('Women'),
                      ],
                    ),
                  },
                  onValueChanged: (v) {
                    HapticFeedback.selectionClick();
                    ref.read(selectedRideProvider.notifier).select(null);
                    ref.read(rideFilterProvider.notifier).change((f) => f.copyWith(scope: v));
                  },
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 38,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final p in pickupPresets)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: _PresetChip(
                          label: p.label,
                          selected: filter.pickup?.label == p.label,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            final selected = filter.pickup?.label == p.label;
                            ref.read(rideFilterProvider.notifier).change((f) =>
                                selected ? f.copyWith(clearPickup: true) : f.copyWith(pickup: p));
                            if (!selected) _flyTo(p.latLng, zoom: 13.5);
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Positioned(
          right: 12,
          bottom: MediaQuery.sizeOf(context).height * 0.5 + 12,
          child: Column(
            children: [
              GlassIconButton(
                icon: CupertinoIcons.location_fill,
                tooltip: 'My location',
                onTap: _locateMe,
              ),
              const SizedBox(height: 8),
              GlassIconButton(
                icon: CupertinoIcons.map,
                tooltip: 'Islamabad overview',
                onTap: () {
                  ref.read(selectedRideProvider.notifier).select(null);
                  _flyTo(islamabadCenter, zoom: 11.6);
                },
              ),
            ],
          ),
        ),

        // ---- spring ride sheet
        Positioned.fill(
          top: topPad + 160,
          child: SpringSheet(
            detents: const [0.14, 0.5, 0.97],
            initialDetent: 1,
            header: _SheetHeader(rides: rides, institutes: institutes),
            bodyBuilder: (context, controller) => _RideList(
              rides: rides,
              controller: controller,
              selectedId: selectedId,
              onShowOnMap: _select,
              scope: filter.scope,
              isFemale: me?.isFemale ?? false,
            ),
          ),
        ),
      ],
    );
  }
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (selected) {
      return Semantics(
        selected: true,
        button: true,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: context.tint,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(label,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
          ),
        ),
      );
    }
    return LiquidGlass(
      onTap: onTap,
      semanticLabel: 'Pickup near $label',
      borderRadius: BorderRadius.circular(20),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: Text(label, style: const TextStyle(fontWeight: FontWeight.w500)),
    );
  }
}

class _SheetHeader extends ConsumerWidget {
  const _SheetHeader({required this.rides, required this.institutes});
  final AsyncValue<List<Ride>> rides;
  final List<Institute> institutes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = ref.watch(rideFilterProvider);
    final n = ref.read(rideFilterProvider.notifier);
    final me = ref.watch(profileProvider).value;
    final count = rides.value?.length;
    final dest = lookupInstitute(institutes, f.destinationInstituteId);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: Text(
                  count == null
                      ? 'Finding rides…'
                      : f.scope == InstituteScope.women
                          ? '$count women-only ride${count == 1 ? '' : 's'}'
                          : '$count ride${count == 1 ? '' : 's'}',
                  key: ValueKey('$count-${f.scope}'),
                  style: context.text.headlineSmall.tabularFigures,
                ),
              ),
              const Spacer(),
              if (f.pickup != null)
                Flexible(
                  child: Text('near ${f.pickup!.label}',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: context.secondaryLabel)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _MenuChip<Duration>(
                  icon: CupertinoIcons.clock,
                  label: _windowLabel(f.window),
                  options: {
                    const Duration(hours: 2): 'Next 2 hours',
                    const Duration(hours: 6): 'Next 6 hours',
                    const Duration(hours: 12): 'Next 12 hours',
                    const Duration(days: 1): 'Next 24 hours',
                    const Duration(days: 7): 'This week',
                  },
                  onSelected: (d) => n.change((x) => x.copyWith(window: d)),
                ),
                _MenuChip<int>(
                  icon: Icons.event_seat_rounded,
                  label: '${f.seatsNeeded} seat${f.seatsNeeded == 1 ? '' : 's'}',
                  options: const {1: '1 seat', 2: '2 seats', 3: '3 seats', 4: '4 seats'},
                  onSelected: (s) => n.change((x) => x.copyWith(seatsNeeded: s)),
                ),
                _MenuChip<String>(
                  icon: Icons.school_rounded,
                  label: dest == null ? 'Any campus' : 'To ${dest.shortName}',
                  options: {
                    '': 'Any campus',
                    for (final i in institutes) i.id: i.shortName,
                  },
                  onSelected: (id) => n.change((x) => id.isEmpty
                      ? x.copyWith(clearDestination: true)
                      : x.copyWith(destinationInstituteId: id)),
                ),
                if (f.pickup != null)
                  _MenuChip<double>(
                    icon: Icons.radar_rounded,
                    label: '${f.radiusKm.toStringAsFixed(0)} km radius',
                    options: {1.0: '1 km', 2.0: '2 km', 3.0: '3 km', 5.0: '5 km'},
                    onSelected: (r) => n.change((x) => x.copyWith(radiusKm: r)),
                  ),
              ],
            ),
          ),
          const TodayCard(margin: EdgeInsets.only(top: 10)),
          if (me != null && !me.canBook) ...[
            const SizedBox(height: 8),
            Material(
              color: AppColors.orange.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => context.push('/verification'),
                child: const Padding(
                  padding: EdgeInsets.all(10),
                  child: Row(
                    children: [
                      Icon(CupertinoIcons.shield, color: AppColors.orange, size: 20),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text('Finish verification to book seats',
                            style: TextStyle(fontWeight: FontWeight.w600)),
                      ),
                      Icon(CupertinoIcons.chevron_forward, size: 16),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String _windowLabel(Duration d) {
    if (d.inDays >= 7) return 'This week';
    if (d.inHours >= 24) return '24 h';
    return '${d.inHours} h';
  }
}

class _MenuChip<T> extends StatelessWidget {
  const _MenuChip({
    required this.icon,
    required this.label,
    required this.options,
    required this.onSelected,
  });

  final IconData icon;
  final String label;
  final Map<T, String> options;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 6),
        child: PopupMenuButton<T>(
          tooltip: label,
          onSelected: (v) {
            HapticFeedback.selectionClick();
            onSelected(v);
          },
          itemBuilder: (_) => [
            for (final e in options.entries) PopupMenuItem<T>(value: e.key, child: Text(e.value)),
          ],
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(color: context.fill, borderRadius: BorderRadius.circular(20)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 15, color: context.tint),
                const SizedBox(width: 5),
                Text(label,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500).tabularFigures),
                const SizedBox(width: 2),
                Icon(CupertinoIcons.chevron_down, size: 12, color: context.secondaryLabel),
              ],
            ),
          ),
        ),
      );
}

class _RideList extends StatelessWidget {
  const _RideList({
    required this.rides,
    required this.controller,
    required this.selectedId,
    required this.onShowOnMap,
    required this.scope,
    required this.isFemale,
  });

  final AsyncValue<List<Ride>> rides;
  final ScrollController controller;
  final String? selectedId;
  final ValueChanged<Ride> onShowOnMap;
  final InstituteScope scope;
  final bool isFemale;

  @override
  Widget build(BuildContext context) {
    if (rides.isLoading && !rides.hasValue) {
      return RideListSkeleton(controller: controller, padding: const EdgeInsets.fromLTRB(12, 8, 12, 24));
    }
    if (rides.hasError && !rides.hasValue) {
      return ListView(
        controller: controller,
        children: [ErrorView(error: rides.error!)],
      );
    }
    final list = rides.value ?? const <Ride>[];
    if (list.isEmpty) {
      final women = scope == InstituteScope.women;
      return ListView(
        controller: controller,
        children: [
          const SizedBox(height: 16),
          EmptyView(
            icon: women ? Icons.woman_rounded : CupertinoIcons.car_detailed,
            title: women ? 'No women-only rides yet' : 'No rides yet',
            message: women && !isFemale
                ? 'Women-only rides are offered by verified female drivers for female riders.'
                : 'Create an alert and we\'ll notify you the moment a matching ride is posted.',
            action: FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(220, 48)),
              onPressed: () => context.push('/alerts/new'),
              icon: const Icon(CupertinoIcons.bell_fill, size: 18),
              label: const Text('Create ride alert'),
            ),
          ),
        ],
      );
    }
    return ListView.separated(
      controller: controller,
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 110),
      itemCount: list.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        if (i == list.length) {
          return Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('Tip: long-press a ride to request a seat instantly.',
                textAlign: TextAlign.center,
                style: TextStyle(color: context.secondaryLabel, fontSize: 12.5)),
          );
        }
        final r = list[i];
        return EntranceFade(
          key: ValueKey(r.id),
          index: i,
          child: RideCard(
            ride: r,
            selected: r.id == selectedId,
            onShowOnMap: () => onShowOnMap(r),
          ),
        );
      },
    );
  }
}
