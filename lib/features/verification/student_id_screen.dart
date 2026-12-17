import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/states.dart';
import '../../providers/providers.dart';
import '../../services/verification_service.dart';
import 'image_slot.dart';

/// Layer 1: student ID front/back + registration number + department/campus.
class StudentIdScreen extends ConsumerStatefulWidget {
  const StudentIdScreen({super.key});

  @override
  ConsumerState<StudentIdScreen> createState() => _StudentIdScreenState();
}

class _StudentIdScreenState extends ConsumerState<StudentIdScreen> {
  final _form = GlobalKey<FormState>();
  final _reg = TextEditingController();
  final _dept = TextEditingController();
  final _campus = TextEditingController();
  PickedImage? _front;
  PickedImage? _back;
  bool _busy = false;

  @override
  void dispose() {
    _reg.dispose();
    _dept.dispose();
    _campus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final me = ref.read(profileProvider).value;
    if (me == null || !_form.currentState!.validate()) return;
    if (_front == null || _back == null) {
      showSnack(context, 'Add both sides of your student ID.');
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(verificationServiceProvider).submitStudentId(
            user: me,
            front: _front!,
            back: _back!,
            registrationNumber: _reg.text,
            department: _dept.text,
            campus: _campus.text,
          );
      HapticFeedback.mediumImpact();
      if (mounted) {
        showSnack(context, 'Submitted! Reviews usually take less than a day.');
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
    final me = ref.watch(profileProvider).value;
    final institutes = ref.watch(institutesProvider).value ?? const [];
    final inst = lookupInstitute(institutes, me?.instituteId);
    _campus.text = _campus.text.isEmpty ? (inst?.campus ?? '') : _campus.text;

    return Scaffold(
      appBar: AppBar(title: const Text('Student ID')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(inst?.name ?? '', style: context.text.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Photograph your university card on a flat surface with all text readable. '
              'Cover your CNIC number if it is printed on the card.',
              style: TextStyle(color: context.secondaryLabel),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: ImageSlot(
                    label: 'ID front',
                    storageLabel: 'id_front',
                    value: _front,
                    onChanged: (v) => setState(() => _front = v),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ImageSlot(
                    label: 'ID back',
                    storageLabel: 'id_back',
                    value: _back,
                    onChanged: (v) => setState(() => _back = v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            TextFormField(
              controller: _reg,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Registration / roll number',
                hintText: 'e.g. FA22-BCS-123',
                helperText: 'Visible only to reviewers. Others never see it.',
              ),
              validator: (v) => (v?.trim().length ?? 0) < 4 ? 'Enter your registration number' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _dept,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Department / programme'),
              validator: (v) => (v?.trim().length ?? 0) < 2 ? 'Enter your department' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _campus,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Campus'),
              validator: (v) => (v?.trim().isEmpty ?? true) ? 'Enter your campus' : null,
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                  : const Text('Submit for review'),
            ),
          ],
        ),
      ),
    );
  }
}
