import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:latlong2/latlong.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/utils/formatters.dart';
import '../models/app_user.dart';
import '../models/ride.dart';

/// SOS + confidential incident reporting. Incidents are readable only by
/// the reporter and admins.
class SafetyService {
  SafetyService(this._db);
  final FirebaseFirestore _db;

  String composeSosMessage({
    required AppUser me,
    required Ride ride,
    required LatLng? location,
  }) {
    final loc = location == null
        ? 'Location unavailable'
        : '${googleMapsLink(location)}\nOSM: ${osmLink(location)}';
    return '🚨 SOS from ${me.displayName} via CampusPool.\n'
        'I may need help on a shared ride.\n'
        'Live location: $loc\n'
        'Ride: ${ride.origin.label} → ${ride.destination.label}, '
        '${formatDeparture(ride.departureAt)}\n'
        'Vehicle: ${ride.vehicle.title}, plate ${ride.vehicle.plate}\n'
        'Driver: ${ride.driverName}\n'
        'Sent ${DateTime.now().toLocal().toString().substring(0, 16)}';
  }

  /// Records the SOS for the safety team, then returns the composed message
  /// for sharing with trusted contacts.
  Future<String> triggerSos({
    required AppUser me,
    required Ride ride,
    required LatLng? location,
  }) async {
    final message = composeSosMessage(me: me, ride: ride, location: location);
    await _db.collection('incidents').add({
      'type': 'sos',
      'reporterId': me.uid,
      'rideId': ride.id,
      'driverId': ride.driverId,
      'location': location == null
          ? null
          : {'lat': location.latitude, 'lng': location.longitude},
      'vehicle': ride.vehicle.toMap(),
      'route': '${ride.origin.label} → ${ride.destination.label}',
      'status': 'open',
      'createdAt': FieldValue.serverTimestamp(),
    });
    return message;
  }

  Future<bool> smsContacts(List<TrustedContact> contacts, String message) {
    final numbers = contacts.map((c) => c.phone.replaceAll(' ', '')).join(',');
    final uri = Uri(scheme: 'sms', path: numbers, queryParameters: {'body': message});
    return launchUrl(uri);
  }

  Future<bool> call(String number) => launchUrl(Uri(scheme: 'tel', path: number));

  Future<void> shareAnywhere(String message) =>
      SharePlus.instance.share(ShareParams(text: message, subject: 'CampusPool SOS'));

  Future<void> reportIncident({
    required String reporterId,
    required String? rideId,
    required String? aboutUid,
    required String category,
    required String description,
  }) =>
      _db.collection('incidents').add({
        'type': 'report',
        'reporterId': reporterId,
        'rideId': rideId,
        'aboutUid': aboutUid,
        'category': category,
        'description': description.trim(),
        'status': 'open',
        'createdAt': FieldValue.serverTimestamp(),
      });
}

const incidentCategories = [
  'Unsafe driving',
  'Harassment or inappropriate behaviour',
  'Identity mismatch (not the verified person)',
  'Vehicle mismatch (plate / car differs)',
  'Fare dispute',
  'No-show',
  'Other',
];
