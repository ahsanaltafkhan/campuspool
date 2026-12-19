import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:latlong2/latlong.dart';

import 'ride.dart';

/// Saved place (Home, Campus, Hostel, or custom), stored in the owner-only
/// `users/{uid}/private/places` document.
enum PlaceKind {
  home('Home'),
  campus('Campus'),
  hostel('Hostel'),
  other('Other');

  const PlaceKind(this.label);
  final String label;

  static PlaceKind parse(Object? v) {
    for (final k in values) {
      if (k.name == v) return k;
    }
    return other;
  }
}

class SavedPlace {
  const SavedPlace({required this.kind, required this.place, this.name});
  final PlaceKind kind;
  final Place place;

  /// Custom name for [PlaceKind.other].
  final String? name;

  String get title => kind == PlaceKind.other ? (name ?? place.label) : kind.label;

  factory SavedPlace.fromMap(Map<String, dynamic> m) => SavedPlace(
        kind: PlaceKind.parse(m['kind']),
        name: m['name'] as String?,
        place: Place.fromMap(Map<String, dynamic>.from(m['place'] as Map? ?? const {})),
      );

  Map<String, dynamic> toMap() => {
        'kind': kind.name,
        'name': ?name,
        'place': place.toMap(),
      };
}

/// Saved search: "G-10 → NUST, weekdays before 8:30". `alerts/{id}`.
/// The free push relay matches every newly posted ride against these.
class RideAlert {
  const RideAlert({
    required this.id,
    required this.uid,
    required this.label,
    this.from,
    this.to,
    this.fromRadiusKm = 3,
    this.toRadiusKm = 3,
    this.days = const [1, 2, 3, 4, 5],
    this.afterMinutes,
    this.beforeMinutes,
    this.womenOnly = false,
    this.active = true,
  });

  final String id;
  final String uid;
  final String label;
  final Place? from;
  final Place? to;
  final double fromRadiusKm;
  final double toRadiusKm;

  /// 1 = Monday … 7 = Sunday. Empty = any day.
  final List<int> days;

  /// Minutes after midnight (Pakistan time) of the earliest/latest departure.
  final int? afterMinutes;
  final int? beforeMinutes;
  final bool womenOnly;
  final bool active;

  bool matches(Ride r) {
    const d = Distance();
    if (from != null && d.as(LengthUnit.Meter, from!.latLng, r.origin.latLng) > fromRadiusKm * 1000) {
      return false;
    }
    if (to != null && d.as(LengthUnit.Meter, to!.latLng, r.destination.latLng) > toRadiusKm * 1000) {
      return false;
    }
    if (womenOnly && !r.womenOnly) return false;
    final t = r.departureAt;
    if (days.isNotEmpty && !days.contains(t.weekday)) return false;
    final m = t.hour * 60 + t.minute;
    if (afterMinutes != null && m < afterMinutes!) return false;
    if (beforeMinutes != null && m > beforeMinutes!) return false;
    return true;
  }

  factory RideAlert.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? const {};
    Place? p(String prefix) {
      final lat = (m['${prefix}Lat'] as num?)?.toDouble();
      final lng = (m['${prefix}Lng'] as num?)?.toDouble();
      if (lat == null || lng == null) return null;
      return Place(label: m['${prefix}Label'] as String? ?? '', lat: lat, lng: lng);
    }

    return RideAlert(
      id: d.id,
      uid: m['uid'] as String? ?? '',
      label: m['label'] as String? ?? 'Ride alert',
      from: p('from'),
      to: p('to'),
      fromRadiusKm: (m['fromRadiusKm'] as num?)?.toDouble() ?? 3,
      toRadiusKm: (m['toRadiusKm'] as num?)?.toDouble() ?? 3,
      days: List<int>.from((m['days'] as List?) ?? const []),
      afterMinutes: (m['afterMinutes'] as num?)?.toInt(),
      beforeMinutes: (m['beforeMinutes'] as num?)?.toInt(),
      womenOnly: m['womenOnly'] as bool? ?? false,
      active: m['active'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toMap() => {
        'uid': uid,
        'label': label,
        'fromLabel': from?.label,
        'fromLat': from?.lat,
        'fromLng': from?.lng,
        'toLabel': to?.label,
        'toLat': to?.lat,
        'toLng': to?.lng,
        'fromRadiusKm': fromRadiusKm,
        'toRadiusKm': toRadiusKm,
        'days': days,
        'afterMinutes': afterMinutes,
        'beforeMinutes': beforeMinutes,
        'womenOnly': womenOnly,
        'active': active,
      };
}

/// One chat message on a booking:
/// `rides/{rideId}/bookings/{riderId}/messages/{id}`. Only the rider and
/// the driver can read or write, so nobody needs to share a phone number.
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.fromUid,
    required this.text,
    this.createdAt,
  });

  final String id;
  final String fromUid;
  final String text;
  final DateTime? createdAt;

  factory ChatMessage.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? const {};
    return ChatMessage(
      id: d.id,
      fromUid: m['fromUid'] as String? ?? '',
      text: m['text'] as String? ?? '',
      createdAt: (m['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}

/// Quick replies so riders and drivers can coordinate without typing.
const quickReplies = [
  'I\'m at the pickup point',
  'Running 5 min late',
  'On my way',
  'Which gate?',
  'Thanks! 👍',
];
