import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';

final _pkr = NumberFormat.decimalPattern('en_PK');
final _time = DateFormat('h:mm a');
final _day = DateFormat('EEE d MMM');

String formatPkr(num amount) => 'Rs ${_pkr.format(amount.round())}';

String formatTime(DateTime t) => _time.format(t);

String formatDeparture(DateTime t) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(t.year, t.month, t.day);
  final diff = day.difference(today).inDays;
  final prefix = switch (diff) {
    0 => 'Today',
    1 => 'Tomorrow',
    _ => _day.format(t),
  };
  return '$prefix · ${_time.format(t)}';
}

String formatCountdown(Duration d) {
  if (d.isNegative) return 'now';
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  if (h > 0) return '${h}h ${m.toString().padLeft(2, '0')}m';
  final s = d.inSeconds.remainder(60);
  return '${m}m ${s.toString().padLeft(2, '0')}s';
}

const _distance = Distance();

double metersBetween(LatLng a, LatLng b) => _distance.as(LengthUnit.Meter, a, b);

/// Simple ETA: straight-line distance × urban detour factor at the current
/// speed (or a 24 km/h Islamabad peak-hour average when stationary).
Duration estimateEta(LatLng from, LatLng to, {double? speedMps}) {
  final meters = metersBetween(from, to) * 1.35;
  final speed = (speedMps != null && speedMps > 2) ? speedMps : 24 / 3.6;
  return Duration(seconds: (meters / speed).round());
}

String formatDistance(double meters) => meters < 1000
    ? '${meters.round()} m'
    : '${(meters / 1000).toStringAsFixed(1)} km';

/// Masks all but the last [visible] characters: "ABC-1234" -> "••••-1234".
String maskId(String value, {int visible = 4}) {
  if (value.length <= visible) return value;
  final tail = value.substring(value.length - visible);
  return '${'•' * math.min(6, value.length - visible)}$tail';
}

String osmLink(LatLng p) =>
    'https://www.openstreetmap.org/?mlat=${p.latitude.toStringAsFixed(6)}&mlon=${p.longitude.toStringAsFixed(6)}#map=17/${p.latitude.toStringAsFixed(6)}/${p.longitude.toStringAsFixed(6)}';

String googleMapsLink(LatLng p) =>
    'https://maps.google.com/?q=${p.latitude.toStringAsFixed(6)},${p.longitude.toStringAsFixed(6)}';
