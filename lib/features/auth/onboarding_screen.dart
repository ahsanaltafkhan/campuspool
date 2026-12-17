import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/states.dart';
import '../../models/institute.dart';
import '../../providers/providers.dart';

/// Layer 1, step 1: institute selection + basic profile.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _name = TextEditingController();
  Institute? _institute;
  String _gender = 'female';
  bool _drive = false;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickInstitute(List<Institute> all) async {
    final picked = await showModalBottomSheet<Institute>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _InstitutePicker(institutes: all),
    );
    if (picked != null) {
      HapticFeedback.selectionClick();
      setState(() => _institute = picked);
    }
  }

  Future<void> _save() async {
    final user = ref.read(authUserProvider).value;
    if (user == null) return;
    if (_name.text.trim().length < 2) {
      showSnack(context, 'Enter your full name.');
      return;
    }
    if (_institute == null) {
      showSnack(context, 'Choose your institute.');
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(userRepoProvider).createProfile(
            uid: user.uid,
            email: user.email ?? '',
            emailVerified: user.emailVerified,
            displayName: _name.text,
            institute: _institute!,
            gender: _gender,
            wantsToDrive: _drive,
          );
      HapticFeedback.mediumImpact();
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = ref.watch(authUserProvider).value?.email ?? '';
    final institutes = ref.watch(institutesProvider).value ?? const <Institute>[];
    final matches = _institute?.matchesEmail(email) ?? false;

    return Scaffold(
      appBar: AppBar(title: const Text('Set up your profile')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          GroupedSection(
            title: 'About you',
            footer: 'Gender is used only to enable women-only rides and is '
                'confirmed against your selfie and ID by a reviewer.',
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: TextField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Full name (as on student ID)'),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: CupertinoSlidingSegmentedControl<String>(
                  groupValue: _gender,
                  children: const {
                    'female': Text('Female'),
                    'male': Text('Male'),
                    'other': Text('Prefer not to say'),
                  },
                  onValueChanged: (v) => setState(() => _gender = v ?? 'other'),
                ),
              ),
            ],
          ),
          GroupedSection(
            title: 'Institute',
            children: [
              ListTile(
                leading: const Icon(Icons.school_rounded),
                title: Text(_institute?.name ?? 'Choose your institute'),
                subtitle: _institute == null ? null : Text(_institute!.campus),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _pickInstitute(institutes),
              ),
              if (_institute != null)
                ListTile(
                  leading: Icon(
                    matches ? Icons.verified_rounded : Icons.info_outline_rounded,
                    color: matches ? AppColors.green : AppColors.orange,
                  ),
                  title: Text(matches
                      ? 'Institute ✓ — your email matches ${_institute!.shortName}'
                      : 'Your email isn\'t a ${_institute!.shortName} address'),
                  subtitle: matches
                      ? null
                      : Text('Your institute will be reviewed manually with your student ID '
                          '(${_institute!.emailDomains.join(', ')}).'),
                ),
            ],
          ),
          GroupedSection(
            children: [
              SwitchListTile.adaptive(
                value: _drive,
                onChanged: (v) => setState(() => _drive = v),
                title: const Text('I also want to offer rides'),
                subtitle: const Text('Requires License ✓ and Vehicle ✓ verification'),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton(
              onPressed: _busy ? null : _save,
              child: _busy
                  ? const SizedBox(
                      height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                  : const Text('Continue'),
            ),
          ),
        ],
      ),
    );
  }
}

class _InstitutePicker extends StatefulWidget {
  const _InstitutePicker({required this.institutes});
  final List<Institute> institutes;

  @override
  State<_InstitutePicker> createState() => _InstitutePickerState();
}

class _InstitutePickerState extends State<_InstitutePicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final list = widget.institutes
        .where((i) =>
            q.isEmpty ||
            i.name.toLowerCase().contains(q) ||
            i.shortName.toLowerCase().contains(q) ||
            i.campus.toLowerCase().contains(q))
        .toList();
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.9,
      builder: (context, controller) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: CupertinoSearchTextField(
              autofocus: true,
              placeholder: 'Search NUST, FAST, COMSATS…',
              onChanged: (v) => setState(() => _q = v),
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? const EmptyView(icon: Icons.search_off_rounded, title: 'No institutes found')
                : ListView.builder(
                    controller: controller,
                    itemCount: list.length,
                    itemBuilder: (_, i) {
                      final inst = list[i];
                      return ListTile(
                        title: Text(inst.name),
                        subtitle: Text('${inst.shortName} · ${inst.campus}'),
                        onTap: () => Navigator.pop(context, inst),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
