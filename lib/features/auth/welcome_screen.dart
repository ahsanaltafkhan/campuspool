import 'dart:async';
import 'dart:math' as math;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/motion/springs.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/providers.dart';
import '../../services/auth_service.dart';

/// Apple-style first run: an animated gradient, paging intro cards with
/// parallax, then sign-in / sign-up in a sheet that springs up from below.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _Intro {
  const _Intro(this.icon, this.title, this.body, this.color);
  final IconData icon;
  final String title;
  final String body;
  final Color color;
}

const _intros = [
  _Intro(Icons.verified_user_rounded, 'Only verified\nstudents.',
      'Every rider and driver is checked: university email, student ID and a live selfie.',
      AppColors.blue),
  _Intro(Icons.route_rounded, 'Share the ride.\nSplit the fuel.',
      'Find a seat to campus from your sector, or offer your own price — drivers choose.',
      AppColors.indigo),
  _Intro(Icons.shield_rounded, 'Safe from\npickup to gate.',
      'Boarding PIN, live tracking, in-app chat and one-swipe SOS to your trusted contacts.',
      AppColors.teal),
];

class _WelcomeScreenState extends State<WelcomeScreen> with TickerProviderStateMixin {
  final _pages = PageController();
  late final AnimationController _bg =
      AnimationController(vsync: this, duration: const Duration(seconds: 14));
  late final AnimationController _enter =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  Timer? _auto;
  double _page = 0;

  @override
  void initState() {
    super.initState();
    _pages.addListener(() => setState(() => _page = _pages.page ?? 0));
    _enter.forward();
    _auto = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || !_pages.hasClients) return;
      final next = ((_pages.page ?? 0).round() + 1) % _intros.length;
      _pages.animateToPage(next,
          duration: const Duration(milliseconds: 650), curve: Curves.easeInOutCubic);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Springs.reduceMotion(context)) {
      _bg.stop();
      _enter.value = 1;
      _auto?.cancel();
    } else if (!_bg.isAnimating) {
      _bg.repeat();
    }
  }

  @override
  void dispose() {
    _auto?.cancel();
    _pages.dispose();
    _bg.dispose();
    _enter.dispose();
    super.dispose();
  }

  void _openAuth(bool signUp) {
    HapticFeedback.mediumImpact();
    _auto?.cancel();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      sheetAnimationStyle: AnimationStyle(
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeOutBack,
        reverseDuration: const Duration(milliseconds: 280),
        reverseCurve: Curves.easeInCubic,
      ),
      builder: (_) => _AuthSheet(startWithSignUp: signUp),
    );
  }

  Interval _iv(double a, double b) => Interval(a, b, curve: Curves.easeOutCubic);

  @override
  Widget build(BuildContext context) {
    final current = _page.round().clamp(0, _intros.length - 1);
    final accent = Color.lerp(
      _intros[_page.floor().clamp(0, _intros.length - 1)].color,
      _intros[_page.ceil().clamp(0, _intros.length - 1)].color,
      _page - _page.floor(),
    )!;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            // ---- animated mesh-like gradient
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _bg,
                builder: (context, _) => CustomPaint(
                  painter: _BlobPainter(t: _bg.value, accent: accent),
                ),
              ),
            ),
            SafeArea(
              child: Column(
                children: [
                  const SizedBox(height: 18),
                  // ---- logo + wordmark
                  FadeTransition(
                    opacity: CurvedAnimation(parent: _enter, curve: _iv(0, 0.5)),
                    child: ScaleTransition(
                      scale: Tween(begin: 0.6, end: 1.0).animate(
                          CurvedAnimation(parent: _enter, curve: const Interval(0, 0.6, curve: Curves.elasticOut))),
                      child: const _AppMark(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  FadeTransition(
                    opacity: CurvedAnimation(parent: _enter, curve: _iv(0.15, 0.6)),
                    child: const Text('CampusPool',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.4,
                        )),
                  ),
                  // ---- paging intro
                  Expanded(
                    child: PageView.builder(
                      controller: _pages,
                      itemCount: _intros.length,
                      onPageChanged: (_) => HapticFeedback.selectionClick(),
                      itemBuilder: (context, i) {
                        final delta = (i - _page).clamp(-1.0, 1.0);
                        return _IntroPage(
                          intro: _intros[i],
                          parallax: delta,
                          enter: _enter,
                        );
                      },
                    ),
                  ),
                  // ---- page dots
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < _intros.length; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 320),
                          curve: Curves.easeOutCubic,
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          width: i == current ? 22 : 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: i == current ? 1 : 0.4),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 26),
                  // ---- actions
                  SlideTransition(
                    position: Tween(begin: const Offset(0, 0.6), end: Offset.zero).animate(
                        CurvedAnimation(parent: _enter, curve: _iv(0.35, 1))),
                    child: FadeTransition(
                      opacity: CurvedAnimation(parent: _enter, curve: _iv(0.35, 0.9)),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Column(
                          children: [
                            _PressableButton(
                              onTap: () => _openAuth(true),
                              child: Container(
                                height: 54,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Text('Create account',
                                    style: TextStyle(
                                      color: Color.lerp(accent, Colors.black, 0.15),
                                      fontSize: 17,
                                      fontWeight: FontWeight.w600,
                                    )),
                              ),
                            ),
                            const SizedBox(height: 6),
                            CupertinoButton(
                              onPressed: () => _openAuth(false),
                              child: const Text('I already have an account',
                                  style: TextStyle(
                                      color: Colors.white, fontSize: 17, fontWeight: FontWeight.w500)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AppMark extends StatelessWidget {
  const _AppMark();

  @override
  Widget build(BuildContext context) => Hero(
        tag: 'app-mark',
        child: Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF34AADC), AppColors.blue, AppColors.indigo],
            ),
            border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 1),
            boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 24, offset: Offset(0, 10))],
          ),
          child: const Icon(Icons.directions_car_filled_rounded, color: Colors.white, size: 38),
        ),
      );
}

