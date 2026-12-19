import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/islamabad_institutes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/verification_badges.dart';
import '../../models/app_user.dart';
import '../../models/ride.dart';
import '../../providers/feature_providers.dart';
import '../../providers/providers.dart';
import '../../services/route_service.dart';
import '../map/osm_map.dart';
import '../map/place_search_screen.dart';

class OfferRideScreen extends ConsumerStatefulWidget {
  const OfferRideScreen({super.key});

  @override
  ConsumerState<OfferRideScreen> createState() => _OfferRideScreenState();
}

class _OfferRideScreenState extends ConsumerState<OfferRideScreen> {
  Place? _origin;
  Place? _dest;
  RoadRoute? _route;
  bool _routing = false;
  DateTime _departure = _roundUp(DateTime.now().add(const Duration(minutes: 45)));
  int _seats = 3;
  int _fare = 150;
  bool _fareEdited = false;
  bool _womenOnly = false;
  bool _myInstituteOnly = false;
  final _notes = TextEditingController();
  bool _busy = false;

  static DateTime _roundUp(DateTime t) =>
      DateTime(t.year, t.month, t.day, t.hour, (t.minute ~/ 15 + 1) * 15);

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _updateRoute() async {
    if (_origin == null || _dest == null) return;
    setState(() => _routing = true);
    final r = await ref.read(routeServiceProvider).route(_origin!.latLng, _dest!.latLng);
    if (!mounted) return;
    setState(() {
      _route = r;
      _routing = false;
    });
    _suggestFare();
  }

  void _suggestFare() {
    if (_fareEdited || _origin == null || _dest == null) return;
    // Fuel split heuristic: ~Rs 30/km for the car (fuel + wear), shared
    // between driver and riders, rounded to Rs 10. Uses the road distance.
    final km = (_route?.meters ?? metersBetween(_origin!.latLng, _dest!.latLng) * 1.3) / 1000;
    final perSeat = (km * 30 / (_seats + 1) / 10).ceil() * 10;
    setState(() => _fare = perSeat.clamp(50, 2000));
  }

