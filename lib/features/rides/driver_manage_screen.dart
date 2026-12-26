import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/liquid_glass.dart';
import '../../core/widgets/pin_pad.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/swipe_card.dart';
import '../../core/widgets/verification_badges.dart';
import '../../models/ride.dart';
import '../../providers/feature_providers.dart';
import '../../providers/providers.dart';
import '../../services/route_service.dart';
import '../../providers/tracking_provider.dart';
import '../seats/vehicle_models.dart';
import '../seats/vehicle_seat_view.dart';
import '../../core/widgets/motion.dart';

/// Driver console: accept/decline requests (swipe), verify boarding PINs,
/// start / complete / cancel the ride.
class DriverManageScreen extends ConsumerWidget {
  const DriverManageScreen({super.key, required this.rideId});
  final String rideId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rideAsync = ref.watch(rideProvider(rideId));
    final bookingsAsync = ref.watch(rideBookingsProvider(rideId));
    final uid = ref.watch(authUserProvider).value?.uid;

    return Scaffold(
      appBar: AppBar(title: const Text('Manage ride')),
      body: AsyncView<Ride?>(
        value: rideAsync,
        data: (ride) {
          if (ride == null) {
            return const EmptyView(icon: Icons.search_off_rounded, title: 'Ride not found');
          }
          if (ride.driverId != uid) {
            return const EmptyView(icon: Icons.lock_outline_rounded, title: 'Only the driver can manage this ride');
          }
          return AsyncView<List<Booking>>(
            value: bookingsAsync,
            data: (bookings) => _ManageBody(ride: ride, bookings: bookings),
          );
        },
      ),
    );
  }
}

class _ManageBody extends ConsumerWidget {
  const _ManageBody({required this.ride, required this.bookings});
  final Ride ride;
  final List<Booking> bookings;

  Future<void> _guard(BuildContext context, Future<void> Function() f, [String? ok]) async {
    try {
      await f();
      HapticFeedback.mediumImpact();
      if (context.mounted && ok != null) showSnack(context, ok);
    } catch (e) {
      HapticFeedback.heavyImpact();
      if (context.mounted) showSnack(context, friendlyError(e), error: true);
    }
  }

  Future<void> _counter(BuildContext context, WidgetRef ref, Booking b) async {
    var fare = b.offerFare ?? ride.farePerSeat;
    final chosen = await showModalBottomSheet<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Counter-offer to ${b.riderName.split(' ').first}', style: ctx.text.headlineSmall),
                const SizedBox(height: 4),
                Text(
                  b.offerFare != null
                      ? 'They offered ${formatPkr(b.offerFare!)}/seat · listed ${formatPkr(ride.farePerSeat)}'
                      : 'Listed at ${formatPkr(ride.farePerSeat)}/seat',
                  style: TextStyle(color: ctx.secondaryLabel).tabularFigures,
                ),
                const SizedBox(height: 18),
                Text('${formatPkr(fare)} per seat',
                    textAlign: TextAlign.center,
                    style: ctx.text.headlineMedium.tabularFigures.copyWith(color: ctx.tint)),
                CupertinoSlider(
                  value: fare.toDouble(),
                  min: ride.minOffer.toDouble(),
                  max: ride.maxOffer.toDouble(),
                  divisions: ((ride.maxOffer - ride.minOffer) / 10).round().clamp(1, 500),
                  onChanged: (v) {
                    final next = (v / 10).round() * 10;
                    if (next != fare) HapticFeedback.selectionClick();
                    set(() => fare = next);
                  },
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, fare),
                  child: Text('Send counter-offer · ${formatPkr(fare)}', style: const TextStyle().tabularFigures),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (chosen == null || !context.mounted) return;
    await _guard(context, () => ref.read(rideRepoProvider).counterOffer(ride, b, chosen),
        'Counter-offer sent');
  }

