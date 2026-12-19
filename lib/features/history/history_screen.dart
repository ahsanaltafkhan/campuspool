import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/apple.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/states.dart';
import '../../providers/feature_providers.dart';

/// Past rides with the fare split, a monthly total spent/earned and an
/// estimated saving versus riding solo.
class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(tripHistoryProvider);
    return LargeTitlePage(
      title: 'History',
      slivers: [
        ...history.when(
          loading: () => [const SliverToBoxAdapter(child: RowsSkeleton())],
          error: (e, _) => [SliverFillRemaining(child: ErrorView(error: e))],
          data: (trips) {
            if (trips.isEmpty) {
              return [
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyView(
                    icon: CupertinoIcons.doc_text,
                    title: 'No trips yet',
                    message: 'Completed rides appear here with receipts and your monthly savings.',
                  ),
                ),
              ];
            }
            final byMonth = <DateTime, List<TripRecord>>{};
            for (final t in trips) {
              (byMonth[DateTime(t.when.year, t.when.month)] ??= []).add(t);
            }
            final months = byMonth.keys.toList()..sort((a, b) => b.compareTo(a));
            final now = DateTime.now();
            final thisMonth = byMonth[DateTime(now.year, now.month)] ?? const <TripRecord>[];
            return [
              SliverToBoxAdapter(child: _MonthSummary(trips: thisMonth)),
              for (final m in months)
                SliverToBoxAdapter(
                  child: InsetGroup(
                    header: DateFormat('MMMM yyyy').format(m),
                    footer: _footer(byMonth[m]!),
                    children: [
                      for (final t in byMonth[m]!) _TripRow(trip: t),
                    ],
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 100)),
            ];
          },
        ),
      ],
    );
  }

  static String _footer(List<TripRecord> trips) {
    final spent = trips.where((t) => !t.asDriver).fold<int>(0, (s, t) => s + t.total);
    final earned = trips.where((t) => t.asDriver).fold<int>(0, (s, t) => s + t.total);
    return [
      if (spent > 0) 'Spent ${formatPkr(spent)}',
      if (earned > 0) 'Fuel shared ${formatPkr(earned)}',
    ].join(' · ');
  }
}

class _MonthSummary extends StatelessWidget {
  const _MonthSummary({required this.trips});
  final List<TripRecord> trips;

  @override
  Widget build(BuildContext context) {
    final rider = trips.where((t) => !t.asDriver);
    final spent = rider.fold<int>(0, (s, t) => s + t.total);
    final saved = rider.fold<int>(0, (s, t) => s + t.savedVsSolo);
    final earned = trips.where((t) => t.asDriver).fold<int>(0, (s, t) => s + t.total);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.blue, AppColors.indigo],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('THIS MONTH',
                style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.8),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6)),
            const SizedBox(height: 8),
            Row(
              children: [
                _Figure(label: 'Spent', value: formatPkr(spent)),
                _Figure(label: 'Saved vs solo', value: formatPkr(saved)),
                _Figure(label: 'Trips', value: '${trips.length}'),
              ],
            ),
            if (earned > 0) ...[
              const SizedBox(height: 8),
              Text('You also shared ${formatPkr(earned)} of fuel costs as a driver.',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 13)),
            ],
            const SizedBox(height: 6),
            Text('Saving is estimated against a solo ride-hailing trip (Rs 150 + Rs 55/km).',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 11)),
          ],
        ),
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.6, end: 1),
              duration: const Duration(milliseconds: 500),
              curve: Curves.easeOutBack,
              builder: (_, s, c) => Transform.scale(scale: s, alignment: Alignment.centerLeft, child: c),
              child: Text(value,
                  style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700)
                      .tabularFigures),
            ),
            Text(label, style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12.5)),
          ],
        ),
      );
}

class _TripRow extends StatelessWidget {
  const _TripRow({required this.trip});
  final TripRecord trip;

  @override
  Widget build(BuildContext context) => AppleRow(
        icon: trip.asDriver ? Icons.directions_car_filled_rounded : CupertinoIcons.car_detailed,
        iconColor: trip.asDriver ? AppColors.indigo : AppColors.blue,
        title: '${trip.from} → ${trip.to}',
        subtitle: '${DateFormat('EEE d MMM · h:mm a').format(trip.when)} · '
            '${trip.asDriver ? '${trip.riders} rider${trip.riders == 1 ? '' : 's'}' : '${trip.seats} seat${trip.seats == 1 ? '' : 's'}'}',
        value: '${trip.asDriver ? '+' : ''}${formatPkr(trip.total)}',
        onTap: () => _showReceipt(context, trip),
      );
}

void _showReceipt(BuildContext context, TripRecord t) {
  HapticFeedback.selectionClick();
  final lines = <(String, String)>[
    ('Route', '${t.from} → ${t.to}'),
    ('Date', DateFormat('EEE d MMM yyyy, h:mm a').format(t.when)),
    if (t.meters != null) ('Distance', formatDistance(t.meters!.toDouble())),
    (t.asDriver ? 'Riders' : 'Seats', '${t.seats}'),
    ('Fuel split per seat', formatPkr(t.perSeat)),
    (t.asDriver ? 'Collected' : 'Total paid', formatPkr(t.total)),
    if (!t.asDriver && t.savedVsSolo > 0) ('Estimated saving vs solo', formatPkr(t.savedVsSolo)),
  ];
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(CupertinoIcons.checkmark_seal_fill, color: AppColors.green, size: 44),
            const SizedBox(height: 6),
            Text('Receipt', textAlign: TextAlign.center, style: ctx.text.headlineSmall),
            Text('CampusPool fuel split · ride ${t.rideId.substring(0, t.rideId.length.clamp(0, 6)).toUpperCase()}',
                textAlign: TextAlign.center,
                style: TextStyle(color: ctx.secondaryLabel, fontSize: 13)),
            const SizedBox(height: 12),
            InsetGroup(
              margin: EdgeInsets.zero,
              children: [
                for (final (k, v) in lines) AppleRow(title: k, trailing: Flexible(child: Text(v, textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w600).tabularFigures))),
              ],
            ),
            const SizedBox(height: 8),
            Text('Paid directly between students (cash, JazzCash or Easypaisa). CampusPool takes no commission.',
                textAlign: TextAlign.center,
                style: TextStyle(color: ctx.secondaryLabel, fontSize: 12)),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(CupertinoIcons.share),
              label: const Text('Share receipt'),
              onPressed: () => SharePlus.instance.share(ShareParams(
                text: [
                  'CampusPool receipt',
                  for (final (k, v) in lines) '$k: $v',
                ].join('\n'),
              )),
            ),
          ],
        ),
      ),
    ),
  );
}
