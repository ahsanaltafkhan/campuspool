import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/apple.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/verification_badges.dart';
import '../../models/app_user.dart';
import '../../models/verification.dart';
import '../../providers/feature_providers.dart';
import '../../providers/providers.dart';
import '../../services/settings_service.dart';
import '../seats/seat_dots.dart';

/// Verification progress: (done, total) over the layers this user needs.
(int, int) verificationProgress(AppUser me) {
  final layers = [
    ...VerificationLayer.riderLayers,
    if (me.wantsToDrive || me.vehicle != null) ...VerificationLayer.driverLayers,
  ];
  return (layers.where(me.approved).length, layers.length);
}

/// "2 of 4 steps done" bar with a colour that fills as you progress.
class VerificationProgressBar extends StatelessWidget {
  const VerificationProgressBar({super.key, required this.me});
  final AppUser me;

  @override
  Widget build(BuildContext context) {
    final (done, total) = verificationProgress(me);
    final rejected = VerificationLayer.values
        .where((l) => me.status(l) == VerificationStatus.rejected)
        .toList();
    final complete = done == total;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(complete ? 'Fully verified' : '$done of $total steps done',
                style: const TextStyle(fontWeight: FontWeight.w600).tabularFigures),
            const Spacer(),
            if (complete) const Icon(CupertinoIcons.checkmark_seal_fill, color: AppColors.green, size: 18),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: total == 0 ? 0 : done / total),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => LinearProgressIndicator(
              value: v,
              minHeight: 7,
              backgroundColor: context.fill,
              color: complete ? AppColors.green : context.tint,
            ),
          ),
        ),
        for (final l in rejected)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(CupertinoIcons.exclamationmark_circle_fill, color: AppColors.red, size: 16),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${l.badge} rejected: ${me.notes[l.key] ?? 'please resubmit a clearer photo.'}',
                    style: const TextStyle(color: AppColors.red, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(profileProvider).value;
    if (me == null) return const RowsSkeleton();
    final institutes = ref.watch(institutesProvider).value ?? const [];
    final inst = lookupInstitute(institutes, me.instituteId);
    final rating = ref.watch(ratingSummaryProvider(me.uid)).value;
    final settings = ref.watch(settingsProvider);
    final alerts = ref.watch(myAlertsProvider).value?.where((a) => a.active).length ?? 0;
    final places = ref.watch(savedPlacesProvider).value?.length ?? 0;
    final contacts = ref.watch(trustedContactsProvider).value?.length ?? 0;
    final blocked = ref.watch(blocksProvider).value?.length ?? 0;
    final email = ref.watch(authUserProvider).value?.email ?? '';

    return LargeTitlePage(
      title: 'Profile',
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => context.push('/user/${me.uid}'),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Hero(
                            tag: 'avatar-${me.uid}',
                            child: CircleAvatar(
                              radius: 30,
                              backgroundColor: context.tint.withValues(alpha: 0.15),
                              child: Text(me.displayName.isEmpty ? '?' : me.displayName[0],
                                  style: TextStyle(
                                      fontSize: 26, color: context.tint, fontWeight: FontWeight.w700)),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(me.displayName, style: context.text.titleLarge),
                                Text(
                                  [inst?.shortName, me.department].whereType<String>().join(' · '),
                                  style: TextStyle(color: context.secondaryLabel),
                                ),
                                Text(
                                  rating != null && rating.count > 0
                                      ? '★ ${rating.average.toStringAsFixed(1)} · ${rating.count} rating${rating.count == 1 ? '' : 's'}'
                                      : 'See how others see you',
                                  style: TextStyle(color: context.tint, fontSize: 13).tabularFigures,
                                ),
                              ],
                            ),
                          ),
                          Icon(CupertinoIcons.chevron_forward, size: 17, color: context.tertiaryLabel),
                        ],
                      ),
                      const SizedBox(height: 14),
                      VerificationBadges.forUser(me),
                      const SizedBox(height: 14),
                      VerificationProgressBar(me: me),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: InsetGroup(
            children: [
              AppleRow(
                icon: CupertinoIcons.checkmark_shield_fill,
                iconColor: AppColors.green,
                title: 'Verification',
                value: '${verificationProgress(me).$1}/${verificationProgress(me).$2}',
                onTap: () => context.push('/verification'),
              ),
              AppleRow(
                icon: CupertinoIcons.star_fill,
                iconColor: AppColors.yellow,
                title: 'Saved Places',
                value: places == 0 ? null : '$places',
                onTap: () => context.push('/places'),
              ),
              AppleRow(
                icon: CupertinoIcons.bell_fill,
                iconColor: AppColors.red,
                title: 'Ride Alerts',
                value: alerts == 0 ? null : '$alerts on',
                onTap: () => context.push('/alerts'),
              ),
              AppleRow(
                icon: CupertinoIcons.doc_text_fill,
                iconColor: AppColors.gray,
                title: 'Trip History & Receipts',
                onTap: () => ref.read(homeTabProvider.notifier).select(2),
              ),
            ],
          ),
        ),
        SliverToBoxAdapter(
          child: InsetGroup(
            header: 'Safety',
            children: [
              AppleRow(
                icon: CupertinoIcons.person_2_fill,
                iconColor: AppColors.teal,
                title: 'Trusted Contacts',
                subtitle: 'Receive your SOS with live location',
                value: contacts == 0 ? null : '$contacts',
                onTap: () => context.push('/contacts'),
              ),
              AppleRow(
                icon: CupertinoIcons.flag_fill,
                iconColor: AppColors.orange,
                title: 'Report a Concern',
                onTap: () => context.push('/report'),
              ),
              AppleRow(
                icon: CupertinoIcons.hand_raised_fill,
                iconColor: AppColors.gray,
                title: 'Blocked People',
                value: blocked == 0 ? null : '$blocked',
                onTap: () => context.push('/blocked'),
              ),
            ],
          ),
        ),
        SliverToBoxAdapter(
          child: InsetGroup(
            header: 'Data',
            footer: 'Low Data Mode loads fewer map tiles, skips extra route downloads and sends '
                'live location less often — useful on mobile data.',
            children: [
              AppleRow(
                icon: CupertinoIcons.antenna_radiowaves_left_right,
                iconColor: AppColors.green,
                title: 'Low Data Mode',
                chevron: false,
                trailing: CupertinoSwitch(
                  value: settings.lowData,
                  activeTrackColor: AppColors.green,
                  onChanged: (v) {
                    HapticFeedback.selectionClick();
                    ref.read(settingsProvider.notifier).setLowData(v);
                  },
                ),
              ),
            ],
          ),
        ),
        if (me.vehicle != null)
          SliverToBoxAdapter(
            child: InsetGroup(
              header: 'Vehicle',
              children: [
                AppleRow(
                  icon: vehicleIcon(me.vehicle!.type),
                  title: me.vehicle!.title,
                  subtitle: 'Plate ${me.vehicle!.plate}',
                  value: '${me.vehicle!.seats} seat${me.vehicle!.seats == 1 ? '' : 's'}',
                ),
              ],
            ),
          ),
        SliverToBoxAdapter(
          child: InsetGroup(
            header: 'About',
            children: [
              AppleRow(
                icon: CupertinoIcons.lock_shield_fill,
                title: 'Privacy Policy',
                onTap: () => context.push('/legal/privacy'),
              ),
              AppleRow(
                icon: CupertinoIcons.doc_plaintext,
                iconColor: AppColors.gray,
                title: 'Terms of Use',
                onTap: () => context.push('/legal/terms'),
              ),
            ],
          ),
        ),
        SliverToBoxAdapter(
          child: InsetGroup(
            footer: 'Signed in as $email',
            children: [
              AppleRow(
                title: 'Sign Out',
                destructive: true,
                chevron: false,
                onTap: () async {
                  final yes = await showActionSheet<bool>(
                    context,
                    message: 'You\'ll need your password to sign back in.',
                    actions: {true: 'Sign Out'},
                    destructive: true,
                  );
                  if (yes != true) return;
                  ref.read(homeTabProvider.notifier).select(0);
                  await ref.read(authServiceProvider).signOut();
                },
              ),
              AppleRow(
                title: 'Delete Account',
                destructive: true,
                onTap: () => context.push('/delete-account'),
              ),
            ],
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 110)),
      ],
    );
  }
}
