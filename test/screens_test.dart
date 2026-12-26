import 'package:campuspool/core/constants/islamabad_institutes.dart';
import 'package:campuspool/features/profile/delete_account_screen.dart';
import 'package:campuspool/features/profile/legal_screen.dart';
import 'package:campuspool/features/rides/book_sheet.dart';
import 'package:campuspool/features/rides/offer_ride_screen.dart';
import 'package:campuspool/features/seats/vehicle_seat_view.dart';
import 'package:campuspool/features/verification/driver_verification_screen.dart';
import 'package:campuspool/models/app_user.dart';
import 'package:campuspool/models/ride.dart';
import 'package:campuspool/models/seat.dart';
import 'package:campuspool/providers/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

Widget app(Widget child, AppUser me, {Ride? live, FakeRides? repo, bool dark = false}) =>
    ProviderScope(
      overrides: [
        profileProvider.overrideWith((_) => Stream.value(me)),
        institutesProvider.overrideWith((_) => Stream.value(islamabadInstitutes)),
        rideProvider.overrideWith((_, _) => Stream.value(live)),
        if (repo != null) rideRepoProvider.overrideWithValue(repo),
      ],
      child: wrap(child, dark: dark),
    );

/// A chip under the 3D view (the accessible way to pick a seat).
Finder chip(String label) =>
    find.descendant(of: find.byType(VehicleSeatView), matching: find.text(label));

Future<void> openSheet(WidgetTester t, Ride r, AppUser me, {FakeRides? repo, bool dark = false}) async {
  await t.pumpWidget(app(
    Scaffold(
      body: Consumer(
        builder: (context, ref, _) {
          ref.watch(profileProvider);
          return Center(
            child: FilledButton(onPressed: () => showBookSheet(context, r), child: const Text('open')),
          );
        },
      ),
    ),
    me,
    live: r,
    repo: repo,
    dark: dark,
  ));
  await t.pump();
  await t.tap(find.text('open'));
  await settle(t);
}

const mixed = {
  'f': SeatFill.open,
  'rl': SeatFill.bookedFemale,
  'rm': SeatFill.luggage,
  'rr': SeatFill.open,
};
const phone = Size(390, 844), small = Size(320, 568), tablet = Size(1024, 768);

void main() {
  setUpAll(loadFonts);

  testWidgets('driver marks occupied seats when offering a car', (t) async {
    setScreen(t, phone);
    await t.pumpWidget(app(const OfferRideScreen(), user(gender: 'male', vehicle: car)));
    await settle(t);
    await t.scrollUntilVisible(find.text('Offering 4 seats'), 120, scrollable: find.byType(Scrollable).first);
    await t.pump();
    await t.ensureVisible(chip('Front'));
    await t.pump();
    await t.tap(chip('Front'));
    await settle(t);
    await t.tap(find.text('Female passenger'));
    await settle(t);
    expect(find.text('Offering 3 seats'), findsOneWidget);
    await shoot(t, 'offer_car');
    await t.scrollUntilVisible(find.text('Repeat weekly'), 120, scrollable: find.byType(Scrollable).first);
    await t.ensureVisible(find.text('Repeat weekly'));
    await t.pump();
    await t.tap(find.text('Repeat weekly'));
    await settle(t);
    await shoot(t, 'offer_repeat');
    await t.scrollUntilVisible(find.text('Post 10 rides'), 120, scrollable: find.byType(Scrollable).first);
  });

  testWidgets('a bike offers its one seat with no choice', (t) async {
    setScreen(t, phone);
    await t.pumpWidget(app(const OfferRideScreen(), user(gender: 'male', vehicle: bike)));
    await settle(t);
    await t.scrollUntilVisible(find.text('Offering 1 seat'), 120, scrollable: find.byType(Scrollable).first);
    await t.tap(find.byType(VehicleSeatView));
    await settle(t);
    expect(find.text('Luggage'), findsNothing);
    await shoot(t, 'offer_bike');
  });

  testWidgets('an expired licence blocks offering', (t) async {
    setScreen(t, phone);
    await t.pumpWidget(app(const OfferRideScreen(), user(vehicle: car, licence: DateTime(2026))));
    await settle(t);
    expect(find.text('Your licence has expired'), findsOneWidget);
  });

  testWidgets('rider picks an own seat and one for a friend', (t) async {
    setScreen(t, phone);
    final repo = FakeRides();
    await openSheet(t, ride(mixed), user(), repo: repo);
    expect(find.text('Tap an empty seat'), findsOneWidget);

    await t.ensureVisible(chip(SeatIds.label('rl')));
    await t.tap(chip(SeatIds.label('rl'))); // taken: explains, selects nothing
    await settle(t);
    expect(find.textContaining('is taken'), findsOneWidget);

    await t.tap(chip('Front'));
    await settle(t);
    await t.tap(chip(SeatIds.label('rr')));
    await settle(t);
    await t.tap(find.text('Male friend'));
    await settle(t);
    await shoot(t, 'book_car');
    await t.tap(find.textContaining('2 seats'));
    await settle(t);
    expect(repo.seatGenders, {'f': 'female', 'rr': 'male'});
    expect(repo.seats, 2);
    await settle(t);
  });

  testWidgets('women-only: a friend seat is female without asking', (t) async {
    setScreen(t, phone);
    final repo = FakeRides();
    await openSheet(t, ride(mixed, womenOnly: true), user(), repo: repo);
    await t.ensureVisible(chip('Front'));
    await t.tap(chip('Front'));
    await settle(t);
    await t.tap(chip(SeatIds.label('rr')));
    await settle(t);
    expect(find.text('Male friend'), findsNothing);
    await t.tap(find.textContaining('2 seats'));
    await settle(t);
    expect(repo.seatGenders, {'f': 'female', 'rr': 'female'});
    await settle(t);
  });

  testWidgets('bike booking needs no seat choice', (t) async {
    setScreen(t, phone);
    final repo = FakeRides();
    await openSheet(t, ride({'p': SeatFill.open}, vehicle: bike), user(), repo: repo, dark: true);
    await shoot(t, 'book_bike');
    await t.tap(find.textContaining('Request ·'));
    await settle(t);
    expect(repo.seats, 1);
    await settle(t);
  });

  // Any overflow or exception fails these.
  for (final (name, size, text) in [('small', small, 1.0), ('tablet', tablet, 1.0), ('large_text', phone, 1.6)]) {
    testWidgets('layouts hold on $name', (t) async {
      setScreen(t, size, text: text);
      await openSheet(t, ride(mixed), user());
      await shoot(t, 'book_$name');
      final screens = {
        'offer': const OfferRideScreen(),
        'driver': const DriverVerificationScreen(),
        'delete': const DeleteAccountScreen(),
      };
      for (final e in screens.entries) {
        await t.pumpWidget(const SizedBox());
        await t.pumpWidget(app(e.value, user(vehicle: car)));
        await settle(t);
        await shoot(t, '${e.key}_$name');
        await t.drag(find.byType(Scrollable).first, const Offset(0, -500));
        await settle(t);
        await shoot(t, '${e.key}2_$name');
      }
      await t.pumpWidget(const SizedBox());
      rootBundle.clear(); // a cached load from another test never completes
      await t.pumpWidget(app(const LegalScreen(doc: 'privacy'), user()));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await settle(t);
      expect(find.text('What we collect'), findsOneWidget);
    });
  }
}
