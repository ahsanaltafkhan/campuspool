import 'dart:math' as math;
import 'dart:ui';

/// Tiny software 3D kit: just enough to draw the two fixed vehicle layouts
/// with [Canvas.drawVertices], so the app needs no 3D engine or model files.
///
/// Axes: x = right, y = up, z = towards the rear (vehicles face -z).
class V3 {
  const V3(this.x, this.y, this.z);
  final double x, y, z;

  V3 operator +(V3 o) => V3(x + o.x, y + o.y, z + o.z);
  V3 operator -(V3 o) => V3(x - o.x, y - o.y, z - o.z);
  V3 operator *(double s) => V3(x * s, y * s, z * s);
  double dot(V3 o) => x * o.x + y * o.y + z * o.z;
  V3 cross(V3 o) => V3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);
  double get length => math.sqrt(dot(this));
  V3 get unit {
    final l = length;
    return l < 1e-9 ? const V3(0, 1, 0) : this * (1 / l);
  }

  V3 rotX(double a) {
    final c = math.cos(a), s = math.sin(a);
    return V3(x, y * c - z * s, y * s + z * c);
  }

  V3 rotZ(double a) {
    final c = math.cos(a), s = math.sin(a);
    return V3(x * c - y * s, x * s + y * c, z);
  }
}

/// Quads with per-vertex normals (smooth) and one colour.
class Mesh {
  Mesh(this.color, {this.alpha = 1, this.gloss = 0, this.twoSided = false});
  final Color color;
  final double alpha;
  final double gloss;
  final bool twoSided;

  final List<V3> pts = [];
  final List<V3> nrm = [];

  /// Four indices per face.
  final List<int> quads = [];

  int add(V3 p, V3 n) {
    pts.add(p);
    nrm.add(n);
    return pts.length - 1;
  }

  void quad(int a, int b, int c, int d) => quads.addAll([a, b, c, d]);

  /// Flat quad with its own normal.
  void flat(V3 a, V3 b, V3 c, V3 d, {V3? normal}) {
    final n = normal ?? (b - a).cross(c - a).unit;
    quad(add(a, n), add(b, n), add(c, n), add(d, n));
  }

  /// Applies a rotation (around [pivot]) to everything added so far.
  Mesh rotated(V3 pivot, {double x = 0, double z = 0}) {
    for (var i = 0; i < pts.length; i++) {
      pts[i] = (pts[i] - pivot).rotX(x).rotZ(z) + pivot;
      nrm[i] = nrm[i].rotX(x).rotZ(z);
    }
    return this;
  }
}

/// Box with rounded edges; [r] equal to the half size gives a sphere/capsule.
Mesh roundBox(
  V3 c,
  V3 half,
  double r,
  Color color, {
  int seg = 2,
  double alpha = 1,
  double gloss = 0,
}) {
  final m = Mesh(color, alpha: alpha, gloss: gloss);
  final ix = math.max(0.0, half.x - r),
      iy = math.max(0.0, half.y - r),
      iz = math.max(0.0, half.z - r);
  final rx = math.min(r, half.x), ry = math.min(r, half.y), rz = math.min(r, half.z);
  final cols = 4 * (seg + 1);
  final rows = 2 * (seg + 1);
  for (var i = 0; i < rows; i++) {
    final top = i > seg;
    final phi = (top ? (i - seg - 1) / seg * 90 : -90 + i / seg * 90) * math.pi / 180;
    for (var j = 0; j < cols; j++) {
      final q = j ~/ (seg + 1);
      final lam = (q * 90 + (j % (seg + 1)) / seg * 90) * math.pi / 180;
      final sx = (q == 0 || q == 3) ? 1.0 : -1.0;
      final sz = q < 2 ? 1.0 : -1.0;
      final n = V3(math.cos(phi) * math.cos(lam), math.sin(phi), math.cos(phi) * math.sin(lam));
      m.add(
        V3(c.x + sx * ix + n.x * rx, c.y + (top ? iy : -iy) + n.y * ry, c.z + sz * iz + n.z * rz),
        n,
      );
    }
  }
  for (var i = 0; i < rows - 1; i++) {
    for (var j = 0; j < cols; j++) {
      final k = (j + 1) % cols;
      m.quad(i * cols + j, i * cols + k, (i + 1) * cols + k, (i + 1) * cols + j);
    }
  }
  final s = seg + 1;
  m.quad(0, s, 2 * s, 3 * s);
  final t = (rows - 1) * cols;
  m.quad(t, t + s, t + 2 * s, t + 3 * s);
  return m;
}