  Future<void> _pickTime() async {
    var temp = _departure;
    await showCupertinoModalPopup<void>(
      context: context,
      builder: (ctx) => Container(
        height: 320,
        color: Theme.of(ctx).scaffoldBackgroundColor,
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: CupertinoButton(
                  child: const Text('Done'),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ),
              Expanded(
                child: CupertinoDatePicker(
                  initialDateTime: _departure,
                  minimumDate: DateTime.now(),
                  maximumDate: DateTime.now().add(const Duration(days: 14)),
                  minuteInterval: 5,
                  onDateTimeChanged: (d) {
                    HapticFeedback.selectionClick();
                    temp = d;
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    setState(() => _departure = temp);
  }

  Future<void> _chooseOrigin() async {
    final p = await PlaceSearchScreen.pick(context, title: 'Pickup point', showCampuses: false);
    if (p == null || !mounted) return;
    setState(() => _origin = p);
    _updateRoute();
  }

  Future<void> _chooseDest() async {
    final p = await PlaceSearchScreen.pick(context, title: 'Destination');
    if (p == null || !mounted) return;
    setState(() => _dest = p);
    _updateRoute();
  }

  Future<void> _submit(AppUser me) async {
    if (_origin == null || _dest == null) {
      showSnack(context, 'Choose pickup and destination.');
      return;
    }
    setState(() => _busy = true);
    try {
      final id = await ref.read(rideRepoProvider).postRide(
            driver: me,
            origin: _origin!,
            destination: _dest!,
            departureAt: _departure,
            seats: _seats,
            farePerSeat: _fare,
            womenOnly: _womenOnly,
            myInstituteOnly: _myInstituteOnly,
            notes: _notes.text,
            route: _route,
          );
      HapticFeedback.mediumImpact();
      if (mounted) context.pushReplacement('/ride/$id/manage');
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(profileProvider).value;
    final institutes = ref.watch(institutesProvider).value ?? islamabadInstitutes;
    if (me == null) return const Scaffold(body: LoadingView());

    if (!me.canDrive) {
      return Scaffold(
        appBar: AppBar(title: const Text('Offer a ride')),
        body: EmptyView(
          icon: Icons.verified_user_outlined,
          title: 'Verified drivers only',
          message: 'To offer rides you need Institute, ID, Selfie, License and Vehicle '
              'verification approved.',
          action: Column(
            children: [
              VerificationBadges.forUser(me),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => context.push('/verification'),
                child: const Text('Continue verification'),
              ),
            ],
          ),
        ),
      );
    }

    if (_dest == null) {
      final home = lookupInstitute(institutes, me.instituteId);
      if (home != null) {
        _dest = Place(
          label: '${home.shortName} · ${home.campus}',
          lat: home.lat,
          lng: home.lng,
          instituteId: home.id,
        );
      }
    }
    final maxSeats = me.vehicle?.seats ?? 4;
    if (_seats > maxSeats) _seats = maxSeats;

    return Scaffold(
      appBar: AppBar(title: const Text('Offer a ride')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          GroupedSection(
            title: 'Route',
            children: [
              ListTile(
                leading: const Icon(Icons.circle, size: 14, color: AppColors.green),
                title: Text(_origin?.label ?? 'Pickup point'),
                subtitle: const Text('Sector, current location or pin'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _chooseOrigin,
              ),
              const Divider(height: 1, indent: 56),
              ListTile(
                leading: const Icon(Icons.location_on_rounded, color: AppColors.red),
                title: Text(_dest?.label ?? 'Destination'),
                subtitle: const Text('Campus, or search any place'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _chooseDest,
              ),
            ],
          ),
          if (_origin != null && _dest != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox(
                      height: 170,
                      child: FlutterMap(
                        key: ValueKey('${_origin!.lat}-${_dest!.lat}-${_route?.points.length}'),
                        options: MapOptions(
                          initialCameraFit: CameraFit.coordinates(
                            coordinates: _route?.points ?? [_origin!.latLng, _dest!.latLng],
                            padding: const EdgeInsets.all(30),
                          ),
                          interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
                        ),
                        children: [
                          const AppTileLayer(),
                          PolylineLayer(polylines: [
                            routePolyline(_route?.points ?? [_origin!.latLng, _dest!.latLng],
                                color: context.tint, dashed: _route == null || _route!.estimated),
                          ]),
                          MarkerLayer(markers: [
                            Marker(
                              point: _origin!.latLng,
                              width: 28,
                              height: 28,
                              child: const PinMarker(color: AppColors.green, icon: Icons.trip_origin_rounded),
                            ),
                            Marker(
                              point: _dest!.latLng,
                              width: 28,
                              height: 28,
                              child: const PinMarker(color: AppColors.red, icon: Icons.flag_rounded),
                            ),
                          ]),
                          const OsmAttribution(),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _routing || _route == null
                        ? 'Finding the road route…'
                        : '${formatDistance(_route!.meters.toDouble())} · about ${_route!.duration.inMinutes} min'
                            '${_route!.estimated ? ' (estimate)' : ' by road'}',
                    style: TextStyle(color: context.secondaryLabel, fontSize: 13).tabularFigures,
                  ),
                ],
              ),
            ),
          GroupedSection(
            title: 'When & seats',
            children: [
              ListTile(
                leading: const Icon(Icons.schedule_rounded),
                title: Text(formatDeparture(_departure), style: const TextStyle().tabularFigures),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _pickTime,
              ),
              const Divider(height: 1, indent: 56),
              ListTile(
                leading: const Icon(Icons.event_seat_rounded),
                title: const Text('Seats offered'),
                trailing: _Stepper(
                  value: _seats,
                  min: 1,
                  max: maxSeats,
                  onChanged: (v) {
                    setState(() => _seats = v);
                    _suggestFare();
                  },
                ),
              ),
              const Divider(height: 1, indent: 56),
              ListTile(
                leading: const Icon(Icons.payments_rounded),
                title: const Text('Fuel split per seat'),
                subtitle: const Text('Cash/JazzCash/Easypaisa directly — CampusPool takes nothing'),
                trailing: _Stepper(
                  value: _fare,
                  min: 50,
                  max: 2000,
                  step: 10,
                  format: (v) => formatPkr(v),
                  onChanged: (v) => setState(() {
                    _fare = v;
                    _fareEdited = true;
                  }),
                ),
              ),
            ],
          ),
          GroupedSection(
            title: 'Preferences',
            children: [
              SwitchListTile.adaptive(
                value: _womenOnly,
                onChanged: me.isFemale ? (v) => setState(() => _womenOnly = v) : null,
                title: const Text('Women only'),
                subtitle: Text(me.isFemale
                    ? 'Only verified female students can book'
                    : 'Available to female drivers'),
              ),
              SwitchListTile.adaptive(
                value: _myInstituteOnly,
                onChanged: (v) => setState(() => _myInstituteOnly = v),
                title: const Text('My institute only'),
                subtitle: const Text('Hide from students of other institutes'),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: TextField(
                  controller: _notes,
                  maxLength: 200,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    hintText: 'Notes (e.g. pickup at main gate, no smoking)',
                  ),
                ),
              ),
            ],
          ),
          GroupedSection(
            title: 'Vehicle',
            children: [
              ListTile(
                leading: const Icon(Icons.directions_car_rounded),
                title: Text(me.vehicle!.title),
                subtitle: Text('Plate ${me.vehicle!.plate}'),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton(
              onPressed: _busy ? null : () => _submit(me),
              child: _busy
                  ? const SizedBox(
                      height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                  : const Text('Post ride'),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.step = 1,
    this.format,
  });

  final int value;
  final int min;
  final int max;
  final int step;
  final ValueChanged<int> onChanged;
  final String Function(int)? format;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Decrease',
            onPressed: value - step >= min
                ? () {
                    HapticFeedback.selectionClick();
                    onChanged(value - step);
                  }
                : null,
            icon: const Icon(Icons.remove_circle_outline_rounded),
          ),
          Text(format?.call(value) ?? '$value',
              style: context.text.titleMedium.tabularFigures),
          IconButton(
            tooltip: 'Increase',
            onPressed: value + step <= max
                ? () {
                    HapticFeedback.selectionClick();
                    onChanged(value + step);
                  }
                : null,
            icon: const Icon(Icons.add_circle_outline_rounded),
          ),
        ],
      );
}
