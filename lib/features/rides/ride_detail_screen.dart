import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/apple.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/verification_badges.dart';
import '../../models/app_user.dart';
import '../../models/ride.dart';
import '../../models/seat.dart';
import '../../providers/feature_providers.dart';
import '../../providers/providers.dart';
import '../discover/ride_card.dart';
import '../map/osm_map.dart';
import 'boarding_pin_card.dart';
import 'book_sheet.dart';
import '../../core/widgets/motion.dart';
import '../seats/seat_dots.dart';
import '../seats/vehicle_models.dart';
import '../seats/vehicle_seat_view.dart';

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
          IconButton(
            tooltip: 'More',
            icon: const Icon(CupertinoIcons.ellipsis_circle),
            onPressed: () async {
              final driverId = rideAsync.value?.driverId;
              final v = await showActionSheet<String>(
                context,
                actions: {
                  if (driverId != null) 'profile': 'View driver profile',
                  'report': 'Report a concern (confidential)',
                },
                destructive: 'report',
              );
              if (!context.mounted) return;
              if (v == 'profile') context.push('/user/$driverId');
              if (v == 'report') {
                context.push('/report?rideId=$rideId${driverId == null ? '' : '&about=$driverId'}');
              }
            },
          ),
        ],
      ),
      body: rideAsync.when(
        loading: () => const Shimmer(
          child: Padding(padding: EdgeInsets.all(16), child: RideCardSkeleton()),
        ),
        error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(rideProvider(rideId))),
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
    final route = ref.watch(rideRouteProvider(ride)).value;
    final confirmed =
        booking != null &&
        (booking.status == BookingStatus.accepted || booking.status == BookingStatus.boarded);

    return ListView(
      padding: EdgeInsets.fromLTRB(pagePadding(context), 4, pagePadding(context), 32),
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
        EntranceFade(
          index: 1,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 210,
              child: FlutterMap(
                key: ValueKey(route?.points.length ?? 0),
                options: MapOptions(
                  initialCameraFit: CameraFit.coordinates(
                    coordinates: route?.points ?? [ride.origin.latLng, ride.destination.latLng],
                    padding: const EdgeInsets.all(36),
                  ),
                  interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
                ),
                children: [
                  const AppTileLayer(),
                  PolylineLayer(
                    polylines: [
                      routePolyline(
                        route?.points ?? [ride.origin.latLng, ride.destination.latLng],
                        color: ride.womenOnly ? AppColors.pink : context.tint,
                        dashed: route == null || route.estimated,
                      ),
                    ],
                  ),
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: ride.origin.latLng,
                        width: 30,
                        height: 30,
                        child: const PinMarker(
                          color: AppColors.green,
                          icon: Icons.trip_origin_rounded,
                        ),
                      ),
                      if (booking?.pickup != null)
                        Marker(
                          point: booking!.pickup!.latLng,
                          width: 28,
                          height: 28,
                          child: const PinMarker(
                            color: AppColors.orange,
                            icon: Icons.person_pin_circle_rounded,
                          ),
                        ),
                      Marker(
                        point: ride.destination.latLng,
                        width: 30,
                        height: 30,
                        child: const PinMarker(color: AppColors.red, icon: Icons.school_rounded),
                      ),
                    ],
                  ),
                  const OsmAttribution(),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(CupertinoIcons.car_detailed, size: 15, color: context.secondaryLabel),
            const SizedBox(width: 5),
            Text(
              route == null
                  ? 'Finding the road route…'
                  : '${formatDistance(route.meters.toDouble())} · about ${route.duration.inMinutes} min'
                        '${route.estimated ? ' (estimate)' : ' by road'}',
              style: TextStyle(color: context.secondaryLabel).tabularFigures,
            ),
          ],
        ),
        const SizedBox(height: 16),
        // ---- seats: who sits where (gender only, never names)
        if (ride.seatMap != null) ...[
          EntranceFade(
            index: 2,
            child: _SeatCard(ride: ride, me: me, booking: booking, isDriver: isDriver),
          ),
          const SizedBox(height: 16),
        ],
        if (ride.seriesId != null) _SeriesStrip(ride: ride),
        // ---- driver card (tap for full profile)
        EntranceFade(
          index: 3,
          child: Card(
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                context.push('/user/${ride.driverId}');
              },
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 22,
                          backgroundColor: context.tint.withValues(alpha: 0.15),
                          child: Text(
                            ride.driverName.isEmpty ? '?' : ride.driverName[0],
                            style: TextStyle(
                              fontSize: 18,
                              color: context.tint,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(ride.driverName, style: context.text.titleMedium),
                              Text(
                                rating != null && rating.count > 0
                                    ? '★ ${rating.average.toStringAsFixed(1)} · ${rating.count} rating${rating.count == 1 ? '' : 's'}'
                                    : 'New driver',
                                style: TextStyle(
                                  color: context.secondaryLabel,
                                  fontSize: 13,
                                ).tabularFigures,
                              ),
                            ],
                          ),
                        ),
                        Text('Profile', style: TextStyle(color: context.tint)),
                        Icon(
                          CupertinoIcons.chevron_forward,
                          size: 16,
                          color: context.tertiaryLabel,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    VerificationBadges.approvedKeys(ride.driverBadges, dense: false),
                    if (rating != null && rating.tagCounts.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final e
                              in (rating.tagCounts.entries.toList()
                                    ..sort((a, b) => b.value.compareTo(a.value)))
                                  .take(4))
                            Pill('${e.key} · ${e.value}', color: AppColors.gray),
                        ],
                      ),
                    ],
                    Divider(height: 24, color: context.separator),
                    Row(
                      children: [
                        Icon(vehicleIcon(ride.vehicle.type), size: 20, color: context.tint),
                        const SizedBox(width: 8),
                        Expanded(child: Text(ride.vehicle.title)),
                        Text(
                          (isDriver || confirmed) ? ride.vehicle.plate : 'Plate after confirmation',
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
          ),
        ),
        const SizedBox(height: 16),
        if (isDriver)
          FilledButton.icon(
            onPressed: () => context.push('/ride/${ride.id}/manage'),
            icon: const Icon(CupertinoIcons.person_2_fill),
            label: const Text('Manage requests & boarding'),
          )
        else
          _RiderActions(ride: ride, me: me, booking: booking),
      ],
    );
  }
}

