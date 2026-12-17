import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/config/app_config.dart';
import '../models/app_user.dart';
import '../models/ride.dart';
import '../models/verification.dart';

class RideException implements Exception {
  RideException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Rides, bookings and boarding. All seat changes run inside Firestore
/// transactions, and `firestore.rules` independently checks that the seat
/// count moves by exactly the booking's seats, so a ride can never be
/// overbooked even by a modified client.
class RideRepository {
  RideRepository(this._db);
  final FirebaseFirestore _db;
  final _rng = Random.secure();

  CollectionReference<Map<String, dynamic>> get _rides => _db.collection('rides');
  DocumentReference<Map<String, dynamic>> rideRef(String id) => _rides.doc(id);
  DocumentReference<Map<String, dynamic>> bookingRef(String rideId, String riderId) =>
      rideRef(rideId).collection('bookings').doc(riderId);
  DocumentReference<Map<String, dynamic>> pinRef(String rideId, String riderId) =>
      bookingRef(rideId, riderId).collection('secret').doc('pin');

  // ---------------------------------------------------------------- queries

  /// Upcoming open rides (filtered further on-device: institute, sector,
  /// time window, seats). One composite index: status + departureAt.
  Stream<List<Ride>> watchOpenRides() => _rides
      .where('status', isEqualTo: 'open')
      .where('departureAt',
          isGreaterThan: Timestamp.fromDate(
              DateTime.now().subtract(const Duration(minutes: 30))))
      .orderBy('departureAt')
      .limit(150)
      .snapshots()
      .map((q) => q.docs.map(Ride.fromDoc).toList());

  Stream<Ride?> watchRide(String id) =>
      rideRef(id).snapshots().map((s) => s.exists ? Ride.fromDoc(s) : null);

  Stream<List<Ride>> watchDriverRides(String uid) => _rides
      .where('driverId', isEqualTo: uid)
      .orderBy('departureAt', descending: true)
      .limit(50)
      .snapshots()
      .map((q) => q.docs.map(Ride.fromDoc).toList());

  Stream<List<Booking>> watchBookings(String rideId) => rideRef(rideId)
      .collection('bookings')
      .snapshots()
      .map((q) => q.docs.map(Booking.fromDoc).toList());

  Stream<Booking?> watchMyBooking(String rideId, String uid) => bookingRef(rideId, uid)
      .snapshots()
      .map((s) => s.exists ? Booking.fromDoc(s) : null);

  /// All of my bookings across rides (collection-group query on riderId).
  Stream<List<Booking>> watchRiderBookings(String uid) => _db
      .collectionGroup('bookings')
      .where('riderId', isEqualTo: uid)
      .orderBy('createdAt', descending: true)
      .limit(50)
      .snapshots()
      .map((q) => q.docs.map(Booking.fromDoc).toList());

  Stream<String?> watchMyPin(String rideId, String uid) =>
      pinRef(rideId, uid).snapshots().map((s) => s.data()?['pin'] as String?);

  // ---------------------------------------------------------------- driver

  Future<String> postRide({
    required AppUser driver,
    required Place origin,
    required Place destination,
    required DateTime departureAt,
    required int seats,
    required int farePerSeat,
    required bool womenOnly,
    required bool myInstituteOnly,
    String? notes,
  }) async {
    if (!driver.canDrive) {
      throw RideException('Complete License ✓ and Vehicle ✓ verification to offer rides.');
    }
    if (womenOnly && !driver.isFemale) {
      throw RideException('Women-only rides can only be offered by female drivers.');
    }
    if (departureAt.isBefore(DateTime.now())) {
      throw RideException('Departure time must be in the future.');
    }
    final maxSeats = driver.vehicle!.seats;
    if (seats < 1 || seats > maxSeats) {
      throw RideException('Seats must be between 1 and $maxSeats.');
    }
    final doc = _rides.doc();
    await doc.set({
      'driverId': driver.uid,
      'driverName': driver.displayName,
      'driverInstituteId': driver.instituteId,
      'driverBadges': [
        for (final l in VerificationLayer.values)
          if (driver.approved(l)) l.key,
      ],
      'vehicle': driver.vehicle!.toMap(),
      'origin': origin.toMap(),
      'destination': destination.toMap(),
      'departureAt': Timestamp.fromDate(departureAt),
      'seatsTotal': seats,
      'seatsAvailable': seats,
      'farePerSeat': farePerSeat,
      'womenOnly': womenOnly,
      'myInstituteOnly': myInstituteOnly,
      'status': 'open',
      'notes': (notes?.trim().isEmpty ?? true) ? null : notes!.trim(),
      'createdAt': FieldValue.serverTimestamp(),
    });
    return doc.id;
  }

  Future<void> acceptBooking(Ride ride, Booking b) async {
    await bookingRef(ride.id, b.riderId).update({
      'status': BookingStatus.accepted.name,
      'respondedAt': FieldValue.serverTimestamp(),
    });
    await _notify(b.riderId, ride.driverId,
        title: 'Seat confirmed 🎉',
        body: '${ride.driverName} accepted your request for ${ride.destination.label}.',
        rideId: ride.id);
  }

