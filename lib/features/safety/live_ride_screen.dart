import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/liquid_glass.dart';
import '../../core/widgets/slide_to_confirm.dart';
import '../../core/widgets/states.dart';
import '../../models/app_user.dart';
import '../../models/ride.dart';
import '../../providers/feature_providers.dart';
import '../../providers/providers.dart';
import '../../services/settings_service.dart';
import '../map/osm_map.dart';
import 'sos_sheet.dart';

/// Active-ride view for both driver and riders: live driver position from
/// Realtime Database, ETA, plate, SOS slider and confidential reporting.
class LiveRideScreen extends ConsumerWidget {
  const LiveRideScreen({super.key, required this.rideId});
  final String rideId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ride = ref.watch(rideProvider(rideId));
    final me = ref.watch(profileProvider).value;
    return Scaffold(
      body: AsyncView<Ride?>(
        value: ride,
        data: (r) => (r == null || me == null)
            ? const EmptyView(icon: Icons.search_off_rounded, title: 'Ride not found')
            : _LiveBody(ride: r, me: me),
      ),
    );
  }
}

class _LiveBody extends ConsumerStatefulWidget {
  const _LiveBody({required this.ride, required this.me});
  final Ride ride;
  final AppUser me;

  @override
  ConsumerState<_LiveBody> createState() => _LiveBodyState();
}

class _LiveBodyState extends ConsumerState<_LiveBody> {
  final _map = MapController();
  StreamSubscription<Position>? _publisher;
  Timer? _ticker;
  bool _follow = true;
  String? _publishError;