/// Tube around the x axis (tyre, steering wheel). [rIn] = 0 gives a disc.
Mesh ringX(V3 c, double rOut, double rIn, double width, Color color,
    {int n = 22, double gloss = 0}) {
  final m = Mesh(color, gloss: gloss);
  final w = width / 2;
  V3 at(double r, double a, double x) =>
      V3(c.x + x, c.y + r * math.sin(a), c.z + r * math.cos(a));
  for (var i = 0; i < n; i++) {
    final a = i / n * 2 * math.pi, b = (i + 1) / n * 2 * math.pi;
    final na = V3(0, math.sin(a), math.cos(a)), nb = V3(0, math.sin(b), math.cos(b));
    m.quad(m.add(at(rOut, a, -w), na), m.add(at(rOut, a, w), na), m.add(at(rOut, b, w), nb),
        m.add(at(rOut, b, -w), nb));
    if (rIn > 0) {
      m.quad(m.add(at(rIn, a, -w), na * -1), m.add(at(rIn, a, w), na * -1),
          m.add(at(rIn, b, w), nb * -1), m.add(at(rIn, b, -w), nb * -1));
    }
    for (final s in const [-1.0, 1.0]) {
      m.flat(at(rOut, a, s * w), at(rOut, b, s * w), at(rIn, b, s * w), at(rIn, a, s * w),
          normal: V3(s, 0, 0));
    }
  }
  return m;
}

/// Rod between two points (square section, softened by the shading).
Mesh rod(V3 a, V3 b, double r, Color color, {double gloss = 0.3}) {
  final m = Mesh(color, gloss: gloss);
  final d = (b - a).unit;
  final u = d.cross(d.y.abs() > .9 ? const V3(1, 0, 0) : const V3(0, 1, 0)).unit;
  final v = d.cross(u);
  const n = 6;
  for (var i = 0; i < n; i++) {
    final p = i / n * 2 * math.pi, q = (i + 1) / n * 2 * math.pi;
    final np = u * math.cos(p) + v * math.sin(p), nq = u * math.cos(q) + v * math.sin(q);
    m.quad(m.add(a + np * r, np), m.add(b + np * r, np), m.add(b + nq * r, nq), m.add(a + nq * r, nq));
  }
  return m;
}

/// Orbit camera with perspective projection.
class Camera {
  Camera({
    required this.size,
    required double yaw,
    required double pitch,
    required double distance,
    required V3 target,
    required this.focal,
    this.center,
  })  : eye = target +
            V3(math.sin(yaw) * math.cos(pitch), math.sin(pitch), -math.cos(yaw) * math.cos(pitch)) *
                distance {
    _f = (target - eye).unit;
    _r = _f.cross(const V3(0, 1, 0)).unit;
    _u = _r.cross(_f);
  }

  final Size size;
  final V3 eye;
  final double focal;
  final Offset? center;
  late final V3 _f, _r, _u;

  double depth(V3 p) => (p - eye).dot(_f);

  Offset project(V3 p) {
    final d = p - eye;
    final z = math.max(0.05, d.dot(_f));
    final c = center ?? size.center(Offset.zero);
    return Offset(c.dx + focal * d.dot(_r) / z, c.dy - focal * d.dot(_u) / z);
  }
}

final V3 _key = const V3(-0.45, 1, -0.55).unit;
final V3 _fill = const V3(0.7, 0.35, 0.6).unit;

class _Face {
  _Face(this.depth, this.p, this.c);
  final double depth;
  final List<Offset> p;
  final List<int> c;
}

/// Collects shaded triangles in paint order and draws them in one call.
class TriangleBatch {
  TriangleBatch(this.cam);
  final Camera cam;
  final List<Offset> _pos = [];
  final List<Color> _col = [];

