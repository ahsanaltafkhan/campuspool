import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/states.dart';
import '../../models/app_user.dart';
import '../../models/ride.dart';
import '../../providers/providers.dart';

/// Runs the SOS flow: records the incident, then offers one-tap ways to
/// reach trusted contacts and Pakistani emergency services.
Future<void> runSos(BuildContext context, WidgetRef ref,
    {required AppUser me, required Ride ride}) async {
  HapticFeedback.heavyImpact();
  final safety = ref.read(safetyServiceProvider);
  final location = await ref.read(locationServiceProvider).currentLatLng();
  String message;
  try {
    message = await safety.triggerSos(me: me, ride: ride, location: location);
  } catch (e) {
    // Even if the incident write fails (offline), still let them share.
    message = safety.composeSosMessage(me: me, ride: ride, location: location);
  }
  final contacts = await ref.read(userRepoProvider).trustedContacts(me.uid);
  if (!context.mounted) return;

  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(Icons.sos_rounded, color: AppColors.red, size: 30),
                SizedBox(width: 10),
                Text('SOS activated',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'The CampusPool safety team has been alerted with your ride, vehicle and '
              '${location == null ? 'last known' : 'live'} location.',
              style: TextStyle(color: ctx.secondaryLabel),
            ),
            const SizedBox(height: 16),
            if (contacts.isNotEmpty)
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.red),
                icon: const Icon(Icons.sms_rounded),
                label: Text('Text ${contacts.length} trusted contact${contacts.length == 1 ? '' : 's'}'),
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  safety.smsContacts(contacts, message);
                },
              )
            else
              OutlinedButton.icon(
                icon: const Icon(Icons.person_add_alt_1_rounded),
                label: const Text('Add trusted contacts'),
                onPressed: () {
                  Navigator.pop(ctx);
                  context.push('/contacts');
                },
              ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.ios_share_rounded),
              label: const Text('Share location via WhatsApp / other apps'),
              onPressed: () => safety.shareAnywhere(message),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.local_police_rounded),
                    label: const Text('Police 15'),
                    onPressed: () {
                      HapticFeedback.mediumImpact();
                      safety.call('15');
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.local_hospital_rounded),
                    label: const Text('Rescue 1122'),
                    onPressed: () {
                      HapticFeedback.mediumImpact();
                      safety.call('1122');
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  if (context.mounted) showSnack(context, 'SOS recorded. Stay on the line with help if needed.');
}
