import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/states.dart';
import '../../models/ride.dart';
import '../../providers/providers.dart';

/// Post-ride ratings + reliability tags for each counterpart.
class RateRideScreen extends ConsumerStatefulWidget {
  const RateRideScreen({super.key, required this.rideId});
  final String rideId;

  @override
  ConsumerState<RateRideScreen> createState() => _RateRideScreenState();
}

class _RateRideScreenState extends ConsumerState<RateRideScreen> {
  final _stars = <String, int>{};
  final _tags = <String, Set<String>>{};
  bool _busy = false;

  Future<void> _submit(String rideId, String me, Map<String, String> people) async {
    if (_stars.isEmpty) {
      showSnack(context, 'Tap the stars to rate.');
      return;
    }
    setState(() => _busy = true);
    try {
      final repo = ref.read(rideRepoProvider);
      for (final uid in _stars.keys) {
        await repo.rate(
          rideId: rideId,
          fromUid: me,
          toUid: uid,
          stars: _stars[uid]!,
          tags: (_tags[uid] ?? const <String>{}).toList(),
        );
      }
      HapticFeedback.mediumImpact();
      if (mounted) {
        showSnack(context, 'Thanks for rating!');
        context.go('/');
      }
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rideAsync = ref.watch(rideProvider(widget.rideId));
    final me = ref.watch(authUserProvider).value?.uid;
    return Scaffold(
      appBar: AppBar(title: const Text('Rate your ride')),
      body: AsyncView<Ride?>(
        value: rideAsync,
        data: (ride) {
          if (ride == null || me == null) {
            return const EmptyView(icon: Icons.search_off_rounded, title: 'Ride not found');
          }
          final isDriver = ride.driverId == me;
          final Map<String, String> people;
          if (isDriver) {
            final bookings = ref.watch(rideBookingsProvider(ride.id)).value ?? const <Booking>[];
            people = {
              for (final b in bookings)
                if (b.status == BookingStatus.completed ||
                    b.status == BookingStatus.boarded ||
                    b.status == BookingStatus.noShow)
                  b.riderId: b.riderName,
            };
          } else {
            people = {ride.driverId: ride.driverName};
          }
          if (people.isEmpty) {
            return const EmptyView(icon: Icons.people_outline_rounded, title: 'Nobody to rate on this ride');
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final e in people.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(e.value, style: context.text.titleMedium),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              for (var s = 1; s <= 5; s++)
                                IconButton(
                                  tooltip: '$s star${s == 1 ? '' : 's'}',
                                  iconSize: 34,
                                  onPressed: () {
                                    HapticFeedback.selectionClick();
                                    setState(() => _stars[e.key] = s);
                                  },
                                  icon: Icon(
                                    s <= (_stars[e.key] ?? 0)
                                        ? Icons.star_rounded
                                        : Icons.star_outline_rounded,
                                    color: AppColors.orange,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final t in reliabilityTags)
                                FilterChip(
                                  label: Text(t),
                                  selected: _tags[e.key]?.contains(t) ?? false,
                                  onSelected: (on) {
                                    HapticFeedback.selectionClick();
                                    setState(() {
                                      final set = _tags.putIfAbsent(e.key, () => <String>{});
                                      on ? set.add(t) : set.remove(t);
                                    });
                                  },
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              FilledButton(
                onPressed: _busy ? null : () => _submit(ride.id, me, people),
                child: const Text('Submit'),
              ),
              TextButton(
                onPressed: () => context.push(
                    '/report?rideId=${ride.id}${isDriver ? '' : '&about=${ride.driverId}'}'),
                child: const Text('Something wrong? Report confidentially'),
              ),
            ],
          );
        },
      ),
    );
  }
}