class _SeatCard extends StatelessWidget {
  const _SeatCard({required this.ride, required this.me, this.booking, required this.isDriver});
  final Ride ride;
  final AppUser me;
  final Booking? booking;
  final bool isDriver;

  @override
  Widget build(BuildContext context) {
    final mine = booking != null && booking!.status.holdsSeat ? booking! : null;
    final canPick =
        !isDriver && mine == null && !ride.vehicle.isBike && bookingBlockReason(ride, me) == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          mine != null
              ? 'Your seat: ${mine.seatLabels ?? '${mine.seats}'}'
              : canPick
              ? 'Tap a seat to book it'
              : 'Seats',
          style: context.text.titleMedium,
        ),
        const SizedBox(height: 8),
        VehicleSeatView(
          type: ride.vehicle.type,
          seats: ride.seatMap!,
          selected: mine?.seatGenders ?? const {},
          bodyColor: vehicleColor(ride.vehicle.color),
          onSeatTap: canPick
              ? (id) {
                  final fill = ride.seatMap![id]!;
                  if (fill.isOpen) {
                    showBookSheet(context, ride, seat: id);
                  } else {
                    showSnack(context, '${SeatIds.label(id)}: ${fill.label.toLowerCase()}');
                  }
                }
              : null,
        ),
      ],
    );
  }
}

