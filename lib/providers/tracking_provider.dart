import 'dart:async';

import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../core/widgets/states.dart';
import '../models/ride.dart';
import '../services/settings_service.dart';
import 'providers.dart';

/// Whether this phone is sharing its position, and for which ride.
class Tracking {
  const Tracking({this.rideId, this.error});
  final String? rideId;
  final String? error;
}

/// Shares the driver's position for as long as their ride is active, whatever
/// screen is open and also in the background (an Android foreground service
/// with a permanent notification). Watched once by the app root, so it also
/// resumes when the app is reopened in the middle of a ride. Android stops it
/// if the driver force-closes the app.
class TrackingController extends Notifier<Tracking> {
  StreamSubscription<Position>? _sub;
  Timer? _expiry;
  String? _wanted;

  /// A ride nobody completed must not be tracked for ever.
  static const _maxAge = Duration(hours: 8);

  @override
  Tracking build() {
    ref.onDispose(_cancel);
    final uid = ref.watch(authUserProvider.select((u) => u.value?.uid));
    final drives = ref.watch(profileProvider.select((p) => p.value?.vehicle != null));
    _cancel();
    if (uid == null || !drives) return const Tracking();
    ref.listen(myDrivenRidesProvider, (_, next) {
      final rides = next.value;
      if (rides != null) _sync(uid, rides);
    }, fireImmediately: true);
    // Restart with the new update rate when Low Data Mode is switched.
    ref.listen(settingsProvider.select((s) => s.lowData), (_, _) {
      final id = _wanted;
      if (id == null) return;
      _cancel();
      unawaited(_start(uid, id));
    });
    return const Tracking();
  }

  static Ride? _active(List<Ride> rides) {
    final cutoff = DateTime.now().subtract(_maxAge);
    for (final r in rides) {
      if (r.status == RideStatus.active && r.departureAt.isAfter(cutoff)) return r;
    }
    return null;
  }

  void _sync(String uid, List<Ride> rides) {
    final ride = _active(rides);
    if (ride?.id == _wanted) return;
    _cancel();
    // `state` may not be set while build() is still running.
    if (ride == null) {
      Future.microtask(() {
        if (ref.mounted && _wanted == null) state = const Tracking();
      });
      return;
    }
    _expiry = Timer(ride.departureAt.add(_maxAge).difference(DateTime.now()), stop);
    unawaited(_start(uid, ride.id));
  }

  Future<void> _start(String uid, String rideId) async {
    _wanted = rideId;
    final loc = ref.read(locationServiceProvider);
    final err = await loc.ensurePermission();
    // Completed, cancelled or signed out while the permission dialog was open.
    if (!ref.mounted || _wanted != rideId || _sub != null) return;
    if (err != null) {
      state = Tracking(error: err);
      return;
    }
    _sub = loc.startPublishing(
      rideId: rideId,
      driverId: uid,
      lowData: ref.read(settingsProvider).lowData,
      onError: (e) {
        if (!ref.mounted || _wanted != rideId) return;
        state = Tracking(
          rideId: rideId,
          error: e is LocationServiceDisabledException
              ? 'Turn on Location services to share your live position.'
              : e is FirebaseException
                  ? 'Live location isn\'t reaching riders right now.'
                  : friendlyError(e),
        );
      },
      onSent: () {
        if (ref.mounted && _wanted == rideId && state.error != null) {
          state = Tracking(rideId: rideId);
        }
      },
    );
    state = Tracking(rideId: rideId);
  }

  /// Tries again after a permission or GPS problem was fixed.
  Future<void> retry() async {
    final id = _wanted;
    final uid = ref.read(authUserProvider).value?.uid;
    if (id == null || uid == null) return;
    await _sub?.cancel();
    _sub = null;
    await _start(uid, id);
  }

  void stop() {
    _cancel();
    state = const Tracking();
  }

  void _cancel() {
    _sub?.cancel();
    _expiry?.cancel();
    _sub = null;
    _expiry = null;
    _wanted = null;
  }
}

final trackingProvider = NotifierProvider<TrackingController, Tracking>(TrackingController.new);
