import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../core/constants/islamabad_institutes.dart';
import '../core/utils/formatters.dart';
import '../models/app_user.dart';
import '../models/institute.dart';
import '../models/ride.dart';
import '../models/verification.dart';
import '../services/auth_service.dart';
import '../services/location_service.dart';
import '../services/notification_service.dart';
import '../services/push_relay.dart';
import '../services/ride_repository.dart';
import '../services/safety_service.dart';
import '../services/storage_service.dart';
import '../services/user_repository.dart';
import '../services/verification_service.dart';

// ------------------------------------------------------------------ services

final firestoreProvider = Provider<FirebaseFirestore>((_) => FirebaseFirestore.instance);
final authServiceProvider = Provider((_) => AuthService(FirebaseAuth.instance));
final userRepoProvider = Provider((ref) => UserRepository(ref.watch(firestoreProvider)));
final storageServiceProvider = Provider((_) => StorageService());
final verificationServiceProvider = Provider(
  (ref) => VerificationService(ref.watch(firestoreProvider), ref.watch(storageServiceProvider)),
);
final pushRelayProvider = Provider((_) => PushRelay());
final rideRepoProvider = Provider(
    (ref) => RideRepository(ref.watch(firestoreProvider), ref.watch(pushRelayProvider)));
final locationServiceProvider =
    Provider((_) => LocationService(FirebaseDatabase.instance));
final safetyServiceProvider = Provider((ref) => SafetyService(ref.watch(firestoreProvider)));
final notificationServiceProvider = Provider((ref) {
  final s = NotificationService(ref.watch(firestoreProvider), ref.watch(userRepoProvider));
  ref.onDispose(s.dispose);
  return s;
});

// ---------------------------------------------------------------- auth/user

final authUserProvider = StreamProvider<User?>(
  (ref) => ref.watch(authServiceProvider).userChanges(),
);

/// The signed-in user's profile (`null` while signed out or before onboarding).
final profileProvider = StreamProvider<AppUser?>((ref) {
  final uid = ref.watch(authUserProvider.select((u) => u.value?.uid));
  if (uid == null) return Stream.value(null);
  return ref.watch(userRepoProvider).watchUser(uid);
});

final userByIdProvider = StreamProvider.autoDispose.family<AppUser?, String>(
  (ref, uid) => ref.watch(userRepoProvider).watchUser(uid),
);

final institutesProvider = StreamProvider<List<Institute>>((ref) async* {
  yield islamabadInstitutes;
  yield* ref.watch(userRepoProvider).watchInstitutes();
});

Institute? lookupInstitute(List<Institute> list, String? id) {
  for (final i in list) {
    if (i.id == id) return i;
  }
  return instituteById(id);
}

final myVerificationRequestsProvider =
    StreamProvider.autoDispose<List<VerificationRequest>>((ref) {
  final uid = ref.watch(authUserProvider.select((u) => u.value?.uid));
  if (uid == null) return Stream.value(const []);
  return ref.watch(verificationServiceProvider).watchMyRequests(uid);
});

final trustedContactsProvider = StreamProvider.autoDispose<List<TrustedContact>>((ref) {
  final uid = ref.watch(authUserProvider.select((u) => u.value?.uid));
  if (uid == null) return Stream.value(const []);
  return ref.watch(userRepoProvider).watchTrustedContacts(uid);
});

/// People I blocked (uid → name). Kept alive: discovery filters depend on it.
final blocksProvider = StreamProvider<Map<String, String>>((ref) {
  final uid = ref.watch(authUserProvider.select((u) => u.value?.uid));
  if (uid == null) return Stream.value(const {});
  return ref.watch(userRepoProvider).watchBlocks(uid);
});

// -------------------------------------------------------------------- rides

/// Discover tabs: my institute, all verified institutes, women-only rides.
enum InstituteScope { mine, all, women }

class RideFilter {
  const RideFilter({
    this.scope = InstituteScope.all,
    this.pickup,
    this.radiusKm = 3,
    this.window = const Duration(hours: 12),
    this.seatsNeeded = 1,
    this.destinationInstituteId,
  });

  final InstituteScope scope;
  final PlacePreset? pickup;
  final double radiusKm;
  final Duration window;
  final int seatsNeeded;
  final String? destinationInstituteId;

  RideFilter copyWith({
    InstituteScope? scope,
    PlacePreset? pickup,
    bool clearPickup = false,
    double? radiusKm,
    Duration? window,
    int? seatsNeeded,
    String? destinationInstituteId,
    bool clearDestination = false,
  }) =>
      RideFilter(
        scope: scope ?? this.scope,
        pickup: clearPickup ? null : (pickup ?? this.pickup),
        radiusKm: radiusKm ?? this.radiusKm,
        window: window ?? this.window,
        seatsNeeded: seatsNeeded ?? this.seatsNeeded,
        destinationInstituteId: clearDestination
            ? null
            : (destinationInstituteId ?? this.destinationInstituteId),
      );
}

