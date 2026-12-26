import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/apple.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/states.dart';
import '../../providers/providers.dart';

class BlockedPeopleScreen extends ConsumerWidget {
  const BlockedPeopleScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = ref.watch(authUserProvider).value?.uid;
    return Scaffold(
      appBar: AppBar(title: const Text('Blocked people')),
      body: AsyncView<Map<String, String>>(
        value: ref.watch(blocksProvider),
        data: (blocked) => blocked.isEmpty
            ? const EmptyView(
                icon: CupertinoIcons.hand_raised,
                title: 'Nobody is blocked',
                message: 'Open someone\'s profile to block them. They aren\'t told.',
              )
            : ListView(
                padding: EdgeInsets.symmetric(horizontal: pagePadding(context, min: 0)),
                children: [
                  InsetGroup(
                    footer: 'Blocked people can\'t book your rides or message you, and you '
                        'won\'t see their rides.',
                    children: [
                      for (final e in blocked.entries)
                        AppleRow(
                          title: e.value,
                          trailing: CupertinoButton(
                            padding: EdgeInsets.zero,
                            onPressed: uid == null
                                ? null
                                : () => ref
                                    .read(userRepoProvider)
                                    .unblock(uid, e.key)
                                    .catchError((Object err) {
                                    if (context.mounted) {
                                      showSnack(context, friendlyError(err), error: true);
                                    }
                                  }),
                            child: const Text('Unblock'),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}
