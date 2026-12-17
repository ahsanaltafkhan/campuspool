import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/verification_badges.dart';
import '../../models/app_user.dart';
import '../../models/ride.dart';
import '../../providers/providers.dart';
import '../discover/ride_card.dart';
import '../map/osm_map.dart';
import 'boarding_pin_card.dart';

class RideDetailScreen extends ConsumerWidget {
  const RideDetailScreen({super.key, required this.rideId});
  final String rideId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rideAsync = ref.watch(rideProvider(rideId));
    final me = ref.watch(profileProvider).value;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ride'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) {
              final driverId = rideAsync.value?.driverId;
              if (v == 'report') {
                context.push('/report?rideId=$rideId${driverId == null ? '' : '&about=$driverId'}');
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'report', child: Text('Report a concern (confidential)')),
            ],
          ),
        ],
      ),
      body: AsyncView<Ride?>(
        value: rideAsync,
        onRetry: () => ref.invalidate(rideProvider(rideId)),
        data: (ride) {
          if (ride == null || me == null) {
            return const EmptyView(icon: Icons.search_off_rounded, title: 'Ride not found');
          }
          return _RideBody(ride: ride, me: me);
        },
      ),
    );
  }
}

class _RideBody extends ConsumerWidget {
  const _RideBody({required this.ride, required this.me});
  final Ride ride;
  final AppUser me;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDriver = ride.driverId == me.uid;
    final booking = isDriver ? null : ref.watch(myBookingProvider(ride.id)).value;
    final institutes = ref.watch(institutesProvider).value ?? const [];
    final rating = ref.watch(ratingSummaryProvider(ride.driverId)).value;
    final confirmed = booking != null &&
        (booking.status == BookingStatus.accepted || booking.status == BookingStatus.boarded);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        Hero(
          tag: ride.heroTag,
          child: Material(
            type: MaterialType.transparency,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: RideSummary(
                  ride: ride,
                  instituteName: lookupInstitute(institutes, ride.driverInstituteId)?.shortName,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: SizedBox(
            height: 190,
            child: FlutterMap(
              options: MapOptions(
                initialCameraFit: CameraFit.coordinates(
                  coordinates: [ride.origin.latLng, ride.destination.latLng],
                  padding: const EdgeInsets.all(36),
                ),
                interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
              ),
              children: [
                osmTileLayer(),
                PolylineLayer(polylines: [
                  Polyline(
                    points: [ride.origin.latLng, ride.destination.latLng],
                    color: AppColors.blue,
                    strokeWidth: 4,
                    pattern: StrokePattern.dashed(segments: const [10, 8]),
                  ),
                ]),
                MarkerLayer(markers: [
                  Marker(
                    point: ride.origin.latLng,
                    width: 30,
                    height: 30,
                    child: const PinMarker(color: AppColors.green, icon: Icons.trip_origin_rounded),
                  ),
                  Marker(
                    point: ride.destination.latLng,
                    width: 30,
                    height: 30,
                    child: const PinMarker(color: AppColors.red, icon: Icons.school_rounded),
                  ),
                ]),
                const OsmAttribution(),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '${formatDistance(metersBetween(ride.origin.latLng, ride.destination.latLng) * 1.3)} · '
          'about ${estimateEta(ride.origin.latLng, ride.destination.latLng).inMinutes} min',
          style: TextStyle(color: context.secondaryLabel).tabularFigures,
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('Driver', style: context.text.titleMedium),
                    const Spacer(),
                    if (rating != null && rating.count > 0)
                      Text('★ ${rating.average.toStringAsFixed(1)} (${rating.count})',
                          style: const TextStyle(fontWeight: FontWeight.w600).tabularFigures),
                  ],
                ),
                const SizedBox(height: 6),
                Text(ride.driverName, style: const TextStyle(fontSize: 16)),
                const SizedBox(height: 8),
                VerificationBadges.approvedKeys(ride.driverBadges, dense: false),
                if (rating != null && rating.tagCounts.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final e in (rating.tagCounts.entries.toList()
                            ..sort((a, b) => b.value.compareTo(a.value)))
                          .take(4))
                        Chip(
                          visualDensity: VisualDensity.compact,
                          label: Text('${e.key} · ${e.value}',
                              style: const TextStyle(fontSize: 12).tabularFigures),
                        ),
                    ],
                  ),
                ],
                const Divider(height: 24),
                Row(
                  children: [
                    const Icon(Icons.directions_car_rounded, size: 20),
                    const SizedBox(width: 8),
                    Expanded(child: Text(ride.vehicle.title)),
                    Text(
                      (isDriver || confirmed) ? ride.vehicle.plate : 'Plate shown after confirmation',
                      style: TextStyle(
                        fontWeight: (isDriver || confirmed) ? FontWeight.w700 : FontWeight.w400,
                        color: (isDriver || confirmed) ? null : context.secondaryLabel,
                        fontSize: (isDriver || confirmed) ? 15 : 12,
                      ),
                    ),
                  ],
                ),
                if (ride.notes != null) ...[
                  const SizedBox(height: 10),
                  Text(ride.notes!, style: TextStyle(color: context.secondaryLabel)),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (isDriver)
          FilledButton.icon(
            onPressed: () => context.push('/ride/${ride.id}/manage'),
            icon: const Icon(Icons.manage_accounts_rounded),
            label: const Text('Manage requests & boarding'),
          )
        else
          _RiderActions(ride: ride, me: me, booking: booking),
      ],
    );
  }
}

