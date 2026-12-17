import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../core/utils/formatters.dart';
import '../models/app_user.dart';
import '../models/verification.dart';
import 'storage_service.dart';

/// Image picked by the user, ready to upload.
class PickedImage {
  const PickedImage({required this.label, required this.bytes});
  final String label;
  final Uint8List bytes;
}

/// Submits verification layers. Images go to private Supabase storage; only
/// object paths + non-sensitive metadata go to Firestore. Each submission
/// sets the layer to `pending` — only admins can mark it `approved`
/// (enforced by `firestore.rules`).
class VerificationService {
  VerificationService(this._db, this._storage);
  final FirebaseFirestore _db;
  final StorageService _storage;

  Future<Map<String, String>> _upload(
      String uid, VerificationLayer layer, List<PickedImage> images) async {
    final paths = <String, String>{};
    for (final img in images) {
      paths[img.label] = await _storage.uploadVerificationImage(
        uid: uid,
        layer: layer.key,
        label: img.label,
        bytes: img.bytes,
      );
    }
    return paths;
  }

  Future<void> _commit({
    required String uid,
    required VerificationLayer layer,
    required Map<String, String> docPaths,
    required Map<String, dynamic> meta,
    Map<String, dynamic> userFields = const {},
    Map<String, dynamic> privateFields = const {},
    List<VerificationLayer> alsoPending = const [],
  }) async {
    final batch = _db.batch();
    final users = _db.collection('users');
    batch.set(
      _db.collection('verificationRequests').doc(VerificationRequest.idFor(uid, layer)),
      {
        'uid': uid,
        'layer': layer.key,
        'status': 'pending',
        'docPaths': docPaths,
        'meta': meta,
        'submittedAt': FieldValue.serverTimestamp(),
        'reviewedAt': null,
        'note': null,
      },
    );
    batch.update(users.doc(uid), {
      'verification.${layer.key}': 'pending',
      for (final l in alsoPending) 'verification.${l.key}': 'pending',
      ...userFields,
    });
    if (privateFields.isNotEmpty) {
      batch.set(users.doc(uid).collection('private').doc('details'), privateFields,
          SetOptions(merge: true));
    }
    await batch.commit();
  }

  /// Layer 1: student ID (front/back) + registration no. + department/campus.
  /// If the Institute layer wasn't auto-verified by email domain, it is sent
  /// for manual review alongside the ID card.
  Future<void> submitStudentId({
    required AppUser user,
    required PickedImage front,
    required PickedImage back,
    required String registrationNumber,
    required String department,
    required String campus,
  }) async {
    final paths = await _upload(user.uid, VerificationLayer.studentId, [front, back]);
    final instituteNeedsReview = !user.approved(VerificationLayer.institute);
    await _commit(
      uid: user.uid,
      layer: VerificationLayer.studentId,
      docPaths: paths,
      meta: {
        'instituteId': user.instituteId,
        'department': department.trim(),
        'campus': campus.trim(),
        // Reviewers compare the full number from the private doc; the
        // request itself only carries a masked copy.
        'registrationMasked': maskId(registrationNumber.trim()),
      },
      userFields: {'department': department.trim(), 'campus': campus.trim()},
      privateFields: {'registrationNumber': registrationNumber.trim()},
      alsoPending: instituteNeedsReview ? [VerificationLayer.institute] : const [],
    );
    if (instituteNeedsReview) {
      await _db
          .collection('verificationRequests')
          .doc(VerificationRequest.idFor(user.uid, VerificationLayer.institute))
          .set({
        'uid': user.uid,
        'layer': VerificationLayer.institute.key,
        'status': 'pending',
        'docPaths': paths,
        'meta': {'instituteId': user.instituteId, 'email': FirebaseAuth.instance.currentUser?.email, 'reason': 'Email domain did not match institute'},
        'submittedAt': FieldValue.serverTimestamp(),
        'reviewedAt': null,
        'note': null,
      });
    }
  }

  /// Layer 2: live selfie captured with the front camera.
  Future<void> submitSelfie({required AppUser user, required PickedImage selfie}) async {
    final paths = await _upload(user.uid, VerificationLayer.selfie, [selfie]);
    await _commit(
      uid: user.uid,
      layer: VerificationLayer.selfie,
      docPaths: paths,
      meta: {'source': 'camera', 'capturedAt': DateTime.now().toIso8601String()},
    );
  }

  /// Layer 3 (drivers): licence + vehicle registration, plate, make/model/
  /// colour, seats and photos. Submitted as two independently-reviewed layers.
  Future<void> submitDriver({
    required AppUser user,
    required PickedImage licenseFront,
    required String licenseNumber,
    required String licenseExpiry,
    required PickedImage registrationCard,
    required List<PickedImage> vehiclePhotos,
    required VehicleInfo vehicle,
  }) async {
    final licPaths = await _upload(user.uid, VerificationLayer.license, [licenseFront]);
    final vehPaths = await _upload(
        user.uid, VerificationLayer.vehicle, [registrationCard, ...vehiclePhotos]);
    final last4 = licenseNumber.trim().length >= 4
        ? licenseNumber.trim().substring(licenseNumber.trim().length - 4)
        : licenseNumber.trim();
    await _commit(
      uid: user.uid,
      layer: VerificationLayer.license,
      docPaths: licPaths,
      meta: {'licenseMasked': maskId(licenseNumber.trim()), 'expiry': licenseExpiry},
      // Only the last 4 digits are kept — Pakistani licence numbers are
      // often the holder's CNIC, which we never store.
      privateFields: {'licenseLast4': last4, 'licenseExpiry': licenseExpiry},
    );
    await _commit(
      uid: user.uid,
      layer: VerificationLayer.vehicle,
      docPaths: vehPaths,
      meta: vehicle.toMap(),
      userFields: {'vehicle': vehicle.toMap(), 'wantsToDrive': true},
    );
  }

  Stream<List<VerificationRequest>> watchMyRequests(String uid) => _db
      .collection('verificationRequests')
      .where('uid', isEqualTo: uid)
      .snapshots()
      .map((q) => q.docs.map(VerificationRequest.fromDoc).toList());
}