class _IntroPage extends StatelessWidget {
  const _IntroPage({required this.intro, required this.parallax, required this.enter});
  final _Intro intro;
  final double parallax;
  final Animation<double> enter;

  @override
  Widget build(BuildContext context) {
    final fade = (1 - parallax.abs() * 1.4).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 30),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Transform.translate(
            offset: Offset(parallax * 90, 0),
            child: Opacity(
              opacity: fade,
              child: Container(
                width: 92,
                height: 92,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.16),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.4)),
                ),
                child: Icon(intro.icon, color: Colors.white, size: 46),
              ),
            ),
          ),
          const SizedBox(height: 28),
          Transform.translate(
            offset: Offset(parallax * 40, 0),
            child: Opacity(
              opacity: fade,
              child: Text(intro.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 40,
                    height: 1.08,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.2,
                  )),
            ),
          ),
          const SizedBox(height: 16),
          Transform.translate(
            offset: Offset(parallax * 20, 0),
            child: Opacity(
              opacity: fade,
              child: Text(intro.body,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.86),
                    fontSize: 17,
                    height: 1.35,
                    letterSpacing: -0.3,
                  )),
            ),
          ),
        ],
      ),
    );
  }
}

/// Soft moving colour blobs (an approximation of Apple's mesh gradients).
class _BlobPainter extends CustomPainter {
  _BlobPainter({required this.t, required this.accent});
  final double t;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final base = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color.lerp(accent, Colors.black, 0.25)!, const Color(0xFF0B1026)],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, base);
    final a = t * 2 * math.pi;
    void blob(double cx, double cy, double r, Color c) {
      final center = Offset(size.width * cx, size.height * cy);
      canvas.drawCircle(
        center,
        size.width * r,
        Paint()
          ..shader = RadialGradient(colors: [c.withValues(alpha: 0.75), c.withValues(alpha: 0)])
              .createShader(Rect.fromCircle(center: center, radius: size.width * r)),
      );
    }

    blob(0.2 + 0.12 * math.sin(a), 0.18 + 0.06 * math.cos(a), 0.75, accent);
    blob(0.85 + 0.1 * math.cos(a * 1.3), 0.42 + 0.08 * math.sin(a), 0.7, AppColors.purple);
    blob(0.35 + 0.15 * math.sin(a * 0.7 + 1), 0.82 + 0.05 * math.cos(a), 0.8, AppColors.teal);
  }

  @override
  bool shouldRepaint(_BlobPainter old) => old.t != t || old.accent != accent;
}

/// Scales down slightly while pressed, springing back on release.
class _PressableButton extends StatefulWidget {
  const _PressableButton({required this.child, required this.onTap});
  final Widget child;
  final VoidCallback onTap;

  @override
  State<_PressableButton> createState() => _PressableButtonState();
}

class _PressableButtonState extends State<_PressableButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: GestureDetector(
          onTapDown: (_) => setState(() => _down = true),
          onTapCancel: () => setState(() => _down = false),
          onTapUp: (_) {
            setState(() => _down = false);
            widget.onTap();
          },
          child: AnimatedScale(
            scale: _down ? 0.96 : 1,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutBack,
            child: widget.child,
          ),
        ),
      );
}

// --------------------------------------------------------------- auth sheet

class _AuthSheet extends ConsumerStatefulWidget {
  const _AuthSheet({required this.startWithSignUp});
  final bool startWithSignUp;

  @override
  ConsumerState<_AuthSheet> createState() => _AuthSheetState();
}

