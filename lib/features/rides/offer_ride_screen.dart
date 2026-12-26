import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/islamabad_institutes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/repeat.dart';
import '../../core/widgets/apple.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/verification_badges.dart';
import '../../models/app_user.dart';
import '../../models/ride.dart';
import '../../models/seat.dart';
import '../../providers/feature_providers.dart';
import '../../providers/providers.dart';
import '../../services/ride_repository.dart';
import '../../services/route_service.dart';
import '../map/osm_map.dart';
import '../map/place_search_screen.dart';
import '../seats/seat_dots.dart';
import '../seats/vehicle_models.dart';
import '../seats/vehicle_seat_view.dart';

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
  SeatMap _seatMap = {};
  bool _repeat = false;
  Set<int> _days = {1, 2, 3, 4, 5};
  int _weeks = 2;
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
    final perSeat = (km * 30 / (openSeats(_seatMap) + 1) / 10).ceil() * 10;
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

  /// Bikes have one fixed back seat; only cars get choices.
  Future<void> _editSeat(String id) async {
    final now = _seatMap[id]!;
    final pick = await showActionSheet<SeatFill>(
      context,
      title: '${SeatIds.label(id)} seat',
      message: 'Riders see this before booking, so everyone is comfortable.',
      actions: {
        if (!now.isOpen) SeatFill.open: 'Offer this seat',
        if (now != SeatFill.female) SeatFill.female: 'Female passenger',
        if (now != SeatFill.male && !_womenOnly) SeatFill.male: 'Male passenger',
        if (now != SeatFill.luggage) SeatFill.luggage: 'Luggage',
      },
    );
    if (pick == null || !mounted) return;
    final next = {..._seatMap, id: pick};
    if (openSeats(next) == 0) {
      showSnack(context, 'Leave at least one seat empty to offer.');
      return;
    }
    HapticFeedback.lightImpact();
    setState(() => _seatMap = next);
    _suggestFare();
  }

  void _setWomenOnly(bool v) {
    if (v && _seatMap.values.any((f) => f.isMale)) {
      showSnack(context, 'A seat is marked as a male passenger. Change it first.');
      return;
    }
    setState(() => _womenOnly = v);
  }

  List<DateTime> get _departures =>
      _repeat ? repeatDates(_departure, _days, _weeks, max: maxSeriesRides) : [_departure];

  Future<void> _submit(AppUser me) async {
    if (_origin == null || _dest == null) {
      showSnack(context, 'Choose pickup and destination.');
      return;
    }
    setState(() => _busy = true);
    try {
      // Licences approved before v1.2 only have a private text date.
      if (me.licenseExpiresAt == null) {
        final until = await ref.read(userRepoProvider).legacyLicenseExpiry(me.uid);
        if (until != null && !_departures.last.isBefore(until)) {
          throw RideException(
            'Your driving licence expires before this ride. '
            'Submit the renewed licence under Verification.',
          );
        }
      }
      final dates = _departures;
      final id = await ref
          .read(rideRepoProvider)
          .postRides(
            driver: me,
            origin: _origin!,
            destination: _dest!,
            departures: dates,
            seatMap: _seatMap,
            farePerSeat: _fare,
            womenOnly: _womenOnly,
            myInstituteOnly: _myInstituteOnly,
            notes: _notes.text,
            route: _route,
          );
      if (!mounted) return;
      await showSuccess(
        context,
        title: dates.length == 1 ? 'Ride posted' : '${dates.length} rides posted',
        message: 'You\'ll be notified when someone requests a seat.',
      );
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
          title: me.licenseExpired ? 'Your licence has expired' : 'Verified drivers only',
          message: me.licenseExpired
              ? 'Submit your renewed driving licence to start offering rides again.'
              : 'To offer rides you need Institute, ID, Selfie, License and Vehicle '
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
    final vehicle = me.vehicle!;
    if (_seatMap.length != vehicle.seatLayout.length ||
        !vehicle.seatLayout.every(_seatMap.containsKey)) {
      _seatMap = {for (final id in vehicle.seatLayout) id: SeatFill.open};
    }
    final seats = openSeats(_seatMap);
    final pad = pagePadding(context, min: 0);

    return Scaffold(
      appBar: AppBar(title: const Text('Offer a ride')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(pad, 0, pad, 32),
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
                          PolylineLayer(
                            polylines: [
                              routePolyline(
                                _route?.points ?? [_origin!.latLng, _dest!.latLng],
                                color: context.tint,
                                dashed: _route == null || _route!.estimated,
                              ),
                            ],
                          ),
                          MarkerLayer(
                            markers: [
                              Marker(
                                point: _origin!.latLng,
                                width: 28,
                                height: 28,
                                child: const PinMarker(
                                  color: AppColors.green,
                                  icon: Icons.trip_origin_rounded,
                                ),
                              ),
                              Marker(
                                point: _dest!.latLng,
                                width: 28,
                                height: 28,
                                child: const PinMarker(
                                  color: AppColors.red,
                                  icon: Icons.flag_rounded,
                                ),
                              ),
                            ],
                          ),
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
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  vehicle.isBike ? 'Your bike' : 'Who\'s in the car?',
                  style: context.text.titleLarge,
                ),
                const SizedBox(height: 2),
                Text(
                  vehicle.isBike
                      ? 'One rider sits behind you.'
                      : 'Tap a seat to mark a passenger or luggage. Green seats are offered.',
                  style: TextStyle(color: context.secondaryLabel),
                ),
                const SizedBox(height: 10),
                VehicleSeatView(
                  type: vehicle.type,
                  seats: _seatMap,
                  bodyColor: vehicleColor(vehicle.color),
                  onSeatTap: vehicle.isBike ? null : _editSeat,
                ),
                const SizedBox(height: 10),
                Center(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: Text(
                      'Offering $seats seat${seats == 1 ? '' : 's'}',
                      key: ValueKey(seats),
                      style: const TextStyle(fontWeight: FontWeight.w600).tabularFigures,
                    ),
                  ),
                ),
              ],
            ),
          ),
          GroupedSection(
            title: 'When & price',
            footer: _repeat
                ? 'Each day is its own ride, so riders can book the days they need.'
                : null,
            children: [
              ListTile(
                leading: const Icon(Icons.schedule_rounded),
                title: Text(formatDeparture(_departure), style: const TextStyle().tabularFigures),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _pickTime,
              ),
              const Divider(height: 1, indent: 56),
              SwitchListTile.adaptive(
                secondary: const Icon(Icons.repeat_rounded),
                value: _repeat,
                onChanged: (v) {
                  HapticFeedback.selectionClick();
                  setState(() => _repeat = v);
                },
                title: const Text('Repeat weekly'),
                subtitle: const Text('For your regular timetable'),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 320),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: !_repeat
                    ? const SizedBox(width: double.infinity)
                    : _RepeatPicker(
                        days: _days,
                        weeks: _weeks,
                        dates: _departures,
                        onDays: (d) => setState(() => _days = d),
                        onWeeks: (w) => setState(() => _weeks = w),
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
                onChanged: me.isFemale ? _setWomenOnly : null,
                title: const Text('Women only'),
                subtitle: Text(
                  me.isFemale
                      ? 'Only verified female students can book'
                      : 'Available to female drivers',
                ),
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
                leading: Icon(vehicleIcon(vehicle.type)),
                title: Text(vehicle.title),
                subtitle: Text('Plate ${vehicle.plate}'),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton(
              onPressed: _busy || _departures.isEmpty ? null : () => _submit(me),
              child: _busy
                  ? const SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    )
                  : Text(
                      _repeat && _departures.length != 1
                          ? 'Post ${_departures.length} rides'
                          : 'Post ride',
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RepeatPicker extends StatelessWidget {
  const _RepeatPicker({
    required this.days,
    required this.weeks,
    required this.dates,
    required this.onDays,
    required this.onWeeks,
  });
  final Set<int> days;
  final int weeks;
  final List<DateTime> dates;
  final ValueChanged<Set<int>> onDays;
  final ValueChanged<int> onWeeks;

  static const _names = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var d = 1; d <= 7; d++)
              Flexible(
                child: Semantics(
                  button: true,
                  selected: days.contains(d),
                  label: _names[d - 1],
                  excludeSemantics: true,
                  child: Pressable(
                    scale: .86,
                    onTap: () => onDays(days.contains(d) ? ({...days}..remove(d)) : {...days, d}),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: days.contains(d) ? context.tint : context.fill,
                      ),
                      child: Text(
                        _names[d - 1][0],
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: days.contains(d) ? Colors.white : null,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        CupertinoSlidingSegmentedControl<int>(
          groupValue: weeks,
          children: const {1: Text('1 week'), 2: Text('2 weeks'), 4: Text('4 weeks')},
          onValueChanged: (v) {
            HapticFeedback.selectionClick();
            onWeeks(v ?? weeks);
          },
        ),
        const SizedBox(height: 10),
        Text(
          dates.isEmpty
              ? 'Pick at least one day.'
              : '${dates.length} ride${dates.length == 1 ? '' : 's'} · last one '
                    '${formatDeparture(dates.last)}'
                    '${dates.length == maxSeriesRides ? ' (the most you can post at once)' : ''}',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: dates.isEmpty ? AppColors.orange : context.secondaryLabel,
            fontSize: 13,
          ).tabularFigures,
        ),
      ],
    ),
  );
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
      RollingNumber(value, format: format ?? (v) => '$v', style: context.text.titleMedium),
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
