import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/ride.dart';
import '../../providers/feature_providers.dart';
import '../../providers/providers.dart';

/// "What's next" card: "Pickup in 12 min · Ali · LEB-1234 · PIN 4821".
class TodayCard extends ConsumerStatefulWidget {
  const TodayCard({super.key, this.margin = const EdgeInsets.fromLTRB(16, 4, 16, 8)});
  final EdgeInsetsGeometry margin;

  @override
  ConsumerState<TodayCard> createState() => _TodayCardState();
}

class _TodayCardState extends ConsumerState<TodayCard> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = ref.watch(todayProvider);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      transitionBuilder: (c, a) => SizeTransition(
        sizeFactor: CurvedAnimation(parent: a, curve: Curves.easeOutCubic),
        child: FadeTransition(opacity: a, child: c),
      ),
      child: item == null
          ? const SizedBox(width: double.infinity, key: ValueKey('none'))
          : Padding(
              key: ValueKey(item.ride.id),
              padding: widget.margin,
              child: _content(context, item),
            ),
    );
  }

  Widget _content(BuildContext context, TodayItem item) {
    final ride = item.ride;
    final diff = ride.departureAt.difference(DateTime.now());
    final when = ride.status == RideStatus.active
        ? 'Ride in progress'
        : diff.isNegative
        ? 'Departing now'
        : diff.inMinutes < 60
        ? '${item.asDriver ? 'Departure' : 'Pickup'} in ${diff.inMinutes} min'
        : '${item.asDriver ? 'Departure' : 'Pickup'} at ${formatTime(ride.departureAt)}';

    final parts = <String>[];
    String? pin;
    var color = context.tint;
    var icon = CupertinoIcons.car_detailed;
    if (item.asDriver) {
      final riders = ride.seatsTotal - ride.seatsAvailable;
      parts.add('$riders rider${riders == 1 ? '' : 's'}');
      parts.add(ride.destination.label);
      color = AppColors.indigo;
      icon = Icons.directions_car_filled_rounded;
    } else {
      final b = item.booking!;
      parts.add(ride.driverName.split(' ').first);
      if (b.status == BookingStatus.requested) {
        parts.add('awaiting driver');
        color = AppColors.orange;
        icon = CupertinoIcons.hourglass;
      } else {
        parts.add(ride.vehicle.plate);
        pin = ref.watch(myPinProvider(ride.id)).value;
        color = AppColors.green;
      }
    }

    return Material(
      color: color,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          final active =
              ride.status == RideStatus.active || item.booking?.status == BookingStatus.boarded;
          context.push(
            item.asDriver
                ? '/ride/${ride.id}/manage'
                : active
                ? '/ride/${ride.id}/live'
                : '/ride/${ride.id}',
          );
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TODAY',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.8),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                    ),
                    Text(
                      when,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ).tabularFigures,
                    ),
                    Text(
                      parts.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 13),
                    ),
                  ],
                ),
              ),
              if (pin != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    children: [
                      Text(
                        'PIN',
                        style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        pin,
                        style: TextStyle(
                          color: color,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ).tabularFigures,
                      ),
                    ],
                  ),
                )
              else
                const Icon(CupertinoIcons.chevron_forward, color: Colors.white, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}
