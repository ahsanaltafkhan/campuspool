import 'package:latlong2/latlong.dart';

class Institute {
  const Institute({
    required this.id,
    required this.name,
    required this.shortName,
    required this.campus,
    required this.emailDomains,
    required this.lat,
    required this.lng,
    this.active = true,
  });

  final String id;
  final String name;
  final String shortName;
  final String campus;
  final List<String> emailDomains;
  final double lat;
  final double lng;
  final bool active;

  LatLng get latLng => LatLng(lat, lng);

  /// True when [email]'s domain equals, or is a sub-domain of, one of
  /// [emailDomains].
  bool matchesEmail(String email) {
    final at = email.lastIndexOf('@');
    if (at < 0) return false;
    final domain = email.substring(at + 1).trim().toLowerCase();
    return emailDomains.any((d) => domain == d || domain.endsWith('.$d'));
  }

  /// Regex mirrored into Firestore so `firestore.rules` can auto-verify the
  /// Institute layer when the signed-in, verified email matches.
  String get emailRegex {
    final alternatives = emailDomains
        .map((d) => d.toLowerCase().replaceAll('.', r'\.'))
        .join('|');
    return r'^[^@]+@([a-z0-9-]+\.)*(' + alternatives + r')$';
  }

  factory Institute.fromMap(String id, Map<String, dynamic> m) => Institute(
        id: id,
        name: (m['name'] as String?) ?? id,
        shortName: (m['shortName'] as String?) ?? id,
        campus: (m['campus'] as String?) ?? '',
        emailDomains:
            ((m['emailDomains'] as List?) ?? const []).whereType<String>().toList(),
        lat: (m['lat'] as num?)?.toDouble() ?? 33.6844,
        lng: (m['lng'] as num?)?.toDouble() ?? 73.0479,
        active: (m['active'] as bool?) ?? true,
      );

  Map<String, dynamic> toMap() => {
        'name': name,
        'shortName': shortName,
        'campus': campus,
        'emailDomains': emailDomains,
        'emailRegex': emailRegex,
        'lat': lat,
        'lng': lng,
        'active': active,
      };
}
