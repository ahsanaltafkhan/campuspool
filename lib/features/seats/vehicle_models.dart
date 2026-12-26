import 'dart:math' as math;
import 'dart:ui';

import '../../models/seat.dart';
import 'mesh.dart';

/// Body colour for a colour typed by the driver ("Pearl White", "maroon").
Color vehicleColor(String name) {
  final n = name.toLowerCase();
  const table = {
    'white': Color(0xFFF1F2F5),
    'pearl': Color(0xFFF1F2F5),
    'silver': Color(0xFFBFC4CB),
    'grey': Color(0xFF878D96),
    'gray': Color(0xFF878D96),
    'graphite': Color(0xFF5B6068),
    'black': Color(0xFF34373D),
    'maroon': Color(0xFF8E2B3A),
    'red': Color(0xFFD93A34),
    'navy': Color(0xFF2B3F73),
    'blue': Color(0xFF3478D8),
    'green': Color(0xFF3E8E5A),
    'yellow': Color(0xFFF0C33C),
    'gold': Color(0xFFCDB27A),
    'beige': Color(0xFFD9CDB4),
    'brown': Color(0xFF80604A),
    'orange': Color(0xFFEE8434),
  };
  for (final e in table.entries) {
    if (n.contains(e.key)) return e.value;
  }
  return const Color(0xFF6FA3DC);
}

const _rubber = Color(0xFF26282C);
const _metal = Color(0xFFC9CDD3);
const _dark = Color(0xFF3B3E45);
const _skin = Color(0xFFE2B48F);
const maleColor = Color(0xFF2F7BEA);
const femaleColor = Color(0xFFF0508C);
const neutralColor = Color(0xFF8E8E93);
const driverColor = Color(0xFF5A5F69);
const luggageColor = Color(0xFFE0913A);

/// One seat position and the meshes that can appear on it.
class SeatSpot {
  SeatSpot(this.id, this.base, this.seat, {this.riding = false});

  /// Null for the driver.
  final String? id;

  /// Middle of the cushion top.
  final V3 base;
  final List<Mesh> seat;

  /// Astride a bike rather than sitting in a chair.
  final bool riding;

  final Map<String, List<Mesh>> _cache = {};

  List<Mesh> person(Color shirt, {required bool longHair}) => _cache.putIfAbsent(
      '${shirt.toARGB32()}$longHair', () => _person(base, shirt, longHair, riding));

  List<Mesh> get luggage => _cache.putIfAbsent('luggage', () => _luggage(base));
}

List<Mesh> _person(V3 b, Color shirt, bool longHair, bool riding) {
  const hair = Color(0xFF2E2623);
  const trousers = Color(0xFF46506A);
  V3 at(double x, double y, double z) => V3(b.x + x, b.y + y, b.z + z);
  final legX = riding ? .15 : .085;
  return [
    // torso, shoulders, neck, head
    roundBox(at(0, .24, .07), const V3(.155, .24, .105), .10, shirt, seg: 3),
    for (final s in const [-1.0, 1.0]) ...[
      roundBox(at(s * .185, .27, .02), const V3(.048, .15, .055), .048, shirt)
          .rotated(at(s * .185, .40, .02), x: riding ? .95 : .55),
      roundBox(at(s * legX, .055, -.13), const V3(.07, .07, .2), .065, trousers),
      roundBox(at(s * legX, -.13, -.31), const V3(.058, .2, .06), .055, trousers),
    ],
    roundBox(at(0, .52, .06), const V3(.045, .06, .045), .045, _skin),
    roundBox(at(0, .66, .045), const V3(.112, .13, .115), .112, _skin, seg: 3),
    // hair: a cap for everyone, falling to the shoulders for women
    roundBox(at(0, .725, .07), const V3(.122, .09, .122), .09, hair, seg: 3),
    if (longHair) ...[
      roundBox(at(0, .57, .15), const V3(.135, .19, .055), .055, hair, seg: 3),
      for (final s in const [-1.0, 1.0])
        roundBox(at(s * .115, .58, .08), const V3(.032, .15, .06), .032, hair),
    ],
  ];
}

