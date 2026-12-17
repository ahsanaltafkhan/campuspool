import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/states.dart';
import '../../providers/providers.dart';

class SuspendedScreen extends ConsumerWidget {
  const SuspendedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reason = ref.watch(profileProvider).value?.suspendedReason;
    return Scaffold(
      body: SafeArea(
        child: EmptyView(
          icon: Icons.block_rounded,
          title: 'Account suspended',
          message: 'Your CampusPool account is suspended pending review.'
              '${reason == null ? '' : '\nReason: $reason'}\n'
              'Contact your campus CampusPool admin if you think this is a mistake.',
          action: OutlinedButton(
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.red),
            onPressed: () => ref.read(authServiceProvider).signOut(),
            child: const Text('Sign out'),
          ),
        ),
      ),
    );
  }
}
