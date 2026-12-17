import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/states.dart';
import '../../providers/providers.dart';
import '../../services/safety_service.dart';

/// Confidential incident report — visible only to you and CampusPool admins.
class ReportIncidentScreen extends ConsumerStatefulWidget {
  const ReportIncidentScreen({super.key, this.rideId, this.aboutUid});
  final String? rideId;
  final String? aboutUid;

  @override
  ConsumerState<ReportIncidentScreen> createState() => _ReportIncidentScreenState();
}

class _ReportIncidentScreenState extends ConsumerState<ReportIncidentScreen> {
  String _category = incidentCategories.first;
  final _text = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final uid = ref.read(authUserProvider).value?.uid;
    if (uid == null) return;
    if (_text.text.trim().length < 10) {
      showSnack(context, 'Please describe what happened (at least 10 characters).');
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(safetyServiceProvider).reportIncident(
            reporterId: uid,
            rideId: widget.rideId,
            aboutUid: widget.aboutUid,
            category: _category,
            description: _text.text,
          );
      HapticFeedback.mediumImpact();
      if (mounted) {
        showSnack(context, 'Report submitted confidentially. Thank you.');
        context.pop();
      }
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Report a concern')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
            child: Text(
              'Reports are confidential: only you and the CampusPool review team can see '
              'them. The other person is not told who reported.',
              style: TextStyle(color: context.secondaryLabel),
            ),
          ),
          GroupedSection(
            title: 'Category',
            children: [
              RadioGroup<String>(
                groupValue: _category,
                onChanged: (v) => setState(() => _category = v ?? _category),
                child: Column(
                  children: [
                    for (final c in incidentCategories)
                      RadioListTile<String>(value: c, title: Text(c)),
                  ],
                ),
              ),
            ],
          ),
          GroupedSection(
            title: 'What happened?',
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: TextField(
                  controller: _text,
                  maxLines: 6,
                  maxLength: 1500,
                  decoration: const InputDecoration(hintText: 'Describe the incident…'),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton(
              onPressed: _busy ? null : _submit,
              child: const Text('Submit report'),
            ),
          ),
        ],
      ),
    );
  }
}