List<Mesh> _luggage(V3 b) => [
      roundBox(V3(b.x, b.y + .21, b.z), const V3(.2, .2, .125), .045, luggageColor, gloss: .25),
      for (final s in const [-.1, .1])
        roundBox(V3(b.x + s, b.y + .21, b.z), const V3(.018, .204, .13), .012,
            const Color(0xFF8A5420)),
      rod(V3(b.x - .06, b.y + .41, b.z), V3(b.x - .06, b.y + .5, b.z), .013, _dark),
      rod(V3(b.x + .06, b.y + .41, b.z), V3(b.x + .06, b.y + .5, b.z), .013, _dark),
      rod(V3(b.x - .07, b.y + .5, b.z), V3(b.x + .07, b.y + .5, b.z), .018, _dark),
    ];

const seatColor = Color(0xFFD5D8DE);

List<Mesh> _chair(double x, double z, {double w = .235}) => [
      roundBox(V3(x, .43, z), V3(w, .075, .25), .06, seatColor, seg: 3),
      roundBox(V3(x, .72, z + .27), V3(w, .29, .065), .06, seatColor, seg: 3)
          .rotated(V3(x, .45, z + .27), x: .16),
      roundBox(V3(x, 1.09, z + .345), V3(w * .55, .08, .045), .043, seatColor),
    ];

/// Shared by both layouts: seats, extra parts, and how to frame them.
abstract class VehicleModel {
  VehicleModel(this.body);
  final Color body;
  List<SeatSpot> get spots;
  V3 get target;
  double get distance;

  /// Focal length for [size] so the whole vehicle fits.
  double focal(Size size);
  double get defaultYaw;
  double get defaultPitch;

  /// Half extents of the ground shadow.
  Offset get footprint;

  void paint(TriangleBatch out, void Function(SeatSpot) paintSpot, double cover);

  static VehicleModel build(VehicleType type, List<String> layout, Color body) =>
      type == VehicleType.bike ? BikeModel(body) : CarModel(body, layout);
}

class CarModel extends VehicleModel {
  CarModel(super.body, List<String> layout) {
    spots = [
      SeatSpot(null, const V3(.37, .5, -.12), _chair(.37, -.12)),
      for (final id in layout)
        switch (id) {
          SeatIds.front => SeatSpot(id, const V3(-.37, .5, -.12), _chair(-.37, -.12)),
          SeatIds.rearLeft => SeatSpot(id, const V3(-.45, .5, .78), _chair(-.45, .78, w: .205)),
          SeatIds.rearMiddle => SeatSpot(id, const V3(0, .5, .78), _chair(0, .78, w: .205)),
          _ => SeatSpot(id, const V3(.45, .5, .78), _chair(.45, .78, w: .205)),
        },
    ];
    _build();
  }

  static const _n = 56;
  @override
  late final List<SeatSpot> spots;
  late final Mesh _shell, _deck, _inner, _floor, _roof;
  late final List<Mesh> _dash, _lamps, _glass;
  late final Map<double, List<Mesh>> _wheels;

  @override
  V3 get target => const V3(0, .52, -.12);
  @override
  double get distance => 7;
  @override
  double get defaultYaw => -.62;
  @override
  double get defaultPitch => .78;
  @override
  Offset get footprint => const Offset(1.0, 2.05);
  @override
  double focal(Size s) => math.min(s.width * 1.42, s.height * 1.82);

  static double _pow(double v, double e) => v.sign * math.pow(v.abs(), e).toDouble();
  static V3 _outline(int i, double inset, double y) {
    final t = i / _n * 2 * math.pi;
    final z = -.1 + 1.86 * inset * _pow(math.sin(t), .5);
    // Slightly narrower nose.
    final w = .87 - (z < -.9 ? (-.9 - z) * .10 : 0);
    return V3(w * inset * _pow(math.cos(t), .5), y, z);
  }

  static V3 _opening(int i, double y) {
    final t = i / _n * 2 * math.pi;
    return V3(.735 * _pow(math.cos(t), .36), y, .27 + .93 * _pow(math.sin(t), .36));
  }

  static double _belt(double z) {
    if (z > -.7) return .84;
    final k = ((-.7 - z) / 1.25).clamp(0.0, 1.0);
    return .84 - .22 * k * k;
  }

