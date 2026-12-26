import 'dart:async';

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../core/config/app_config.dart';
import '../core/utils/formatters.dart';
import '../models/ride.dart';

class LocationService {
  LocationService(this._rtdb);
  final FirebaseDatabase _rtdb;

  /// Keyed by driver uid first, so only that driver can ever write it
  /// (see database.rules.json) and nobody can squat a ride's node.
  DatabaseReference _live(String driverId, String rideId) =>
      _rtdb.ref('liveRides/$driverId/$rideId');

  /// Requests foreground location permission. Returns a user-facing error
  /// message, or null if granted.
  Future<String?> ensurePermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return 'Turn on Location services to share your live position.';
    }
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) {
      p = await Geolocator.requestPermission();
    }
    if (p == LocationPermission.denied) return 'Location permission was denied.';
    if (p == LocationPermission.deniedForever) {
      return 'Location permission is permanently denied. Enable it in Settings.';
    }
    return null;
  }

  Future<LatLng?> currentLatLng() async {
    if (await ensurePermission() != null) return null;
    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );
      return LatLng(p.latitude, p.longitude);
    } catch (_) {
      final last = await Geolocator.getLastKnownPosition();
      return last == null ? null : LatLng(last.latitude, last.longitude);
    }
  }

  /// Streams the driver's position to RTDB `liveRides/{rideId}`, throttled
  /// by time AND distance so a 40-minute ride costs only a few hundred tiny
  /// writes — comfortably inside the Spark plan's RTDB limits.
  StreamSubscription<Position> startPublishing({
    required String rideId,
    required String driverId,
    void Function(Object error)? onError,
    void Function()? onSent,
    bool lowData = false,
  }) {
    // Low Data Mode: update about every 20 s / 100 m instead of 8 s / 35 m.
    final minInterval =
        lowData ? const Duration(seconds: 20) : AppConfig.liveLocationMinInterval;
    final minDistance = lowData ? 100.0 : AppConfig.liveLocationMinDistanceMeters;
    LatLng? lastSent;
    DateTime lastAt = DateTime.fromMillisecondsSinceEpoch(0);
    return Geolocator.getPositionStream(
      locationSettings: AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: lowData ? 40 : 15,
        intervalDuration: Duration(seconds: lowData ? 10 : 4),
        // Keeps running with the screen off or another app (maps, music) in
        // front. The notification stays until the ride is completed.
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'Your ride is live',
          notificationText: 'Riders can see your position until you complete the ride.',
          notificationChannelName: 'Live ride',
          notificationIcon: AndroidResource(name: 'ic_stat_campuspool', defType: 'drawable'),
          color: Color(0xFF007AFF),
          enableWakeLock: true,
          setOngoing: true,
        ),
      ),
    ).listen(
      (pos) {
        final here = LatLng(pos.latitude, pos.longitude);
        final now = DateTime.now();
        final moved = lastSent == null ? double.infinity : metersBetween(lastSent!, here);
        final elapsed = now.difference(lastAt);
        if (moved < minDistance && elapsed < minInterval) {
          return;
        }
        // Even when stationary, refresh at most every 30 s to show liveness.
        if (moved < 5 && elapsed < const Duration(seconds: 30)) return;
        lastSent = here;
        lastAt = now;
        _live(driverId, rideId).set({
          'lat': double.parse(pos.latitude.toStringAsFixed(6)),
          'lng': double.parse(pos.longitude.toStringAsFixed(6)),
          'heading': pos.heading.isFinite ? pos.heading.roundToDouble() : null,
          'speed': pos.speed.isFinite ? double.parse(pos.speed.toStringAsFixed(1)) : null,
          'updatedAt': ServerValue.timestamp,
        }).then((_) => onSent?.call(), onError: (Object e) => onError?.call(e));
      },
      onError: (Object e) => onError?.call(e),
    );
  }

  Stream<LivePosition?> watchLive(String driverId, String rideId) =>
      _live(driverId, rideId).onValue.map((e) => LivePosition.fromRtdb(e.snapshot.value));

  Future<void> clearLive(String driverId, String rideId) =>
      _live(driverId, rideId).remove();
}
