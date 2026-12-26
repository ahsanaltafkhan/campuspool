/// Seat layouts and per-seat occupancy.
///
/// A ride's `seatMap` is readable by every verified student, so it holds only
/// what helps people feel comfortable (empty / luggage / male / female) and
/// never who the passenger is.
library;

enum VehicleType {
  car,
  bike;

  static VehicleType parse(Object? v) => v == 'bike' ? bike : car;
}

/// Seat ids. Pakistan drives on the left, so the driver sits front-right.
class SeatIds {
  const SeatIds._();
  static const front = 'f';
  static const rearLeft = 'rl';
  static const rearMiddle = 'rm';
  static const rearRight = 'rr';
  static const pillion = 'p';

  /// Passenger seats of the two fixed layouts, in the order they are offered.
  static List<String> layout(VehicleType type, int passengerSeats) =>
      type == VehicleType.bike
          ? const [pillion]
          : [
              front,
              if (passengerSeats >= 2) rearLeft,
              if (passengerSeats >= 4) rearMiddle,
              if (passengerSeats >= 3) rearRight,
            ];

  static String label(String id) => switch (id) {
        front => 'Front',
        rearLeft => 'Rear left',
        rearMiddle => 'Rear middle',
        rearRight => 'Rear right',
        pillion => 'Back seat',
        _ => 'Seat',
      };
}

/// What a seat holds. `male`/`female`/`luggage` are set by the driver when
/// offering; `booked*` appear when a CampusPool rider holds the seat.
enum SeatFill {
  open('open'),
  male('male'),
  female('female'),
  luggage('luggage'),
  bookedMale('b_male'),
  bookedFemale('b_female'),
  bookedOther('b_other');

  const SeatFill(this.key);
  final String key;

  static SeatFill parse(Object? v) {
    for (final f in values) {
      if (f.key == v) return f;
    }
    return bookedOther; // unknown → never show as free
  }

  static SeatFill booked(String gender) => switch (gender) {
        'male' => bookedMale,
        'female' => bookedFemale,
        _ => bookedOther,
      };

  bool get isOpen => this == open;
  bool get isBooked => this == bookedMale || this == bookedFemale || this == bookedOther;
  bool get isMale => this == male || this == bookedMale;
  bool get isFemale => this == female || this == bookedFemale;

  String get label => switch (this) {
        open => 'Empty',
        male => 'Male passenger',
        female => 'Female passenger',
        luggage => 'Luggage',
        bookedMale => 'Booked · male',
        bookedFemale => 'Booked · female',
        bookedOther => 'Booked',
      };
}

typedef SeatMap = Map<String, SeatFill>;

SeatMap? parseSeatMap(Object? raw) => raw is! Map
    ? null
    : {for (final e in raw.entries) e.key as String: SeatFill.parse(e.value)};

Map<String, String> encodeSeatMap(SeatMap m) =>
    {for (final e in m.entries) e.key: e.value.key};

int openSeats(SeatMap m) => m.values.where((f) => f.isOpen).length;

/// Seat map after a rider takes [genders] (seat id → occupant gender).
/// Returns null if any of those seats is no longer open.
SeatMap? holdSeats(SeatMap m, Map<String, String> genders) {
  final out = {...m};
  for (final e in genders.entries) {
    if (out[e.key] != SeatFill.open) return null;
    out[e.key] = SeatFill.booked(e.value);
  }
  return out;
}

/// Seat map after a booking's seats are given back.
SeatMap releaseSeats(SeatMap m, Map<String, String> genders) => {
      ...m,
      for (final id in genders.keys)
        if (m.containsKey(id)) id: SeatFill.open,
    };

/// "2 empty · 1 female · 1 luggage" for cards and screen readers.
String seatSummary(SeatMap m) {
  final f = m.values;
  final parts = <String>[
    '${f.where((x) => x.isOpen).length} empty',
    if (f.any((x) => x.isFemale)) '${f.where((x) => x.isFemale).length} female',
    if (f.any((x) => x.isMale)) '${f.where((x) => x.isMale).length} male',
    if (f.any((x) => x == SeatFill.bookedOther))
      '${f.where((x) => x == SeatFill.bookedOther).length} booked',
    if (f.any((x) => x == SeatFill.luggage)) 'luggage',
  ];
  return parts.join(' · ');
}