  static int _shade(Color base, V3 n, V3 toEye, double alpha, double gloss) {
    final k = math.max(0.0, n.dot(_key)), f = math.max(0.0, n.dot(_fill));
    final light = 0.50 + 0.10 * n.y + 0.46 * k + 0.12 * f;
    var spec = 0.0;
    if (gloss > 0) {
      final h = (_key + toEye).unit;
      spec = gloss * math.pow(math.max(0.0, n.dot(h)), 24).toDouble();
    }
    int ch(double v) => ((v * light + spec).clamp(0.0, 1.0) * 255).round();
    return ((alpha * 255).round() << 24) | (ch(base.r) << 16) | (ch(base.g) << 8) | ch(base.b);
  }

  /// Adds [meshes] as one group: faces inside it are depth-sorted, and the
  /// whole group paints over everything added before.
  void add(
    Iterable<Mesh> meshes, {
    V3 pivot = const V3(0, 0, 0),
    double scale = 1,
    double lift = 0,
    double alpha = 1,
    Color? tint,
    double tintAmount = 0,
    bool Function(V3 center, V3 normal)? where,
  }) {
    if (alpha <= 0.01 || scale <= 0.01) return;
    final faces = <_Face>[];
    for (final m in meshes) {
      final base = tint == null ? m.color : Color.lerp(m.color, tint, tintAmount)!;
      final pts = (scale == 1 && lift == 0)
          ? m.pts
          : [for (final p in m.pts) (p - pivot) * scale + pivot + V3(0, lift, 0)];
      for (var q = 0; q < m.quads.length; q += 4) {
        final i = [m.quads[q], m.quads[q + 1], m.quads[q + 2], m.quads[q + 3]];
        final c = (pts[i[0]] + pts[i[1]] + pts[i[2]] + pts[i[3]]) * .25;
        final n = (m.nrm[i[0]] + m.nrm[i[1]] + m.nrm[i[2]] + m.nrm[i[3]]).unit;
        final toEye = (cam.eye - c).unit;
        final facing = n.dot(toEye) > 0;
        if (!facing && !m.twoSided) continue;
        if (where != null && !where(c, n)) continue;
        faces.add(_Face(
          cam.depth(c),
          [for (final k in i) cam.project(pts[k])],
          [
            for (final k in i)
              _shade(base, facing ? m.nrm[k] : m.nrm[k] * -1, toEye, m.alpha * alpha, m.gloss),
          ],
        ));
      }
    }
    faces.sort((a, b) => b.depth.compareTo(a.depth));
    for (final f in faces) {
      for (final k in const [0, 1, 2, 0, 2, 3]) {
        _pos.add(f.p[k]);
        _col.add(Color(f.c[k]));
      }
    }
  }

  void flush(Canvas canvas) {
    if (_pos.isEmpty) return;
    canvas.drawVertices(
      Vertices(VertexMode.triangles, _pos, colors: _col),
      BlendMode.modulate,
      Paint()..color = const Color(0xFFFFFFFF),
    );
    _pos.clear();
    _col.clear();
  }

  /// True if [at] falls on any visible face of [meshes].
  bool hit(Iterable<Mesh> meshes, Offset at) {
    for (final m in meshes) {
      for (var q = 0; q < m.quads.length; q += 4) {
        final p = [for (var k = 0; k < 4; k++) cam.project(m.pts[m.quads[q + k]])];
        if (_inTri(at, p[0], p[1], p[2]) || _inTri(at, p[0], p[2], p[3])) return true;
      }
    }
    return false;
  }

  static bool _inTri(Offset p, Offset a, Offset b, Offset c) {
    double s(Offset u, Offset v) => (p.dx - v.dx) * (u.dy - v.dy) - (u.dx - v.dx) * (p.dy - v.dy);
    final x = s(a, b), y = s(b, c), z = s(c, a);
    if (x == 0 && y == 0 && z == 0) return false;
    return !((x < 0 || y < 0 || z < 0) && (x > 0 || y > 0 || z > 0));
  }
}