  Future<void> _openPin(BuildContext context, WidgetRef ref, Booking b) async {
    final repo = ref.read(rideRepoProvider);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        var attempts = b.pinAttempts;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Board ${b.riderName}', style: ctx.text.titleLarge),
                const SizedBox(height: 4),
                Text('Ask the rider for their 4-digit boarding PIN.',
                    style: TextStyle(color: ctx.secondaryLabel)),
                const SizedBox(height: 18),
                LiquidGlass(
                  padding: const EdgeInsets.all(16),
                  child: PinPad(
                    onCompleted: (pin) async {
                      try {
                        final ok = await repo.verifyBoardingPin(
                            ride, b.withPinAttempts(attempts), pin);
                        attempts++;
                        if (ok && ctx.mounted) {
                          Navigator.pop(ctx);
                          showSnack(context, '${b.riderName} is on board ✓');
                        } else if (!ok && ctx.mounted) {
                          final left = AppConfig.maxPinAttempts - attempts;
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text('Wrong PIN. $left attempt(s) left.'),
                            behavior: SnackBarBehavior.floating,
                          ));
                        }
                        return ok;
                      } catch (e) {
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (context.mounted) showSnack(context, friendlyError(e), error: true);
                        return false;
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(rideRepoProvider);
    final route = ref.watch(rideRouteProvider(ride)).value;
    final requested = bookings.where((b) => b.status == BookingStatus.requested).toList()
      // Best offers first, then earliest request.
      ..sort((a, b) {
        final c = b.agreedFare(ride.farePerSeat).compareTo(a.agreedFare(ride.farePerSeat));
        if (c != 0) return c;
        return (a.createdAt ?? DateTime(0)).compareTo(b.createdAt ?? DateTime(0));
      });
    final accepted = bookings.where((b) => b.status == BookingStatus.accepted).toList();
    final boarded = bookings
        .where((b) => b.status == BookingStatus.boarded || b.status == BookingStatus.completed)
        .toList();
    final seatsTaken = ride.seatsTotal - ride.seatsAvailable;
    final earnings =
        boarded.fold<int>(0, (s, b) => s + b.seats * b.agreedFare(ride.farePerSeat));

    return ListView(
      padding: EdgeInsets.fromLTRB(pagePadding(context), 4, pagePadding(context), 32),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${ride.origin.label} → ${ride.destination.label}',
                    style: context.text.titleMedium),
                const SizedBox(height: 4),
                Text(formatDeparture(ride.departureAt),
                    style: TextStyle(color: context.secondaryLabel).tabularFigures),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _Stat(label: 'Seats held', value: '$seatsTaken/${ride.seatsTotal}'),
                    _Stat(label: 'Per seat', value: formatPkr(ride.farePerSeat)),
                    _Stat(label: 'Boarded total', value: formatPkr(earnings)),
                  ],
                ),
                const SizedBox(height: 6),
                Text('Status: ${ride.status.name}',
                    style: TextStyle(color: context.secondaryLabel, fontSize: 12)),
              ],
            ),
          ),
        ),
        if (ride.seatMap != null) ...[
          const SizedBox(height: 14),
          VehicleSeatView(
            type: ride.vehicle.type,
            seats: ride.seatMap!,
            bodyColor: vehicleColor(ride.vehicle.color),
          ),
        ],
        const SizedBox(height: 18),
        _Header('Requests', requested.length,
            hint: requested.isEmpty ? null : 'Best offers first · swipe → accept, ← decline'),
        if (requested.isEmpty)
          const _Muted('No pending requests yet.')
        else
          for (final b in requested)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SwipeCard(
                onSwipeRight: () => _guard(context, () => repo.acceptBooking(ride, b), 'Accepted ${b.riderName}'),
                onSwipeLeft: () => _guard(context, () => repo.rejectBooking(ride, b), 'Declined — seats released'),
                child: _RiderTile(
                  booking: b,
                  ride: ride,
                  route: route,
                  actions: [
                    if (ride.maxOffer > ride.minOffer)
                      _TileAction(
                        icon: Icons.local_offer_rounded,
                        label: 'Counter',
                        color: AppColors.orange,
                        onTap: () => _counter(context, ref, b),
                      ),
                    _TileAction(
                      icon: CupertinoIcons.chat_bubble_fill,
                      label: 'Chat',
                      color: AppColors.blue,
                      onTap: () => context.push('/chat/${ride.id}/${b.riderId}'),
                    ),
                    _TileAction(
                      icon: CupertinoIcons.xmark,
                      label: 'Decline',
                      color: AppColors.red,
                      onTap: () => _guard(context, () => repo.rejectBooking(ride, b), 'Declined — seats released'),
                    ),
                    _TileAction(
                      icon: CupertinoIcons.checkmark_alt,
                      label: 'Accept',
                      color: AppColors.green,
                      onTap: () => _guard(context, () => repo.acceptBooking(ride, b), 'Accepted ${b.riderName}'),
                    ),
                  ],
                ),
              ),
            ),
        const SizedBox(height: 10),
        _Header('Confirmed — awaiting boarding', accepted.length),
        if (accepted.isEmpty)
          const _Muted('Accepted riders appear here. Verify their PIN as they get in.')
        else
          for (final b in accepted)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _RiderTile(
                booking: b,
                ride: ride,
                route: route,
                actions: [
                  _TileAction(
                    icon: CupertinoIcons.chat_bubble_fill,
                    label: 'Chat',
                    color: AppColors.blue,
                    onTap: () => context.push('/chat/${ride.id}/${b.riderId}'),
                  ),
                  if (ride.status == RideStatus.active)
                    _TileAction(
                      icon: Icons.person_off_rounded,
                      label: 'No-show',
                      color: AppColors.gray,
                      onTap: () => _guard(context, () => repo.markNoShow(ride, b)),
                    ),
                  _TileAction(
                    icon: Icons.pin_rounded,
                    label: 'Enter PIN',
                    color: AppColors.green,
                    onTap: b.pinAttempts >= AppConfig.maxPinAttempts
                        ? null
                        : () => _openPin(context, ref, b),
                  ),
                ],
              ),
            ),
        const SizedBox(height: 10),
        _Header('On board', boarded.length),
        if (boarded.isEmpty)
          const _Muted('Nobody on board yet.')
        else
          for (final b in boarded)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _RiderTile(
                booking: b,
                ride: ride,
                route: route,
                actions: const [],
                trailing: const Icon(CupertinoIcons.checkmark_seal_fill, color: AppColors.green),
              ),
            ),
        const SizedBox(height: 20),
        if (ride.status == RideStatus.open)
          FilledButton.icon(
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Start ride & share live location'),
            onPressed: () async {
              await _guard(context, () => repo.startRide(ride));
              if (context.mounted) context.push('/ride/${ride.id}/live');
            },
          ),
        if (ride.status == RideStatus.open)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Riders see your position until you complete the ride, also while you use '
              'another app or the screen is off.',
              textAlign: TextAlign.center,
              style: TextStyle(color: context.secondaryLabel, fontSize: 13),
            ),
          ),
        if (ride.status == RideStatus.active) ...[
          FilledButton.icon(
            icon: const Icon(Icons.navigation_rounded),
            label: const Text('Open live view'),
            onPressed: () => context.push('/ride/${ride.id}/live'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.flag_rounded),
            label: const Text('Complete ride'),
            onPressed: () async {
              await _guard(context, () async {
                await repo.completeRide(ride, bookings);
                ref.read(trackingProvider.notifier).stop();
                await ref.read(locationServiceProvider).clearLive(ride.driverId, ride.id);
              }, 'Ride completed. Thanks for driving!');
              if (context.mounted) context.push('/ride/${ride.id}/rate');
            },
          ),
        ],
        if (ride.status == RideStatus.open) ...[
          const SizedBox(height: 8),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.red),
            onPressed: () async {
              final yes = await showDialog<bool>(
                context: context,
                builder: (c) => AlertDialog.adaptive(
                  title: const Text('Cancel this ride?'),
                  content: const Text('All riders will be notified.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep')),
                    TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Cancel ride')),
                  ],
                ),
              );
              if (yes == true && context.mounted) {
                await _guard(context, () => repo.cancelRide(ride, bookings), 'Ride cancelled');
                if (context.mounted) context.pop();
              }
            },
            child: const Text('Cancel ride'),
          ),
          if (ride.seriesId != null)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.red),
              onPressed: () async {
                final yes = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog.adaptive(
                    title: const Text('Cancel all dates?'),
                    content: const Text(
                        'Every upcoming ride in this repeat is cancelled and its riders are notified.'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep')),
                      TextButton(
                          onPressed: () => Navigator.pop(c, true), child: const Text('Cancel all')),
                    ],
                  ),
                );
                if (yes == true && context.mounted) {
                  await _guard(context, () => repo.cancelSeries(ride), 'All dates cancelled');
                  if (context.mounted) context.pop();
                }
              },
              child: const Text('Cancel all repeating dates'),
            ),
        ],
      ],
    );
  }
}

