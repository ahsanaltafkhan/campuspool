import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../../core/theme/app_theme.dart';
import '../../models/seat.dart';
import 'mesh.dart';
import 'vehicle_models.dart';

/// Interactive 3D view of one of the two fixed layouts (car or bike).
///
/// Drag sideways to turn it (with inertia); tap a seat to act on it. The
/// chips below mirror every seat for screen readers and larger text.
class VehicleSeatView extends StatefulWidget {
  const VehicleSeatView({
    super.key,
    required this.type,
    required this.seats,
    this.selected = const {},
    this.onSeatTap,
    this.bodyColor = const Color(0xFFF1F2F5),
    this.height,
    this.showChips = true,
    this.initialYaw,
  });

  final VehicleType type;
  final SeatMap seats;

  /// Seats the user is choosing → gender of who will sit there.
  final Map<String, String> selected;

  /// Null makes the view look-only (always the case for bikes).
  final ValueChanged<String>? onSeatTap;
  final Color bodyColor;
  final double? height;
  final bool showChips;

  /// Starting angle in radians (0 = facing the front bumper).
  final double? initialYaw;

  @override
  State<VehicleSeatView> createState() => _VehicleSeatViewState();
}

class _VehicleSeatViewState extends State<VehicleSeatView> with TickerProviderStateMixin {
  late VehicleModel _model;
  late final AnimationController _intro, _yaw, _change;

