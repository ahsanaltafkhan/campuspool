import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/apple.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/states.dart';
import '../../models/app_user.dart';
import '../../models/ride.dart';
import '../../models/seat.dart';
import '../../providers/providers.dart';
import '../map/place_search_screen.dart';
import '../seats/vehicle_models.dart';
import '../seats/vehicle_seat_view.dart';

/// Why [me] can't book [r] right now (null = can book).
String? bookingBlockReason(Ride r, AppUser me) {
  if (!me.canBook) return 'Complete Institute ✓, ID ✓ and Selfie ✓ to book.';
  if (r.status != RideStatus.open) return 'This ride is no longer taking bookings.';
  if (r.driverId == me.uid) return 'This is your ride.';
  if (r.womenOnly && !me.isFemale) return 'This ride is women-only.';
  if (r.myInstituteOnly && r.driverInstituteId != me.instituteId) {
    return 'This driver only accepts riders from their institute.';
  }
  if (r.seatsAvailable == 0) return 'Ride is full.';
  return null;
}

/// Request a seat: seats, optional own price (inDrive-style) and optional
/// pickup point. Springs up from the bottom; returns true if requested.
/// [seat] pre-selects a seat tapped on the 3D view.
Future<bool> showBookSheet(BuildContext context, Ride ride, {String? seat}) async {
  HapticFeedback.mediumImpact();
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    sheetAnimationStyle: AnimationStyle(
      duration: const Duration(milliseconds: 480),
      curve: Curves.easeOutBack,
      reverseDuration: const Duration(milliseconds: 240),
    ),
    builder: (_) => _BookSheet(ride: ride, seat: seat),
  );
  if (ok == true && context.mounted) {
    await showSuccess(
      context,
      title: 'Request sent',
      message: 'Your seat is held while the driver decides.',
    );
  }
  return ok ?? false;
}

class _BookSheet extends ConsumerStatefulWidget {
  const _BookSheet({required this.ride, this.seat});
  final Ride ride;
  final String? seat;

  @override
  ConsumerState<_BookSheet> createState() => _BookSheetState();
}

class _BookSheetState extends ConsumerState<_BookSheet> {
  int _count = 1;

