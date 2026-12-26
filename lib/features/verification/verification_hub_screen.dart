import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/verification_badges.dart';
import '../../models/app_user.dart';
import '../../models/verification.dart';
import '../../providers/providers.dart';
import '../profile/profile_screen.dart';

/// Overview of every verification layer with its own status.
class VerificationHubScreen extends ConsumerWidget {
  const VerificationHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(profileProvider).value;
    if (me == null) return const Scaffold(body: LoadingView());
    final email = ref.watch(authUserProvider).value;

    return Scaffold(
      appBar: AppBar(title: const Text('Verification')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          pagePadding(context, min: 0),
          0,
          pagePadding(context, min: 0),
          32,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    VerificationProgressBar(me: me),
                    const SizedBox(height: 12),
                    VerificationBadges.forUser(me),
                  ],
                ),
              ),
            ),
          ),
          if (!AppConfig.isSupabaseConfigured)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Card(
                color: Color(0x22FF9F0A),
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                    'Document storage isn\'t configured in this build '
                    '(SUPABASE_URL / SUPABASE_ANON_KEY). Uploads will fail.',
                  ),
                ),
              ),
            ),
          GroupedSection(
            title: 'Layer 1 · Student',
            children: [
              _LayerTile(
                me: me,
                layer: VerificationLayer.institute,
                title: 'Institute',
                subtitle: (email?.emailVerified ?? false)
                    ? 'Email ${email!.email} verified'
                    : 'Verify your email first',
                onTap: null,
              ),
              const Divider(height: 1, indent: 56),
              _LayerTile(
                me: me,
                layer: VerificationLayer.studentId,
                title: 'Student ID card',
                subtitle: 'Front & back, registration no., department',
                onTap: () => context.push('/verification/student'),
              ),
            ],
          ),
          GroupedSection(
            title: 'Layer 2 · Real person',
            children: [
              _LayerTile(
                me: me,
                layer: VerificationLayer.selfie,
                title: 'Live selfie',
                subtitle: 'Taken with your front camera now',
                onTap: () => context.push('/verification/selfie'),
              ),
            ],
          ),
          GroupedSection(
            title: 'Layer 3 · Drivers',
            footer: 'Only needed if you want to offer rides.',
            children: [
              _LayerTile(
                me: me,
                layer: VerificationLayer.license,
                title: 'Driving licence',
                subtitle: _licenseNote(me) ?? 'Licence photo, last digits only stored',
                warn: _licenseNote(me) != null,
                allowApproved: _licenseNote(me) != null,
                // Until the licence and vehicle are both in, ask for them together.
                onTap: () => context.push(
                  me.vehicle == null ? '/verification/driver' : '/verification/driver?part=license',
                ),
              ),
              const Divider(height: 1, indent: 56),
              _LayerTile(
                me: me,
                layer: VerificationLayer.vehicle,
                title: 'Vehicle',
                subtitle: me.approved(VerificationLayer.vehicle) && me.vehicle != null
                    ? '${me.vehicle!.title} · tap to change'
                    : 'Car or bike: registration, plate, photos',
                allowApproved: true,
                onTap: () => context.push(
                  me.status(VerificationLayer.license) == VerificationStatus.none
                      ? '/verification/driver'
                      : '/verification/driver?part=vehicle',
                ),
              ),
            ],
          ),
          const GroupedSection(
            title: 'Layer 4 · Every ride',
            children: [
              ListTile(
                leading: Icon(Icons.pin_rounded),
                title: Text('Boarding PIN'),
                subtitle: Text(
                  'Each booking gets a unique 4-digit PIN the driver must '
                  'enter when you board.',
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            child: Text(
              'Documents are stored in a private bucket and seen only by CampusPool '
              'reviewers via short-lived links. We never display your CNIC or full ID numbers.',
              style: TextStyle(color: context.secondaryLabel, fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }
}

/// Reminder shown from 30 days before the licence runs out.
String? _licenseNote(AppUser me) {
  if (!me.approved(VerificationLayer.license)) return null;
  if (me.licenseExpired) return 'Expired — submit your renewed licence';
  final d = me.licenseDaysLeft;
  return d == null || d > 30 ? null : 'Expires in $d day${d == 1 ? '' : 's'} — tap to renew';
}

class _LayerTile extends StatelessWidget {
  const _LayerTile({
    required this.me,
    required this.layer,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.warn = false,
    this.allowApproved = false,
  });

  final AppUser me;
  final VerificationLayer layer;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool warn;

  /// Can be opened again after approval (renewal, new vehicle).
  final bool allowApproved;

  @override
  Widget build(BuildContext context) {
    final s = me.status(layer);
    final note = me.notes[layer.key];
    final (color, icon, label) = warn
        ? (AppColors.orange, Icons.event_busy_rounded, 'Renew')
        : switch (s) {
            VerificationStatus.approved => (AppColors.green, Icons.verified_rounded, 'Verified'),
            VerificationStatus.pending => (AppColors.orange, Icons.schedule_rounded, 'In review'),
            VerificationStatus.rejected => (
              AppColors.red,
              Icons.error_rounded,
              'Rejected — resubmit',
            ),
            VerificationStatus.none => (
              Colors.grey,
              Icons.radio_button_unchecked_rounded,
              'Not started',
            ),
          };
    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(title),
      subtitle: Text(
        s == VerificationStatus.rejected && note != null ? 'Reviewer: $note' : subtitle,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(color: color, fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
          if (onTap != null && (s != VerificationStatus.approved || allowApproved))
            const Icon(Icons.chevron_right_rounded),
        ],
      ),
      onTap:
          (onTap != null &&
              (s != VerificationStatus.approved || allowApproved) &&
              s != VerificationStatus.pending)
          ? onTap
          : null,
    );
  }
}
