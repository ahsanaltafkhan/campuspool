import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/states.dart';
import '../../providers/providers.dart';
import '../../services/auth_service.dart';

class EmailVerifyScreen extends ConsumerStatefulWidget {
  const EmailVerifyScreen({super.key});

  @override
  ConsumerState<EmailVerifyScreen> createState() => _EmailVerifyScreenState();
}

class _EmailVerifyScreenState extends ConsumerState<EmailVerifyScreen> {
  Timer? _poll;
  bool _busy = false;
  int _cooldown = 0;
  Timer? _cooldownTimer;

  @override
  void initState() {
    super.initState();
    // Gently poll so the screen advances on its own after the link is tapped.
    _poll = Timer.periodic(const Duration(seconds: 6), (_) => _check(silent: true));
  }

  @override
  void dispose() {
    _poll?.cancel();
    _cooldownTimer?.cancel();
    super.dispose();
  }

  Future<void> _check({bool silent = false}) async {
    if (_busy) return;
    setState(() => _busy = !silent);
    try {
      final ok = await ref.read(authServiceProvider).refreshEmailVerified();
      if (ok) {
        HapticFeedback.mediumImpact();
      } else if (!silent && mounted) {
        showSnack(context, 'Not verified yet — tap the link in your inbox.');
      }
    } catch (e) {
      if (!silent && mounted) showSnack(context, authErrorMessage(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    try {
      await ref.read(authServiceProvider).sendEmailVerification();
      if (!mounted) return;
      showSnack(context, 'Verification email sent.');
      setState(() => _cooldown = 60);
      _cooldownTimer?.cancel();
      _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted || _cooldown <= 1) {
          t.cancel();
          if (mounted) setState(() => _cooldown = 0);
        } else {
          setState(() => _cooldown--);
        }
      });
    } catch (e) {
      if (mounted) showSnack(context, authErrorMessage(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = ref.watch(authUserProvider).value?.email ?? '';
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.mark_email_unread_outlined, size: 64, color: AppColors.blue),
              const SizedBox(height: 16),
              Text('Verify your email',
                  textAlign: TextAlign.center, style: context.text.headlineMedium),
              const SizedBox(height: 10),
              Text(
                'We sent a link to\n$email\nOpen it, then come back here.',
                textAlign: TextAlign.center,
                style: TextStyle(color: context.secondaryLabel, height: 1.4),
              ),
              const SizedBox(height: 28),
              FilledButton(
                onPressed: _busy ? null : () => _check(),
                child: _busy
                    ? const SizedBox(
                        height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                    : const Text('I\'ve verified'),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: _cooldown > 0 ? null : _resend,
                child: Text(
                  _cooldown > 0 ? 'Resend in ${_cooldown}s' : 'Resend email',
                  style: const TextStyle().tabularFigures,
                ),
              ),
              TextButton(
                onPressed: () => ref.read(authServiceProvider).signOut(),
                child: const Text('Use a different account'),
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: context.fill,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Can\'t find the email?', style: TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    Text(
                      '• It comes from noreply@campuspool-5820.firebaseapp.com and can take a few minutes.\n'
                      '• Check Spam, Junk and Promotions, then mark it "Not spam".\n'
                      '• University mailboxes (Outlook) sometimes block it. You can sign up with '
                      'Gmail instead; your institute is then confirmed from your student ID.',
                      style: TextStyle(color: context.secondaryLabel, fontSize: 13, height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
