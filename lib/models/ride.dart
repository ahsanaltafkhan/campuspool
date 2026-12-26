import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:latlong2/latlong.dart';

import 'app_user.dart';
import 'seat.dart';

class Place {
  const Place({required this.label, required this.lat, required this.lng, this.instituteId});

  final String label;
  final double lat;
  final double lng;
  final String? instituteId;

  LatLng get latLng => LatLng(lat, lng);

  factory Place.fromMap(Map<String, dynamic> m) => Place(
        label: m['label'] as String? ?? '',
        lat: (m['lat'] as num?)?.toDouble() ?? 0,
        lng: (m['lng'] as num?)?.toDouble() ?? 0,
        instituteId: m['instituteId'] as String?,
      );

  Map<String, dynamic> toMap() => {
        'label': label,
        'lat': lat,
        'lng': lng,
        if (instituteId != null) 'instituteId': instituteId,
      };
}

enum RideStatus {
  open,
  active,
  completed,
  cancelled;

  static RideStatus parse(Object? v) => switch (v) {
        'active' => active,
        'completed' => completed,
        'cancelled' => cancelled,
        _ => open,
      };
}

/// `rides/{rideId}`
class Ride {
  const Ride({
    required this.id,
    required this.driverId,
    required this.driverName,
    required this.driverInstituteId,
    required this.driverBadges,
    required this.vehicle,
    required this.origin,
    required this.destination,
    required this.departureAt,
    required this.seatsTotal,
    required this.seatsAvailable,
    required this.farePerSeat,
    required this.womenOnly,
    required this.myInstituteOnly,
    required this.status,
    this.notes,
    this.routePolyline,
    this.routeMeters,
    this.routeSeconds,
    this.seatMap,
    this.seriesId,
  });

  final String id;
  final String driverId;
  final String driverName;
  final String driverInstituteId;

  /// Snapshot of the driver's approved layers at posting time.
  final List<String> driverBadges;
  final VehicleInfo vehicle;
  final Place origin;
  final Place destination;
  final DateTime departureAt;
  final int seatsTotal;
  final int seatsAvailable;

  /// PKR fuel split per seat.
  final int farePerSeat;
  final bool womenOnly;

  /// Driver only accepts riders from their own institute.
  final bool myInstituteOnly;
  final RideStatus status;
  final String? notes;

  /// Road route from OSRM at posting time (Google encoded polyline, 1e5),
  /// so every rider sees the real route without another routing request.
  final String? routePolyline;
  final int? routeMeters;
  final int? routeSeconds;

  /// Seat id → occupancy. Null on rides posted before v1.2.
  final SeatMap? seatMap;

  /// Shared by all dates of a repeating ride.
  final String? seriesId;

  String get heroTag => 'ride-card-$id';

  /// Lowest price a rider may offer (inDrive-style), and the highest.
  int get minOffer => ((farePerSeat * 0.6) / 10).ceil() * 10;
  int get maxOffer => ((farePerSeat * 1.5) / 10).floor() * 10;

  factory Ride.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? const {};
    return Ride(
      id: d.id,
      driverId: m['driverId'] as String? ?? '',
      driverName: m['driverName'] as String? ?? 'Driver',
      driverInstituteId: m['driverInstituteId'] as String? ?? '',
      driverBadges: List<String>.from(m['driverBadges'] as List? ?? const []),
      vehicle: VehicleInfo.fromMap(Map<String, dynamic>.from(m['vehicle'] as Map? ?? const {})),
      origin: Place.fromMap(Map<String, dynamic>.from(m['origin'] as Map? ?? const {})),
      destination:
          Place.fromMap(Map<String, dynamic>.from(m['destination'] as Map? ?? const {})),
      departureAt: (m['departureAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      seatsTotal: (m['seatsTotal'] as num?)?.toInt() ?? 0,
      seatsAvailable: (m['seatsAvailable'] as num?)?.toInt() ?? 0,
      farePerSeat: (m['farePerSeat'] as num?)?.toInt() ?? 0,
      womenOnly: m['womenOnly'] as bool? ?? false,
      myInstituteOnly: m['myInstituteOnly'] as bool? ?? false,
      status: RideStatus.parse(m['status']),
      notes: m['notes'] as String?,
      routePolyline: m['routePolyline'] as String?,
      routeMeters: (m['routeMeters'] as num?)?.toInt(),
      routeSeconds: (m['routeSeconds'] as num?)?.toInt(),
      seatMap: parseSeatMap(m['seatMap']),
      seriesId: m['seriesId'] as String?,
    );
  }
}

enum BookingStatus {
  requested,
  accepted,
  rejected,
  cancelled,
  boarded,
  completed,
  noShow;

  static BookingStatus parse(Object? v) {
    for (final s in values) {
      if (s.name == v) return s;
    }
    return requested;
  }

  bool get holdsSeat => this == requested || this == accepted || this == boarded;
}

/// `rides/{rideId}/bookings/{riderUid}` — one booking per rider per ride.
/// The boarding PIN itself lives in `.../bookings/{riderUid}/secret/pin`,
/// readable only by the rider; the driver submits a guess and the security
/// rules compare it server-side.
class Booking {
  const Booking({
    required this.rideId,
    required this.riderId,
    required this.riderName,
    required this.riderInstituteId,
    required this.riderBadges,
    required this.seats,
    required this.status,
    required this.driverId,
    required this.pinAttempts,
    this.createdAt,
    this.boardedAt,
    this.offerFare,
    this.counterFare,
    this.pickup,
    this.farePerSeat,
    this.rideFrom,
    this.rideTo,
    this.departureAt,
    this.seatGenders = const {},
  });