/// Other upcoming dates of a repeating ride.
class _SeriesStrip extends ConsumerWidget {
  const _SeriesStrip({required this.ride});
  final Ride ride;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final others = (ref.watch(seriesProvider(ride.seriesId!)).value ?? const <Ride>[])
        .where(
          (r) =>
              r.id != ride.id &&
              r.status == RideStatus.open &&
              r.departureAt.isAfter(DateTime.now()),
        )
        .toList();
    if (others.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Also runs on', style: context.text.titleMedium),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final r in others)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Pressable(
                      onTap: () => context.push('/ride/${r.id}'),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: context.cardColor,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              formatDeparture(r.departureAt).split(' · ').first,
                              style: const TextStyle(fontWeight: FontWeight.w600).tabularFigures,
                            ),
                            Text(
                              r.seatsAvailable == 0 ? 'Full' : '${r.seatsAvailable} left',
                              style: TextStyle(
                                color: context.secondaryLabel,
                                fontSize: 12.5,
                              ).tabularFigures,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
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

  @override
  Widget build(BuildContext context) {
    final ride = widget.ride;
    final b = widget.booking;
    final repo = ref.read(rideRepoProvider);

    if (b != null && (b.status.holdsSeat || b.status == BookingStatus.completed)) {
      final pin = ref.watch(myPinProvider(ride.id)).value;
      final canChat =
          b.status == BookingStatus.requested ||
          b.status == BookingStatus.accepted ||
          b.status == BookingStatus.boarded;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _StatusBanner(booking: b, listed: ride.farePerSeat),
          if (b.status == BookingStatus.requested && b.hasCounter) ...[
            const SizedBox(height: 10),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Counter-offer from ${ride.driverName.split(' ').first}',
                      style: context.text.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${formatPkr(b.counterFare!)} per seat'
                      '${b.offerFare != null ? ' (you offered ${formatPkr(b.offerFare!)})' : ''}',
                      style: TextStyle(color: context.secondaryLabel).tabularFigures,
                    ),
                    const SizedBox(height: 10),
                    FilledButton(
                      onPressed: _busy
                          ? null
                          : () => _run(
                              () => repo.acceptCounter(ride, b, widget.me.displayName),
                              success: 'Price agreed — the driver will confirm your seat.',
                            ),
                      child: Text(
                        'Accept ${formatPkr(b.counterFare!)}/seat',
                        style: const TextStyle().tabularFigures,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (b.status == BookingStatus.accepted) ...[
            BoardingPinCard(pin: pin, plate: ride.vehicle.plate),
            const SizedBox(height: 12),
          ],
          if (canChat) ...[
            OutlinedButton.icon(
              onPressed: () => context.push('/chat/${ride.id}/${widget.me.uid}'),
              icon: const Icon(CupertinoIcons.chat_bubble_2_fill),
              label: Text('Message ${ride.driverName.split(' ').first}'),
            ),
            const SizedBox(height: 8),
          ],
          if (b.status == BookingStatus.accepted || b.status == BookingStatus.boarded)
            FilledButton.icon(
              onPressed: () => context.push('/ride/${ride.id}/live'),
              icon: const Icon(CupertinoIcons.location_north_fill),
              label: Text(ride.status == RideStatus.active ? 'Track live ride' : 'Open ride view'),
            ),
          if (b.status == BookingStatus.completed)
            FilledButton.icon(
              onPressed: () => context.push('/ride/${ride.id}/rate'),
              icon: const Icon(CupertinoIcons.star_fill),
              label: const Text('Rate this ride'),
            ),
          if (b.status == BookingStatus.requested || b.status == BookingStatus.accepted) ...[
            const SizedBox(height: 4),
            CupertinoButton(
              onPressed: _busy
                  ? null
                  : () => _run(
                      () => repo.cancelBooking(rideId: ride.id, riderId: widget.me.uid),
                      success: 'Booking cancelled — seats released.',
                    ),
              child: const Text('Cancel booking', style: TextStyle(color: AppColors.red)),
            ),
          ],
        ],
      );
    }

    final reason = bookingBlockReason(ride, widget.me);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (b != null &&
            (b.status == BookingStatus.rejected || b.status == BookingStatus.cancelled))
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _StatusBanner(booking: b, listed: ride.farePerSeat),
          ),
        FilledButton(
          onPressed: reason != null ? null : () => showBookSheet(context, ride),
          child: Text(
            ride.seatMap != null && !ride.vehicle.isBike
                ? 'Choose a seat'
                : ride.maxOffer > ride.minOffer
                ? 'Request a seat or make an offer'
                : 'Request a seat · ${formatPkr(ride.farePerSeat)}',
            style: const TextStyle().tabularFigures,
          ),
        ),
        if (reason != null) ...[
          const SizedBox(height: 8),
          Text(
            reason,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.orange),
          ),
          if (!widget.me.canBook)
            CupertinoButton(
              onPressed: () => context.push('/verification'),
              child: const Text('Go to verification'),
            ),
        ],
      ],
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.booking, required this.listed});
  final Booking booking;
  final int listed;

  @override
  Widget build(BuildContext context) {
    final fare = booking.agreedFare(listed);
    final (color, icon, text) = switch (booking.status) {
      BookingStatus.requested => (
        AppColors.orange,
        CupertinoIcons.hourglass,
        booking.offerFare != null
            ? 'You offered ${formatPkr(booking.offerFare!)}/seat for ${booking.seats} seat(s) — waiting for the driver.'
            : 'Requested ${booking.seats} seat(s) — waiting for the driver.',
      ),
      BookingStatus.accepted => (
        AppColors.green,
        CupertinoIcons.checkmark_seal_fill,
        'Confirmed at ${formatPkr(fare)}/seat'
            '${booking.seatLabels == null ? '' : ' · ${booking.seatLabels}'}. Show your PIN when you board.',
      ),
      BookingStatus.boarded => (
        AppColors.blue,
        Icons.airline_seat_recline_normal_rounded,
        'On board. Have a safe ride.',
      ),
      BookingStatus.completed => (
        AppColors.green,
        CupertinoIcons.flag_fill,
        'Ride completed · ${formatPkr(fare * booking.seats)} total.',
      ),
      BookingStatus.rejected => (
        AppColors.red,
        CupertinoIcons.xmark_circle_fill,
        'The driver declined your last request.',
      ),
      BookingStatus.cancelled => (
        AppColors.gray,
        CupertinoIcons.xmark_circle,
        'You cancelled this booking.',
      ),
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
          Expanded(
            child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600).tabularFigures),
          ),
        ],
      ),
    );
  }
}
