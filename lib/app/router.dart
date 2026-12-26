import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/widgets/app_mark.dart';
import '../features/profile/blocked_people_screen.dart';
import '../features/profile/delete_account_screen.dart';
import '../features/profile/legal_screen.dart';
import '../features/alerts/alerts_screen.dart';
import '../features/auth/email_verify_screen.dart';
import '../features/chat/chat_screen.dart';
import '../features/profile/public_profile_screen.dart';
import '../features/profile/saved_places_screen.dart';
import '../models/extras.dart';
import '../features/auth/onboarding_screen.dart';
import '../features/auth/welcome_screen.dart';
import '../features/home/home_shell.dart';
import '../features/profile/suspended_screen.dart';
import '../features/profile/trusted_contacts_screen.dart';
import '../features/rides/offer_ride_screen.dart';
import '../features/rides/ride_detail_screen.dart';
import '../features/rides/driver_manage_screen.dart';
import '../features/safety/live_ride_screen.dart';
import '../features/safety/rate_ride_screen.dart';
import '../features/safety/report_incident_screen.dart';
import '../features/verification/driver_verification_screen.dart';
import '../features/verification/selfie_screen.dart';
import '../features/verification/student_id_screen.dart';
import '../features/verification/verification_hub_screen.dart';
import '../providers/providers.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

/// Bridges Riverpod auth/profile state into go_router's refresh mechanism.
class _RouterRefresh extends ChangeNotifier {
  _RouterRefresh(Ref ref) {
    ref.listen(authUserProvider, (_, _) => notifyListeners());
    ref.listen(profileProvider, (_, _) => notifyListeners());
  }
}

const _publicPaths = {'/welcome'};
const _gatePaths = {'/welcome', '/verify-email', '/onboarding', '/splash', '/suspended'};

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _RouterRefresh(ref);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authUserProvider);
      final loc = state.matchedLocation;
      // Readable before signing up.
      if (loc.startsWith('/legal/')) return null;
      if (auth.isLoading && !auth.hasValue) return '/splash';
      final user = auth.value;
      if (user == null) return _publicPaths.contains(loc) ? null : '/welcome';
      if (!user.emailVerified) return loc == '/verify-email' ? null : '/verify-email';

      final profile = ref.read(profileProvider);
      if (profile.isLoading && !profile.hasValue) {
        return loc == '/splash' ? null : '/splash';
      }
      final p = profile.value;
      if (p == null) return loc == '/onboarding' ? null : '/onboarding';
      if (p.suspended) return loc == '/suspended' ? null : '/suspended';
      if (_gatePaths.contains(loc)) return '/';
      return null;
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const _Splash()),
      GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
      GoRoute(path: '/verify-email', builder: (_, _) => const EmailVerifyScreen()),
      GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
      GoRoute(path: '/suspended', builder: (_, _) => const SuspendedScreen()),
      GoRoute(path: '/', builder: (_, _) => const HomeShell()),
      GoRoute(path: '/verification', builder: (_, _) => const VerificationHubScreen()),
      GoRoute(path: '/verification/student', builder: (_, _) => const StudentIdScreen()),
      GoRoute(path: '/verification/selfie', builder: (_, _) => const SelfieScreen()),
      GoRoute(path: '/verification/driver', builder: (_, s) => DriverVerificationScreen(part: s.uri.queryParameters['part'])),
      GoRoute(path: '/offer', builder: (_, _) => const OfferRideScreen()),
      GoRoute(path: '/contacts', builder: (_, _) => const TrustedContactsScreen()),
      GoRoute(path: '/blocked', builder: (_, _) => const BlockedPeopleScreen()),
      GoRoute(path: '/delete-account', builder: (_, _) => const DeleteAccountScreen()),
      GoRoute(
        path: '/legal/:doc',
        pageBuilder: (_, s) => CupertinoPage(
          fullscreenDialog: true,
          child: LegalScreen(doc: s.pathParameters['doc'] == 'terms' ? 'terms' : 'privacy'),
        ),
      ),
      GoRoute(path: '/places', builder: (_, _) => const SavedPlacesScreen()),
      GoRoute(path: '/alerts', builder: (_, _) => const AlertsScreen()),
      GoRoute(
        path: '/alerts/new',
        pageBuilder: (_, s) => CupertinoPage(
          fullscreenDialog: true,
          child: AlertEditorScreen(alert: s.extra is RideAlert ? s.extra! as RideAlert : null),
        ),
      ),
      GoRoute(
        path: '/user/:uid',
        builder: (_, s) => PublicProfileScreen(uid: s.pathParameters['uid']!),
      ),
      GoRoute(
        path: '/chat/:rideId/:riderId',
        builder: (_, s) => ChatScreen(
          rideId: s.pathParameters['rideId']!,
          riderId: s.pathParameters['riderId']!,
        ),
      ),
      GoRoute(
        path: '/ride/:id',
        builder: (_, s) => RideDetailScreen(rideId: s.pathParameters['id']!),
        routes: [
          GoRoute(
            path: 'manage',
            builder: (_, s) => DriverManageScreen(rideId: s.pathParameters['id']!),
          ),
          GoRoute(
            path: 'live',
            builder: (_, s) => LiveRideScreen(rideId: s.pathParameters['id']!),
          ),
          GoRoute(
            path: 'rate',
            builder: (_, s) => RateRideScreen(rideId: s.pathParameters['id']!),
          ),
        ],
      ),
      GoRoute(
        path: '/report',
        builder: (_, s) => ReportIncidentScreen(
          rideId: s.uri.queryParameters['rideId'],
          aboutUid: s.uri.queryParameters['about'],
        ),
      ),
    ],
  );
});

class _Splash extends StatelessWidget {
  const _Splash();
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AppMark(size: 84),
              const SizedBox(height: 22),
              const CupertinoActivityIndicator(),
            ],
          ),
        ),
      );
}
