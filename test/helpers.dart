import 'dart:io';
import 'dart:ui' as ui;

import 'package:campuspool/core/theme/app_theme.dart';
import 'package:campuspool/models/app_user.dart';
import 'package:campuspool/models/ride.dart';
import 'package:campuspool/models/seat.dart';
import 'package:campuspool/models/verification.dart';
import 'package:campuspool/services/ride_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pass --dart-define=RENDER_DIR=D:/out to also save PNGs for visual review.
const renderDir = String.fromEnvironment('RENDER_DIR');

/// Real fonts, so text has its true width in overflow checks.
Future<void> loadFonts() async {
  final fonts = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  Future<void> load(String family, List<String> files) {
    final l = FontLoader(family);
    for (final name in files) {
      final f = File('$fonts/$name');
      if (f.existsSync()) l.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    }
    return l.load();
  }

  const roboto = ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf'];
  for (final family in ['Roboto', 'CupertinoSystemText', 'CupertinoSystemDisplay']) {
    await load(family, roboto);
  }
  await load('MaterialIcons', ['MaterialIcons-Regular.otf']);
  final cupertino = await rootBundle.load('packages/cupertino_icons/assets/CupertinoIcons.ttf');
  await (FontLoader('packages/cupertino_icons/CupertinoIcons')..addFont(Future.value(cupertino))).load();
}

final _shot = GlobalKey();

/// Styles without a family fall back to the platform font on a phone, but to
/// a block-glyph font in tests.
ThemeData _roboto(ThemeData t) => t.copyWith(
      textTheme: t.textTheme.apply(fontFamily: 'Roboto'),
      primaryTextTheme: t.primaryTextTheme.apply(fontFamily: 'Roboto'),
    );

Widget wrap(Widget child, {bool dark = false}) => RepaintBoundary(
      key: _shot,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _roboto(dark ? AppTheme.dark() : AppTheme.light()),
        home: child,
      ),
    );

void setScreen(WidgetTester t, Size size, {double text = 1}) {
  t.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  t.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(() {
    t.view.reset();
    t.platformDispatcher.clearTextScaleFactorTestValue();
  });
}

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 300));
  }
}

Future<void> shoot(WidgetTester t, String name) async {
  if (renderDir.isEmpty) return;
  await t.runAsync(() async {
    final img = await (_shot.currentContext!.findRenderObject()! as RenderRepaintBoundary)
        .toImage(pixelRatio: 2);
    final b = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$renderDir/$name.png').writeAsBytesSync(b!.buffer.asUint8List());
  });
}

const car = VehicleInfo(
    make: 'Suzuki', model: 'Cultus', color: 'Red', plate: 'LEB-1234', seats: 4);
const bike = VehicleInfo(
    type: VehicleType.bike, make: 'Honda', model: 'CD 70', color: 'Blue', plate: 'RIN-55', seats: 1);

AppUser user({
  String uid = 'me',
  String gender = 'female',
  VehicleInfo? vehicle,
  DateTime? licence,
}) =>
    AppUser(
      uid: uid,
      email: '',
      displayName: 'Sara Khan',
      instituteId: 'nust',
      gender: gender,
      vehicle: vehicle,
      wantsToDrive: vehicle != null,
      licenseExpiresAt: licence,
      verification: {for (final l in VerificationLayer.values) l: VerificationStatus.approved},
    );

Ride ride(SeatMap seats, {VehicleInfo vehicle = car, bool womenOnly = false}) => Ride(
      id: 'r1',
      driverId: 'driver',
      driverName: 'Ali Raza',
      driverInstituteId: 'nust',
      driverBadges: const ['institute', 'license', 'vehicle'],
      vehicle: vehicle,
      origin: const Place(label: 'G-10 Markaz', lat: 33.67, lng: 73.01),
      destination: const Place(label: 'NUST H-12', lat: 33.64, lng: 72.99),
      departureAt: DateTime.now().add(const Duration(days: 1)),
      seatsTotal: openSeats(seats),
      seatsAvailable: openSeats(seats),
      farePerSeat: 150,
      womenOnly: womenOnly,
      myInstituteOnly: false,
      status: RideStatus.open,
      seatMap: seats,
    );

class FakeRides implements RideRepository {
  Map<String, String>? seatGenders;
  int? seats;

  @override
  Future<void> requestSeat({
    required AppUser rider,
    required String rideId,
    required int seats,
    Map<String, String> seatGenders = const {},
    int? offerFare,
    Place? pickup,
  }) async {
    this.seats = seats;
    this.seatGenders = Map.of(seatGenders);
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}
