import 'package:flutter/material.dart';

import '../../models/app_user.dart';
import '../../models/verification.dart';
import '../theme/app_theme.dart';

/// Granular per-layer badges — "Institute ✓  Selfie ✓  ID ✓  License ✓ …".
/// Never a single vague checkmark.
class VerificationBadges extends StatelessWidget {
  const VerificationBadges({
    super.key,
    required this.layers,
    this.showPending = false,
    this.dense = false,
  });

  /// Build from a full profile (shows every relevant layer and its state).
  factory VerificationBadges.forUser(AppUser u, {bool dense = false}) {
    final relevant = [
      ...VerificationLayer.riderLayers,
      if (u.wantsToDrive || u.vehicle != null) ...VerificationLayer.driverLayers,
    ];
    return VerificationBadges(
      layers: {for (final l in relevant) l: u.status(l)},
      showPending: true,
      dense: dense,
    );
  }

  /// Build from a snapshot list of approved layer keys (ride / booking docs).
  factory VerificationBadges.approvedKeys(List<String> keys, {bool dense = true}) {
    return VerificationBadges(
      layers: {
        for (final k in keys)
          if (VerificationLayer.fromKey(k) != null)
            VerificationLayer.fromKey(k)!: VerificationStatus.approved,
      },
      dense: dense,
    );
  }

  final Map<VerificationLayer, VerificationStatus> layers;
  final bool showPending;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final entries = layers.entries
        .where((e) => showPending || e.value == VerificationStatus.approved)
        .toList();
    if (entries.isEmpty) {
      return Text('Not verified yet',
          style: TextStyle(color: context.secondaryLabel, fontSize: 12));
    }
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [for (final e in entries) _Badge(layer: e.key, status: e.value, dense: dense)],
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.layer, required this.status, required this.dense});
  final VerificationLayer layer;
  final VerificationStatus status;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final (color, icon, word) = switch (status) {
      VerificationStatus.approved => (AppColors.green, Icons.check_rounded, 'verified'),
      VerificationStatus.pending => (AppColors.orange, Icons.schedule_rounded, 'pending review'),
      VerificationStatus.rejected => (AppColors.red, Icons.close_rounded, 'rejected'),
      VerificationStatus.none => (Colors.grey, Icons.remove_rounded, 'not submitted'),
    };
    return Semantics(
      label: '${layer.badge} $word',
      child: ExcludeSemantics(
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: dense ? 7 : 10, vertical: dense ? 3 : 5),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.13),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                layer.badge,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w600,
                  fontSize: dense ? 11 : 12.5,
                ),
              ),
              const SizedBox(width: 3),
              Icon(icon, size: dense ? 12 : 14, color: color),
            ],
          ),
        ),
      ),
    );
  }
}