  /// Reject and release the held seats atomically.
  Future<void> rejectBooking(Ride ride, Booking b) async {
    await _db.runTransaction((tx) async {
      final r = await tx.get(rideRef(ride.id));
      final bk = await tx.get(bookingRef(ride.id, b.riderId));
      if (!r.exists || !bk.exists) throw RideException('Ride or booking no longer exists.');
      final current = Booking.fromDoc(bk);
      if (current.status != BookingStatus.requested &&
          current.status != BookingStatus.accepted) {
        throw RideException('This request was already handled.');
      }
      final available = (r.data()!['seatsAvailable'] as num).toInt();
      tx.update(bk.reference, {
        'status': BookingStatus.rejected.name,
        'respondedAt': FieldValue.serverTimestamp(),
      });
      tx.update(r.reference, {
        'seatsAvailable': available + current.seats,
        'seatTxRider': b.riderId,
      });
    });
    await _notify(b.riderId, ride.driverId,
        title: 'Request declined',
        body: 'Your request for ${ride.destination.label} was declined. Try another ride.',
        rideId: ride.id);
  }

  /// Driver submits the rider's 4-digit PIN in two steps, so every guess is
  /// counted before it is checked (brute force is capped at
  /// [AppConfig.maxPinAttempts] even for a modified client):
  ///  1. record the guess + increment `pinAttempts` (always allowed < max);
  ///  2. flip status to `boarded` — the rules allow this only if the recorded
  ///     guess equals the rider-only secret PIN, which the driver can't read.
  Future<bool> verifyBoardingPin(Ride ride, Booking b, String pin) async {
    if (b.pinAttempts >= AppConfig.maxPinAttempts) {
      throw RideException('Too many wrong PINs. Ask the rider to re-book.');
    }
    final ref = bookingRef(ride.id, b.riderId);
    await ref.update({
      'pinGuess': pin,
      'pinAttempts': b.pinAttempts + 1,
      'lastPinAt': FieldValue.serverTimestamp(),
    });
    try {
      await ref.update({
        'status': BookingStatus.boarded.name,
        'boardedAt': FieldValue.serverTimestamp(),
      });
      return true;
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') return false;
      rethrow;
    }
  }

  Future<void> markNoShow(Ride ride, Booking b) async {
    await _db.runTransaction((tx) async {
      final r = await tx.get(rideRef(ride.id));
      final bk = await tx.get(bookingRef(ride.id, b.riderId));
      final current = Booking.fromDoc(bk);
      if (current.status != BookingStatus.accepted) return;
      tx.update(bk.reference, {'status': BookingStatus.noShow.name});
      tx.update(r.reference, {
        'seatsAvailable': (r.data()!['seatsAvailable'] as num).toInt() + current.seats,
        'seatTxRider': b.riderId,
      });
    });
  }

  Future<void> startRide(Ride ride) => rideRef(ride.id).update({
        'status': 'active',
        'startedAt': FieldValue.serverTimestamp(),
      });

  Future<void> completeRide(Ride ride, List<Booking> bookings) async {
    final batch = _db.batch();
    batch.update(rideRef(ride.id), {
      'status': 'completed',
      'completedAt': FieldValue.serverTimestamp(),
    });
    for (final b in bookings.where((b) => b.status == BookingStatus.boarded)) {
      batch.update(bookingRef(ride.id, b.riderId), {'status': BookingStatus.completed.name});
    }
    await batch.commit();
    for (final b in bookings.where((b) => b.status == BookingStatus.boarded)) {
      await _notify(b.riderId, ride.driverId,
          title: 'Ride complete',
          body: 'Arrived at ${ride.destination.label}. Rate your ride with ${ride.driverName}.',
          rideId: ride.id);
    }
  }

  Future<void> cancelRide(Ride ride, List<Booking> bookings) async {
    await rideRef(ride.id).update({'status': 'cancelled'});
    for (final b in bookings.where((b) => b.status.holdsSeat)) {
      await _notify(b.riderId, ride.driverId,
          title: 'Ride cancelled',
          body: '${ride.driverName} cancelled the ride to ${ride.destination.label}.',
          rideId: ride.id);
    }
  }

  // ----------------------------------------------------------------- rider