  static V3 _normal2(V3 a, V3 b) => V3(b.z - a.z, 0, a.x - b.x).unit;

  void _build() {
    _shell = Mesh(body, gloss: .35);
    const rings = [(.20, .955), (.34, 1.0), (.62, 1.0), (.93, .995), (1.0, .965)];
    V3 ring(int i, int k) {
      final (f, inset) = rings[k];
      final p = _outline(i % _n, inset, 0);
      return V3(p.x, k == 0 ? .2 : f * _belt(p.z), p.z);
    }

    for (var i = 0; i < _n; i++) {
      for (var k = 0; k < rings.length - 1; k++) {
        final a = ring(i, k), b = ring(i + 1, k), c = ring(i + 1, k + 1), d = ring(i, k + 1);
        final up = k == 0 ? -.35 : (k == rings.length - 2 ? .7 : .08);
        V3 n(V3 p, V3 q) {
          final m = _normal2(p, q);
          return V3(m.x, up, m.z).unit;
        }

        final prev = ring(i + _n - 1, 1), next = ring(i + 2, 1);
        final na = n(prev, ring(i + 1, 1)), nb = n(ring(i, 1), next);
        _shell.quad(_shell.add(a, na), _shell.add(b, nb), _shell.add(c, nb), _shell.add(d, na));
      }
    }

    _deck = Mesh(body, gloss: .35);
    _inner = Mesh(const Color(0xFF83878F));
    _floor = Mesh(const Color(0xFF4A4D55));
    const steps = 3;
    V3 deck(int i, int s) {
      final o = ring(i % _n, rings.length - 1), p = _opening(i % _n, .86);
      final t = s / steps;
      final x = o.x + (p.x - o.x) * t, z = o.z + (p.z - o.z) * t;
      return V3(x, _belt(z) + .02 * math.sin(t * math.pi / 2), z);
    }

    for (var i = 0; i < _n; i++) {
      for (var s = 0; s < steps; s++) {
        final a = deck(i, s), b = deck(i + 1, s), c = deck(i + 1, s + 1), d = deck(i, s + 1);
        var n = (c - a).cross(b - d).unit;
        if (n.y < 0) n = n * -1;
        _deck.flat(a, b, c, d, normal: n);
      }
      final a = _opening(i, .86), b = _opening((i + 1) % _n, .86);
      final inward = _normal2(a, b) * -1;
      _inner.flat(a, b, V3(b.x, .28, b.z), V3(a.x, .28, a.z), normal: inward);
      _floor.flat(V3(a.x, .28, a.z), V3(b.x, .28, b.z), const V3(0, .28, .27), const V3(0, .28, .27),
          normal: const V3(0, 1, 0));
    }

    _dash = [
      roundBox(const V3(0, .72, -.58), const V3(.70, .13, .1), .07, _dark),
      roundBox(const V3(0, .43, .02), const V3(.075, .1, .3), .05, _dark),
      ringX(const V3(.37, .80, -.44), .165, .125, .035, _dark, n: 18)
          .rotated(const V3(.37, .80, -.44), z: math.pi / 2)
          .rotated(const V3(.37, .80, -.44), x: 1.15),
    ];

    _lamps = [
      for (final s in const [-1.0, 1.0]) ...[
        roundBox(V3(s * .56, .5, -1.86), const V3(.15, .055, .06), .05, const Color(0xFFFFF6D8),
            gloss: .6),
        roundBox(V3(s * .62, .62, 1.7), const V3(.12, .06, .05), .045, const Color(0xFFE5322D),
            gloss: .5),
        // wing mirrors
        roundBox(V3(s * .93, .93, -.52), const V3(.075, .055, .04), .035, body, gloss: .3),
      ],
      roundBox(const V3(0, .40, -1.90), const V3(.34, .06, .04), .035, _dark),
      roundBox(const V3(0, .42, 1.72), const V3(.17, .055, .03), .02, const Color(0xFFF6F6F6)),
    ];

    _wheels = {
      for (final s in const [-1.0, 1.0])
        s: [
          for (final z in const [-1.18, 1.05]) ...[
            ringX(V3(s * .785, .3, z), .3, .17, .17, _rubber),
            ringX(V3(s * .80, .3, z), .175, 0, .15, _metal, gloss: .4),
          ],
        ],
    };

    const glassC = Color(0xFFBFE2F5);
    Mesh pane(V3 a, V3 b, V3 c, V3 d) =>
        Mesh(glassC, alpha: .30, gloss: .6, twoSided: true)..flat(a, b, c, d);
    _glass = [
      pane(const V3(-.68, .87, -.70), const V3(.68, .87, -.70), const V3(.58, 1.33, -.30),
          const V3(-.58, 1.33, -.30)),
      for (final s in const [-1.0, 1.0])
        rod(V3(s * .69, .87, -.70), V3(s * .59, 1.34, -.30), .022, body),
      rod(const V3(-.59, 1.34, -.30), const V3(.59, 1.34, -.30), .022, body),
    ];

    // Roof: only seen during the entrance, when it lifts off.
    _roof = Mesh(body, gloss: .4);
    V3 roof(int i, double k, double y) {
      final t = i / _n * 2 * math.pi;
      return V3(.63 * k * _pow(math.cos(t), .45), y, .36 + .72 * k * _pow(math.sin(t), .45));
    }

    for (var i = 0; i < _n; i++) {
      const up = V3(0, 1, 0);
      _roof.quad(_roof.add(roof(i, .8, 1.43), up), _roof.add(roof(i + 1, .8, 1.43), up),
          _roof.add(const V3(0, 1.45, .36), up), _roof.add(const V3(0, 1.45, .36), up));
      final a = roof(i, 1, 1.36), b = roof(i + 1, 1, 1.36);
      final o = _normal2(a, b);
      final n = V3(o.x * .5, .85, o.z * .5).unit;
      _roof.quad(_roof.add(a, n), _roof.add(b, n), _roof.add(roof(i + 1, .8, 1.43), up),
          _roof.add(roof(i, .8, 1.43), up));
      final c = _opening(i, .87), d = _opening((i + 1) % _n, .87);
      _roof.flat(c, d, b, a, normal: V3(o.x, .35, o.z).unit);
    }
  }