  /// Seats whose content just changed (they spring in).
  Set<String> _changed = {};
  bool _still = false;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _buildModel();
    _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
    _yaw = AnimationController.unbounded(vsync: this, value: widget.initialYaw ?? _model.defaultYaw);
    _change = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 520), value: 1);
  }

  void _buildModel() => _model = VehicleModel.build(
      widget.type,
      SeatIds.layout(VehicleType.car, 4).where(widget.seats.containsKey).toList(),
      widget.bodyColor);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (_still) {
      _intro.value = 1;
    } else if (!_started) {
      _intro.forward();
    }
    _started = true;
  }

  @override
  void didUpdateWidget(covariant VehicleSeatView old) {
    super.didUpdateWidget(old);
    if (old.type != widget.type ||
        old.bodyColor != widget.bodyColor ||
        old.seats.keys.join() != widget.seats.keys.join()) {
      _buildModel();
    }
    final diff = {
      for (final id in widget.seats.keys)
        if (old.seats[id] != widget.seats[id] || old.selected[id] != widget.selected[id]) id,
    };
    if (diff.isNotEmpty) {
      _changed = diff;
      _still ? _change.value = 1 : _change.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    _yaw.dispose();
    _change.dispose();
    super.dispose();
  }

  Camera _camera(Size size) {
    final t = Curves.easeOutCubic.transform(_intro.value);
    return Camera(
      size: size,
      yaw: _yaw.value + (1 - t) * 1.5,
      pitch: _model.defaultPitch * (.45 + .55 * t),
      distance: _model.distance * (1.35 - .35 * t),
      target: _model.target,
      focal: _model.focal(size),
    );
  }

  void _onTap(Offset at, Size size) {
    if (widget.onSeatTap == null) return;
    final cam = _camera(size);
    final batch = TriangleBatch(cam);
    final near = _model.spots.where((s) => s.id != null).toList()
      ..sort((a, b) => cam.depth(a.base).compareTo(cam.depth(b.base)));
    for (final s in near) {
      // The badge floats above the seat and is the easiest thing to aim for.
      if ((cam.project(badgePoint(s, _occupied(s.id!))) - at).distance < 24) {
        return widget.onSeatTap!(s.id!);
      }
    }
    for (final s in near) {
      final body = _occupied(s.id!) ? s.person(neutralColor, longHair: false) : const <Mesh>[];
      if (batch.hit([...s.seat, ...body], at)) return widget.onSeatTap!(s.id!);
    }
  }

  bool _occupied(String id) =>
      widget.selected.containsKey(id) || !(widget.seats[id]?.isOpen ?? true);

  static V3 badgePoint(SeatSpot s, bool occupied) => s.base + V3(0, occupied ? 1.02 : .34, .05);

  @override
  Widget build(BuildContext context) {
    final interactive = widget.onSeatTap != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(builder: (context, box) {
          final h = widget.height ?? (box.maxWidth * .80).clamp(230.0, 400.0);
          final size = Size(box.maxWidth, h);
          return ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, -.1),
                  radius: 1.0,
                  colors: context.isDark
                      ? const [Color(0xFF3A3F4B), Color(0xFF17181C)]
                      : const [Color(0xFFFFFFFF), Color(0xFFDDE3EC)],
                ),
              ),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragStart: (_) => _yaw.stop(),
                onHorizontalDragUpdate: (d) => _yaw.value += d.delta.dx * .0085,
                onHorizontalDragEnd: (d) {
                  if (_still) return;
                  _yaw.animateWith(FrictionSimulation(
                      .06, _yaw.value, (d.velocity.pixelsPerSecond.dx * .0085).clamp(-9.0, 9.0)));
                },
                onTapUp: (d) => _onTap(d.localPosition, size),
                child: ExcludeSemantics(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      size: size,
                      painter: _ScenePainter(
                        state: this,
                        model: _model,
                        seats: widget.seats,
                        selected: widget.selected,
                        dark: context.isDark,
                        tint: context.tint,
                        interactive: interactive,
                        repaint: Listenable.merge([_intro, _yaw, _change]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
        if (widget.showChips) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              for (final e in widget.seats.entries)
                _SeatChip(
                  id: e.key,
                  fill: e.value,
                  chosen: widget.selected[e.key],
                  onTap: interactive ? () => widget.onSeatTap!(e.key) : null,
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Icon and colour for a seat state. Shape and label carry the meaning too,
/// so it never depends on colour alone.
(IconData, Color) seatBadge(SeatFill f) => switch (f) {
      SeatFill.open => (Icons.event_seat_rounded, AppColors.green),
      SeatFill.luggage => (Icons.luggage_rounded, luggageColor),
      SeatFill.male || SeatFill.bookedMale => (Icons.male_rounded, maleColor),
      SeatFill.female || SeatFill.bookedFemale => (Icons.female_rounded, femaleColor),
      SeatFill.bookedOther => (Icons.person_rounded, neutralColor),
    };

class _SeatChip extends StatelessWidget {
  const _SeatChip({required this.id, required this.fill, this.chosen, this.onTap});
  final String id;
  final SeatFill fill;
  final String? chosen;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = chosen != null ? (Icons.check_rounded, context.tint) : seatBadge(fill);
    final text = chosen != null ? 'Selected' : fill.label;
    return Semantics(
      button: onTap != null,
      selected: chosen != null,
      label: '${SeatIds.label(id)} seat, $text',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
          decoration: BoxDecoration(
            color: chosen != null ? color.withValues(alpha: .14) : context.fill,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: chosen != null ? color : Colors.transparent, width: 1.5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                child: Icon(icon, size: 17, color: Colors.white),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(SeatIds.label(id),
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    Text(text, style: TextStyle(fontSize: 11.5, color: context.secondaryLabel)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScenePainter extends CustomPainter {
  _ScenePainter({
    required this.state,
    required this.model,
    required this.seats,
    required this.selected,
    required this.dark,
    required this.tint,
    required this.interactive,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final _VehicleSeatViewState state;
  final VehicleModel model;
  final SeatMap seats;
  final Map<String, String> selected;
  final bool dark;
  final Color tint;
  final bool interactive;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final cam = state._camera(size);
    final intro = state._intro.value;
    final pop = state._change.value;

    // Soft contact shadow.
    final path = Path();
    for (var i = 0; i < 40; i++) {
      final a = i / 40 * 2 * math.pi;
      final p = cam.project(V3(model.footprint.dx * _sq(math.cos(a)), 0,
          model.target.z + model.footprint.dy * _sq(math.sin(a))));
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      path..close(),
      Paint()
        ..color = Colors.black.withValues(alpha: dark ? .55 : .26)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, size.width * .025),
    );

    final batch = TriangleBatch(cam);
    // The roof covers the cabin first, then lifts away.
    final cover = 1 - const Interval(.30, .72, curve: Curves.easeInOutCubic).transform(intro);
    model.paint(batch, (s) => _spot(batch, s, pop), cover);
    batch.flush(canvas);

    final show = const Interval(.72, 1, curve: Curves.easeOut).transform(intro);
    if (show > 0) {
      final order = [...model.spots]
        ..sort((a, b) => cam.depth(b.base).compareTo(cam.depth(a.base)));
      for (final s in order) {
        _badge(canvas, cam, s, show, pop);
      }
    }
  }

  static double _sq(double v) => v.sign * math.pow(v.abs(), .6).toDouble();

  double _spring(String? id, double pop) => state._changed.contains(id)
      ? Curves.easeOutBack.transform(pop)
      : 1;

  void _spot(TriangleBatch out, SeatSpot s, double pop) {
    if (s.id == null) {
      out.add([...s.seat, ...s.person(driverColor, longHair: false)]);
      return;
    }
    final fill = seats[s.id] ?? SeatFill.open;
    final mine = selected[s.id];
    final k = _spring(s.id, pop);
    final grow = .4 + .6 * k;
    if (mine != null) {
      out.add(s.seat, tint: tint, tintAmount: .85, lift: .05 * k);
      out.add(_figure(s, mine), pivot: s.base, scale: grow, lift: .05 * k);
    } else if (fill.isOpen) {
      out.add(s.seat, tint: AppColors.green, tintAmount: .72);
    } else if (fill == SeatFill.luggage) {
      out.add(s.seat);
      out.add(s.luggage, pivot: s.base, scale: grow);
    } else {
      out.add(s.seat);
      out.add(_figure(s, fill.isMale ? 'male' : fill.isFemale ? 'female' : 'other'),
          pivot: s.base, scale: grow);
    }
  }

  List<Mesh> _figure(SeatSpot s, String gender) => switch (gender) {
        'male' => s.person(maleColor, longHair: false),
        'female' => s.person(femaleColor, longHair: true),
        _ => s.person(neutralColor, longHair: false),
      };

  void _badge(Canvas canvas, Camera cam, SeatSpot s, double show, double pop) {
    final id = s.id;
    final mine = id != null && selected.containsKey(id);
    final occupied = id == null || mine || !(seats[id]?.isOpen ?? true);
    final (icon, color) = id == null
        ? (Icons.airline_seat_recline_normal_rounded, driverColor)
        : mine
            ? (Icons.check_rounded, tint)
            : (seats[id]!.isOpen && interactive
                ? (Icons.add_rounded, AppColors.green)
                : seatBadge(seats[id]!));
    // Luggage is shorter than a person.
    final lower = id != null && !mine && seats[id] == SeatFill.luggage ? .3 : 0.0;
    final at = cam.project(_VehicleSeatViewState.badgePoint(s, occupied) - V3(0, lower, 0));
    final r = 13.0 * show * (.5 + .5 * _spring(id, pop));
    canvas.drawCircle(
        at + const Offset(0, 1.5),
        r + 1,
        Paint()
          ..color = Colors.black.withValues(alpha: .28 * show)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
    canvas.drawCircle(at, r + 1.6, Paint()..color = Colors.white.withValues(alpha: show));
    canvas.drawCircle(at, r, Paint()..color = color.withValues(alpha: show));
    final tp = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: r * 1.35,
          color: Colors.white.withValues(alpha: show),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
    tp.dispose();
  }

  @override
  bool shouldRepaint(_ScenePainter old) =>
      old.model != model ||
      old.seats != seats ||
      old.selected != selected ||
      old.dark != dark ||
      old.interactive != interactive;
}
