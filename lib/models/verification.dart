import 'package:cloud_firestore/cloud_firestore.dart';

/// Individual verification layers, each with its own badge.
enum VerificationLayer {
  institute('institute', 'Institute'),
  studentId('studentId', 'ID'),
  selfie('selfie', 'Selfie'),
  license('license', 'License'),
  vehicle('vehicle', 'Vehicle');

  const VerificationLayer(this.key, this.badge);
  final String key;
  final String badge;

  static VerificationLayer? fromKey(String k) {
    for (final l in values) {
      if (l.key == k) return l;
    }
    return null;
  }

  static const riderLayers = [institute, studentId, selfie];
  static const driverLayers = [license, vehicle];
}

enum VerificationStatus {
  none,
  pending,
  approved,
  rejected;

  static VerificationStatus parse(Object? v) => switch (v) {
        'pending' => pending,
        'approved' => approved,
        'rejected' => rejected,
        _ => none,
      };
}

/// A submission for one layer, reviewed by an admin.
/// Document id: `{uid}_{layer}` in `verificationRequests`.
class VerificationRequest {
  const VerificationRequest({
    required this.id,
    required this.uid,
    required this.layer,
    required this.status,
    required this.docPaths,
    required this.meta,
    this.submittedAt,
    this.reviewedAt,
    this.note,
  });

  final String id;
  final String uid;
  final VerificationLayer layer;
  final VerificationStatus status;

  /// label -> Supabase storage object path (never a public URL).
  final Map<String, String> docPaths;

  /// Non-sensitive metadata shown to the reviewer (department, make/model…).
  final Map<String, dynamic> meta;
  final DateTime? submittedAt;
  final DateTime? reviewedAt;
  final String? note;

  static String idFor(String uid, VerificationLayer layer) => '${uid}_${layer.key}';

  factory VerificationRequest.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? const {};
    return VerificationRequest(
      id: d.id,
      uid: m['uid'] as String? ?? '',
      layer: VerificationLayer.fromKey(m['layer'] as String? ?? '') ??
          VerificationLayer.studentId,
      status: VerificationStatus.parse(m['status']),
      docPaths: Map<String, String>.from(m['docPaths'] as Map? ?? const {}),
      meta: Map<String, dynamic>.from(m['meta'] as Map? ?? const {}),
      submittedAt: (m['submittedAt'] as Timestamp?)?.toDate(),
      reviewedAt: (m['reviewedAt'] as Timestamp?)?.toDate(),
      note: m['note'] as String?,
    );
  }
}
