// Renders UI to PNG for visual review. Skipped unless RENDER_DIR is defined:
//   flutter test test/render_preview_test.dart --dart-define=RENDER_DIR=D:/out
import 'dart:io';
import 'dart:ui' as ui;

import 'package:campuspool/core/theme/app_theme.dart';
import 'package:campuspool/features/seats/vehicle_seat_view.dart';
import 'package:campuspool/features/seats/vehicle_models.dart';
import 'package:campuspool/models/seat.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const dir = String.fromEnvironment('RENDER_DIR');

Future<void> loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  final fonts = '$root/bin/cache/artifacts/material_fonts';
  for (final (family, file) in [
    ('MaterialIcons', 'MaterialIcons-Regular.otf'),
    ('Roboto', 'Roboto-Regular.ttf'),
  ]) {
    final f = File('$fonts/$file');
    if (!f.existsSync()) continue;
    final l = FontLoader(family)..addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    await l.load();
  }
}

Future<void> snap(WidgetTester t, Widget child, String name,
    {Size size = const Size(390, 440), bool dark = false, int ms = 1600}) async {
  final key = GlobalKey();
  t.view.physicalSize = size * 2;
  t.view.devicePixelRatio = 2;
  await t.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: dark ? AppTheme.dark() : AppTheme.light(),
    home: RepaintBoundary(
      key: key,
      child: Scaffold(body: SingleChildScrollView(padding: const EdgeInsets.all(12), child: child)),
    ),
  ));
  await t.pump(Duration(milliseconds: ms ~/ 2));
  await t.pump(Duration(milliseconds: ms - ms ~/ 2));
  await t.runAsync(() async {
    final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary)
        .toImage(pixelRatio: 2);
    final b = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$dir/$name.png').writeAsBytesSync(b!.buffer.asUint8List());
  });
  await t.pumpWidget(const SizedBox());
}

void main() {
  testWidgets('render', skip: dir.isEmpty, (t) async {
    addTearDown(t.view.reset);
    await t.runAsync(loadFonts);
    const four = {
      'f': SeatFill.open,
      'rl': SeatFill.female,
      'rm': SeatFill.luggage,
      'rr': SeatFill.bookedMale,
    };
    await snap(t, VehicleSeatView(type: VehicleType.car, seats: four, onSeatTap: (_) {}), 'car');
    await snap(t, VehicleSeatView(type: VehicleType.car, seats: four, onSeatTap: (_) {}), 'car_intro', ms: 420);
    await snap(
        t,
        VehicleSeatView(
          type: VehicleType.car,
          seats: const {'f': SeatFill.open, 'rl': SeatFill.open, 'rr': SeatFill.bookedFemale},
          selected: const {'f': 'female'},
          onSeatTap: (_) {},
          bodyColor: vehicleColor('Red'),
        ),
        'car_sel',
        dark: true);
    for (final y in [1.2, 2.5, 3.14, 4.6]) {
      await snap(t, VehicleSeatView(type: VehicleType.car, seats: four, onSeatTap: (_) {}, initialYaw: y, showChips: false, bodyColor: vehicleColor('blue')), 'car_y$y', size: const Size(390, 330));
      await snap(t, VehicleSeatView(type: VehicleType.bike, seats: const {'p': SeatFill.bookedFemale}, initialYaw: y, showChips: false), 'bike_y$y', size: const Size(390, 330));
    }
    await snap(t, VehicleSeatView(type: VehicleType.bike, seats: const {'p': SeatFill.open}, bodyColor: vehicleColor('Red')), 'bike');
    await snap(t, VehicleSeatView(type: VehicleType.bike, seats: const {'p': SeatFill.bookedMale}, bodyColor: vehicleColor('Blue')), 'bike2');
  });
}