  /// Atomically holds [seats] seats and creates the booking + secret PIN.
  Future<void> requestSeat({
    required AppUser rider,
    required String rideId,
    required int seats,
  }) async {
    if (!rider.canBook) {
      throw RideException('Finish Institute ✓, ID ✓ and Selfie ✓ verification to book seats.');
    }
    final pin = (_rng.nextInt(9000) + 1000).toString();
    late Ride ride;
    await _db.runTransaction((tx) async {
      final rs = await tx.get(rideRef(rideId));
      if (!rs.exists) throw RideException('This ride no longer exists.');
      ride = Ride.fromDoc(rs);
      final bs = await tx.get(bookingRef(rideId, rider.uid));
      if (ride.status != RideStatus.open) throw RideException('This ride is no longer open.');
      if (ride.driverId == rider.uid) throw RideException('You can\'t book your own ride.');
      if (ride.womenOnly && !rider.isFemale) {
        throw RideException('This is a women-only ride.');
      }
      if (ride.myInstituteOnly && ride.driverInstituteId != rider.instituteId) {
        throw RideException('This driver only accepts riders from their institute.');
      }
      if (bs.exists && Booking.fromDoc(bs).status.holdsSeat) {
        throw RideException('You already have a booking on this ride.');
      }
      if (seats < 1 || seats > ride.seatsAvailable) {
        throw RideException(ride.seatsAvailable == 0
            ? 'Sorry — this ride just filled up.'
            : 'Only ${ride.seatsAvailable} seat(s) left.');
      }
      tx.set(bookingRef(rideId, rider.uid), {
        'rideId': rideId,
        'riderId': rider.uid,
        'driverId': ride.driverId,
        'riderName': rider.displayName,
        'riderInstituteId': rider.instituteId,
        'riderBadges': [
          for (final l in VerificationLayer.riderLayers)
            if (rider.approved(l)) l.key,
        ],
        'seats': seats,
        'status': BookingStatus.requested.name,
        'pinAttempts': 0,
        'createdAt': FieldValue.serverTimestamp(),
      });
      tx.set(pinRef(rideId, rider.uid), {'pin': pin, 'riderId': rider.uid});
      tx.update(rideRef(rideId), {
        'seatsAvailable': ride.seatsAvailable - seats,
        'seatTxRider': rider.uid,
      });
    });
    await _notify(ride.driverId, rider.uid,
        title: 'New seat request',
        body: '${rider.displayName} requested $seats seat(s) to ${ride.destination.label}.',
        rideId: rideId);
  }

  /// Rider cancels and releases seats atomically.
  Future<void> cancelBooking({required String rideId, required String riderId}) async {
    String? driverId;
    await _db.runTransaction((tx) async {
      final rs = await tx.get(rideRef(rideId));
      final bs = await tx.get(bookingRef(rideId, riderId));
      if (!rs.exists || !bs.exists) return;
      final b = Booking.fromDoc(bs);
      if (b.status != BookingStatus.requested && b.status != BookingStatus.accepted) {
        throw RideException('This booking can no longer be cancelled.');
      }
      driverId = b.driverId;
      tx.update(bs.reference, {
        'status': BookingStatus.cancelled.name,
        'cancelledAt': FieldValue.serverTimestamp(),
      });
      tx.update(rs.reference, {
        'seatsAvailable': (rs.data()!['seatsAvailable'] as num).toInt() + b.seats,
        'seatTxRider': riderId,
      });
    });
    if (driverId != null) {
      await _notify(driverId!, riderId,
          title: 'Booking cancelled', body: 'A rider cancelled their seat.', rideId: rideId);
    }
  }

  // ---------------------------------------------------------- ratings etc.

  Future<void> rate({
    required String rideId,
    required String fromUid,
    required String toUid,
    required int stars,
    required List<String> tags,
    String? comment,
  }) =>
      _db.collection('ratings').doc('${rideId}_${fromUid}_$toUid').set({
        'rideId': rideId,
        'fromUid': fromUid,
        'toUid': toUid,
        'stars': stars,
        'tags': tags,
        'comment': comment,
        'createdAt': FieldValue.serverTimestamp(),
      });

  Future<RatingSummary> ratingSummary(String uid) async {
    final q = await _db.collection('ratings').where('toUid', isEqualTo: uid).limit(200).get();
    if (q.docs.isEmpty) return RatingSummary.empty;
    var sum = 0;
    final tags = <String, int>{};
    for (final d in q.docs) {
      final r = RideRating.fromMap(d.data());
      sum += r.stars;
      for (final t in r.tags) {
        tags[t] = (tags[t] ?? 0) + 1;
      }
    }
    return RatingSummary(average: sum / q.docs.length, count: q.docs.length, tagCounts: tags);
  }

  // ------------------------------------------------------------ inbox push

  /// In-app notification inbox (`users/{uid}/inbox`). The recipient's app
  /// listens and raises a local notification. On the free Spark plan there
  /// are no Cloud Functions, so this replaces server-sent FCM for
  /// app-to-app events; FCM is still wired for console campaigns and for an
  /// optional free relay (see README).
  Future<void> _notify(String toUid, String fromUid,
      {required String title, required String body, String? rideId}) async {
    try {
      await _db.collection('users').doc(toUid).collection('inbox').add({
        'fromUid': fromUid,
        'title': title,
        'body': body,
        'rideId': rideId,
        'read': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      // Notifications are best-effort; never fail the booking flow on them.
    }
  }
}
