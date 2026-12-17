import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import '../../core/constants/islamabad_institutes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/verification_badges.dart';
import '../../models/app_user.dart';
import '../../models/institute.dart';
import '../../models/ride.dart';
import '../../providers/providers.dart';
import '../map/map_picker_screen.dart';

class OfferRideScreen extends ConsumerStatefulWidget {
  const OfferRideScreen({super.key});

  @override
  ConsumerState<OfferRideScreen> createState() => _OfferRideScreenState();
}

class _OfferRideScreenState extends ConsumerState<OfferRideScreen> {
  Place? _origin;
  Institute? _dest;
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

  void _suggestFare() {
    if (_fareEdited || _origin == null || _dest == null) return;
    // Fuel split heuristic: ~Rs 30/km for the car (fuel + wear), shared
    // between driver and riders, rounded to Rs 10.
    final km = metersBetween(_origin!.latLng, _dest!.latLng) * 1.3 / 1000;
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
    final choice = await showModalBottomSheet<Object>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              leading: const Icon(Icons.my_location_rounded),
              title: const Text('Use my current location'),
              onTap: () => Navigator.pop(ctx, 'gps'),
            ),
            ListTile(
              leading: const Icon(Icons.pin_drop_rounded),
              title: const Text('Drop a pin on the map'),
              onTap: () => Navigator.pop(ctx, 'map'),
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final p in pickupPresets)
                    ActionChip(label: Text(p.label), onPressed: () => Navigator.pop(ctx, p)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice is PlacePreset) {
      setState(() => _origin = Place(label: choice.label, lat: choice.lat, lng: choice.lng));
    } else if (choice == 'gps') {
      final p = await ref.read(locationServiceProvider).currentLatLng();
      if (!mounted) return;
      if (p == null) return showSnack(context, 'Couldn\'t get your location.');
      setState(() => _origin = Place(label: _nearestLabel(p), lat: p.latitude, lng: p.longitude));
    } else if (choice == 'map') {
      final p = await MapPickerScreen.pick(context, initial: _origin?.latLng);
      if (p == null || !mounted) return;
      setState(() => _origin = Place(label: _nearestLabel(p), lat: p.latitude, lng: p.longitude));
    }
    _suggestFare();
  }

  String _nearestLabel(LatLng p) {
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
            destination: Place(
              label: '${_dest!.shortName} · ${_dest!.campus}',
              lat: _dest!.lat,
              lng: _dest!.lng,
              instituteId: _dest!.id,
            ),
            departureAt: _departure,
            seats: _seats,
            farePerSeat: _fare,
            womenOnly: _womenOnly,
            myInstituteOnly: _myInstituteOnly,
            notes: _notes.text,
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

    _dest ??= lookupInstitute(institutes, me.instituteId);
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
                title: Text(_dest == null ? 'Destination campus' : _dest!.name),
                subtitle: _dest == null ? null : Text(_dest!.campus),
                trailing: DropdownButton<String>(
                  value: _dest?.id,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final i in institutes)
                      DropdownMenuItem(value: i.id, child: Text(i.shortName)),
                  ],
                  onChanged: (id) {
                    setState(() => _dest = lookupInstitute(institutes, id));
                    _suggestFare();
                  },
                ),
              ),
            ],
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
