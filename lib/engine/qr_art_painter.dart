import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import '../models/qr_design_config.dart';
import 'image_sampler.dart';
import 'qr_matrix_service.dart';

// ===========================================================================
// Geometry sinks: one shape description feeds both ui.Path and SVG path data.
// ===========================================================================

abstract class ShapeSink {
  void moveTo(double x, double y);
  void lineTo(double x, double y);

  /// Circular arc (≤ 180°) from the current point to (x, y).
  void arcTo(double x, double y, double radius, {required bool clockwise});
  void close();
}

class UiPathSink implements ShapeSink {
  UiPathSink(this.path);
  final ui.Path path;

  @override
  void moveTo(double x, double y) => path.moveTo(x, y);
  @override
  void lineTo(double x, double y) => path.lineTo(x, y);
  @override
  void arcTo(double x, double y, double radius, {required bool clockwise}) =>
      path.arcToPoint(Offset(x, y), radius: Radius.circular(radius), clockwise: clockwise);
  @override
  void close() => path.close();
}

class SvgPathSink implements ShapeSink {
  final StringBuffer buffer = StringBuffer();

  static String n(double v) {
    final s = v.toStringAsFixed(2);
    if (!s.contains('.')) return s;
    var t = s.replaceFirst(RegExp(r'0+$'), '');
    if (t.endsWith('.')) t = t.substring(0, t.length - 1);
    return t == '-0' ? '0' : t;
  }

  @override
  void moveTo(double x, double y) => buffer.write('M${n(x)} ${n(y)}');
  @override
  void lineTo(double x, double y) => buffer.write('L${n(x)} ${n(y)}');
  @override
  void arcTo(double x, double y, double radius, {required bool clockwise}) =>
      buffer.write('A${n(radius)} ${n(radius)} 0 0 ${clockwise ? 1 : 0} ${n(x)} ${n(y)}');
  @override
  void close() => buffer.write('Z');

  bool get isEmpty => buffer.isEmpty;
  @override
  String toString() => buffer.toString();
}

/// Primitive shapes expressed through a [ShapeSink].
abstract final class Shapes {
  static void rect(ShapeSink s, double x, double y, double w, double h) {
    s
      ..moveTo(x, y)
      ..lineTo(x + w, y)
      ..lineTo(x + w, y + h)
      ..lineTo(x, y + h)
      ..close();
  }

  static void rectR(ShapeSink s, Rect r) => rect(s, r.left, r.top, r.width, r.height);

  /// Rounded rectangle with independent corner radii.
  static void rrect(
    ShapeSink s,
    Rect r, {
    double tl = 0,
    double tr = 0,
    double br = 0,
    double bl = 0,
  }) {
    final maxR = math.min(r.width, r.height) / 2;
    tl = tl.clamp(0, maxR);
    tr = tr.clamp(0, maxR);
    br = br.clamp(0, maxR);
    bl = bl.clamp(0, maxR);
    final x = r.left, y = r.top, w = r.width, h = r.height;
    s.moveTo(x + tl, y);
    s.lineTo(x + w - tr, y);
    if (tr > 0) s.arcTo(x + w, y + tr, tr, clockwise: true);
    s.lineTo(x + w, y + h - br);
    if (br > 0) s.arcTo(x + w - br, y + h, br, clockwise: true);
    s.lineTo(x + bl, y + h);
    if (bl > 0) s.arcTo(x, y + h - bl, bl, clockwise: true);
    s.lineTo(x, y + tl);
    if (tl > 0) s.arcTo(x + tl, y, tl, clockwise: true);
    s.close();
  }

  static void rrectAll(ShapeSink s, Rect r, double radius) =>
      rrect(s, r, tl: radius, tr: radius, br: radius, bl: radius);

  static void circle(ShapeSink s, double cx, double cy, double r) {
    s
      ..moveTo(cx + r, cy)
      ..arcTo(cx - r, cy, r, clockwise: true)
      ..arcTo(cx + r, cy, r, clockwise: true)
      ..close();
  }

  static void diamond(ShapeSink s, double cx, double cy, double half) {
    s
      ..moveTo(cx, cy - half)
      ..lineTo(cx + half, cy)
      ..lineTo(cx, cy + half)
      ..lineTo(cx - half, cy)
      ..close();
  }

