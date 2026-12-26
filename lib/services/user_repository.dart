import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/constants/islamabad_institutes.dart';
import '../core/constants/legal.dart';
import '../core/utils/repeat.dart';
import '../models/app_user.dart';
import '../models/institute.dart';
import '../models/verification.dart';

class UserRepository {
  UserRepository(this._db);
  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> userRef(String uid) =>
      _db.collection('users').doc(uid);

  DocumentReference<Map<String, dynamic>> privateRef(String uid) =>
      userRef(uid).collection('private').doc('details');

  Stream<AppUser?> watchUser(String uid) => userRef(uid)
      .snapshots()
      .map((s) => s.exists ? AppUser.fromDoc(s) : null);

  Future<AppUser?> getUser(String uid) async {
    final s = await userRef(uid).get();
    return s.exists ? AppUser.fromDoc(s) : null;
  }

  /// Institutes from Firestore (extensible), falling back to the built-in list.
  Stream<List<Institute>> watchInstitutes() => _db
          .collection('institutes')
          .where('active', isEqualTo: true)
          .snapshots()
          .map((q) {
        if (q.docs.isEmpty) return islamabadInstitutes;
        final list = q.docs.map((d) => Institute.fromMap(d.id, d.data())).toList()
          ..sort((a, b) => a.shortName.compareTo(b.shortName));
        return list;
      });

  /// Creates the profile. The Institute layer is auto-approved only when the
  /// verified email matches the institute's domain — `firestore.rules`
  /// re-checks this against `institutes/{id}.emailRegex`, so it can't be faked.
  Future<void> createProfile({
    required String uid,
    required String email,
    required bool emailVerified,
    required String displayName,
    required Institute institute,
    required String gender,
    required bool wantsToDrive,
  }) async {
    final verification = AppUser.initialVerification();
    if (emailVerified && institute.matchesEmail(email)) {
      verification[VerificationLayer.institute.key] = 'approved';
    }
    // Email stays in the owner-only private doc, never on the public profile.
    await privateRef(uid).set({
      'email': email.toLowerCase(),
      // Record of consent to the Terms and Privacy Policy shown at sign-up.
      'termsVersion': legalVersion,
      'termsAcceptedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    await userRef(uid).set({
      'displayName': displayName.trim(),
      'instituteId': institute.id,
      'gender': gender,
      'wantsToDrive': wantsToDrive,
      'verification': verification,
      'suspended': false,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> updateBasics(String uid, {String? displayName, bool? wantsToDrive}) =>
      userRef(uid).update({
        if (displayName != null) 'displayName': displayName.trim(),
        'wantsToDrive': ?wantsToDrive,
      });

  /// Expiry typed as text before v1.2 (owner-only document).
  Future<DateTime?> legacyLicenseExpiry(String uid) async =>
      parseExpiry((await privateRef(uid).get()).data()?['licenseExpiry'] as String?);

  // ---------------------------------------------------------------- blocks

  CollectionReference<Map<String, dynamic>> _blocks(String uid) =>
      userRef(uid).collection('blocks');

  /// People [uid] has blocked: uid → name. Private to the owner.
  Stream<Map<String, String>> watchBlocks(String uid) => _blocks(uid)
      .snapshots()
      .map((q) => {for (final d in q.docs) d.id: d.data()['name'] as String? ?? 'Student'});

  Future<void> block(String uid, String other, String name) => _blocks(uid)
      .doc(other)
      .set({'name': name, 'createdAt': FieldValue.serverTimestamp()});

  Future<void> unblock(String uid, String other) => _blocks(uid).doc(other).delete();

  Future<List<TrustedContact>> trustedContacts(String uid) async {
    final s = await privateRef(uid).get();
    final list = (s.data()?['trustedContacts'] as List?) ?? const [];
    return list
        .whereType<Map>()
        .map((m) => TrustedContact.fromMap(Map<String, dynamic>.from(m)))
        .toList();
  }

  Stream<List<TrustedContact>> watchTrustedContacts(String uid) =>
      privateRef(uid).snapshots().map((s) {
        final list = (s.data()?['trustedContacts'] as List?) ?? const [];
        return list
            .whereType<Map>()
            .map((m) => TrustedContact.fromMap(Map<String, dynamic>.from(m)))
            .toList();
      });

  Future<void> saveTrustedContacts(String uid, List<TrustedContact> contacts) =>
      privateRef(uid).set(
        {'trustedContacts': contacts.map((c) => c.toMap()).toList()},
        SetOptions(merge: true),
      );

  Future<void> addFcmToken(String uid, String token) => privateRef(uid).set(
        {'fcmTokens': FieldValue.arrayUnion([token])},
        SetOptions(merge: true),
      );
}