class _RiderActions extends ConsumerStatefulWidget {
  const _RiderActions({required this.ride, required this.me, required this.booking});
  final Ride ride;
  final AppUser me;
  final Booking? booking;

  @override
  ConsumerState<_RiderActions> createState() => _RiderActionsState();
}

class _RiderActionsState extends ConsumerState<_RiderActions> {
  int _seats = 1;
  bool _busy = false;

  Future<void> _run(Future<void> Function() f, {String? success}) async {
    setState(() => _busy = true);
    try {
      await f();
      HapticFeedback.mediumImpact();
      if (mounted && success != null) showSnack(context, success);
    } catch (e) {
      HapticFeedback.heavyImpact();
      if (mounted) showSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _blockReason() {
    final r = widget.ride, me = widget.me;
    if (!me.canBook) return 'Complete Institute ✓, ID ✓ and Selfie ✓ to book.';
    if (r.status != RideStatus.open) return 'This ride is no longer taking bookings.';
    if (r.womenOnly && !me.isFemale) return 'This ride is women-only.';
    if (r.myInstituteOnly && r.driverInstituteId != me.instituteId) {
      return 'This driver only accepts riders from their institute.';
    }
    if (r.seatsAvailable == 0) return 'Ride is full.';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final ride = widget.ride;
    final b = widget.booking;
    final repo = ref.read(rideRepoProvider);

    if (b != null && (b.status.holdsSeat || b.status == BookingStatus.completed)) {
      final pin = ref.watch(myPinProvider(ride.id)).value;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _StatusBanner(booking: b),
          const SizedBox(height: 12),
          if (b.status == BookingStatus.accepted) ...[
            BoardingPinCard(pin: pin, plate: ride.vehicle.plate),
            const SizedBox(height: 12),
          ],
          if (b.status == BookingStatus.accepted || b.status == BookingStatus.boarded)
            FilledButton.icon(
              onPressed: () => context.push('/ride/${ride.id}/live'),
              icon: const Icon(Icons.navigation_rounded),
              label: Text(ride.status == RideStatus.active ? 'Track live ride' : 'Open ride view'),
            ),
          if (b.status == BookingStatus.completed)
            FilledButton.icon(
              onPressed: () => context.push('/ride/${ride.id}/rate'),
              icon: const Icon(Icons.star_rounded),
              label: const Text('Rate this ride'),
            ),
          if (b.status == BookingStatus.requested || b.status == BookingStatus.accepted) ...[
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () => _run(
                        () => repo.cancelBooking(rideId: ride.id, riderId: widget.me.uid),
                        success: 'Booking cancelled — seats released.',
                      ),
              child: const Text('Cancel booking'),
            ),
          ],
        ],
      );
    }

    final reason = _blockReason();
    final maxSeats = ride.seatsAvailable.clamp(1, 4);
    if (_seats > maxSeats) _seats = maxSeats;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (b != null && (b.status == BookingStatus.rejected || b.status == BookingStatus.cancelled))
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _StatusBanner(booking: b),
          ),
        Row(
          children: [
            const Text('Seats', style: TextStyle(fontWeight: FontWeight.w600)),
            const Spacer(),
            IconButton(
              tooltip: 'Fewer seats',
              onPressed: _seats > 1
                  ? () {
                      HapticFeedback.selectionClick();
                      setState(() => _seats--);
                    }
                  : null,
              icon: const Icon(Icons.remove_circle_outline_rounded),
            ),
            Text('$_seats', style: context.text.titleLarge.tabularFigures),
            IconButton(
              tooltip: 'More seats',
              onPressed: _seats < maxSeats
                  ? () {
                      HapticFeedback.selectionClick();
                      setState(() => _seats++);
                    }
                  : null,
              icon: const Icon(Icons.add_circle_outline_rounded),
            ),
          ],
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: (_busy || reason != null)
              ? null
              : () => _run(
                    () => repo.requestSeat(rider: widget.me, rideId: ride.id, seats: _seats),
                    success: 'Request sent! Your seat is held while the driver confirms.',
                  ),
          child: _busy
              ? const SizedBox(
                  height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
              : Text('Request $_seats seat${_seats == 1 ? '' : 's'} · ${formatPkr(ride.farePerSeat * _seats)}',
                  style: const TextStyle().tabularFigures),
        ),
        if (reason != null) ...[
          const SizedBox(height: 8),
          Text(reason, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.orange)),
          if (!widget.me.canBook)
            TextButton(
              onPressed: () => context.push('/verification'),
              child: const Text('Go to verification'),
            ),
        ],
      ],
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.booking});
  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final (color, icon, text) = switch (booking.status) {
      BookingStatus.requested => (AppColors.orange, Icons.hourglass_top_rounded,
          'Requested ${booking.seats} seat(s) — waiting for the driver.'),
      BookingStatus.accepted => (AppColors.green, Icons.check_circle_rounded,
          'Confirmed! Show your PIN when you board.'),
      BookingStatus.boarded => (AppColors.blue, Icons.airline_seat_recline_normal_rounded,
          'On board. Have a safe ride.'),
      BookingStatus.completed => (AppColors.green, Icons.flag_rounded, 'Ride completed.'),
      BookingStatus.rejected => (AppColors.red, Icons.cancel_rounded,
          'The driver declined your last request.'),
      BookingStatus.cancelled => (Colors.grey, Icons.cancel_outlined, 'You cancelled this booking.'),
      BookingStatus.noShow => (AppColors.red, Icons.person_off_rounded, 'Marked as no-show.'),
    };
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }
}

