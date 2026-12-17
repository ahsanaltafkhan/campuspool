import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/verification_badges.dart';
import '../../models/ride.dart';
import '../../providers/providers.dart';

/// Ride card used in discovery lists. Plain (non-glass) surface on purpose:
/// lists may hold many cards. The [Hero] flies into [RideDetailScreen].
class RideCard extends ConsumerWidget {
  const RideCard({super.key, required this.ride, this.onTap});
  final Ride ride;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final institutes = ref.watch(institutesProvider).value ?? const [];
    final inst = lookupInstitute(institutes, ride.driverInstituteId);
    return Hero(
      tag: ride.heroTag,
      child: Material(
        type: MaterialType.transparency,
        child: Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap ??
                () {
                  HapticFeedback.selectionClick();
                  context.push('/ride/${ride.id}');
                },
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: RideSummary(ride: ride, instituteName: inst?.shortName),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shared content for the card and the detail header (keeps the Hero
/// flight visually continuous).
class RideSummary extends StatelessWidget {
  const RideSummary({super.key, required this.ride, this.instituteName});
  final Ride ride;
  final String? instituteName;

  @override
  Widget build(BuildContext context) {
    final secondary = TextStyle(color: context.secondaryLabel, fontSize: 13);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                formatDeparture(ride.departureAt),
                style: context.text.titleMedium.tabularFigures,
              ),
            ),
            Text(formatPkr(ride.farePerSeat),
                style: context.text.titleMedium.tabularFigures
                    .copyWith(color: AppColors.blue)),
            Text(' /seat', style: secondary),
          ],
        ),
        const SizedBox(height: 8),
        _RouteLine(from: ride.origin.label, to: ride.destination.label),
        const SizedBox(height: 10),
        Row(
          children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: AppColors.blue.withValues(alpha: 0.15),
              child: Text(ride.driverName.isEmpty ? '?' : ride.driverName[0],
                  style: const TextStyle(color: AppColors.blue, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${ride.driverName}${instituteName == null ? '' : ' · $instituteName'}',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            if (ride.womenOnly)
              const Padding(
                padding: EdgeInsets.only(right: 6),
                child: Icon(Icons.woman_rounded, color: AppColors.pink, size: 20,
                    semanticLabel: 'Women only'),
              ),
            Icon(Icons.event_seat_rounded, size: 16, color: context.secondaryLabel),
            const SizedBox(width: 3),
            Text('${ride.seatsAvailable} left', style: secondary.tabularFigures),
          ],
        ),
        const SizedBox(height: 8),
        VerificationBadges.approvedKeys(ride.driverBadges),
      ],
    );
  }
}

class _RouteLine extends StatelessWidget {
  const _RouteLine({required this.from, required this.to});
  final String from;
  final String to;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Column(
            children: [
              const Icon(Icons.circle, size: 9, color: AppColors.green),
              Container(width: 1.5, height: 16, color: Colors.grey.withValues(alpha: 0.4)),
              const Icon(Icons.location_on_rounded, size: 13, color: AppColors.red),
            ],
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(from, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 8),
                Text(to,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ],
      );
}
