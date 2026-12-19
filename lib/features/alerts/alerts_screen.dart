import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/apple.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/states.dart';
import '../../models/extras.dart';
import '../../models/ride.dart';
import '../../providers/feature_providers.dart';
import '../../providers/providers.dart';
import '../map/place_search_screen.dart';

const _dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String _time(int m) {
  final h = m ~/ 60, mm = m % 60;
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12:${mm.toString().padLeft(2, '0')} ${h < 12 ? 'AM' : 'PM'}';
}

String describeAlert(RideAlert a) {
  final days = a.days.isEmpty
      ? 'Any day'
      : (a.days.length == 5 && a.days.every((d) => d <= 5))
          ? 'Weekdays'
          : a.days.map((d) => _dayNames[d - 1]).join(', ');
  final time = a.afterMinutes != null && a.beforeMinutes != null
      ? '${_time(a.afterMinutes!)}–${_time(a.beforeMinutes!)}'
      : a.beforeMinutes != null
          ? 'before ${_time(a.beforeMinutes!)}'
          : a.afterMinutes != null
              ? 'after ${_time(a.afterMinutes!)}'
              : 'any time';
  return '$days · $time${a.womenOnly ? ' · women only' : ''}';
}

/// Saved searches. When a matching ride is posted you get a push.
class AlertsScreen extends ConsumerWidget {
  const AlertsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alerts = ref.watch(myAlertsProvider);
    final rides = ref.watch(openRidesProvider).value ?? const <Ride>[];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ride Alerts'),
        actions: [
          IconButton(
            tooltip: 'New alert',
            icon: const Icon(CupertinoIcons.add),
            onPressed: () => context.push('/alerts/new'),
          ),
        ],
      ),
      body: alerts.when(
        loading: () => const RowsSkeleton(count: 3),
        error: (e, _) => ErrorView(error: e),
        data: (list) {
          if (list.isEmpty) {
            return EmptyView(
              icon: CupertinoIcons.bell,
              title: 'No alerts yet',
              message: 'Save a search like "G-10 → NUST, weekdays before 8:30" and we\'ll notify you '
                  'the moment a matching ride is posted.',
              action: FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(200, 48)),
                onPressed: () => context.push('/alerts/new'),
                icon: const Icon(CupertinoIcons.bell_fill, size: 18),
                label: const Text('Create alert'),
              ),
            );
          }
          return ListView(
            children: [
              InsetGroup(
                footer: 'Alerts work even when CampusPool is closed.',
                children: [
                  for (final a in list)
                    Dismissible(
                      key: ValueKey(a.id),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        color: AppColors.red,
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        child: const Icon(CupertinoIcons.trash, color: Colors.white),
                      ),
                      onDismissed: (_) {
                        HapticFeedback.mediumImpact();
                        ref.read(socialRepoProvider).deleteAlert(a.id);
                      },
                      child: AppleRow(
                        icon: CupertinoIcons.bell_fill,
                        iconColor: a.active ? AppColors.red : AppColors.gray,
                        title: a.label,
                        subtitle: '${describeAlert(a)}'
                            '${() {
                          final n = rides.where(a.matches).length;
                          return n == 0 ? '' : '\n$n matching ride${n == 1 ? '' : 's'} now';
                        }()}',
                        onTap: () => context.push('/alerts/new', extra: a),
                        trailing: CupertinoSwitch(
                          value: a.active,
                          activeTrackColor: AppColors.green,
                          onChanged: (v) {
                            HapticFeedback.selectionClick();
                            ref.read(socialRepoProvider).setAlertActive(a.id, v);
                          },
                        ),
                      ),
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

/// Create or edit a ride alert.
class AlertEditorScreen extends ConsumerStatefulWidget {
  const AlertEditorScreen({super.key, this.alert});
  final RideAlert? alert;

  @override
  ConsumerState<AlertEditorScreen> createState() => _AlertEditorScreenState();
}

class _AlertEditorScreenState extends ConsumerState<AlertEditorScreen> {
  late Place? _from = widget.alert?.from;
  late Place? _to = widget.alert?.to;
  late double _radius = widget.alert?.fromRadiusKm ?? 3;
  late final Set<int> _days = {...(widget.alert?.days ?? const [1, 2, 3, 4, 5])};
  late int? _after = widget.alert?.afterMinutes ?? 6 * 60 + 30;
  late int? _before = widget.alert?.beforeMinutes ?? 8 * 60 + 30;
  late bool _women = widget.alert?.womenOnly ?? false;
  bool _busy = false;

  String get _label {
    String short(Place? p) {
      if (p == null) return 'Anywhere';
      final l = p.label;
      return l.contains(' · ') ? l.split(' · ').first : l;
    }

    return '${short(_from)} → ${short(_to)}';
  }

  Future<void> _pickTime(bool after) async {
    var value = (after ? _after : _before) ?? 8 * 60;
    await showCupertinoModalPopup<void>(
      context: context,
      builder: (ctx) => Container(
        height: 300,
        color: Theme.of(ctx).scaffoldBackgroundColor,
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Row(
                children: [
                  CupertinoButton(
                    child: const Text('Any time'),
                    onPressed: () {
                      setState(() => after ? _after = null : _before = null);
                      Navigator.pop(ctx);
                    },
                  ),
                  const Spacer(),
                  CupertinoButton(
                    child: const Text('Done', style: TextStyle(fontWeight: FontWeight.w600)),
                    onPressed: () {
                      setState(() => after ? _after = value : _before = value);
                      Navigator.pop(ctx);
                    },
                  ),
                ],
              ),
              Expanded(
                child: CupertinoDatePicker(
                  mode: CupertinoDatePickerMode.time,
                  minuteInterval: 15,
                  initialDateTime: DateTime(2026, 1, 1, value ~/ 60, (value % 60) ~/ 15 * 15),
                  onDateTimeChanged: (d) {
                    HapticFeedback.selectionClick();
                    value = d.hour * 60 + d.minute;
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _save() async {
    final uid = ref.read(authUserProvider).value?.uid;
    if (uid == null) return;
    if (_from == null && _to == null) {
      showSnack(context, 'Choose at least a pickup area or a destination.');
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(socialRepoProvider).saveAlert(RideAlert(
            id: widget.alert?.id ?? '',
            uid: uid,
            label: _label,
            from: _from,
            to: _to,
            fromRadiusKm: _radius,
            toRadiusKm: 3,
            days: _days.toList()..sort(),
            afterMinutes: _after,
            beforeMinutes: _before,
            womenOnly: _women,
            active: widget.alert?.active ?? true,
          ));
      HapticFeedback.mediumImpact();
      if (!mounted) return;
      Navigator.pop(context);
      showSnack(context, 'Alert saved. We\'ll notify you when a matching ride is posted.');
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(profileProvider).value;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.alert == null ? 'New Alert' : 'Edit Alert'),
        leadingWidth: 84,
        leading: TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        actions: [
          TextButton(
            onPressed: _busy ? null : _save,
            child: const Text('Save', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
      body: ListView(
        children: [
          InsetGroup(
            header: 'Route',
            children: [
              AppleRow(
                icon: Icons.trip_origin_rounded,
                iconColor: AppColors.green,
                title: _from?.label ?? 'Pickup area',
                subtitle: _from == null ? 'Any pickup' : 'Within ${_radius.toStringAsFixed(0)} km',
                onTap: () async {
                  final p = await PlaceSearchScreen.pick(context, title: 'Pickup area', showCampuses: false);
                  if (p != null) setState(() => _from = p);
                },
              ),
              AppleRow(
                icon: Icons.school_rounded,
                iconColor: AppColors.indigo,
                title: _to?.label ?? 'Destination',
                subtitle: _to == null ? 'Any destination' : 'Campus or place',
                onTap: () async {
                  final p = await PlaceSearchScreen.pick(context, title: 'Destination');
                  if (p != null) setState(() => _to = p);
                },
              ),
              AppleRow(
                icon: Icons.radar_rounded,
                iconColor: AppColors.teal,
                title: 'Pickup radius',
                chevron: false,
                trailing: CupertinoSlidingSegmentedControl<double>(
                  groupValue: _radius,
                  children: {1.0: const Text("1 km"), 3.0: const Text("3 km"), 5.0: const Text("5 km")},
                  onValueChanged: (v) => setState(() => _radius = v ?? 3),
                ),
              ),
            ],
          ),
          InsetGroup(
            header: 'Days',
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var d = 1; d <= 7; d++)
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _days.contains(d) ? _days.remove(d) : _days.add(d));
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          width: 40,
                          height: 40,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _days.contains(d) ? context.tint : context.fill,
                          ),
                          child: Text(_dayNames[d - 1].substring(0, 1),
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: _days.contains(d) ? Colors.white : null,
                              )),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          InsetGroup(
            header: 'Departure time',
            children: [
              AppleRow(
                icon: CupertinoIcons.sunrise_fill,
                iconColor: AppColors.orange,
                title: 'Earliest',
                value: _after == null ? 'Any' : _time(_after!),
                onTap: () => _pickTime(true),
              ),
              AppleRow(
                icon: CupertinoIcons.clock_fill,
                iconColor: AppColors.blue,
                title: 'Latest',
                value: _before == null ? 'Any' : _time(_before!),
                onTap: () => _pickTime(false),
              ),
            ],
          ),
          if (me?.isFemale ?? false)
            InsetGroup(
              children: [
                AppleRow(
                  icon: Icons.woman_rounded,
                  iconColor: AppColors.pink,
                  title: 'Women-only rides',
                  chevron: false,
                  trailing: CupertinoSwitch(
                    value: _women,
                    activeTrackColor: AppColors.green,
                    onChanged: (v) => setState(() => _women = v),
                  ),
                ),
              ],
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton(
              onPressed: _busy ? null : _save,
              child: Text(widget.alert == null ? 'Create alert' : 'Save changes'),
            ),
          ),
        ],
      ),
    );
  }
}