class _RiderTile extends ConsumerWidget {
  const _RiderTile({
    required this.booking,
    required this.ride,
    required this.route,
    required this.actions,
    this.trailing,
  });
  final Booking booking;
  final Ride ride;
  final RoadRoute? route;
  final List<_TileAction> actions;
  final Widget? trailing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final institutes = ref.watch(institutesProvider).value ?? const [];
    final inst = lookupInstitute(institutes, booking.riderInstituteId);
    final rating = ref.watch(ratingSummaryProvider(booking.riderId)).value;
    final offer = booking.offerFare;
    final detour = booking.pickup == null
        ? null
        : distanceToRoute(booking.pickup!.latLng,
            route?.points ?? [ride.origin.latLng, ride.destination.latLng]);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              context.push('/user/${booking.riderId}');
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    backgroundColor: context.tint.withValues(alpha: 0.15),
                    child: Text(booking.riderName.isEmpty ? '?' : booking.riderName[0],
                        style: TextStyle(color: context.tint, fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(booking.riderName,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                            ),
                            const SizedBox(width: 6),
                            Icon(CupertinoIcons.chevron_forward, size: 14, color: context.tertiaryLabel),
                          ],
                        ),
                        Text(
                          [
                            inst?.shortName,
                            booking.seatLabels ?? '${booking.seats} seat${booking.seats == 1 ? '' : 's'}',
                            if (rating != null && rating.count > 0)
                              '★ ${rating.average.toStringAsFixed(1)} (${rating.count})'
                            else
                              'New rider',
                          ].whereType<String>().join(' · '),
                          style: TextStyle(color: context.secondaryLabel, fontSize: 13).tabularFigures,
                        ),
                        if (booking.pickup != null)
                          Text(
                            'Pickup: ${booking.pickup!.label}'
                            '${detour == null ? '' : ' · ${formatDistance(detour)} off route'}',
                            style: TextStyle(
                              color: detour != null && detour > 1500 ? AppColors.orange : context.secondaryLabel,
                              fontSize: 13,
                            ).tabularFigures,
                          ),
                        const SizedBox(height: 4),
                        VerificationBadges.approvedKeys(booking.riderBadges),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(formatPkr(booking.agreedFare(ride.farePerSeat)),
                          style: context.text.titleMedium.tabularFigures.copyWith(
                              color: offer != null ? AppColors.orange : null)),
                      Text(offer != null ? 'their offer' : 'per seat',
                          style: TextStyle(color: context.secondaryLabel, fontSize: 11)),
                      if (booking.counterFare != null && booking.hasCounter)
                        Text('you: ${formatPkr(booking.counterFare!)}',
                            style: TextStyle(color: context.tint, fontSize: 11).tabularFigures),
                      ?trailing,
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (actions.isNotEmpty) ...[
            Divider(height: 0.5, color: context.separator),
            Row(
              children: [
                for (final a in actions) Expanded(child: a),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _TileAction extends StatelessWidget {
  const _TileAction({required this.icon, required this.label, required this.color, required this.onTap});
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                onTap!();
              },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Column(
            children: [
              Icon(icon, size: 20, color: onTap == null ? context.tertiaryLabel : color),
              const SizedBox(height: 2),
              Text(label,
                  style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: onTap == null ? context.tertiaryLabel : color)),
            ],
          ),
        ),
      );
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value, style: context.text.titleMedium.tabularFigures),
            Text(label, style: TextStyle(color: context.secondaryLabel, fontSize: 12)),
          ],
        ),
      );
}

class _Header extends StatelessWidget {
  const _Header(this.title, this.count, {this.hint});
  final String title;
  final int count;
  final String? hint;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          children: [
            Text('$title ($count)', style: context.text.titleMedium.tabularFigures),
            const Spacer(),
            if (hint != null)
              Text(hint!, style: TextStyle(color: context.secondaryLabel, fontSize: 11.5)),
          ],
        ),
      );
}

class _Muted extends StatelessWidget {
  const _Muted(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(text, style: TextStyle(color: context.secondaryLabel)),
      );
}
