import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/apple.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/states.dart';
import '../../models/ride.dart';
import '../../providers/providers.dart';
import '../discover/ride_card.dart';
import '../home/today_card.dart';

class MyRidesScreen extends ConsumerStatefulWidget {
  const MyRidesScreen({super.key});

  @override
  ConsumerState<MyRidesScreen> createState() => _MyRidesScreenState();
}

class _MyRidesScreenState extends ConsumerState<MyRidesScreen> {
  bool _asDriver = false;

  @override
  Widget build(BuildContext context) {
    return LargeTitlePage(
      title: 'My Rides',
      trailing: IconButton(
        tooltip: 'Offer a ride',
        icon: const Icon(CupertinoIcons.add_circled),
        onPressed: () => context.push('/offer'),
      ),
      onRefresh: () async {
        ref.invalidate(myBookingsProvider);
        ref.invalidate(myDrivenRidesProvider);
        await Future<void>.delayed(const Duration(milliseconds: 500));
      },
      slivers: [
        const SliverToBoxAdapter(child: TodayCard()),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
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
        ),
        _asDriver ? const _DriverList() : const _RiderList(),
        const SliverToBoxAdapter(child: SizedBox(height: 110)),
      ],
    );
  }
}

class _RiderList extends ConsumerWidget {
  const _RiderList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookings = ref.watch(myBookingsProvider);
    if (bookings.isLoading && !bookings.hasValue) {
      return const SliverToBoxAdapter(child: RideListSkeleton(count: 3));
    }
    if (bookings.hasError && !bookings.hasValue) {
      return SliverToBoxAdapter(
        child: ErrorView(error: bookings.error!, onRetry: () => ref.invalidate(myBookingsProvider)),
      );
    }
    final list = bookings.value ?? const <Booking>[];
    if (list.isEmpty) {
      return SliverToBoxAdapter(
        child: EmptyView(
          icon: Icons.event_seat_outlined,
          title: 'No bookings yet',
          message: 'Find a verified ride on the map, or create an alert for your daily route.',
          action: Column(
            children: [
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(220, 48)),
                onPressed: () => ref.read(homeTabProvider.notifier).select(0),
                child: const Text('Discover rides'),
              ),
              CupertinoButton(
                onPressed: () => context.push('/alerts/new'),
                child: const Text('Create a ride alert'),
              ),
            ],
          ),
        ),
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverList.separated(
        itemCount: list.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, i) =>
            EntranceFade(index: i, child: _BookingRow(booking: list[i])),
      ),
    );
  }
}

class _BookingRow extends ConsumerWidget {
  const _BookingRow({required this.booking});
  final Booking booking;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ride = ref.watch(rideProvider(booking.rideId)).value;
    if (ride == null) return const Shimmer(child: RideCardSkeleton());
    final (label, color) = switch (booking.status) {
      BookingStatus.requested => (booking.hasCounter ? 'COUNTER-OFFER' : 'REQUESTED', AppColors.orange),
      BookingStatus.accepted => ('CONFIRMED', AppColors.green),
      BookingStatus.boarded => ('ON BOARD', AppColors.blue),
      BookingStatus.completed => ('COMPLETED', AppColors.green),
      BookingStatus.rejected => ('DECLINED', AppColors.gray),
      BookingStatus.cancelled => ('CANCELLED', AppColors.gray),
      BookingStatus.noShow => ('NO-SHOW', AppColors.red),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 5),
          child: Row(
            children: [
              Pill(label, color: color),
              const Spacer(),
              Text('${formatPkr(booking.agreedFare(ride.farePerSeat) * booking.seats)} · ${booking.seats} seat${booking.seats == 1 ? '' : 's'}',
                  style: TextStyle(color: context.secondaryLabel, fontSize: 12.5).tabularFigures),
            ],
          ),
        ),
        RideCard(ride: ride, quickBook: false),
      ],
    );
  }
}

class _DriverList extends ConsumerWidget {
  const _DriverList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(profileProvider).value;
    final rides = ref.watch(myDrivenRidesProvider);
    if (rides.isLoading && !rides.hasValue) {
      return const SliverToBoxAdapter(child: RideListSkeleton(count: 3));
    }
    final list = rides.value ?? const <Ride>[];
    if (list.isEmpty) {
      return SliverToBoxAdapter(
        child: EmptyView(
          icon: CupertinoIcons.car_detailed,
          title: 'You haven\'t offered rides',
          message: me?.canDrive == true
              ? 'Share your empty seats and split fuel costs.'
              : 'Get License ✓ and Vehicle ✓ verified to start offering rides.',
          action: FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(220, 48)),
            onPressed: () => context.push(me?.canDrive == true ? '/offer' : '/verification'),
            child: Text(me?.canDrive == true ? 'Offer a ride' : 'Driver verification'),
          ),
        ),
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverList.separated(
        itemCount: list.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, i) {
          final r = list[i];
          final color = switch (r.status) {
            RideStatus.open => AppColors.blue,
            RideStatus.active => AppColors.green,
            RideStatus.completed => AppColors.gray,
            RideStatus.cancelled => AppColors.red,
          };
          return EntranceFade(
            index: i,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 5),
                  child: Row(
                    children: [
                      Pill(r.status.name.toUpperCase(), color: color),
                      const Spacer(),
                      Text('${r.seatsTotal - r.seatsAvailable}/${r.seatsTotal} seats held',
                          style: TextStyle(color: context.secondaryLabel, fontSize: 12.5).tabularFigures),
                    ],
                  ),
                ),
                RideCard(
                  ride: r,
                  quickBook: false,
                  onTap: () => context.push('/ride/${r.id}/manage'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