  /// Concave fillet filling the inside corner at (cx, cy); [dx]/[dy] (±1)
  /// point from the corner into the light cell.
  static void fillet(ShapeSink s, double cx, double cy, int dx, int dy, double r) {
    s
      ..moveTo(cx, cy)
      ..lineTo(cx + dx * r, cy)
      ..arcTo(cx, cy + dy * r, r, clockwise: dx * dy < 0)
      ..close();
  }

  /// Leaf / teardrop: two opposite corners rounded heavily.
  static void leaf(ShapeSink s, Rect r, double big, {required bool mainDiagonal, double small = 0}) {
    if (mainDiagonal) {
      rrect(s, r, tl: big, br: big, tr: small, bl: small);
    } else {
      rrect(s, r, tr: big, bl: big, tl: small, br: small);
    }
  }
}

// ===========================================================================
// Layout
// ===========================================================================

class QrLayout {
  QrLayout(this.size, this.n, int quietZone)
    : m = size / (n + 2 * quietZone),
      origin = (size / (n + 2 * quietZone)) * quietZone;

  final double size;
  final int n;

  /// Module size in pixels.
  final double m;
  final double origin;

  Rect get canvasRect => Rect.fromLTWH(0, 0, size, size);
  Rect get matrixRect => Rect.fromLTWH(origin, origin, n * m, n * m);
  double x(int col) => origin + col * m;
  double y(int row) => origin + row * m;
  Rect eyeRect(int r0, int c0) => Rect.fromLTWH(x(c0), y(r0), 7 * m, 7 * m);
}

/// Photo-weave cells ready for drawing: per cell `x, y, size`, a colour and
/// whether it is a dot (else a square).
class WeaveBatch {
  WeaveBatch(int capacity)
    : geometry = Float32List(capacity * 3),
      colors = Uint32List(capacity),
      dots = Uint8List(capacity);

  final Float32List geometry;
  final Uint32List colors;
  final Uint8List dots;
  int count = 0;

  void add(double x, double y, double size, int argb, bool dot) {
    final i = count++;
    geometry[i * 3] = x;
    geometry[i * 3 + 1] = y;
    geometry[i * 3 + 2] = size;
    colors[i] = argb;
    dots[i] = dot ? 1 : 0;
  }
}

// ===========================================================================
// Renderer (shared by the live preview, PNG export and SVG export)
// ===========================================================================

class QrArtRenderer {
  QrArtRenderer({required this.config, required this.matrix, this.image}) {
    _cut = _computeCutout();
  }

  final QrDesignConfig config;
  final QrMatrix matrix;
  final QrSourceImage? image;

  late final Uint8List? _cut;

  bool get showLogo => image != null && config.imageMode == ImageMode.logo;
  bool get showWeave => image != null && config.imageMode == ImageMode.photoWeave;

  QrLayout layout(double size) => QrLayout(size, matrix.size, config.quietZone);

  // ---------------------------------------------------------------- logo ---

  /// Logo square, in module units relative to the matrix origin.
  Rect get _logoModuleRect {
    final n = matrix.size.toDouble();
    final side = config.logoScale * n;
    return Rect.fromCenter(center: Offset(n / 2, n / 2), width: side, height: side);
  }

  Uint8List? _computeCutout() {
    if (!showLogo) return null;
    final n = matrix.size;
    final cut = _logoModuleRect.inflate(config.logoPadding);
    final mask = Uint8List(n * n);
    final rad = cut.width / 2;
    for (var r = 0; r < n; r++) {
      for (var c = 0; c < n; c++) {
        final p = Offset(c + 0.5, r + 0.5);
        final inside = config.logoMask == LogoMask.circle
            ? (p - cut.center).distance <= rad
            : cut.contains(p);
        if (inside) mask[r * n + c] = 1;
      }
    }
    return mask;
  }

  bool isCut(int r, int c) {
    final cut = _cut;
    if (cut == null) return false;
    return cut[r * matrix.size + c] == 1;
  }

