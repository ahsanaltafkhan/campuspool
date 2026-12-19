import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/states.dart';
import '../../models/extras.dart';
import '../../models/ride.dart';
import '../../providers/feature_providers.dart';
import '../../providers/providers.dart';

/// iMessage-style chat between a rider and the driver for one booking.
/// Phone numbers never need to be exchanged (masked contact).
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.rideId, required this.riderId});
  final String rideId;
  final String riderId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  bool _sending = false;

  static final _phone = RegExp(r'(\+?92|0)\s*3\d{2}[\s-]?\d{7}|\b\d{10,}\b');

  @override
  void dispose() {
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send(Ride ride, String text) async {
    final t = text.trim();
    if (t.isEmpty || _sending) return;
    final me = ref.read(profileProvider).value;
    if (me == null) return;
    if (_phone.hasMatch(t)) {
      final go = await showCupertinoDialog<bool>(
        context: context,
        builder: (c) => CupertinoAlertDialog(
          title: const Text('Share a phone number?'),
          content: const Text(
              'You don\'t need to — chat here keeps your number private. Send anyway?'),
          actions: [
            CupertinoDialogAction(
                isDefaultAction: true, onPressed: () => Navigator.pop(c, false), child: const Text('Edit')),
            CupertinoDialogAction(onPressed: () => Navigator.pop(c, true), child: const Text('Send')),
          ],
        ),
      );
      if (go != true) return;
    }
    setState(() => _sending = true);
    HapticFeedback.lightImpact();
    final toUid = me.uid == ride.driverId ? widget.riderId : ride.driverId;
    try {
      _text.clear();
      await ref.read(socialRepoProvider).sendMessage(
            rideId: ride.id,
            riderId: widget.riderId,
            fromUid: me.uid,
            toUid: toUid,
            fromName: me.firstName,
            text: t,
          );
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ride = ref.watch(rideProvider(widget.rideId)).value;
    final me = ref.watch(profileProvider).value;
    final msgs = ref.watch(messagesProvider((widget.rideId, widget.riderId)));
    final isDriver = ride != null && me != null && ride.driverId == me.uid;
    // Riders may only read their own booking; drivers read the ride's list.
    final Booking? booking = isDriver
        ? ref.watch(rideBookingsProvider(widget.rideId)).value
            ?.where((b) => b.riderId == widget.riderId)
            .firstOrNull
        : ref.watch(myBookingProvider(widget.rideId)).value;
    final other = ride == null
        ? 'Chat'
        : isDriver
            ? (booking?.riderName ?? 'Rider')
            : ride.driverName;
    final open = booking == null ||
        booking.status == BookingStatus.requested ||
        booking.status == BookingStatus.accepted ||
        booking.status == BookingStatus.boarded;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: context.tint.withValues(alpha: 0.15),
              child: Text(other.isEmpty ? '?' : other[0],
                  style: TextStyle(fontSize: 13, color: context.tint, fontWeight: FontWeight.w700)),
            ),
            Text(other, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          ],
        ),
        toolbarHeight: 64,
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Text(
              ride == null
                  ? ''
                  : '🔒 Numbers stay private · ${ride.origin.label} → ${ride.destination.label} · ${formatDeparture(ride.departureAt)}',
              textAlign: TextAlign.center,
              style: TextStyle(color: context.secondaryLabel, fontSize: 12).tabularFigures,
            ),
          ),
          Expanded(
            child: msgs.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorView(error: e),
              data: (list) {
                if (list.isEmpty) {
                  return EmptyView(
                    icon: CupertinoIcons.chat_bubble_2,
                    title: 'Say hello 👋',
                    message: 'Agree on the exact pickup spot. Your phone number stays private.',
                  );
                }
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (_scroll.hasClients) {
                    _scroll.animateTo(_scroll.position.maxScrollExtent,
                        duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
                  }
                });
                return ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  itemCount: list.length,
                  itemBuilder: (context, i) {
                    final m = list[i];
                    final mine = m.fromUid == me?.uid;
                    final prev = i > 0 ? list[i - 1] : null;
                    final showTime = prev == null ||
                        (m.createdAt != null &&
                            prev.createdAt != null &&
                            m.createdAt!.difference(prev.createdAt!).inMinutes > 10);
                    return Column(
                      children: [
                        if (showTime && m.createdAt != null)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(formatDeparture(m.createdAt!),
                                style: TextStyle(color: context.secondaryLabel, fontSize: 11.5)),
                          ),
                        _Bubble(message: m, mine: mine),
                      ],
                    );
                  },
                );
              },
            ),
          ),
          if (ride != null && open) ...[
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final q in quickReplies)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ActionChip(
                        label: Text(q),
                        onPressed: () => _send(ride, q),
                      ),
                    ),
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 8, 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: CupertinoTextField(
                        controller: _text,
                        placeholder: 'Message',
                        minLines: 1,
                        maxLines: 5,
                        maxLength: 500,
                        textCapitalization: TextCapitalization.sentences,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                        style: TextStyle(color: context.isDark ? Colors.white : Colors.black, fontSize: 17),
                        decoration: BoxDecoration(
                          color: context.cardColor,
                          border: Border.all(color: context.separator),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        onSubmitted: (v) => _send(ride, v),
                      ),
                    ),
                    const SizedBox(width: 6),
                    ValueListenableBuilder(
                      valueListenable: _text,
                      builder: (_, v, _) => AnimatedScale(
                        scale: v.text.trim().isEmpty ? 0.8 : 1,
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOutBack,
                        child: IconButton.filled(
                          tooltip: 'Send',
                          style: IconButton.styleFrom(backgroundColor: context.tint),
                          onPressed: v.text.trim().isEmpty ? null : () => _send(ride, _text.text),
                          icon: const Icon(CupertinoIcons.arrow_up, color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ] else if (ride != null)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text('This chat is closed because the booking ended.',
                    style: TextStyle(color: context.secondaryLabel)),
              ),
            ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, required this.mine});
  final ChatMessage message;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final bg = mine ? context.tint : (context.isDark ? const Color(0xFF26252A) : const Color(0xFFE9E9EB));
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.85, end: 1),
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutBack,
        builder: (_, s, child) => Transform.scale(
          scale: s,
          alignment: mine ? Alignment.bottomRight : Alignment.bottomLeft,
          child: child,
        ),
        child: Container(
          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.75),
          margin: const EdgeInsets.symmetric(vertical: 2),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(mine ? 18 : 5),
              bottomRight: Radius.circular(mine ? 5 : 18),
            ),
          ),
          child: Text(
            message.text,
            style: TextStyle(
              fontSize: 17,
              letterSpacing: -0.3,
              color: mine ? Colors.white : (context.isDark ? Colors.white : Colors.black),
            ),
          ),
        ),
      ),
    );
  }
}