class _AuthSheetState extends ConsumerState<_AuthSheet> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  late bool _signUp = widget.startWithSignUp;
  bool _busy = false;
  bool _obscure = true;

  /// Shown inside the sheet: a SnackBar would sit behind the modal sheet.
  String? _error;
  String? _info;

  void _show({String? error, String? info}) {
    if (!mounted) return;
    setState(() {
      _error = error;
      _info = info;
    });
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) {
      HapticFeedback.heavyImpact();
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    final auth = ref.read(authServiceProvider);
    try {
      if (_signUp) {
        await auth.signUp(email: _email.text, password: _password.text);
      } else {
        await auth.signIn(email: _email.text, password: _password.text);
      }
      HapticFeedback.mediumImpact();
      if (mounted) Navigator.of(context).pop();
    } on FirebaseAuthException catch (e) {
      HapticFeedback.heavyImpact();
      if (_signUp && e.code == 'email-already-in-use') {
        // Switch to sign-in, keeping the email, so they can just type the password.
        setState(() => _signUp = false);
        _password.clear();
        _show(error: 'An account already exists for this email. Sign in with your password, '
            'or tap "Forgot password?".');
      } else {
        _show(error: authErrorMessage(e));
      }
    } catch (e) {
      HapticFeedback.heavyImpact();
      _show(error: authErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgot() async {
    if (_email.text.trim().isEmpty) {
      _show(error: 'Enter your email first, then tap "Forgot password?".');
      return;
    }
    try {
      await ref.read(authServiceProvider).resetPassword(_email.text);
      _show(info: 'If an account exists, a reset link was sent to ${_email.text.trim()}. '
          'Check Spam or Junk if you don\'t see it in a few minutes.');
    } catch (e) {
      _show(error: authErrorMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, inset + 20),
      child: Form(
        key: _form,
        child: AnimatedSize(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                transitionBuilder: (c, a) => FadeTransition(
                  opacity: a,
                  child: SlideTransition(
                    position: Tween(begin: const Offset(0, 0.25), end: Offset.zero).animate(a),
                    child: c,
                  ),
                ),
                child: Text(
                  _signUp ? 'Create your account' : 'Welcome back',
                  key: ValueKey(_signUp),
                  style: context.text.headlineMedium,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _signUp
                    ? 'Use your university email — your Institute badge is verified instantly.'
                    : 'Sign in with your university email.',
                style: TextStyle(color: context.secondaryLabel, fontSize: 15),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: CupertinoSlidingSegmentedControl<bool>(
                  groupValue: _signUp,
                  children: const {
                    false: Padding(padding: EdgeInsets.symmetric(vertical: 7), child: Text('Sign in')),
                    true: Padding(padding: EdgeInsets.symmetric(vertical: 7), child: Text('Create account')),
                  },
                  onValueChanged: (v) {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _signUp = v ?? false;
                      _error = null;
                      _info = null;
                    });
                  },
                ),
              ),
              const SizedBox(height: 16),
              // iOS form: both fields in one rounded group.
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: ColoredBox(
                  color: context.cardColor,
                  child: Column(
                    children: [
                      TextFormField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.email],
                        decoration: const InputDecoration(
                          hintText: 'you@student.university.edu.pk',
                          prefixIcon: Icon(CupertinoIcons.mail),
                          fillColor: Colors.transparent,
                        ),
                        validator: (v) {
                          final s = v?.trim() ?? '';
                          if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(s)) {
                            return 'Enter a valid email';
                          }
                          return null;
                        },
                      ),
                      Padding(
                        padding: const EdgeInsets.only(left: 48),
                        child: Divider(height: 0.5, color: context.separator),
                      ),
                      TextFormField(
                        controller: _password,
                        obscureText: _obscure,
                        textInputAction: TextInputAction.done,
                        autofillHints: [_signUp ? AutofillHints.newPassword : AutofillHints.password],
                        decoration: InputDecoration(
                          hintText: _signUp ? 'Create a password' : 'Password',
                          fillColor: Colors.transparent,
                          prefixIcon: const Icon(CupertinoIcons.lock),
                          suffixIcon: IconButton(
                            tooltip: _obscure ? 'Show password' : 'Hide password',
                            icon: Icon(_obscure ? CupertinoIcons.eye : CupertinoIcons.eye_slash),
                            onPressed: () => setState(() => _obscure = !_obscure),
                          ),
                        ),
                        validator: (v) {
                          final s = v ?? '';
                          if (s.length < 8) return 'At least 8 characters';
                          if (_signUp &&
                              !(RegExp(r'[A-Za-z]').hasMatch(s) && RegExp(r'\d').hasMatch(s))) {
                            return 'Use letters and numbers';
                          }
                          return null;
                        },
                        onFieldSubmitted: (_) => _submit(),
                      ),
                    ],
                  ),
                ),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: (_error ?? _info) == null
                    ? const SizedBox(height: 20)
                    : Padding(
                        key: ValueKey(_error ?? _info),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: (_error != null ? AppColors.red : AppColors.green)
                                .withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                _error != null
                                    ? CupertinoIcons.exclamationmark_circle_fill
                                    : CupertinoIcons.checkmark_circle_fill,
                                size: 18,
                                color: _error != null ? AppColors.red : AppColors.green,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(_error ?? _info!,
                                    style: const TextStyle(fontSize: 13.5, height: 1.3)),
                              ),
                            ],
                          ),
                        ),
                      ),
              ),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: _busy
                      ? const SizedBox(
                          key: ValueKey('busy'),
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                      : Text(_signUp ? 'Continue' : 'Sign in', key: ValueKey(_signUp)),
                ),
              ),
              if (!_signUp)
                CupertinoButton(onPressed: _forgot, child: const Text('Forgot password?'))
              else
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    'We\'ll email you a verification link. Your email is never shown to other students.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.secondaryLabel, fontSize: 12.5),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