  /// Chosen seats → gender of who sits there. [_mine] is the rider's own.
  final Map<String, String> _chosen = {};
  String? _mine;
  String? _hint;
  late int _fare = widget.ride.farePerSeat;
  bool _makeOffer = false;
  Place? _pickup;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final seat = widget.seat;
    final me = ref.read(profileProvider).value;
    if (seat != null && me != null && (widget.ride.seatMap?[seat]?.isOpen ?? false)) {
      _chosen[seat] = me.gender ?? 'other';
      _mine = seat;
    }
  }

  Future<void> _tapSeat(Ride ride, AppUser me, String id) async {
    final fill = ride.seatMap![id]!;
    if (_chosen.containsKey(id)) {
      HapticFeedback.selectionClick();
      setState(() {
        _chosen.remove(id);
        if (_mine == id) _mine = null;
        _hint = _mine == null && _chosen.isNotEmpty ? 'Now tap your own seat.' : null;
      });
      return;
    }
    if (!fill.isOpen) {
      HapticFeedback.lightImpact();
      setState(() => _hint = '${SeatIds.label(id)} is taken (${fill.label.toLowerCase()}).');
      return;
    }
    if (_mine == null) {
      HapticFeedback.lightImpact();
      setState(() {
        _mine = id;
        _chosen[id] = me.gender ?? 'other';
        _hint = null;
      });
      return;
    }
    // A second seat is for a friend; others will see their gender too.
    final gender = ride.womenOnly
        ? 'female'
        : await showActionSheet<String>(
            context,
            title: 'Who is this seat for?',
            message: 'Others on the ride see only male or female, never a name.',
            actions: const {'female': 'Female friend', 'male': 'Male friend'},
          );
    if (gender == null || !mounted) return;
    HapticFeedback.lightImpact();
    setState(() {
      _chosen[id] = gender;
      _hint = null;
    });
  }

  Future<void> _submit(AppUser me, int seats) async {
    setState(() => _busy = true);
    try {
      await ref
          .read(rideRepoProvider)
          .requestSeat(
            rider: me,
            rideId: widget.ride.id,
            seats: seats,
            seatGenders: _chosen,
            offerFare: _makeOffer ? _fare : null,
            pickup: _pickup,
          );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      HapticFeedback.heavyImpact();
      // A snack bar would sit behind this sheet.
      // On success the sheet stays busy while it closes, so the live seat map
      // can't report the rider's own new booking as "just taken".
      if (mounted) {
        setState(() {
          _hint = friendlyError(e);
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Live copy: seats taken by others disappear while this sheet is open.
    final ride = ref.watch(rideProvider(widget.ride.id)).value ?? widget.ride;
    final me = ref.watch(profileProvider).value;
    if (me == null) return const SizedBox(height: 200, child: LoadingView());
    final map = ride.seatMap;
    final pickSeats = map != null && !ride.vehicle.isBike;
    if (pickSeats) {
      final gone = _chosen.keys.where((id) => !(map[id]?.isOpen ?? false)).toList();
      if (gone.isNotEmpty && !_busy) {
        gone.forEach(_chosen.remove);
        if (gone.contains(_mine)) _mine = null;
        _hint = '${gone.map(SeatIds.label).join(', ')} was just taken. Pick another seat.';
      }
    }
    final seats = pickSeats ? _chosen.length : (map != null ? 1 : _count);
    final ready = !pickSeats || _mine != null;
    final reason = bookingBlockReason(ride, me);
    final maxSeats = ride.seatsAvailable.clamp(1, 4);
    final canOffer = ride.maxOffer > ride.minOffer;
    final per = _makeOffer ? _fare : ride.farePerSeat;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.viewInsetsOf(context).bottom + 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    pickSeats ? 'Choose your seat' : 'Request a seat',
                    style: context.text.headlineSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${ride.origin.label} → ${ride.destination.label}\n${formatDeparture(ride.departureAt)} · ${ride.driverName}',
                    style: TextStyle(color: context.secondaryLabel).tabularFigures,
                  ),
                  const SizedBox(height: 14),
                  if (map != null) ...[
                    VehicleSeatView(
                      type: ride.vehicle.type,
                      seats: map,
                      selected: ride.vehicle.isBike && map.values.first.isOpen
                          ? {SeatIds.pillion: me.gender ?? 'other'}
                          : _chosen,
                      bodyColor: vehicleColor(ride.vehicle.color),
                      onSeatTap: pickSeats && reason == null
                          ? (id) => _tapSeat(ride, me, id)
                          : null,
                    ),
                    const SizedBox(height: 14),
                  ],
                  InsetGroup(
                    margin: EdgeInsets.zero,
                    children: [
                      if (map == null)
                        AppleRow(
                          icon: Icons.event_seat_rounded,
                          title: 'Seats',
                          chevron: false,
                          trailing: _Stepper(
                            value: _count,
                            min: 1,
                            max: maxSeats,
                            onChanged: (v) => setState(() => _count = v),
                          ),
                        ),
                      AppleRow(
                        icon: Icons.place_rounded,
                        iconColor: AppColors.green,
                        title: _pickup == null
                            ? 'Pickup: ${ride.origin.label}'
                            : 'Pickup: ${_pickup!.label}',
                        subtitle: _pickup == null
                            ? 'Tap to ask for a different pickup point'
                            : 'Driver sees the detour',
                        onTap: () async {
                          final p = await PlaceSearchScreen.pick(
                            context,
                            title: 'Your pickup point',
                            showCampuses: false,
                          );
                          if (p != null) setState(() => _pickup = p);
                        },
                      ),
                      if (canOffer)
                        AppleRow(
                          icon: Icons.local_offer_rounded,
                          iconColor: AppColors.orange,
                          title: 'Offer your own price',
                          subtitle: 'Drivers can accept or counter',
                          chevron: false,
                          trailing: CupertinoSwitch(
                            value: _makeOffer,
                            activeTrackColor: AppColors.green,
                            onChanged: (v) {
                              HapticFeedback.selectionClick();
                              setState(() => _makeOffer = v);
                            },
                          ),
                        ),
                    ],
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                    child: !_makeOffer
                        ? const SizedBox(width: double.infinity)
                        : Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Card(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                                child: Column(
                                  children: [
                                    Text(
                                      '${formatPkr(_fare)} per seat',
                                      style: context.text.headlineSmall.tabularFigures.copyWith(
                                        color: context.tint,
                                      ),
                                    ),
                                    Text(
                                      'Listed at ${formatPkr(ride.farePerSeat)}',
                                      style: TextStyle(
                                        color: context.secondaryLabel,
                                        fontSize: 13,
                                      ).tabularFigures,
                                    ),
                                    CupertinoSlider(
                                      value: _fare.toDouble(),
                                      min: ride.minOffer.toDouble(),
                                      max: ride.maxOffer.toDouble(),
                                      divisions: ((ride.maxOffer - ride.minOffer) / 10)
                                          .round()
                                          .clamp(1, 500),
                                      onChanged: (v) {
                                        final next = (v / 10).round() * 10;
                                        if (next != _fare) HapticFeedback.selectionClick();
                                        setState(() => _fare = next);
                                      },
                                    ),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          formatPkr(ride.minOffer),
                                          style: TextStyle(
                                            color: context.secondaryLabel,
                                            fontSize: 12,
                                          ),
                                        ),
                                        Text(
                                          formatPkr(ride.maxOffer),
                                          style: TextStyle(
                                            color: context.secondaryLabel,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: _hint == null
                ? const SizedBox(width: double.infinity, height: 14)
                : Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        _hint!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.orange,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
          ),
          if (reason != null) ...[
            Text(
              reason,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.orange),
            ),
            if (!me.canBook)
              CupertinoButton(
                onPressed: () {
                  Navigator.pop(context);
                  context.push('/verification');
                },
                child: const Text('Go to verification'),
              ),
          ] else
            FilledButton(
              onPressed: _busy || !ready ? null : () => _submit(me, seats),
              child: _busy
                  ? const SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                    )
                  : !ready
                  ? const Text('Tap an empty seat')
                  : RollingNumber(
                      per * seats,
                      format: (v) =>
                          '${_makeOffer ? 'Send offer' : 'Request'}'
                          '${seats > 1 ? ' $seats seats' : ''} · ${formatPkr(v)}',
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
  });
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(color: context.fill, borderRadius: BorderRadius.circular(9)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _btn(context, CupertinoIcons.minus, value > min ? () => onChanged(value - 1) : null),
        SizedBox(
          width: 28,
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600).tabularFigures,
          ),
        ),
        _btn(context, CupertinoIcons.plus, value < max ? () => onChanged(value + 1) : null),
      ],
    ),
  );

  Widget _btn(BuildContext context, IconData icon, VoidCallback? onTap) => IconButton(
    visualDensity: VisualDensity.compact,
    icon: Icon(icon, size: 18),
    color: context.isDark ? Colors.white : Colors.black,
    onPressed: onTap == null
        ? null
        : () {
            HapticFeedback.selectionClick();
            onTap();
          },
  );
}