  Rect? logoRect(QrLayout l) {
    if (!showLogo) return null;
    final r = _logoModuleRect;
    return Rect.fromLTWH(
      l.origin + r.left * l.m,
      l.origin + r.top * l.m,
      r.width * l.m,
      r.height * l.m,
    );
  }

  void buildMask(ShapeSink s, Rect r, LogoMask mask) {
    switch (mask) {
      case LogoMask.square:
        Shapes.rectR(s, r);
      case LogoMask.rounded:
        Shapes.rrectAll(s, r, r.width * 0.22);
      case LogoMask.circle:
        Shapes.circle(s, r.center.dx, r.center.dy, r.width / 2);
    }
  }

  // ------------------------------------------------------------- modules ---

  /// Whether a data/timing/alignment module is drawn as ink.
  bool isInk(int r, int c) =>
      matrix.isDark(r, c) && !matrix.isFinder(r, c) && !isCut(r, c);

  void buildModules(ShapeSink s, QrLayout l) {
    final n = matrix.size;
    final m = l.m;
    final shape = config.moduleShape;
    for (var r = 0; r < n; r++) {
      for (var c = 0; c < n; c++) {
        final x = l.x(c), y = l.y(r);
        if (!isInk(r, c)) {
          if (shape == ModuleShape.liquid && !matrix.isFinder(r, c) && !isCut(r, c)) {
            _liquidFillets(s, r, c, x, y, m);
          }
          continue;
        }
        switch (shape) {
          case ModuleShape.square:
            Shapes.rect(s, x, y, m, m);
          case ModuleShape.rounded:
            Shapes.rrectAll(s, Rect.fromLTWH(x + m * 0.04, y + m * 0.04, m * 0.92, m * 0.92), m * 0.3);
          case ModuleShape.circle:
            Shapes.circle(s, x + m / 2, y + m / 2, m * 0.46);
          case ModuleShape.diamond:
            Shapes.diamond(s, x + m / 2, y + m / 2, m * 0.54);
          case ModuleShape.liquid:
            final t = isInk(r - 1, c), b = isInk(r + 1, c);
            final lf = isInk(r, c - 1), rt = isInk(r, c + 1);
            final rad = m * 0.5;
            Shapes.rrect(
              s,
              Rect.fromLTWH(x, y, m, m),
              tl: !t && !lf ? rad : 0,
              tr: !t && !rt ? rad : 0,
              br: !b && !rt ? rad : 0,
              bl: !b && !lf ? rad : 0,
            );
          case ModuleShape.halftone:
            final sub = m / 3;
            final rad = sub * (0.32 + 0.18 * config.halftoneIntensity);
            for (var i = 0; i < 3; i++) {
              for (var j = 0; j < 3; j++) {
                Shapes.circle(s, x + (j + 0.5) * sub, y + (i + 0.5) * sub, rad);
              }
            }
        }
      }
    }
  }

  void _liquidFillets(ShapeSink s, int r, int c, double x, double y, double m) {
    final t = isInk(r - 1, c), b = isInk(r + 1, c);
    final lf = isInk(r, c - 1), rt = isInk(r, c + 1);
    final f = m * 0.28;
    if (t && lf) Shapes.fillet(s, x, y, 1, 1, f);
    if (t && rt) Shapes.fillet(s, x + m, y, -1, 1, f);
    if (b && rt) Shapes.fillet(s, x + m, y + m, -1, -1, f);
    if (b && lf) Shapes.fillet(s, x, y + m, 1, -1, f);
  }

  // ---------------------------------------------------------------- eyes ---

  Rect eyeRect(QrLayout l, int index) {
    final (r0, c0) = matrix.finderOrigins[index];
    return l.eyeRect(r0, c0);
  }

