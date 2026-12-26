import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/apple.dart';
import '../../core/widgets/verification_badges.dart';
import '../../models/ride.dart';
import '../../models/seat.dart';
import '../../providers/providers.dart';
import '../rides/book_sheet.dart';
import '../seats/seat_dots.dart';

/// Ride card used in discovery lists. Plain (non-glass) surface on purpose:
/// lists may hold many cards. The [Hero] flies into the ride details.
///
/// Tap → details · Long-press → quick-book sheet · Map button → show route.
class RideCard extends ConsumerStatefulWidget {
  const RideCard({
    super.key,
    required this.ride,
    this.onTap,
    this.selected = false,
    this.onShowOnMap,
    this.quickBook = true,
  });
  final Ride ride;
  final VoidCallback? onTap;
  final bool selected;
  final VoidCallback? onShowOnMap;
  final bool quickBook;

  @override
  ConsumerState<RideCard> createState() => _RideCardState();
}

class _RideCardState extends ConsumerState<RideCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final ride = widget.ride;
    final institutes = ref.watch(institutesProvider).value ?? const [];
    final inst = lookupInstitute(institutes, ride.driverInstituteId);
    final tint = context.tint;
    return Semantics(
      button: true,
      hint: widget.quickBook ? 'Long-press to request a seat' : null,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) => setState(() => _pressed = false),
        onTap: widget.onTap ??
            () {
              HapticFeedback.selectionClick();
              context.push('/ride/${ride.id}');
            },
        onLongPress: widget.quickBook
            ? () {
                setState(() => _pressed = false);
                showBookSheet(context, ride);
              }
            : null,
        child: AnimatedScale(
          scale: _pressed ? 0.975 : 1,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutBack,
          child: Hero(
            tag: ride.heroTag,
            child: Material(
              type: MaterialType.transparency,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                decoration: BoxDecoration(
                  color: context.cardColor,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: widget.selected ? tint : Colors.transparent,
                    width: 2,
                  ),
                  boxShadow: widget.selected
                      ? [BoxShadow(color: tint.withValues(alpha: 0.25), blurRadius: 16)]
                      : null,
                ),
                padding: const EdgeInsets.all(14),
                child: RideSummary(
                  ride: ride,
                  instituteName: inst?.shortName,
                  onShowOnMap: widget.onShowOnMap,
                ),
              ),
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
  const RideSummary({super.key, required this.ride, this.instituteName, this.onShowOnMap});
  final Ride ride;
  final String? instituteName;
  final VoidCallback? onShowOnMap;

  @override
  Widget build(BuildContext context) {
    final secondary = TextStyle(color: context.secondaryLabel, fontSize: 13);
    final mins = ride.routeSeconds == null ? null : (ride.routeSeconds! / 60).round();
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
                style: context.text.titleMedium.tabularFigures.copyWith(color: context.tint)),
            Text(' /seat', style: secondary),
          ],
        ),
        if (ride.womenOnly || ride.myInstituteOnly || ride.maxOffer > ride.minOffer) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              if (ride.womenOnly)
                const Pill('Women only', color: AppColors.pink, icon: Icons.woman_rounded, filled: true),
              if (ride.myInstituteOnly)
                Pill('${instituteName ?? 'Institute'} only', color: AppColors.indigo, icon: Icons.school_rounded),
              if (ride.maxOffer > ride.minOffer)
                const Pill('Offers welcome', color: AppColors.orange, icon: Icons.local_offer_rounded),
            ],
          ),
        ],
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(child: _RouteLine(from: ride.origin.label, to: ride.destination.label)),
            if (onShowOnMap != null)
              IconButton(
                tooltip: 'Show route on map',
                visualDensity: VisualDensity.compact,
                icon: const Icon(CupertinoIcons.map),
                onPressed: () {
                  HapticFeedback.selectionClick();
                  onShowOnMap!();
                },
              ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: context.tint.withValues(alpha: 0.15),
              child: Text(ride.driverName.isEmpty ? '?' : ride.driverName[0],
                  style: TextStyle(color: context.tint, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${ride.driverName}${instituteName == null ? '' : ' · $instituteName'}',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            if (mins != null) ...[
              Icon(vehicleIcon(ride.vehicle.type), size: 15, color: context.secondaryLabel),
              const SizedBox(width: 3),
              Text('$mins min · ', style: secondary.tabularFigures),
            ],
            Icon(Icons.event_seat_rounded, size: 15, color: context.secondaryLabel),
            const SizedBox(width: 3),
            Text('${ride.seatsAvailable} left', style: secondary.tabularFigures),
          ],
        ),
        if (ride.seatMap != null) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(seatSummary(ride.seatMap!),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: secondary.tabularFigures),
              ),
              SeatDots(ride.seatMap!),
            ],
          ),
        ],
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
              Container(width: 1.5, height: 16, color: context.separator),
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
