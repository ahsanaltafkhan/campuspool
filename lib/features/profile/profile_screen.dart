import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/verification_badges.dart';
import '../../models/app_user.dart';
import '../../providers/providers.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);
    return SafeArea(
      child: AsyncView<AppUser?>(
        value: profile,
        data: (me) {
          if (me == null) return const LoadingView();
          final institutes = ref.watch(institutesProvider).value ?? const [];
          final inst = lookupInstitute(institutes, me.instituteId);
          final rating = ref.watch(ratingSummaryProvider(me.uid)).value;
          return ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Text('Profile', style: context.text.headlineMedium),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 28,
                              backgroundColor: AppColors.blue.withValues(alpha: 0.15),
                              child: Text(me.displayName[0],
                                  style: const TextStyle(
                                      fontSize: 24,
                                      color: AppColors.blue,
                                      fontWeight: FontWeight.w700)),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(me.displayName, style: context.text.titleLarge),
                                  Text(
                                    [inst?.shortName, me.department]
                                        .whereType<String>()
                                        .join(' · '),
                                    style: TextStyle(color: context.secondaryLabel),
                                  ),
                                  if (rating != null && rating.count > 0)
                                    Text(
                                      '★ ${rating.average.toStringAsFixed(1)} · ${rating.count} rating${rating.count == 1 ? '' : 's'}',
                                      style: const TextStyle(fontWeight: FontWeight.w600)
                                          .tabularFigures,
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        VerificationBadges.forUser(me),
                        const SizedBox(height: 10),
                        Text(
                          me.canDrive
                              ? 'You can book seats and offer rides.'
                              : me.canBook
                                  ? 'You can book seats.${me.wantsToDrive ? ' Driver layers pending.' : ''}'
                                  : 'Complete verification to start booking.',
                          style: TextStyle(color: context.secondaryLabel),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              GroupedSection(
                children: [
                  ListTile(
                    leading: const Icon(Icons.verified_user_outlined),
                    title: const Text('Verification'),
                    subtitle: const Text('Institute, ID, selfie, licence, vehicle'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.push('/verification'),
                  ),
                  const Divider(height: 1, indent: 56),
                  ListTile(
                    leading: const Icon(Icons.shield_outlined),
                    title: const Text('Trusted contacts'),
                    subtitle: const Text('Receive your SOS with live location'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.push('/contacts'),
                  ),
                  const Divider(height: 1, indent: 56),
                  ListTile(
                    leading: const Icon(Icons.flag_outlined),
                    title: const Text('Report a concern'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.push('/report'),
                  ),
                ],
              ),
              if (me.vehicle != null)
                GroupedSection(
                  title: 'Vehicle',
                  children: [
                    ListTile(
                      leading: const Icon(Icons.directions_car_rounded),
                      title: Text(me.vehicle!.title),
                      subtitle: Text('Plate ${me.vehicle!.plate} · ${me.vehicle!.seats} seats'),
                    ),
                  ],
                ),
              GroupedSection(
                footer: 'Signed in as ${ref.watch(authUserProvider).value?.email ?? ''}',
                children: [
                  ListTile(
                    leading: const Icon(Icons.logout_rounded, color: AppColors.red),
                    title: const Text('Sign out', style: TextStyle(color: AppColors.red)),
                    onTap: () async {
                      ref.read(homeTabProvider.notifier).select(0);
                      await ref.read(authServiceProvider).signOut();
                    },
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