class RideFilterNotifier extends Notifier<RideFilter> {
  @override
  RideFilter build() => const RideFilter();

  void change(RideFilter Function(RideFilter) f) => state = f(state);
}

final rideFilterProvider =
    NotifierProvider<RideFilterNotifier, RideFilter>(RideFilterNotifier.new);

final openRidesProvider = StreamProvider<List<Ride>>(
  (ref) => ref.watch(rideRepoProvider).watchOpenRides(),
);

/// Rides after applying the discovery filters on-device.
final filteredRidesProvider = Provider<AsyncValue<List<Ride>>>((ref) {
  final rides = ref.watch(openRidesProvider);
  final f = ref.watch(rideFilterProvider);
  final me = ref.watch(profileProvider).value;
  final blocked = ref.watch(blocksProvider).value ?? const {};
  return rides.whenData((list) {
    final now = DateTime.now();
    final until = now.add(f.window);
    return list.where((r) {
      if (me != null && r.driverId == me.uid) return false;
      if (blocked.containsKey(r.driverId)) return false;
      if (r.seatsAvailable < f.seatsNeeded) return false;
      if (r.departureAt.isAfter(until)) return false;
      if (f.scope == InstituteScope.women && !r.womenOnly) return false;
      if (f.scope == InstituteScope.mine &&
          (me?.instituteId == null || r.driverInstituteId != me!.instituteId)) {
        return false;
      }
      if (r.myInstituteOnly && me != null && r.driverInstituteId != me.instituteId) {
        return false;
      }
      if (f.destinationInstituteId != null &&
          r.destination.instituteId != f.destinationInstituteId) {
        return false;
      }
      if (f.pickup != null &&
          metersBetween(f.pickup!.latLng, r.origin.latLng) > f.radiusKm * 1000) {
        return false;
      }
      return true;
    }).toList();
  });
});

final rideProvider = StreamProvider.autoDispose.family<Ride?, String>(
  (ref, id) => ref.watch(rideRepoProvider).watchRide(id),
);

final seriesProvider = StreamProvider.autoDispose.family<List<Ride>, String>(
  (ref, id) => ref.watch(rideRepoProvider).watchSeries(id),
);

final rideBookingsProvider = StreamProvider.autoDispose.family<List<Booking>, String>(
  (ref, rideId) => ref.watch(rideRepoProvider).watchBookings(rideId),
);

final myBookingProvider = StreamProvider.autoDispose.family<Booking?, String>((ref, rideId) {
  final uid = ref.watch(authUserProvider.select((u) => u.value?.uid));
  if (uid == null) return Stream.value(null);
  return ref.watch(rideRepoProvider).watchMyBooking(rideId, uid);
});

final myPinProvider = StreamProvider.autoDispose.family<String?, String>((ref, rideId) {
  final uid = ref.watch(authUserProvider.select((u) => u.value?.uid));
  if (uid == null) return Stream.value(null);
  return ref.watch(rideRepoProvider).watchMyPin(rideId, uid);
});

final myBookingsProvider = StreamProvider.autoDispose<List<Booking>>((ref) {
  final uid = ref.watch(authUserProvider.select((u) => u.value?.uid));
  if (uid == null) return Stream.value(const []);
  return ref.watch(rideRepoProvider).watchRiderBookings(uid);
});

final myDrivenRidesProvider = StreamProvider.autoDispose<List<Ride>>((ref) {
  final uid = ref.watch(authUserProvider.select((u) => u.value?.uid));
  if (uid == null) return Stream.value(const []);
  return ref.watch(rideRepoProvider).watchDriverRides(uid);
});

/// Keyed by (driverId, rideId) — the RTDB path is liveRides/{driverId}/{rideId}.
final livePositionProvider =
    StreamProvider.autoDispose.family<LivePosition?, (String, String)>(
  (ref, key) => ref.watch(locationServiceProvider).watchLive(key.$1, key.$2),
);

final ratingSummaryProvider = FutureProvider.autoDispose.family<RatingSummary, String>(
  (ref, uid) => ref.watch(rideRepoProvider).ratingSummary(uid),
);

/// Device location for centring the map (null if unavailable/denied).
final myLocationProvider = FutureProvider.autoDispose<LatLng?>(
  (ref) => ref.watch(locationServiceProvider).currentLatLng(),
);

/// Selected tab of the home shell.
class HomeTabNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void select(int i) => state = i;
}

final homeTabProvider = NotifierProvider<HomeTabNotifier, int>(HomeTabNotifier.new);