  bool get _isDriver => widget.ride.driverId == widget.me.uid;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) setState(() {});
    });
    if (_isDriver && widget.ride.status == RideStatus.active) _startPublishing();
  }

  @override
  void didUpdateWidget(covariant _LiveBody old) {
    super.didUpdateWidget(old);
    if (_isDriver) {
      if (widget.ride.status == RideStatus.active && _publisher == null) _startPublishing();
      if (widget.ride.status != RideStatus.active) _stopPublishing();
    }
  }

  Future<void> _startPublishing() async {
    final loc = ref.read(locationServiceProvider);
    final err = await loc.ensurePermission();
    if (err != null) {
      if (mounted) setState(() => _publishError = err);
      return;
    }
    _publisher = loc.startPublishing(
      rideId: widget.ride.id,
      driverId: widget.me.uid,
      lowData: ref.read(settingsProvider).lowData,
      onError: (e) {
        if (mounted) setState(() => _publishError = friendlyError(e));
      },
    );
    if (mounted) setState(() => _publishError = null);
  }

  void _stopPublishing() {
    _publisher?.cancel();
    _publisher = null;
  }

  @override
  void dispose() {
    _stopPublishing();
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ride = widget.ride;
    final live = ref.watch(livePositionProvider((ride.driverId, ride.id))).value;
    final booking = _isDriver ? null : ref.watch(myBookingProvider(ride.id)).value;
    final boarded = _isDriver || booking?.status == BookingStatus.boarded;
    final LatLng target = boarded ? ride.destination.latLng : ride.origin.latLng;

    final car = live?.latLng;
    if (car != null && _follow) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          _map.move(car, _map.camera.zoom < 13 ? 15 : _map.camera.zoom);
        } catch (_) {}
      });
    }
    // ETA along the real road route when we have one: remaining route
    // distance from the point nearest the car, at the current speed.
    final route = ref.watch(rideRouteProvider(ride)).value;
    Duration? eta;
    List<LatLng>? remaining;
    if (car != null) {
      if (boarded && route != null && !route.estimated && route.points.length > 1) {
        var idx = 0;
        var best = double.infinity;
        for (var i = 0; i < route.points.length; i++) {
          final d = metersBetween(car, route.points[i]);
          if (d < best) {
            best = d;
            idx = i;
          }
        }
        remaining = [car, ...route.points.sublist(idx)];
        var meters = 0.0;
        for (var i = 1; i < remaining.length; i++) {
          meters += metersBetween(remaining[i - 1], remaining[i]);
        }
        final speed = (live?.speed != null && live!.speed! > 2) ? live.speed! : 24 / 3.6;
        eta = Duration(seconds: (meters / speed).round());
      } else {
        eta = estimateEta(car, target, speedMps: live?.speed);
      }
    }
    final age = live == null ? null : DateTime.now().difference(live.updatedAt);
    final topPad = MediaQuery.paddingOf(context).top;

    return Stack(
      children: [
        Positioned.fill(
          child: FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: car ?? ride.origin.latLng,
              initialZoom: 14,
              onPositionChanged: (_, hasGesture) {
                if (hasGesture && _follow) setState(() => _follow = false);
              },
            ),
            children: [
              const AppTileLayer(),
              PolylineLayer(polylines: [
                if (route != null && !route.estimated)
                  routePolyline(route.points, color: context.tint.withValues(alpha: 0.35), width: 6),
                if (remaining != null)
                  routePolyline(remaining, color: context.tint, width: 6)
                else
                  routePolyline([car ?? ride.origin.latLng, target], color: context.tint, dashed: true),
              ]),
              MarkerLayer(markers: [
                Marker(
                  point: ride.origin.latLng,
                  width: 28,
                  height: 28,
                  child: const PinMarker(color: AppColors.green, icon: Icons.trip_origin_rounded),
                ),
                Marker(
                  point: ride.destination.latLng,
                  width: 30,
                  height: 30,
                  child: const PinMarker(color: AppColors.red, icon: Icons.school_rounded),
                ),
                if (car != null)
                  Marker(
                    point: car,
                    width: 44,
                    height: 44,
                    child: Transform.rotate(
                      angle: (live?.heading ?? 0) * 3.14159 / 180,
                      child: const PinMarker(
                        color: AppColors.blue,
                        icon: Icons.navigation_rounded,
                        label: 'Driver location',
                      ),
                    ),
                  ),
              ]),
              const OsmAttribution(),
            ],
          ),
        ),
        Positioned(
          top: topPad + 8,
          left: 12,
          right: 12,
          child: Row(
            children: [
              GlassIconButton(
                icon: Icons.arrow_back_rounded,
                tooltip: 'Back',
                onTap: () => context.pop(),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: LiquidGlass(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  borderRadius: BorderRadius.circular(16),
                  child: Row(
                    children: [
                      Icon(
                        live == null ? Icons.location_searching_rounded : Icons.sensors_rounded,
                        size: 18,
                        color: live == null ? AppColors.orange : AppColors.green,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _isDriver
                              ? (_publishError ??
                                  (ride.status == RideStatus.active
                                      ? 'Sharing live location'
                                      : 'Start the ride to share location'))
                              : (live == null
                                  ? 'Waiting for driver location…'
                                  : 'Updated ${formatCountdown(age!).replaceAll('now', '0s')} ago'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600).tabularFigures,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GlassIconButton(
                icon: _follow ? Icons.gps_fixed_rounded : Icons.gps_not_fixed_rounded,
                tooltip: 'Follow car',
                onTap: () => setState(() => _follow = true),
              ),
            ],
          ),
        ),
        Positioned(
          left: 12,
          right: 12,
          bottom: MediaQuery.paddingOf(context).bottom + 12,
          child: LiquidGlass(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(boarded ? 'ETA to ${ride.destination.label}' : 'Driver ETA to pickup',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: context.secondaryLabel, fontSize: 12.5)),
                          Text(
                            eta == null ? '—' : '${eta.inMinutes.clamp(1, 999)} min',
                            style: context.text.headlineMedium.tabularFigures,
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: context.isDark ? Colors.white : Colors.black,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        ride.vehicle.plate,
                        semanticsLabel: 'Plate ${ride.vehicle.plate}',
                        style: TextStyle(
                          color: context.isDark ? Colors.black : Colors.white,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.2,
                          fontFeatures: tabular,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text('${ride.vehicle.title} · ${ride.driverName}',
                    style: TextStyle(color: context.secondaryLabel)),
                const SizedBox(height: 14),
                SlideToConfirm(
                  label: 'Slide for SOS',
                  onConfirmed: () => runSos(context, ref, me: widget.me, ride: ride),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    TextButton.icon(
                      onPressed: () => context.push(
                          '/report?rideId=${ride.id}${_isDriver ? '' : '&about=${ride.driverId}'}'),
                      icon: const Icon(Icons.flag_outlined, size: 18),
                      label: const Text('Report'),
                    ),
                    const Spacer(),
                    if (_isDriver)
                      TextButton.icon(
                        onPressed: () => context.push('/ride/${ride.id}/manage'),
                        icon: const Icon(Icons.groups_rounded, size: 18),
                        label: const Text('Riders & boarding'),
                      )
                    else
                      TextButton.icon(
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          context.push('/contacts');
                        },
                        icon: const Icon(Icons.shield_outlined, size: 18),
                        label: const Text('Trusted contacts'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
