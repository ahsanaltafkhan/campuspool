import 'package:campuspool/core/utils/repeat.dart';
import 'package:campuspool/models/app_user.dart';
import 'package:campuspool/models/seat.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  test('repeat dates keep the time, skip other days and stop at the limit', () {
    final first = DateTime(2026, 12, 26, 7, 45); // Saturday
    final d = repeatDates(first, {1, 2, 3, 4, 5}, 2);
    expect(d.length, 10);
    expect(d.first, DateTime(2026, 12, 28, 7, 45));
    expect(d.last, DateTime(2027, 1, 8, 7, 45));
    expect(d.every((x) => x.weekday < 6 && x.hour == 7 && x.minute == 45), isTrue);
    expect(repeatDates(first, {1, 2, 3, 4, 5, 6, 7}, 4).length, 20);
    expect(repeatDates(first, {}, 4), isEmpty);
  });

  test('licence expiry is valid through its last day', () {
    expect(parseExpiry('31/12/2026'), DateTime(2027, 1, 1));
    for (final bad in ['31/02/2027', '1/1/2027', 'soon', '', null]) {
      expect(parseExpiry(bad), isNull, reason: '$bad');
    }
    expect(user(vehicle: car, licence: DateTime.now().add(const Duration(hours: 1))).canDrive, isTrue);
    expect(user(vehicle: car, licence: DateTime.now()).canDrive, isFalse);
    expect(user(vehicle: car).canDrive, isTrue); // approved before v1.2
  });

  test('seats: holding, conflicts and releasing', () {
    final map = {'f': SeatFill.open, 'rl': SeatFill.male, 'rm': SeatFill.luggage, 'rr': SeatFill.open};
    expect(openSeats(map), 2);
    final held = holdSeats(map, {'f': 'female'})!;
    expect(held['f']!.isFemale && held['f']!.isBooked, isTrue);
    expect(openSeats(held), 1);
    expect(holdSeats(held, {'f': 'male'}), isNull);
    expect(holdSeats(map, {'rl': 'male'}), isNull);
    expect(releaseSeats(held, {'f': 'female'}), map);
    expect(parseSeatMap(encodeSeatMap(map)), map);
  });

  test('fixed layouts: bike one seat, cars three or four', () {
    expect(SeatIds.layout(VehicleType.bike, 4), ['p']);
    expect(SeatIds.layout(VehicleType.car, 3).length, 3);
    expect(SeatIds.layout(VehicleType.car, 4).length, 4);
    // Vehicles saved before v1.2 have no type and must compare equal in the rules.
    expect(car.toMap().containsKey('type'), isFalse);
    expect(VehicleInfo.fromMap(bike.toMap()).isBike, isTrue);
  });
}
