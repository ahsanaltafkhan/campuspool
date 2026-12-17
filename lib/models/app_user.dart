import 'package:cloud_firestore/cloud_firestore.dart';

import 'verification.dart';

class VehicleInfo {
  const VehicleInfo({
    required this.make,
    required this.model,
    required this.color,
    required this.plate,
    required this.seats,
  });

  final String make;
  final String model;
  final String color;

  /// Registration plate. Shown to confirmed riders so they can identify the
  /// car — this is a vehicle identifier, not a personal ID.
  final String plate;
  final int seats;

  String get title => '$color $make $model';

  factory VehicleInfo.fromMap(Map<String, dynamic> m) => VehicleInfo(
        make: m['make'] as String? ?? '',
        model: m['model'] as String? ?? '',
        color: m['color'] as String? ?? '',
        plate: m['plate'] as String? ?? '',
        seats: (m['seats'] as num?)?.toInt() ?? 3,
      );

  Map<String, dynamic> toMap() => {
        'make': make,
        'model': model,
        'color': color,
        'plate': plate,
        'seats': seats,
      };
}

/// Public profile at `users/{uid}`. Sensitive data (registration number,
/// licence digits, trusted contacts) lives in `users/{uid}/private/details`,
/// readable only by the owner and admins.
class AppUser {
  const AppUser({
    required this.uid,
    required this.email,
    required this.displayName,
    required this.verification,
    this.instituteId,
    this.department,
    this.campus,
    this.gender,
    this.vehicle,
    this.wantsToDrive = false,
    this.suspended = false,
    this.suspendedReason,
    this.notes = const {},
    this.createdAt,
  });

  final String uid;
  final String email;
  final String displayName;
  final String? instituteId;
  final String? department;
  final String? campus;

  /// 'female' | 'male' | 'other' — used only for women-only rides.
  final String? gender;
  final VehicleInfo? vehicle;
  final bool wantsToDrive;
  final bool suspended;
  final String? suspendedReason;
  final Map<VerificationLayer, VerificationStatus> verification;

  /// Reviewer notes per layer (e.g. why something was rejected).
  final Map<String, String> notes;
  final DateTime? createdAt;

  VerificationStatus status(VerificationLayer l) =>
      verification[l] ?? VerificationStatus.none;

  bool approved(VerificationLayer l) => status(l) == VerificationStatus.approved;

  /// Riders: Institute + Student ID + Selfie approved, not suspended.
  bool get canBook =>
      !suspended && VerificationLayer.riderLayers.every(approved);

  /// Drivers: everything riders need, plus License + Vehicle.
  bool get canDrive =>
      canBook && VerificationLayer.driverLayers.every(approved) && vehicle != null;

  bool get isFemale => gender == 'female';

  String get firstName => displayName.split(' ').first;

  factory AppUser.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? const {};
    final v = Map<String, dynamic>.from(m['verification'] as Map? ?? const {});
    return AppUser(
      uid: d.id,
      email: m['email'] as String? ?? '',
      displayName: m['displayName'] as String? ?? 'Student',
      instituteId: m['instituteId'] as String?,
      department: m['department'] as String?,
      campus: m['campus'] as String?,
      gender: m['gender'] as String?,
      vehicle: m['vehicle'] is Map
          ? VehicleInfo.fromMap(Map<String, dynamic>.from(m['vehicle'] as Map))
          : null,
      wantsToDrive: m['wantsToDrive'] as bool? ?? false,
      suspended: m['suspended'] as bool? ?? false,
      suspendedReason: m['suspendedReason'] as String?,
      verification: {
        for (final l in VerificationLayer.values)
          l: VerificationStatus.parse(v[l.key]),
      },
      notes: Map<String, String>.from(m['verificationNotes'] as Map? ?? const {}),
      createdAt: (m['createdAt'] as Timestamp?)?.toDate(),
    );
  }

  static Map<String, dynamic> initialVerification() => {
        for (final l in VerificationLayer.values) l.key: 'none',
      };
}

class TrustedContact {
  const TrustedContact({required this.name, required this.phone});
  final String name;
  final String phone;

  factory TrustedContact.fromMap(Map<String, dynamic> m) => TrustedContact(
        name: m['name'] as String? ?? '',
        phone: m['phone'] as String? ?? '',
      );

  Map<String, dynamic> toMap() => {'name': name, 'phone': phone};
}
