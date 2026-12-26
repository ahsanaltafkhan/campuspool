import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_theme.dart';
import '../providers/providers.dart';
import '../providers/tracking_provider.dart';
import 'router.dart';

class CampusPoolApp extends ConsumerStatefulWidget {
  const CampusPoolApp({super.key});

  @override
  ConsumerState<CampusPoolApp> createState() => _CampusPoolAppState();
}

class _CampusPoolAppState extends ConsumerState<CampusPoolApp> {
  StreamSubscription<String>? _taps;

  @override
  void initState() {
    super.initState();
    final notifications = ref.read(notificationServiceProvider);
    _taps = notifications.taps.listen((rideId) {
      ref.read(routerProvider).push('/ride/$rideId');
    });
  }

  @override
  void dispose() {
    _taps?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Attach / detach push + inbox listeners as the user signs in/out.
    ref.listen(
      authUserProvider.select((u) => (u.value?.uid, u.value?.emailVerified ?? false)),
      (prev, next) {
        final n = ref.read(notificationServiceProvider);
        final (uid, verified) = next;
        if (uid == null) {
          n.detachUser();
        } else if (verified) {
          n.attachUser(uid);
        }
      },
    );

    // Shares the driver's position while a ride is active, on any screen.
    ref.listen(trackingProvider, (_, _) {});

    return MaterialApp.router(
      title: 'CampusPool',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system,
      routerConfig: ref.watch(routerProvider),
    );
  }
}

/// Shown when `flutterfire configure` hasn't been run yet.
class SetupRequiredApp extends StatelessWidget {
  const SetupRequiredApp({super.key, required this.error});
  final Object error;

  @override
  Widget build(BuildContext context) => MaterialApp(
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        home: Scaffold(
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.build_circle_outlined, size: 56, color: AppColors.orange),
                  const SizedBox(height: 16),
                  const Text('Firebase is not configured',
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 12),
                  const Text(
                    'Run `flutterfire configure` in the project folder to generate '
                    'lib/firebase_options.dart, then rebuild the app.',
                  ),
                  const SizedBox(height: 16),
                  Text('$error', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                ],
              ),
            ),
          ),
        ),
      );
}
