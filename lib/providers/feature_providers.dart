import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/extras.dart';
import '../models/ride.dart';
import '../services/place_search_service.dart';
import '../services/route_service.dart';
import '../services/settings_service.dart';
import '../services/social_repository.dart';
import 'providers.dart';

final routeServiceProvider = Provider((_) => RouteService());
final placeSearchProvider = Provider((_) => PlaceSearchService());
final socialRepoProvider = Provider(
  (ref) => SocialRepository(ref.watch(firestoreProvider), ref.watch(pushRelayProvider)),
);

/// The road route for a ride: stored polyline if the ride has one, else
/// OSRM (skipped in low-data mode, which uses a straight-line estimate).
final rideRouteProvider = FutureProvider.autoDispose.family<RoadRoute, Ride>((ref, ride) async {
  if (ride.routePolyline != null && ride.routePolyline!.isNotEmpty) {
    return RoadRoute.fromEncoded(ride.routePolyline!,
        meters: ride.routeMeters, seconds: ride.routeSeconds);
  }
  if (ref.watch(settingsProvider).lowData) {
    return RoadRoute.straight(ride.origin.latLng, ride.destination.latLng);
  }
  ref.keepAlive();
  return ref.read(routeServiceProvider).route(ride.origin.latLng, ride.destination.latLng);
});

final savedPlacesProvider = StreamProvider.autoDispose<List<SavedPlace>>((ref) {
  final uid = ref.watch(authUserProvider.select((u) => u.value?.uid));
  if (uid == null) return Stream.value(const []);
  return ref.watch(socialRepoProvider).watchPlaces(uid);
});

final myAlertsProvider = StreamProvider.autoDispose<List<RideAlert>>((ref) {
  final uid = ref.watch(authUserProvider.select((u) => u.value?.uid));
  if (uid == null) return Stream.value(const []);
  return ref.watch(socialRepoProvider).watchAlerts(uid);
});

/// Keyed by (rideId, riderId).
final messagesProvider =
    StreamProvider.autoDispose.family<List<ChatMessage>, (String, String)>(
  (ref, key) => ref.watch(socialRepoProvider).watchMessages(key.$1, key.$2),
);

/// Ride highlighted on the Discover map (route drawn, card selected).
class SelectedRideNotifier extends Notifier<String?> {
  @override
  String? build() => null;
  void select(String? id) => state = id;
}

final selectedRideProvider =
    NotifierProvider<SelectedRideNotifier, String?>(SelectedRideNotifier.new);

/// What's next today, for the "Today" card.
class TodayItem {
  const TodayItem({required this.ride, this.booking, required this.asDriver});
  final Ride ride;
  final Booking? booking;
  final bool asDriver;
}

final todayProvider = Provider.autoDispose<TodayItem?>((ref) {
  final bookings = ref.watch(myBookingsProvider).value ?? const <Booking>[];
  final driven = ref.watch(myDrivenRidesProvider).value ?? const <Ride>[];
  final now = DateTime.now();
  final horizon = now.add(const Duration(hours: 18));
  final candidates = <TodayItem>[];
  for (final r in driven) {
    if ((r.status == RideStatus.open || r.status == RideStatus.active) &&
        r.departureAt.isAfter(now.subtract(const Duration(hours: 2))) &&
        r.departureAt.isBefore(horizon)) {
      candidates.add(TodayItem(ride: r, asDriver: true));
    }
  }
  for (final b in bookings) {
    if (b.status != BookingStatus.accepted &&
        b.status != BookingStatus.boarded &&
        b.status != BookingStatus.requested) {
      continue;
    }
    final ride = ref.watch(rideProvider(b.rideId)).value;
    if (ride == null) continue;
    if (ride.status == RideStatus.completed || ride.status == RideStatus.cancelled) continue;
    if (ride.departureAt.isBefore(now.subtract(const Duration(hours: 2))) ||
        ride.departureAt.isAfter(horizon)) {
      continue;
    }
    candidates.add(TodayItem(ride: ride, booking: b, asDriver: false));
  }
  if (candidates.isEmpty) return null;
  candidates.sort((a, b) => a.ride.departureAt.compareTo(b.ride.departureAt));
  return candidates.first;
});

/// Trip history entry (completed ride as rider or driver).
class TripRecord {
  const TripRecord({
    required this.rideId,
    required this.from,
    required this.to,
    required this.when,
    required this.seats,
    required this.perSeat,
    required this.asDriver,
    this.meters,
    this.riders = 0,
  });

  final String rideId;
  final String from;
  final String to;
  final DateTime when;
  final int seats;
  final int perSeat;
  final bool asDriver;
  final int? meters;
  final int riders;

  /// Rider: what they paid. Driver: what they collected.
  int get total => seats * perSeat;

  /// Rider: estimated saving vs a solo ride-hailing trip
  /// (Rs 150 base + Rs 55/km, typical Islamabad car fare).
  int get savedVsSolo {
    if (asDriver || meters == null) return 0;
    final solo = 150 + (meters! / 1000) * 55;
    return (solo * seats - total).clamp(0, 100000).round();
  }
}

final tripHistoryProvider = Provider.autoDispose<AsyncValue<List<TripRecord>>>((ref) {
  final bookingsAsync = ref.watch(myBookingsProvider);
  final drivenAsync = ref.watch(myDrivenRidesProvider);
  if (bookingsAsync.isLoading || drivenAsync.isLoading) {
    return const AsyncValue.loading();
  }
  final out = <TripRecord>[];
  for (final b in bookingsAsync.value ?? const <Booking>[]) {
    if (b.status != BookingStatus.completed && b.status != BookingStatus.boarded) continue;
    final ride = ref.watch(rideProvider(b.rideId)).value;
    if (b.status == BookingStatus.boarded && ride?.status != RideStatus.completed) continue;
    final per = b.offerFare ?? b.farePerSeat ?? ride?.farePerSeat ?? 0;
    out.add(TripRecord(
      rideId: b.rideId,
      from: b.rideFrom ?? ride?.origin.label ?? 'Pickup',
      to: b.rideTo ?? ride?.destination.label ?? 'Campus',
      when: b.departureAt ?? ride?.departureAt ?? b.createdAt ?? DateTime.now(),
      seats: b.seats,
      perSeat: per,
      asDriver: false,
      meters: ride?.routeMeters ??
          (ride == null ? null : RoadRoute.straight(ride.origin.latLng, ride.destination.latLng).meters),
    ));
  }
  for (final r in drivenAsync.value ?? const <Ride>[]) {
    if (r.status != RideStatus.completed) continue;
    final taken = r.seatsTotal - r.seatsAvailable;
    out.add(TripRecord(
      rideId: r.id,
      from: r.origin.label,
      to: r.destination.label,
      when: r.departureAt,
      seats: taken,
      perSeat: r.farePerSeat,
      asDriver: true,
      meters: r.routeMeters,
      riders: taken,
    ));
  }
  out.sort((a, b) => b.when.compareTo(a.when));
  return AsyncValue.data(out);
});
