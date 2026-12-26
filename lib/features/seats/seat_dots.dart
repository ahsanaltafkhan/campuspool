import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../models/seat.dart';
import 'vehicle_seat_view.dart';

IconData vehicleIcon(VehicleType t) =>
    t == VehicleType.bike ? Icons.two_wheeler_rounded : Icons.directions_car_filled_rounded;

/// Compact seat row for ride cards: who is already on board at a glance.
class SeatDots extends StatelessWidget {
  const SeatDots(this.seats, {super.key, this.size = 20});
  final SeatMap seats;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Seats: ${seatSummary(seats)}',
        excludeSemantics: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final f in seats.values)
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    color: f.isOpen ? null : seatBadge(f).$2.withValues(alpha: .16),
                    shape: BoxShape.circle,
                    border: f.isOpen ? Border.all(color: AppColors.green, width: 1.4) : null,
                  ),
                  child: f.isOpen
                      ? null
                      : Icon(seatBadge(f).$1, size: size * .7, color: seatBadge(f).$2),
                ),
              ),
          ],
        ),
      );
}
