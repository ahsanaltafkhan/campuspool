import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'user_repository.dart';

/// Background FCM handler (must be a top-level function).
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // Notification payloads are displayed by the system automatically.
  // Data-only messages could be handled here.
}

/// Push + in-app notifications.
///
/// * FCM: token registration, foreground display, tap handling. Works with
///   Firebase Console campaigns (free) and an optional relay.
/// * Inbox: listens to `users/{uid}/inbox` and raises local notifications
///   for booking requests / acceptances — no Cloud Functions needed.
class NotificationService {
  NotificationService(this._db, this._users);
  final FirebaseFirestore _db;
  final UserRepository _users;
  final _local = FlutterLocalNotificationsPlugin();
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _inboxSub;
  StreamSubscription<RemoteMessage>? _fgSub;
  StreamSubscription<String>? _tokenSub;
  bool _initialised = false;

  /// Emits a rideId when the user taps a notification.
  final _taps = StreamController<String>.broadcast();
  Stream<String> get taps => _taps.stream;

  static const _channel = AndroidNotificationChannel(
    'campuspool_rides',
    'Ride updates',
    description: 'Booking requests, confirmations and ride status',
    importance: Importance.high,
  );

  Future<void> init() async {
    if (_initialised) return;
    _initialised = true;
    await _local.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
      onDidReceiveNotificationResponse: (r) {
        final rideId = r.payload;
        if (rideId != null && rideId.isNotEmpty) _taps.add(rideId);
      },
    );
    await _local
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(_channel);

    _fgSub = FirebaseMessaging.onMessage.listen((m) {
      final n = m.notification;
      if (n != null) _show(n.title ?? 'CampusPool', n.body ?? '', m.data['rideId'] as String?);
    });
    FirebaseMessaging.onMessageOpenedApp.listen((m) {
      final rideId = m.data['rideId'] as String?;
      if (rideId != null) _taps.add(rideId);
    });
  }

  /// Called after sign-in.
  Future<void> attachUser(String uid) async {
    await init();
    try {
      final settings = await FirebaseMessaging.instance.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional) {
        await _local
            .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
            ?.requestNotificationsPermission();
        // FCM 17+: register by Firebase Installation ID (enabled in
        // AndroidManifest via firebase_messaging_installation_id_enabled).
        // The FID is the direct-send target for an optional push relay.
        await _tokenSub?.cancel();
        _tokenSub = FirebaseMessaging.instance.onRegistered
            .listen((fid) => _users.addFcmToken(uid, fid));
        await FirebaseMessaging.instance.register();
      }
    } catch (e) {
      debugPrint('FCM setup skipped: $e');
    }

    final since = Timestamp.now();
    await _inboxSub?.cancel();
    _inboxSub = _db
        .collection('users')
        .doc(uid)
        .collection('inbox')
        .where('createdAt', isGreaterThan: since)
        .snapshots()
        .listen((q) {
      for (final change in q.docChanges) {
        if (change.type != DocumentChangeType.added) continue;
        final d = change.doc.data();
        if (d == null || d['read'] == true) continue;
        _show(d['title'] as String? ?? 'CampusPool', d['body'] as String? ?? '',
            d['rideId'] as String?);
        change.doc.reference.update({'read': true}).ignore();
      }
    }, onError: (Object e) => debugPrint('Inbox listener: $e'));
  }

  Future<void> detachUser() async {
    await _inboxSub?.cancel();
    await _tokenSub?.cancel();
    _inboxSub = null;
  }

  Future<void> _show(String title, String body, String? rideId) => _local.show(
        id: DateTime.now().millisecondsSinceEpoch.remainder(1 << 31),
        title: title,
        body: body,
        payload: rideId,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _channel.id,
            _channel.name,
            channelDescription: _channel.description,
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
      );

  void dispose() {
    _fgSub?.cancel();
    _inboxSub?.cancel();
    _tokenSub?.cancel();
    _taps.close();
  }
}
