import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/states.dart';
import '../../providers/providers.dart';
import '../../services/verification_service.dart';
import 'image_slot.dart';

/// Layer 2: live selfie (camera only — gallery uploads are not accepted).
class SelfieScreen extends ConsumerStatefulWidget {
  const SelfieScreen({super.key});

  @override
  ConsumerState<SelfieScreen> createState() => _SelfieScreenState();
}

class _SelfieScreenState extends ConsumerState<SelfieScreen> {
  PickedImage? _selfie;
  bool _busy = false;

  Future<void> _submit() async {
    final me = ref.read(profileProvider).value;
    if (me == null || _selfie == null) return;
    setState(() => _busy = true);
    try {
      await ref.read(verificationServiceProvider).submitSelfie(user: me, selfie: _selfie!);
      HapticFeedback.mediumImpact();
      if (mounted) {
        showSnack(context, 'Selfie submitted for review.');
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
      appBar: AppBar(title: const Text('Live selfie')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'A reviewer compares this with your student ID photo to confirm you are a '
            'real, matching person.',
            style: TextStyle(color: context.secondaryLabel),
          ),
          const SizedBox(height: 12),
          for (final tip in const [
            'Face the camera in good light',
            'No sunglasses, masks or filters',
            'Hold up 2 fingers next to your face (liveness check)',
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(children: [
                const Icon(Icons.check_circle_outline_rounded, size: 18, color: AppColors.green),
                const SizedBox(width: 8),
                Expanded(child: Text(tip)),
              ]),
            ),
          const SizedBox(height: 18),
          Center(
            child: SizedBox(
              width: 240,
              child: ImageSlot(
                label: 'Open front camera',
                storageLabel: 'selfie',
                value: _selfie,
                cameraOnly: true,
                frontCamera: true,
                icon: Icons.face_retouching_natural_rounded,
                aspectRatio: 0.78,
                onChanged: (v) => setState(() => _selfie = v),
              ),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: (_busy || _selfie == null) ? null : _submit,
            child: _busy
                ? const SizedBox(
                    height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                : const Text('Submit selfie'),
          ),
        ],
      ),
    );
  }
}