  /// Outer ring of finder [index] (0 = TL, 1 = TR, 2 = BL). Fill even-odd.
  void buildEyeFrame(ShapeSink s, QrLayout l, int index) {
    final o = eyeRect(l, index);
    final m = l.m;
    final inner = o.deflate(m);
    switch (config.eyeFrameShape) {
      case EyeShape.square:
        Shapes.rectR(s, o);
        Shapes.rectR(s, inner);
      case EyeShape.rounded:
        Shapes.rrectAll(s, o, m * 2.0);
        Shapes.rrectAll(s, inner, m * 1.15);
      case EyeShape.circle:
        Shapes.circle(s, o.center.dx, o.center.dy, o.width / 2);
        Shapes.circle(s, o.center.dx, o.center.dy, inner.width / 2);
      case EyeShape.leaf:
        Shapes.leaf(s, o, m * 3.2, mainDiagonal: index == 0);
        Shapes.leaf(s, inner, m * 2.2, mainDiagonal: index == 0);
      case EyeShape.doubleInk:
        const line = 0.42;
        Shapes.rrectAll(s, o, m * 0.55);
        Shapes.rrectAll(s, o.deflate(m * line), m * 0.35);
        Shapes.rrectAll(s, o.deflate(m * (1 - line)), m * 0.3);
        Shapes.rrectAll(s, inner, m * 0.15);
    }
  }

  /// Centre 3x3 pupil of finder [index]. Fill non-zero.
  void buildEyePupil(ShapeSink s, QrLayout l, int index) {
    final p = eyeRect(l, index).deflate(l.m * 2);
    final m = l.m;
    switch (config.eyePupilShape) {
      case EyeShape.square:
        Shapes.rectR(s, p);
      case EyeShape.rounded:
        Shapes.rrectAll(s, p, m * 0.9);
      case EyeShape.circle:
        Shapes.circle(s, p.center.dx, p.center.dy, p.width / 2);
      case EyeShape.leaf:
        Shapes.leaf(s, p, m * 1.4, mainDiagonal: index == 0);
      case EyeShape.doubleInk:
        Shapes.rrectAll(s, p.shift(Offset(-m * 0.12, -m * 0.12)), m * 0.35);
        Shapes.rrectAll(s, p.shift(Offset(m * 0.12, m * 0.12)), m * 0.35);
    }
  }

  // --------------------------------------------------------- photo weave ---

  /// Builds the luminance-mapped sub-module mosaic.
  ///
  /// Each data module becomes a 3x3 grid: the centre sub-pixel carries the
  /// true QR bit in ink/light colour, the 8 neighbours carry the photo's own
  /// colour, luminance-pushed toward the bit by the matrix strength. Finder,
  /// timing, alignment, format and version modules stay solid and crisp.
  WeaveBatch buildWeave(QrLayout l) {
    final img = image!;
    final n = matrix.size;
    final grid = n * 3;
    final samples = img.sampleGrid(grid);
    final adjust = config.imageAdjust;
    final m = l.m;
    final sub = m / 3;
    final mr = l.matrixRect;
    final s = config.matrixStrength;
    final dotMode =
        config.moduleShape == ModuleShape.circle || config.moduleShape == ModuleShape.halftone;
    final intensity = config.halftoneIntensity;
    final light = config.lightColor.toARGB32() | 0xFF000000;
    final darkMax = 1.0 - 0.75 * s; // dark modules: luma ≤ darkMax
    final lightMin = 0.78 * s; // light modules: luma ≥ lightMin
    final centerFrac = 1 / 3 + s * 0.17;

    final batch = WeaveBatch(n * n * 9);
    for (var r = 0; r < n; r++) {
      for (var c = 0; c < n; c++) {
        final x = l.x(c), y = l.y(r);
        final dark = matrix.isDark(r, c);
        final zone = matrix.zone(r, c);
        if (zone.isProtected) {
          final ink = dark && zone != QrZone.finder;
          final color = ink ? config.moduleFill.colorAt(Offset(x + m / 2, y + m / 2), mr) : light;
          batch.add(x, y, m, color, false);
          continue;
        }
        for (var i = 0; i < 3; i++) {
          for (var j = 0; j < 3; j++) {
            if (i == 1 && j == 1) continue;
            var px = adjust.apply(samples[(r * 3 + i) * grid + c * 3 + j]);
            px = _push(px, dark, darkMax, lightMin);
            if (dotMode) {
              final darkness = 1 - luma(px);
              final k = (1 - intensity) + intensity * (math.sqrt(darkness) * 1.2).clamp(0.22, 1.0);
              final d = sub * k;
              batch.add(x + j * sub + (sub - d) / 2, y + i * sub + (sub - d) / 2, d, px, true);
            } else {
              batch.add(x + j * sub, y + i * sub, sub, px, false);
            }
          }
        }
        final cs = m * centerFrac;
        final cx = x + (m - cs) / 2, cy = y + (m - cs) / 2;
        final cc = dark ? config.moduleFill.colorAt(Offset(x + m / 2, y + m / 2), mr) : light;
        batch.add(cx, cy, cs, cc, dotMode);
      }
    }
    return batch;
  }