  final String rideId;
  final String riderId;
  final String riderName;
  final String riderInstituteId;
  final List<String> riderBadges;
  final int seats;
  final BookingStatus status;
  final String driverId;
  final int pinAttempts;
  final DateTime? createdAt;
  final DateTime? boardedAt;

  /// Rider's own price per seat (inDrive-style), if they made an offer.
  final int? offerFare;

  /// Driver's counter-offer per seat, if any.
  final int? counterFare;

  /// Where the rider wants to be picked up (optional).
  final Place? pickup;

  /// Snapshots taken at booking time (for history and receipts).
  final int? farePerSeat;
  final String? rideFrom;
  final String? rideTo;
  final DateTime? departureAt;

  /// Seats this booking holds → gender of the person in each.
  final Map<String, String> seatGenders;

  String? get seatLabels => seatGenders.isEmpty
      ? null
      : seatGenders.keys.map(SeatIds.label).join(', ');

  /// Price per seat the rider will pay if accepted now.
  int agreedFare(int listed) => offerFare ?? farePerSeat ?? listed;

  bool get hasCounter => counterFare != null && counterFare != offerFare;

  Booking withPinAttempts(int n) => Booking(
        rideId: rideId,
        riderId: riderId,
        riderName: riderName,
        riderInstituteId: riderInstituteId,
        riderBadges: riderBadges,
        seats: seats,
        status: status,
        driverId: driverId,
        pinAttempts: n,
        createdAt: createdAt,
        boardedAt: boardedAt,
        offerFare: offerFare,
        counterFare: counterFare,
        pickup: pickup,
        farePerSeat: farePerSeat,
        rideFrom: rideFrom,
        rideTo: rideTo,
        departureAt: departureAt,
        seatGenders: seatGenders,
      );

  factory Booking.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? const {};
    return Booking(
      rideId: m['rideId'] as String? ?? d.reference.parent.parent?.id ?? '',
      riderId: d.id,
      riderName: m['riderName'] as String? ?? 'Rider',
      riderInstituteId: m['riderInstituteId'] as String? ?? '',
      riderBadges: List<String>.from(m['riderBadges'] as List? ?? const []),
      seats: (m['seats'] as num?)?.toInt() ?? 1,
      status: BookingStatus.parse(m['status']),
      driverId: m['driverId'] as String? ?? '',
      pinAttempts: (m['pinAttempts'] as num?)?.toInt() ?? 0,
      createdAt: (m['createdAt'] as Timestamp?)?.toDate(),
      boardedAt: (m['boardedAt'] as Timestamp?)?.toDate(),
      offerFare: (m['offerFare'] as num?)?.toInt(),
      counterFare: (m['counterFare'] as num?)?.toInt(),
      pickup: m['pickup'] is Map
          ? Place.fromMap(Map<String, dynamic>.from(m['pickup'] as Map))
          : null,
      farePerSeat: (m['farePerSeat'] as num?)?.toInt(),
      rideFrom: m['rideFrom'] as String?,
      rideTo: m['rideTo'] as String?,
      departureAt: (m['departureAt'] as Timestamp?)?.toDate(),
      seatGenders: Map<String, String>.from(m['seatGenders'] as Map? ?? const {}),
    );
  }
}

/// Live position published to Realtime Database at `liveRides/{rideId}`.
class LivePosition {
  const LivePosition({
    required this.lat,
    required this.lng,
    required this.updatedAt,
    this.heading,
    this.speed,
  });

  final double lat;
  final double lng;
  final double? heading;
  final double? speed;
  final DateTime updatedAt;

  LatLng get latLng => LatLng(lat, lng);

  static LivePosition? fromRtdb(Object? v) {
    if (v is! Map) return null;
    final lat = (v['lat'] as num?)?.toDouble();
    final lng = (v['lng'] as num?)?.toDouble();
    if (lat == null || lng == null) return null;
    return LivePosition(
      lat: lat,
      lng: lng,
      heading: (v['heading'] as num?)?.toDouble(),
      speed: (v['speed'] as num?)?.toDouble(),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
          (v['updatedAt'] as num?)?.toInt() ?? 0),
    );
  }
}

/// Ratings + reliability tags: `ratings/{rideId}_{fromUid}_{toUid}`.
class RideRating {
  const RideRating({
    required this.fromUid,
    required this.toUid,
    required this.rideId,
    required this.stars,
    required this.tags,
  });

  final String fromUid;
  final String toUid;
  final String rideId;
  final int stars;
  final List<String> tags;

  factory RideRating.fromMap(Map<String, dynamic> m) => RideRating(
        fromUid: m['fromUid'] as String? ?? '',
        toUid: m['toUid'] as String? ?? '',
        rideId: m['rideId'] as String? ?? '',
        stars: (m['stars'] as num?)?.toInt() ?? 0,
        tags: List<String>.from(m['tags'] as List? ?? const []),
      );
}

const reliabilityTags = [
  'On time',
  'Safe driving',
  'Clean car',
  'Friendly',
  'Exact pickup',
  'Paid promptly',
  'Late',
  'No-show',
];

class RatingSummary {
  const RatingSummary({required this.average, required this.count, required this.tagCounts});
  final double average;
  final int count;
  final Map<String, int> tagCounts;

  static const empty = RatingSummary(average: 0, count: 0, tagCounts: {});
}
