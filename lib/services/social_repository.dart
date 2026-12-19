import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/extras.dart';
import 'push_relay.dart';

/// Chat per booking, ride alerts and saved places.
class SocialRepository {
  SocialRepository(this._db, this._push);
  final FirebaseFirestore _db;
  final PushRelay _push;

  // ------------------------------------------------------------------ chat

  CollectionReference<Map<String, dynamic>> _messages(String rideId, String riderId) =>
      _db.collection('rides').doc(rideId).collection('bookings').doc(riderId).collection('messages');

  Stream<List<ChatMessage>> watchMessages(String rideId, String riderId) =>
      _messages(rideId, riderId)
          .orderBy('createdAt')
          .limitToLast(200)
          .snapshots()
          .map((q) => q.docs.map(ChatMessage.fromDoc).toList());

  Future<void> sendMessage({
    required String rideId,
    required String riderId,
    required String fromUid,
    required String toUid,
    required String fromName,
    required String text,
  }) async {
    final t = text.trim();
    if (t.isEmpty) return;
    await _messages(rideId, riderId).add({
      'fromUid': fromUid,
      'text': t.length > 500 ? t.substring(0, 500) : t,
      'createdAt': FieldValue.serverTimestamp(),
    });
    try {
      final inbox = await _db.collection('users').doc(toUid).collection('inbox').add({
        'fromUid': fromUid,
        'title': '💬 $fromName',
        'body': t.length > 120 ? '${t.substring(0, 120)}…' : t,
        'rideId': rideId,
        'kind': 'chat',
        'read': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
      await _push.notify(toUid, inbox.id);
    } catch (_) {/* best-effort */}
  }

  // ---------------------------------------------------------------- alerts

  CollectionReference<Map<String, dynamic>> get _alerts => _db.collection('alerts');

  Stream<List<RideAlert>> watchAlerts(String uid) => _alerts
      .where('uid', isEqualTo: uid)
      .limit(20)
      .snapshots()
      .map((q) => q.docs.map(RideAlert.fromDoc).toList());

  Future<void> saveAlert(RideAlert a) {
    final data = {...a.toMap(), 'updatedAt': FieldValue.serverTimestamp()};
    return a.id.isEmpty ? _alerts.add(data) : _alerts.doc(a.id).set(data);
  }

  Future<void> setAlertActive(String id, bool active) =>
      _alerts.doc(id).update({'active': active, 'updatedAt': FieldValue.serverTimestamp()});

  Future<void> deleteAlert(String id) => _alerts.doc(id).delete();

  // ---------------------------------------------------------- saved places

  DocumentReference<Map<String, dynamic>> _places(String uid) =>
      _db.collection('users').doc(uid).collection('private').doc('places');

  Stream<List<SavedPlace>> watchPlaces(String uid) => _places(uid).snapshots().map((s) {
        final list = (s.data()?['places'] as List?) ?? const [];
        return list
            .whereType<Map>()
            .map((m) => SavedPlace.fromMap(Map<String, dynamic>.from(m)))
            .toList();
      });

  Future<void> savePlaces(String uid, List<SavedPlace> places) =>
      _places(uid).set({'places': places.map((p) => p.toMap()).toList()});
}