  static int _push(int argb, bool dark, double darkMax, double lightMin) {
    final l = luma(argb);
    var r = (argb >> 16) & 0xFF, g = (argb >> 8) & 0xFF, b = argb & 0xFF;
    if (dark && l > darkMax) {
      final k = l == 0 ? 0 : darkMax / l;
      r = (r * k).round();
      g = (g * k).round();
      b = (b * k).round();
    } else if (!dark && l < lightMin) {
      final k = (lightMin - l) / (1 - l);
      r = (r + (255 - r) * k).round();
      g = (g + (255 - g) * k).round();
      b = (b + (255 - b) * k).round();
    } else {
      return argb | 0xFF000000;
    }
    return 0xFF000000 | (r.clamp(0, 255) << 16) | (g.clamp(0, 255) << 8) | b.clamp(0, 255);
  }

  // --------------------------------------------------------------- paint ---

  static ui.Image? _atlas;
  static const double _spriteSize = 64;
  static const Rect _squareSprite = Rect.fromLTWH(8, 8, 64, 64);
  static const Rect _dotSprite = Rect.fromLTWH(88, 8, 64, 64);

  /// White square + white disc sprites used to draw all weave cells with one
  /// `drawRawAtlas` call (keeps slider dragging at 60 fps).
  static ui.Image _spriteAtlas() {
    final existing = _atlas;
    if (existing != null) return existing;
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    final white = Paint()..color = const Color(0xFFFFFFFF);
    canvas.drawRect(const Rect.fromLTWH(0, 0, 80, 80), white);
    canvas.drawCircle(const Offset(120, 40), 32, white..isAntiAlias = true);
    final img = rec.endRecording().toImageSync(160, 80);
    return _atlas = img;
  }

  void paint(Canvas canvas, double size) {
    final l = layout(size);
    if (!config.transparentBackground) {
      canvas.drawRect(l.canvasRect, Paint()..color = config.backgroundColor);
    }

    if (showWeave) {
      canvas.drawRect(l.matrixRect, Paint()..color = config.lightColor);
      _paintWeave(canvas, buildWeave(l));
    } else {
      final path = ui.Path();
      buildModules(UiPathSink(path), l);
      canvas.drawPath(path, config.moduleFill.paintFor(l.matrixRect));
    }

    for (var i = 0; i < 3; i++) {
      final rect = eyeRect(l, i);
      final frame = ui.Path()..fillType = ui.PathFillType.evenOdd;
      buildEyeFrame(UiPathSink(frame), l, i);
      canvas.drawPath(frame, config.eyeFrameFill.paintFor(rect));
      final pupil = ui.Path();
      buildEyePupil(UiPathSink(pupil), l, i);
      canvas.drawPath(pupil, config.eyePupilFill.paintFor(rect));
    }

    if (showLogo) _paintLogo(canvas, l);
  }

