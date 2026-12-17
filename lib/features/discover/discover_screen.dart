import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import '../../core/constants/islamabad_institutes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/liquid_glass.dart';
import '../../core/widgets/spring_sheet.dart';
import '../../core/widgets/states.dart';
import '../../models/institute.dart';
import '../../models/ride.dart';
import '../../providers/providers.dart';
import '../map/osm_map.dart';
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

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(rideFilterProvider);
    final rides = ref.watch(filteredRidesProvider);
    final institutes = ref.watch(institutesProvider).value ?? islamabadInstitutes;
    final me = ref.watch(profileProvider).value;
    final topPad = MediaQuery.paddingOf(context).top;

    return Stack(
      children: [
        Positioned.fill(
          child: FlutterMap(
            mapController: _map,
            options: const MapOptions(
              initialCenter: islamabadCenter,
              initialZoom: 11.6,
              minZoom: 9,
              maxZoom: 18,
            ),
            children: [
              osmTileLayer(),
              if (filter.pickup != null)
                CircleLayer(circles: [
                  CircleMarker(
                    point: filter.pickup!.latLng,
                    radius: filter.radiusKm * 1000,
                    useRadiusInMeter: true,
                    color: AppColors.blue.withValues(alpha: 0.12),
                    borderColor: AppColors.blue.withValues(alpha: 0.6),
                    borderStrokeWidth: 1.5,
                  ),
                ]),
              MarkerLayer(markers: [
                for (final i in institutes)
                  Marker(
                    point: i.latLng,
                    width: 30,
                    height: 30,
                    child: Tooltip(
                      message: i.name,
                      child: const PinMarker(
                          color: AppColors.indigo, icon: Icons.school_rounded),
                    ),
                  ),
                for (final r in rides.value ?? const <Ride>[])
                  Marker(
                    point: r.origin.latLng,
                    width: 34,
                    height: 34,
                    child: GestureDetector(
                      onTap: () => context.push('/ride/${r.id}'),
                      child: PinMarker(
                        color: r.womenOnly ? AppColors.pink : AppColors.blue,
                        icon: Icons.directions_car_rounded,
                        label: 'Ride from ${r.origin.label}',
                      ),
                    ),
                  ),
              ]),
              const OsmAttribution(),
            ],
          ),
        ),

        // ---- floating Liquid Glass controls
        Positioned(
          top: topPad + 10,
          left: 12,
          right: 12,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: LiquidGlass(
                      padding: const EdgeInsets.all(4),
                      borderRadius: BorderRadius.circular(18),
                      child: CupertinoSlidingSegmentedControl<InstituteScope>(
                        backgroundColor: Colors.transparent,
                        groupValue: filter.scope,
                        children: const {
                          InstituteScope.mine: Text('My Institute'),
                          InstituteScope.all: Text('All Verified'),
                        },
                        onValueChanged: (v) {
                          HapticFeedback.selectionClick();
                          ref
                              .read(rideFilterProvider.notifier)
                              .change((f) => f.copyWith(scope: v));
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GlassIconButton(
                    icon: Icons.add_road_rounded,
                    tooltip: 'Offer a ride',
                    color: AppColors.blue,
                    onTap: () {
                      HapticFeedback.lightImpact();
                      context.push('/offer');
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 40,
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
                icon: Icons.my_location_rounded,
                tooltip: 'My location',
                onTap: _locateMe,
              ),
              const SizedBox(height: 8),
              GlassIconButton(
                icon: Icons.center_focus_strong_rounded,
                tooltip: 'Islamabad overview',
                onTap: () => _flyTo(islamabadCenter, zoom: 11.6),
              ),
            ],
          ),
        ),

        // ---- spring ride sheet
        Positioned.fill(
          top: topPad + 110,
          child: SpringSheet(
            detents: const [0.16, 0.5, 0.97],
            initialDetent: 1,
            header: _SheetHeader(rides: rides, institutes: institutes),
            bodyBuilder: (context, controller) => _RideList(
              rides: rides,
              controller: controller,
              canBook: me?.canBook ?? false,
              onFocus: (r) => _flyTo(r.origin.latLng, zoom: 14.5),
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
              color: AppColors.blue,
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
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                count == null ? 'Finding rides…' : '$count ride${count == 1 ? '' : 's'}',
                style: context.text.titleLarge.tabularFigures,
              ),
              const Spacer(),
              if (f.pickup != null)
                Text('near ${f.pickup!.label}', style: TextStyle(color: context.secondaryLabel)),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _MenuChip<Duration>(
                  icon: Icons.schedule_rounded,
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
                      Icon(Icons.shield_outlined, color: AppColors.orange, size: 20),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text('Finish verification to book seats',
                            style: TextStyle(fontWeight: FontWeight.w600)),
                      ),
                      Icon(Icons.chevron_right_rounded),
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
            for (final e in options.entries)
              PopupMenuItem<T>(value: e.key, child: Text(e.value)),
          ],
          child: Chip(
            avatar: Icon(icon, size: 16),
            label: Text(label, style: const TextStyle().tabularFigures),
          ),
        ),
      );
}

class _RideList extends StatelessWidget {
  const _RideList({
    required this.rides,
    required this.controller,
    required this.canBook,
    required this.onFocus,
  });

  final AsyncValue<List<Ride>> rides;
  final ScrollController controller;
  final bool canBook;
  final ValueChanged<Ride> onFocus;

  @override
  Widget build(BuildContext context) {
    return AsyncView<List<Ride>>(
      value: rides,
      loadingMessage: 'Loading rides…',
      data: (list) {
        if (list.isEmpty) {
          return ListView(
            controller: controller,
            children: const [
              SizedBox(height: 24),
              EmptyView(
                icon: Icons.directions_car_outlined,
                title: 'No rides match',
                message: 'Try a wider time window, another sector, or All Verified institutes.',
              ),
            ],
          );
        }
        return ListView.separated(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
          itemCount: list.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, i) => GestureDetector(
            onLongPress: () {
              HapticFeedback.lightImpact();
              onFocus(list[i]);
            },
            child: RideCard(ride: list[i]),
          ),
        );
      },
    );
  }
}
