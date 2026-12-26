import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/apple.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/verification_badges.dart';
import '../../models/app_user.dart';
import '../../models/verification.dart';
import '../../providers/providers.dart';

/// What another student can see about you before accepting/booking:
/// name, institute, granular verification badges, rating, reliability tags,
/// vehicle (make/model only — the plate is shown after confirmation).
/// Never email, registration numbers or IDs.
class PublicProfileScreen extends ConsumerWidget {
  const PublicProfileScreen({super.key, required this.uid});
  final String uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(userByIdProvider(uid));
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: user.when(
        loading: () => const RowsSkeleton(count: 4),
        error: (e, _) => ErrorView(error: e),
        data: (u) => u == null
            ? const EmptyView(icon: CupertinoIcons.person_crop_circle_badge_xmark, title: 'Profile not found')
            : _Body(user: u),
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.user});
  final AppUser user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final institutes = ref.watch(institutesProvider).value ?? const [];
    final inst = lookupInstitute(institutes, user.instituteId);
    final rating = ref.watch(ratingSummaryProvider(user.uid)).value;
    final me = ref.watch(authUserProvider).value?.uid;
    final verified = VerificationLayer.values.where(user.approved).length;
    final tags = (rating?.tagCounts.entries.toList() ?? [])..sort((a, b) => b.value.compareTo(a.value));
    final positive = tags.where((e) => e.key != 'Late' && e.key != 'No-show').toList();
    final negative = tags.where((e) => e.key == 'Late' || e.key == 'No-show').toList();

    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        const SizedBox(height: 8),
        Center(
          child: Hero(
            tag: 'avatar-${user.uid}',
            child: CircleAvatar(
              radius: 46,
              backgroundColor: context.tint.withValues(alpha: 0.15),
              child: Text(user.displayName.isEmpty ? '?' : user.displayName[0],
                  style: TextStyle(fontSize: 40, color: context.tint, fontWeight: FontWeight.w700)),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(user.displayName, textAlign: TextAlign.center, style: context.text.headlineMedium),
        Text(
          [inst?.name, user.department].whereType<String>().join(' · '),
          textAlign: TextAlign.center,
          style: TextStyle(color: context.secondaryLabel),
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              _Stat(
                value: rating == null || rating.count == 0 ? '—' : rating.average.toStringAsFixed(1),
                label: rating == null || rating.count == 0
                    ? 'No ratings'
                    : '★ ${rating.count} rating${rating.count == 1 ? '' : 's'}',
              ),
              const SizedBox(width: 10),
              _Stat(value: '$verified/5', label: 'Checks passed'),
              const SizedBox(width: 10),
              _Stat(
                value: user.createdAt == null ? '—' : DateFormat('MMM yy').format(user.createdAt!),
                label: 'Member since',
              ),
            ],
          ),
        ),
        InsetGroup(
          header: 'Verification',
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: VerificationBadges.forUser(user),
            ),
          ],
        ),
        if (positive.isNotEmpty || negative.isNotEmpty)
          InsetGroup(
            header: 'What riders and drivers say',
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final e in positive) Pill('${e.key} · ${e.value}', color: AppColors.green),
                    for (final e in negative) Pill('${e.key} · ${e.value}', color: AppColors.red),
                  ],
                ),
              ),
            ],
          ),
        if (user.vehicle != null)
          InsetGroup(
            header: 'Vehicle',
            footer: 'The plate number is shown to riders once their seat is confirmed.',
            children: [
              AppleRow(
                icon: CupertinoIcons.car_detailed,
                title: user.vehicle!.title,
                value: '${user.vehicle!.seats} seats',
              ),
            ],
          ),
        if (me != null && me != user.uid)
          InsetGroup(
            children: [
              AppleRow(
                icon: CupertinoIcons.flag_fill,
                iconColor: AppColors.red,
                title: 'Report a concern',
                subtitle: 'Confidential — only CampusPool reviewers see it',
                onTap: () => context.push('/report?about=${user.uid}'),
              ),
              _BlockRow(user: user, myUid: me),
            ],
          ),
      ],
    );
  }
}

class _BlockRow extends ConsumerWidget {
  const _BlockRow({required this.user, required this.myUid});
  final AppUser user;
  final String myUid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final blocked = ref.watch(blocksProvider).value?.containsKey(user.uid) ?? false;
    final name = user.firstName;
    return AppleRow(
      icon: CupertinoIcons.hand_raised_fill,
      iconColor: AppColors.gray,
      title: blocked ? 'Unblock $name' : 'Block $name',
      destructive: !blocked,
      chevron: false,
      onTap: () async {
        final repo = ref.read(userRepoProvider);
        try {
          if (blocked) {
            await repo.unblock(myUid, user.uid);
            return;
          }
          final yes = await showActionSheet<bool>(
            context,
            title: 'Block $name?',
            message: 'You won\'t see each other\'s rides in search or be able to book or message each '
                'other. $name isn\'t told. A booking you already share is not cancelled.',
            actions: {true: 'Block'},
            destructive: true,
          );
          if (yes != true) return;
          await repo.block(myUid, user.uid, user.displayName);
          if (context.mounted) showSnack(context, '$name is blocked');
        } catch (e) {
          if (context.mounted) showSnack(context, friendlyError(e), error: true);
        }
      },
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(color: context.cardColor, borderRadius: BorderRadius.circular(14)),
          child: Column(
            children: [
              Text(value, style: context.text.titleLarge.tabularFigures),
              const SizedBox(height: 2),
              Text(label,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: context.secondaryLabel, fontSize: 12)),
            ],
          ),
        ),
      );
}