  void _paintWeave(Canvas canvas, WeaveBatch b) {
    final atlas = _spriteAtlas();
    final n = b.count;
    final xforms = Float32List(n * 4);
    final rects = Float32List(n * 4);
    for (var i = 0; i < n; i++) {
      final size = b.geometry[i * 3 + 2];
      xforms[i * 4] = size / _spriteSize;
      xforms[i * 4 + 1] = 0;
      xforms[i * 4 + 2] = b.geometry[i * 3];
      xforms[i * 4 + 3] = b.geometry[i * 3 + 1];
      final src = b.dots[i] == 1 ? _dotSprite : _squareSprite;
      rects[i * 4] = src.left;
      rects[i * 4 + 1] = src.top;
      rects[i * 4 + 2] = src.right;
      rects[i * 4 + 3] = src.bottom;
    }
    canvas.drawRawAtlas(
      atlas,
      xforms,
      rects,
      Int32List.view(b.colors.buffer, 0, n),
      BlendMode.modulate,
      null,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  void _paintLogo(Canvas canvas, QrLayout l) {
    final img = image!;
    final lr = logoRect(l)!;
    final m = l.m;
    if (!config.transparentBackground && config.logoPadding > 0) {
      final cut = ui.Path();
      buildMask(UiPathSink(cut), lr.inflate(config.logoPadding * m * 0.85), config.logoMask);
      canvas.drawPath(cut, Paint()..color = config.backgroundColor);
    }
    final mask = ui.Path();
    buildMask(UiPathSink(mask), lr, config.logoMask);
    canvas.save();
    canvas.clipPath(mask);
    final paint = Paint()
      ..filterQuality = FilterQuality.high
      ..isAntiAlias = true
      ..color = Color.fromRGBO(0, 0, 0, config.logoOpacity);
    final cf = config.imageAdjust.colorFilter;
    if (cf != null) paint.colorFilter = cf;
    canvas.drawImageRect(img.image, img.squareCrop, lr, paint);
    canvas.restore();
    if (config.logoBorder) {
      final w = m * 0.24;
      final border = ui.Path();
      buildMask(UiPathSink(border), lr.deflate(w / 2), config.logoMask);
      canvas.drawPath(
        border,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w
          ..color = config.moduleFill.primary,
      );
    }
  }
}

// ===========================================================================
// CustomPainter for the live preview
// ===========================================================================

class QrArtPainter extends CustomPainter {
  const QrArtPainter({
    required this.config,
    required this.matrix,
    this.image,
    this.message,
  });

  final QrDesignConfig config;
  final QrMatrix? matrix;
  final QrSourceImage? image;

  /// Shown when there is no matrix (empty or invalid content).
  final String? message;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    canvas.save();
    canvas.translate((size.width - side) / 2, (size.height - side) / 2);
    final mtx = matrix;
    if (mtx == null) {
      _paintEmpty(canvas, side);
    } else {
      canvas.clipRect(Rect.fromLTWH(0, 0, side, side));
      QrArtRenderer(config: config, matrix: mtx, image: image).paint(canvas, side);
    }
    canvas.restore();
  }

  void _paintEmpty(Canvas canvas, double side) {
    final r = Rect.fromLTWH(0, 0, side, side).deflate(side * 0.08);
    final ink = Paint()
      ..color = const Color(0x551E1E1E)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    // Dashed sketch frame.
    const dash = 9.0, gap = 6.0;
    void dashed(Offset a, Offset b) {
      final len = (b - a).distance;
      final dir = (b - a) / len;
      for (var d = 0.0; d < len; d += dash + gap) {
        canvas.drawLine(a + dir * d, a + dir * math.min(d + dash, len), ink);
      }
    }

    dashed(r.topLeft, r.topRight);
    dashed(r.topRight, r.bottomRight);
    dashed(r.bottomRight, r.bottomLeft);
    dashed(r.bottomLeft, r.topLeft);
    // Pencil cross-hatch.
    canvas.save();
    canvas.clipRect(r.deflate(6));
    final hatch = Paint()
      ..color = const Color(0x181E1E1E)
      ..strokeWidth = 1;
    for (var d = -side; d < side * 2; d += 14) {
      canvas.drawLine(Offset(r.left + d, r.top), Offset(r.left + d - side, r.bottom), hatch);
    }
    canvas.restore();
    final text = message ?? 'Add content to draft your code';
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          color: Color(0xFF1E1E1E),
          fontSize: 13,
          fontFamily: 'monospace',
          fontFamilyFallback: ['Menlo', 'Consolas', 'Courier New'],
          backgroundColor: Color(0xFFFAF7F0),
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: r.width * 0.8);
    tp.paint(canvas, r.center - Offset(tp.width / 2, tp.height / 2));
    tp.dispose();
  }

  @override
  bool shouldRepaint(QrArtPainter old) =>
      old.config != config ||
      old.matrix != matrix ||
      old.image != image ||
      old.message != message;
}
