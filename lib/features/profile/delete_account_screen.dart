import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/apple.dart';
import '../../core/widgets/motion.dart';
import '../../providers/providers.dart';
import '../../services/auth_service.dart';

/// Permanent deletion: says what goes and what stays, asks for the password,
/// then confirms once more.
class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  ConsumerState<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    final yes = await showActionSheet<bool>(
      context,
      title: 'Delete your account permanently?',
      message: 'This can\'t be undone.',
      actions: {true: 'Delete Account'},
      destructive: true,
    );
    if (yes != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    // Signing out at the end sends the router to the welcome screen.
    final tabs = ref.read(homeTabProvider.notifier);
    try {
      await ref.read(authServiceProvider).deleteAccount(_password.text);
      tabs.select(0);
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        setState(() => _error =
            e.code == 'invalid-credential' || e.code == 'wrong-password'
                ? 'That password is incorrect.'
                : authErrorMessage(e));
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pad = pagePadding(context, min: 0);
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Delete account')),
        body: ListView(
          padding: EdgeInsets.fromLTRB(pad, 8, pad, 32),
          children: [
            const InsetGroup(
              header: 'Deleted straight away',
              children: [
                AppleRow(
                  icon: CupertinoIcons.person_crop_square_fill,
                  iconColor: AppColors.red,
                  title: 'Profile, ID photos and selfie',
                ),
                AppleRow(
                  icon: CupertinoIcons.car_detailed,
                  iconColor: AppColors.red,
                  title: 'Licence and vehicle documents',
                ),
                AppleRow(
                  icon: CupertinoIcons.chat_bubble_2_fill,
                  iconColor: AppColors.red,
                  title: 'Contacts, alerts and your messages',
                ),
              ],
            ),
            const InsetGroup(
              header: 'Kept',
              footer: 'Cancel any upcoming rides or bookings first.',
              children: [
                AppleRow(
                  icon: CupertinoIcons.clock_fill,
                  iconColor: AppColors.gray,
                  title: 'Past rides, without your name',
                  subtitle: 'So the other people keep their history',
                ),
                AppleRow(
                  icon: CupertinoIcons.shield_fill,
                  iconColor: AppColors.gray,
                  title: 'Safety reports and SOS records',
                  subtitle: 'To protect other students',
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _password,
                    obscureText: true,
                    enabled: !_busy,
                    autofillHints: const [AutofillHints.password],
                    decoration: InputDecoration(
                      labelText: 'Your password',
                      errorText: _error,
                      errorMaxLines: 3,
                    ),
                    onChanged: (_) => setState(() => _error = null),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: AppColors.red),
                    onPressed: _busy || _password.text.isEmpty ? null : _delete,
                    child: _busy
                        ? const SizedBox(
                            height: 22,
                            width: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                        : const Text('Delete my account'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