  @override
  void paint(TriangleBatch out, void Function(SeatSpot) paintSpot, double cover) {
    final eye = out.cam.eye;
    // A piece of the shell hides the cabin only if the camera is on its outer
    // side; that decides whether it is painted before or after the interior.
    bool nearDeck(V3 c, V3 _) {
      final o = V3(c.x, 0, c.z - .27);
      final wx = o.x.abs() / .735, wz = o.z.abs() / .93;
      return wx > wz ? eye.x * o.x > 0 && eye.x.abs() > .735 : (eye.z - .27) * o.z > 0 && (eye.z - .27).abs() > .93;
    }

    final nearSide = eye.x >= 0 ? 1.0 : -1.0;
    final glassNear = eye.z < -.5;

    out.add(_wheels[-nearSide]!);
    out.add([_floor]);
    out.add([_inner]);
    out.add([_deck], where: (c, n) => !nearDeck(c, n));
    if (!glassNear) out.add(_glass);

    final parts = <(double, void Function())>[
      for (final m in _dash.take(2)) (out.cam.depth(m.pts.first), () => out.add([m])),
      (out.cam.depth(const V3(.37, .8, -.44)), () => out.add([_dash[2]])),
      for (final s in spots) (out.cam.depth(s.base + const V3(0, .1, .1)), () => paintSpot(s)),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    for (final p in parts) {
      p.$2();
    }

    out.add([_shell]);
    out.add([_deck], where: nearDeck);
    out.add(_wheels[nearSide]!);
    out.add(_lamps, where: (c, n) => (c.z < 0) == (eye.z < 0) || c.z.abs() < .8);
    if (glassNear) out.add(_glass);
    out.add([_roof], lift: (1 - cover) * .9, alpha: cover);
  }
}

class BikeModel extends VehicleModel {
  BikeModel(super.body) {
    const seatY = .80;
    spots = [
      SeatSpot(null, const V3(0, seatY, -.02), const [], riding: true),
      SeatSpot(
        SeatIds.pillion,
        const V3(0, seatY + .03, .44),
        [roundBox(const V3(0, .765, .44), const V3(.135, .06, .23), .055, seatColor, seg: 3)],
        riding: true,
      ),
    ];
    final mid = [
      roundBox(const V3(0, .74, -.02), const V3(.13, .06, .23), .055, _dark, seg: 3),
      roundBox(const V3(0, .79, -.38), const V3(.14, .12, .2), .1, body, seg: 3, gloss: .5),
      roundBox(const V3(0, .40, -.12), const V3(.13, .15, .2), .06, _metal, gloss: .3),
      roundBox(const V3(0, .56, .28), const V3(.12, .08, .2), .05, body, gloss: .4),
    ];
    const f = V3(0, .31, -.86), r = V3(0, .31, .70);
    _parts = [
      ([ringX(f, .31, .245, .09, _rubber), ringX(f, .07, 0, .1, _metal), ..._spokes(f)], f),
      ([ringX(r, .31, .245, .10, _rubber), ringX(r, .07, 0, .12, _metal), ..._spokes(r)], r),
      ([
        for (final s in const [-1.0, 1.0]) ...[
          rod(V3(s * .075, .31, -.86), V3(s * .075, .98, -.60), .022, _metal),
          rod(V3(s * .05, 1.0, -.58), V3(s * .32, 1.04, -.44), .018, _metal),
          rod(V3(s * .25, 1.03, -.48), V3(s * .36, 1.045, -.42), .028, _rubber),
          rod(V3(s * .2, 1.02, -.5), V3(s * .26, 1.2, -.52), .008, _dark),
          roundBox(V3(s * .27, 1.23, -.52), const V3(.06, .04, .015), .014, _dark),
        ],
        roundBox(const V3(0, .92, -.70), const V3(.09, .09, .07), .068, const Color(0xFFFFF6D8),
            gloss: .6),
        roundBox(const V3(0, .64, -.88), const V3(.055, .02, .2), .02, body, gloss: .4),
      ], const V3(0, .9, -.66)),
      ([mid[0]], const V3(0, .74, -.05)),
      ([mid[1]], const V3(0, .79, -.38)),
      ([mid[2], mid[3]], const V3(0, .42, .02)),
      ([
        for (final s in const [-1.0, 1.0]) ...[
          rod(V3(s * .1, .31, .70), V3(s * .1, .68, .44), .018, _metal),
          rod(V3(s * .1, .31, .70), V3(s * .09, .33, -.05), .018, _dark),
          rod(V3(s * .06, .26, -.05), V3(s * .26, .26, -.05), .015, _dark),
          rod(V3(s * .08, .38, .28), V3(s * .24, .38, .28), .015, _dark),
        ],
        rod(const V3(.14, .27, -.05), const V3(.16, .30, .86), .038, _metal, gloss: .6),
        roundBox(const V3(0, .70, .74), const V3(.06, .035, .04), .03, const Color(0xFFE5322D),
            gloss: .5),
        rod(const V3(-.1, .84, .72), const V3(.1, .84, .72), .015, _metal),
      ], const V3(0, .3, .5)),
    ];
  }

  static List<Mesh> _spokes(V3 c) => [
        for (var i = 0; i < 4; i++)
          rod(
            c + V3(0, .25 * math.sin(i * math.pi / 4), .25 * math.cos(i * math.pi / 4)),
            c - V3(0, .25 * math.sin(i * math.pi / 4), .25 * math.cos(i * math.pi / 4)),
            .007,
            _metal,
          ),
      ];

  @override
  late final List<SeatSpot> spots;
  late final List<(List<Mesh>, V3)> _parts;

  @override
  V3 get target => const V3(0, .86, -.05);
  @override
  double get distance => 6;
  @override
  double get defaultYaw => -.95;
  @override
  double get defaultPitch => .36;
  @override
  Offset get footprint => const Offset(.34, 1.2);
  @override
  double focal(Size s) => math.min(s.width * 2.0, s.height * 2.12);

  @override
  void paint(TriangleBatch out, void Function(SeatSpot) paintSpot, double cover) {
    final parts = <(double, void Function())>[
      for (final (m, c) in _parts) (out.cam.depth(c), () => out.add(m)),
      for (final s in spots) (out.cam.depth(s.base + const V3(0, .3, 0)), () => paintSpot(s)),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    for (final p in parts) {
      p.$2();
    }
  }
}
