import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/states.dart';
import '../../models/ride.dart';
import '../../providers/providers.dart';
import '../discover/ride_card.dart';

class MyRidesScreen extends ConsumerStatefulWidget {
  const MyRidesScreen({super.key});

  @override
  ConsumerState<MyRidesScreen> createState() => _MyRidesScreenState();
}

class _MyRidesScreenState extends ConsumerState<MyRidesScreen> {
  bool _asDriver = false;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                Text('My Rides', style: context.text.headlineMedium),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SizedBox(
              width: double.infinity,
              child: CupertinoSlidingSegmentedControl<bool>(
                groupValue: _asDriver,
                children: const {false: Text('As rider'), true: Text('As driver')},
                onValueChanged: (v) {
                  HapticFeedback.selectionClick();
                  setState(() => _asDriver = v ?? false);
                },
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(child: _asDriver ? const _DriverList() : const _RiderList()),
        ],
      ),
    );
  }
}

class _RiderList extends ConsumerWidget {
  const _RiderList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncView<List<Booking>>(
      value: ref.watch(myBookingsProvider),
      onRetry: () => ref.invalidate(myBookingsProvider),
      data: (list) {
        if (list.isEmpty) {
          return EmptyView(
            icon: Icons.event_seat_outlined,
            title: 'No bookings yet',
            message: 'Find a verified ride on the Discover map.',
            action: FilledButton(
              onPressed: () => ref.read(homeTabProvider.notifier).select(0),
              child: const Text('Discover rides'),
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: list.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, i) => _BookingRow(booking: list[i]),
        );
      },
    );
  }
}

class _BookingRow extends ConsumerWidget {
  const _BookingRow({required this.booking});
  final Booking booking;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ride = ref.watch(rideProvider(booking.rideId)).value;
    if (ride == null) {
      return const Card(child: SizedBox(height: 90, child: LoadingView()));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 4),
          child: Text(
            _label(booking.status),
            style: TextStyle(
              color: _color(booking.status),
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
            ),
          ),
        ),
        RideCard(ride: ride),
      ],
    );
  }

  static String _label(BookingStatus s) => switch (s) {
        BookingStatus.requested => 'REQUESTED',
        BookingStatus.accepted => 'CONFIRMED',
        BookingStatus.boarded => 'ON BOARD',
        BookingStatus.completed => 'COMPLETED',
        BookingStatus.rejected => 'DECLINED',
        BookingStatus.cancelled => 'CANCELLED',
        BookingStatus.noShow => 'NO-SHOW',
      };

  static Color _color(BookingStatus s) => switch (s) {
        BookingStatus.accepted || BookingStatus.completed => AppColors.green,
        BookingStatus.boarded => AppColors.blue,
        BookingStatus.requested => AppColors.orange,
        _ => Colors.grey,
      };
}

class _DriverList extends ConsumerWidget {
  const _DriverList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(profileProvider).value;
    return AsyncView<List<Ride>>(
      value: ref.watch(myDrivenRidesProvider),
      onRetry: () => ref.invalidate(myDrivenRidesProvider),
      data: (list) {
        if (list.isEmpty) {
          return EmptyView(
            icon: Icons.directions_car_outlined,
            title: 'You haven\'t offered rides',
            message: me?.canDrive == true
                ? 'Share your empty seats and split fuel costs.'
                : 'Get License ✓ and Vehicle ✓ verified to start offering rides.',
            action: FilledButton(
              onPressed: () => context.push(me?.canDrive == true ? '/offer' : '/verification'),
              child: Text(me?.canDrive == true ? 'Offer a ride' : 'Driver verification'),
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: list.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, i) {
            final r = list[i];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 4),
                  child: Text(
                    '${r.status.name.toUpperCase()} · ${r.seatsTotal - r.seatsAvailable}/${r.seatsTotal} seats held · ${formatPkr(r.farePerSeat)}',
                    style: TextStyle(
                      color: context.secondaryLabel,
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ).tabularFigures,
                  ),
                ),
                RideCard(
                  ride: r,
                  onTap: () => context.push('/ride/${r.id}/manage'),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
