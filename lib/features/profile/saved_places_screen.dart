import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/apple.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/states.dart';
import '../../models/extras.dart';
import '../../providers/feature_providers.dart';
import '../../providers/providers.dart';
import '../map/place_search_screen.dart';

/// Home, Campus, Hostel (+ custom) — one tap in every place picker.
/// Stored in the owner-only private document.
class SavedPlacesScreen extends ConsumerWidget {
  const SavedPlacesScreen({super.key});

  Future<void> _set(BuildContext context, WidgetRef ref, List<SavedPlace> current, PlaceKind kind,
      {SavedPlace? editing}) async {
    final uid = ref.read(authUserProvider).value?.uid;
    if (uid == null) return;
    final p = await PlaceSearchScreen.pick(context,
        title: kind == PlaceKind.other ? 'Add a place' : 'Set ${kind.label}',
        showCampuses: kind != PlaceKind.home);
    if (p == null || !context.mounted) return;
    String? name;
    if (kind == PlaceKind.other) {
      final ctrl = TextEditingController(text: editing?.name ?? '');
      name = await showCupertinoDialog<String>(
        context: context,
        builder: (c) => CupertinoAlertDialog(
          title: const Text('Name this place'),
          content: Padding(
            padding: const EdgeInsets.only(top: 10),
            child: CupertinoTextField(controller: ctrl, placeholder: 'e.g. Gym, Work', autofocus: true),
          ),
          actions: [
            CupertinoDialogAction(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
            CupertinoDialogAction(
              isDefaultAction: true,
              onPressed: () => Navigator.pop(c, ctrl.text.trim().isEmpty ? 'Favourite' : ctrl.text.trim()),
              child: const Text('Save'),
            ),
          ],
        ),
      );
      if (name == null) return;
    }
    final next = [
      for (final s in current)
        if (!(identical(s, editing) || (kind != PlaceKind.other && s.kind == kind))) s,
      SavedPlace(kind: kind, place: p, name: name),
    ];
    try {
      await ref.read(socialRepoProvider).savePlaces(uid, next);
      HapticFeedback.mediumImpact();
    } catch (e) {
      if (context.mounted) showSnack(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final places = ref.watch(savedPlacesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Saved Places')),
      body: places.when(
        loading: () => const RowsSkeleton(count: 3),
        error: (e, _) => ErrorView(error: e),
        data: (list) {
          SavedPlace? find(PlaceKind k) {
            for (final s in list) {
              if (s.kind == k) return s;
            }
            return null;
          }

          final others = list.where((s) => s.kind == PlaceKind.other).toList();
          Widget row(PlaceKind k, IconData icon, Color color) {
            final s = find(k);
            return AppleRow(
              icon: icon,
              iconColor: color,
              title: k.label,
              subtitle: s?.place.label ?? 'Add',
              onTap: () => _set(context, ref, list, k),
            );
          }

          return ListView(
            children: [
              InsetGroup(
                footer: 'Saved places appear first whenever you choose a pickup, destination or alert. '
                    'Only you can see them.',
                children: [
                  row(PlaceKind.home, CupertinoIcons.house_fill, AppColors.blue),
                  row(PlaceKind.campus, Icons.school_rounded, AppColors.indigo),
                  row(PlaceKind.hostel, CupertinoIcons.building_2_fill, AppColors.orange),
                ],
              ),
              InsetGroup(
                header: 'Favourites',
                children: [
                  for (final s in others)
                    Dismissible(
                      key: ValueKey('${s.name}-${s.place.lat}'),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        color: AppColors.red,
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        child: const Icon(CupertinoIcons.trash, color: Colors.white),
                      ),
                      onDismissed: (_) {
                        final uid = ref.read(authUserProvider).value?.uid;
                        if (uid == null) return;
                        ref.read(socialRepoProvider).savePlaces(uid, [
                          for (final x in list)
                            if (!identical(x, s)) x,
                        ]);
                      },
                      child: AppleRow(
                        icon: CupertinoIcons.star_fill,
                        iconColor: AppColors.yellow,
                        title: s.title,
                        subtitle: s.place.label,
                        onTap: () => _set(context, ref, list, PlaceKind.other, editing: s),
                      ),
                    ),
                  AppleRow(
                    icon: CupertinoIcons.add,
                    iconColor: AppColors.green,
                    title: 'Add a place',
                    onTap: () => _set(context, ref, list, PlaceKind.other),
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
