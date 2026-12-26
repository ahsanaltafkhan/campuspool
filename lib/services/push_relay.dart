import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../core/config/app_config.dart';

/// Calls the free Supabase Edge Function `push`, which sends real FCM push
/// notifications (the Spark plan has no Cloud Functions). Best-effort: the
/// in-app inbox still delivers the message if this fails.
class PushRelay {
  PushRelay({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;

  Uri get _url => Uri.parse('${AppConfig.supabaseUrl}/functions/v1/push');

  Future<void> _call(Map<String, dynamic> body) async {
    if (!AppConfig.isSupabaseConfigured) return;
    try {
      final token = await FirebaseAuth.instance.currentUser?.getIdToken();
      if (token == null) return;
      final res = await _client
          .post(
            _url,
            headers: {
              'Authorization': 'Bearer $token',
              'apikey': AppConfig.supabaseAnonKey,
              'Content-Type': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) debugPrint('Push relay ${res.statusCode}: ${res.body}');
    } catch (e) {
      debugPrint('Push relay skipped: $e');
    }
  }

  /// Push an inbox message the current user just wrote for [toUid].
  Future<void> notify(String toUid, String inboxId) =>
      _call({'action': 'notify', 'toUid': toUid, 'inboxId': inboxId});

  /// Tell the relay rides were posted so it can match saved ride alerts. A
  /// repeating ride sends all its ids at once: one alert, not one per day.
  Future<void> ridesPosted(List<String> rideIds) => _call(rideIds.length == 1
      ? {'action': 'ridePosted', 'rideId': rideIds.first}
      : {'action': 'ridesPosted', 'rideIds': rideIds});
}
