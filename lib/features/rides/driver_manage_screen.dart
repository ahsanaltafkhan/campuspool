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
import '../../providers/providers.dart';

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
    final requested = bookings.where((b) => b.status == BookingStatus.requested).toList();
    final accepted = bookings.where((b) => b.status == BookingStatus.accepted).toList();
    final boarded = bookings
        .where((b) => b.status == BookingStatus.boarded || b.status == BookingStatus.completed)
        .toList();
    final seatsTaken = ride.seatsTotal - ride.seatsAvailable;
    final earnings = boarded.fold<int>(0, (s, b) => s + b.seats * ride.farePerSeat);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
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
        const SizedBox(height: 18),
        _Header('Requests', requested.length,
            hint: requested.isEmpty ? null : 'Swipe right to accept, left to decline'),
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
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Decline',
                        icon: const Icon(Icons.close_rounded, color: AppColors.red),
                        onPressed: () => _guard(context, () => repo.rejectBooking(ride, b)),
                      ),
                      IconButton(
                        tooltip: 'Accept',
                        icon: const Icon(Icons.check_rounded, color: AppColors.green),
                        onPressed: () => _guard(context, () => repo.acceptBooking(ride, b)),
                      ),
                    ],
                  ),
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
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (ride.status == RideStatus.active)
                      IconButton(
                        tooltip: 'Mark no-show',
                        icon: const Icon(Icons.person_off_outlined),
                        onPressed: () => _guard(context, () => repo.markNoShow(ride, b)),
                      ),
                    FilledButton.tonal(
                      onPressed: b.pinAttempts >= AppConfig.maxPinAttempts
                          ? null
                          : () => _openPin(context, ref, b),
                      child: const Text('Enter PIN'),
                    ),
                  ],
                ),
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
                trailing: const Icon(Icons.verified_rounded, color: AppColors.green),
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
        ],
      ],
    );
  }
}

class _RiderTile extends ConsumerWidget {
  const _RiderTile({required this.booking, required this.trailing});
  final Booking booking;
  final Widget trailing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final institutes = ref.watch(institutesProvider).value ?? const [];
    final inst = lookupInstitute(institutes, booking.riderInstituteId);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            CircleAvatar(child: Text(booking.riderName.isEmpty ? '?' : booking.riderName[0])),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(booking.riderName, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text('${inst?.shortName ?? ''} · ${booking.seats} seat(s)',
                      style: TextStyle(color: context.secondaryLabel, fontSize: 12.5)),
                  const SizedBox(height: 4),
                  VerificationBadges.approvedKeys(booking.riderBadges),
                ],
              ),
            ),
            trailing,
          ],
        ),
      ),
    );
  }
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
