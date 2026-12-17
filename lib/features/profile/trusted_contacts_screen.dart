import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/states.dart';
import '../../models/app_user.dart';
import '../../providers/providers.dart';

/// Up to 5 trusted contacts who receive SOS messages. Stored in the
/// owner-only private profile document.
class TrustedContactsScreen extends ConsumerWidget {
  const TrustedContactsScreen({super.key});

  Future<void> _add(BuildContext context, WidgetRef ref, List<TrustedContact> current) async {
    final name = TextEditingController();
    final phone = TextEditingController(text: '+92');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Add trusted contact'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Name')),
            const SizedBox(height: 10),
            TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Mobile number'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Add')),
        ],
      ),
    );
    if (ok != true) return;
    final p = phone.text.replaceAll(RegExp(r'[^\d+]'), '');
    if (name.text.trim().isEmpty || p.length < 10) {
      if (context.mounted) showSnack(context, 'Enter a name and a valid mobile number.');
      return;
    }
    final uid = ref.read(authUserProvider).value!.uid;
    await ref.read(userRepoProvider).saveTrustedContacts(
        uid, [...current, TrustedContact(name: name.text.trim(), phone: p)]);
    HapticFeedback.lightImpact();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final contacts = ref.watch(trustedContactsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Trusted contacts')),
      body: AsyncView<List<TrustedContact>>(
        value: contacts,
        data: (list) => ListView(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Text(
                'When you slide SOS during a ride, these people get your live location, '
                'route, vehicle and plate by SMS. Only you can see this list.',
                style: TextStyle(color: context.secondaryLabel),
              ),
            ),
            GroupedSection(
              footer: list.isEmpty ? null : 'Swipe left to remove.',
              children: [
                if (list.isEmpty)
                  const ListTile(title: Text('No trusted contacts yet')),
                for (var i = 0; i < list.length; i++)
                  Dismissible(
                    key: ValueKey('${list[i].phone}$i'),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      color: AppColors.red,
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 20),
                      child: const Icon(Icons.delete_rounded, color: Colors.white),
                    ),
                    onDismissed: (_) {
                      HapticFeedback.mediumImpact();
                      final uid = ref.read(authUserProvider).value!.uid;
                      ref.read(userRepoProvider)
                          .saveTrustedContacts(uid, [...list]..removeAt(i));
                    },
                    child: ListTile(
                      leading: const Icon(Icons.person_rounded),
                      title: Text(list[i].name),
                      subtitle: Text(list[i].phone, style: const TextStyle().tabularFigures),
                    ),
                  ),
              ],
            ),
            if (list.length < 5)
              Padding(
                padding: const EdgeInsets.all(16),
                child: OutlinedButton.icon(
                  onPressed: () => _add(context, ref, list),
                  icon: const Icon(Icons.person_add_alt_1_rounded),
                  label: const Text('Add contact'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
