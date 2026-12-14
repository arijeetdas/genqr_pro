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
  QrLayout(
    this.size,
    this.n,
    int quietZone, {
    this.offsetX = 0.0,
    this.offsetY = 0.0,
  }) : m = size / (n + 2 * quietZone),
       origin = (size / (n + 2 * quietZone)) * quietZone,
       originX = offsetX + (size / (n + 2 * quietZone)) * quietZone,
       originY = offsetY + (size / (n + 2 * quietZone)) * quietZone;

  final double size;
  final int n;

  /// Module size in pixels.
  final double m;
  final double origin;
  final double offsetX;
  final double offsetY;
  final double originX;
  final double originY;

  Rect get canvasRect => Rect.fromLTWH(offsetX, offsetY, size, size);
  Rect get matrixRect => Rect.fromLTWH(originX, originY, n * m, n * m);
  double x(int col) => originX + col * m;
  double y(int row) => originY + row * m;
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
  QrArtRenderer({
    required this.config,
    required this.matrix,
    this.image,
    this.bgImage,
    this.outlineImage,
    this.aboveImage,
    this.aboveImage2,
    this.beneathImage,
    this.beneathImage2,
  }) {
    _cut = _computeCutout();
  }

  final QrDesignConfig config;
  final QrMatrix matrix;
  final QrSourceImage? image;
  final QrSourceImage? bgImage;
  final QrSourceImage? outlineImage;
  final QrSourceImage? aboveImage;
  final QrSourceImage? aboveImage2;
  final QrSourceImage? beneathImage;
  final QrSourceImage? beneathImage2;

  late final Uint8List? _cut;

  bool get showLogo => image != null && config.imageMode == ImageMode.logo;
  bool get showWeave => image != null && config.imageMode == ImageMode.photoWeave;
  bool get showBgImage =>
      !config.transparentBackground &&
      config.backgroundMode == BackgroundMode.image &&
      bgImage != null;
  bool get showOutlineImage =>
      config.outlineEnabled &&
      config.outlineFillMode == BackgroundMode.image &&
      outlineImage != null;

  static const double standeeExtraFraction = 0.24;
  static const double outlineBandExtraFraction = 0.175;

  /// Label card data shown beneath the QR frame when Outline + UPI/Wi-Fi is enabled.
  ({String title, String? subtitle, String caption, String? badge})? get footerCard {
    final q = config.content;
    if (!config.outlineEnabled) return null;
    if (q.type == QrContentType.upi && config.upiStandeeLabel) {
      final payee = q.upiPayeeName.trim().isNotEmpty ? q.upiPayeeName.trim() : 'UPI Payment';
      final pa = q.upiId.trim();
      final am = q.normalizedUpiAmount;
      return (
        title: payee,
        subtitle: pa.isNotEmpty ? pa : null,
        caption: 'SCAN & PAY WITH ANY UPI APP',
        badge: am.isNotEmpty ? 'PAY ₹$am' : null,
      );
    }
    if (q.type == QrContentType.wifi && config.wifiLabel) {
      final ssid = q.wifiSsid.trim().isNotEmpty ? q.wifiSsid.trim() : 'Wi-Fi Network';
      return (
        title: ssid,
        subtitle: 'WI-FI · ${q.wifiSecurity.label}',
        caption: 'SCAN TO JOIN WI-FI',
        badge: null,
      );
    }
    return null;
  }

  static bool hasFooterCard(QrDesignConfig cfg) =>
      cfg.isUpiStandeeActive || cfg.isWifiLabelActive;

  /// Whether the Top (`isTop: true`) or Bottom (`isTop: false`) Outline slot
  /// holds the active UPI Standee / Wi-Fi SSID block:
  /// - `above` -> Above slot
  /// - `beneath` or `both` -> Beneath slot
  static bool slotHasBasicLabel(QrDesignConfig cfg, {required bool isTop}) {
    if (!hasFooterCard(cfg)) return false;
    return isTop
        ? cfg.outlinePlacement == OutlinePlacement.above
        : cfg.outlinePlacement != OutlinePlacement.above;
  }

  static double extraTopFraction(QrDesignConfig cfg) {
    if (!cfg.hasAboveSlot) return 0.0;
    return slotHasBasicLabel(cfg, isTop: true) && cfg.isUpiStandeeActive
        ? standeeExtraFraction
        : outlineBandExtraFraction;
  }

  static double extraBottomFraction(QrDesignConfig cfg) {
    if (!cfg.hasBeneathSlot) return 0.0;
    return slotHasBasicLabel(cfg, isTop: false) && cfg.isUpiStandeeActive
        ? standeeExtraFraction
        : outlineBandExtraFraction;
  }

  bool get showStandee => footerCard != null;

  static double aspectRatioFor(QrDesignConfig cfg) =>
      1.0 / (1.0 + extraTopFraction(cfg) + extraBottomFraction(cfg));

  double totalHeight(double width) =>
      width * (1.0 + extraTopFraction(config) + extraBottomFraction(config));

  int exportHeight(int width) => totalHeight(width.toDouble()).round();

  bool get hasShadowFrame =>
      config.frameStyle == QrFrameStyle.sketch ||
      config.frameStyle == QrFrameStyle.polaroid;

  double sketchShadowOffset(double width) =>
      hasShadowFrame ? width * 0.025 : 0.0;

  double cardWidth(double width) => width - sketchShadowOffset(width);

  double cardHeight(double width) => totalHeight(width) - sketchShadowOffset(width);

  double outlineBezel(double cw) =>
      config.outlineEnabled
          ? (config.frameStyle == QrFrameStyle.polaroid ? cw * 0.036 : cw * 0.052)
          : 0.0;

  /// Inner QR card aperture rectangle inside `0..cw × 0..ch`.
  Rect qrApertureRect(double cw, double ch) {
    if (!config.outlineEnabled) return Rect.fromLTWH(0, 0, cw, cw);
    final b = outlineBezel(cw);
    final aboveH = cw * extraTopFraction(config);
    final side = math.max(10.0, cw - 2 * b);
    return Rect.fromLTWH(b, b + aboveH, side, side);
  }

  /// Upper Outline banner rectangle when [QrDesignConfig.hasAboveSlot] is true.
  Rect aboveBannerRect(double cw, double ch) {
    final b = outlineBezel(cw);
    final qrBox = qrApertureRect(cw, ch);
    final ptrClear =
        config.frameStyle == QrFrameStyle.bubble && !config.hasBeneathSlot
            ? cw * 0.044
            : 0.0;
    final top = b * 0.30;
    final bottom = math.max(top + 8, qrBox.top - ptrClear - cw * 0.012);
    return Rect.fromLTWH(b * 0.45, top, cw - b * 0.90, bottom - top);
  }

  /// Lower Outline banner rectangle when [QrDesignConfig.hasBeneathSlot] is true.
  Rect beneathBannerRect(double cw, double ch) {
    final b = outlineBezel(cw);
    final qrBox = qrApertureRect(cw, ch);
    final ptrClear = config.frameStyle == QrFrameStyle.bubble ? cw * 0.044 : 0.0;
    final top = qrBox.bottom + ptrClear + cw * 0.012;
    final bottom = ch - b * 0.30;
    return Rect.fromLTWH(b * 0.45, top, cw - b * 0.90, math.max(8.0, bottom - top));
  }

  /// Builds the outer card silhouette for `0..w × 0..h` for the active [QrFrameStyle].
  void buildFramePath(ShapeSink s, double w, double h) {
    switch (config.frameStyle) {
      case QrFrameStyle.card:
        Shapes.rect(s, 0, 0, w, h);
      case QrFrameStyle.rounded:
      case QrFrameStyle.bubble:
        Shapes.rrectAll(s, Rect.fromLTWH(0, 0, w, h), w * 0.070);
      case QrFrameStyle.stamp:
        buildStampPath(s, w, h);
      case QrFrameStyle.ticket:
        final r = w * 0.055;
        s
          ..moveTo(r, 0)
          ..lineTo(w - r, 0)
          ..arcTo(w, r, r, clockwise: false)
          ..lineTo(w, h - r)
          ..arcTo(w - r, h, r, clockwise: false)
          ..lineTo(r, h)
          ..arcTo(0, h - r, r, clockwise: false)
          ..lineTo(0, r)
          ..arcTo(r, 0, r, clockwise: false)
          ..close();
      case QrFrameStyle.sketch:
        Shapes.rrectAll(s, Rect.fromLTWH(0, 0, w, h), w * 0.035);
      case QrFrameStyle.chamfer:
        buildChamferPath(s, w, h);
      case QrFrameStyle.polaroid:
        Shapes.rrectAll(s, Rect.fromLTWH(0, 0, w, h), w * 0.022);
      case QrFrameStyle.scallop:
        buildScallopPath(s, w, h);
      case QrFrameStyle.plaque:
        buildPlaquePath(s, w, h);
    }
  }

  /// Builds the inner rounded QR aperture (with inverted triangle pointer when
  /// [QrFrameStyle.bubble] is active and Outline is enabled).
  void buildInnerAperturePath(ShapeSink s, double cw, double ch) {
    final qrBox = qrApertureRect(cw, ch);
    final r = config.frameStyle == QrFrameStyle.bubble ? cw * 0.045 : cw * 0.030;
    if (config.frameStyle != QrFrameStyle.bubble || !config.outlineEnabled) {
      Shapes.rrectAll(s, qrBox, r);
      return;
    }

    final pointUp = config.hasAboveSlot && !config.hasBeneathSlot;
    final pointDown = config.hasBeneathSlot;
    if (!pointUp && !pointDown) {
      Shapes.rrectAll(s, qrBox, r);
      return;
    }

    final x0 = qrBox.left;
    final y0 = qrBox.top;
    final x1 = qrBox.right;
    final y1 = qrBox.bottom;
    final halfBase = cw * 0.044;
    final depth = cw * 0.046;
    final safePad = r + halfBase + cw * 0.015;
    final minCx = x0 + safePad;
    final maxCx = x1 - safePad;
    final cx = minCx + (maxCx - minCx) * ((config.pointerPosition.clamp(-1.0, 1.0) + 1.0) * 0.5);

    s.moveTo(x0 + r, y0);
    if (pointUp) {
      s
        ..lineTo(cx - halfBase, y0)
        ..lineTo(cx, y0 - depth)
        ..lineTo(cx + halfBase, y0);
    }
    s.lineTo(x1 - r, y0);
    s.arcTo(x1, y0 + r, r, clockwise: true);
    s.lineTo(x1, y1 - r);
    s.arcTo(x1 - r, y1, r, clockwise: true);
    if (pointDown) {
      s
        ..lineTo(cx + halfBase, y1)
        ..lineTo(cx, y1 + depth)
        ..lineTo(cx - halfBase, y1);
    }
    s.lineTo(x0 + r, y1);
    s.arcTo(x0, y1 - r, r, clockwise: true);
    s.lineTo(x0, y0 + r);
    s.arcTo(x0 + r, y0, r, clockwise: true);
    s.close();
  }

  /// Chamfered octagonal steel/print card frame.
  void buildChamferPath(ShapeSink s, double w, double h, {double inset = 0}) {
    final x0 = inset;
    final y0 = inset;
    final x1 = w - inset;
    final y1 = h - inset;
    final c = math.max(0.0, w * 0.052 - inset * 0.42);
    s
      ..moveTo(x0 + c, y0)
      ..lineTo(x1 - c, y0)
      ..lineTo(x1, y0 + c)
      ..lineTo(x1, y1 - c)
      ..lineTo(x1 - c, y1)
      ..lineTo(x0 + c, y1)
      ..lineTo(x0, y1 - c)
      ..lineTo(x0, y0 + c)
      ..close();
  }

  /// Rosette scalloped gallery seal with symmetrical outward rounded petals.
  void buildScallopPath(ShapeSink s, double w, double h, {double inset = 0}) {
    final pad = inset + math.min(w, h) * 0.022;
    final spanX = math.max(20.0, w - 2 * pad);
    final spanY = math.max(20.0, h - 2 * pad);
    final pitch = math.max(w / 18.0, layout(w).m * 1.15);
    final nx = math.max(10, (spanX / pitch).round());
    final dx = spanX / nx;
    final ny = math.max(10, (spanY / dx).round());
    final dy = spanY / ny;
    final rx = dx * 0.62;
    final ry = dy * 0.62;

    s.moveTo(pad, pad);
    for (var i = 0; i < nx; i++) {
      s.arcTo(pad + (i + 1) * dx, pad, rx, clockwise: true);
    }
    for (var i = 0; i < ny; i++) {
      s.arcTo(w - pad, pad + (i + 1) * dy, ry, clockwise: true);
    }
    for (var i = nx - 1; i >= 0; i--) {
      s.arcTo(pad + i * dx, h - pad, rx, clockwise: true);
    }
    for (var i = ny - 1; i >= 0; i--) {
      s.arcTo(pad, pad + i * dy, ry, clockwise: true);
    }
    s.close();
  }

  /// Stepped architectural notched crest plaque.
  void buildPlaquePath(ShapeSink s, double w, double h, {double inset = 0}) {
    final x0 = inset;
    final y0 = inset;
    final x1 = w - inset;
    final y1 = h - inset;
    final s1 = math.max(0.0, w * 0.052 - inset * 0.35);
    final s2 = math.max(0.0, w * 0.024 - inset * 0.35);
    s
      ..moveTo(x0 + s1, y0)
      ..lineTo(x1 - s1, y0)
      ..lineTo(x1 - s1, y0 + s2)
      ..lineTo(x1 - s2, y0 + s2)
      ..lineTo(x1 - s2, y0 + s1)
      ..lineTo(x1, y0 + s1)
      ..lineTo(x1, y1 - s1)
      ..lineTo(x1 - s2, y1 - s1)
      ..lineTo(x1 - s2, y1 - s2)
      ..lineTo(x1 - s1, y1 - s2)
      ..lineTo(x1 - s1, y1)
      ..lineTo(x0 + s1, y1)
      ..lineTo(x0 + s1, y1 - s2)
      ..lineTo(x0 + s2, y1 - s2)
      ..lineTo(x0 + s2, y1 - s1)
      ..lineTo(x0, y1 - s1)
      ..lineTo(x0, y0 + s1)
      ..lineTo(x0 + s2, y0 + s1)
      ..lineTo(x0 + s2, y0 + s2)
      ..lineTo(x0 + s1, y0 + s2)
      ..close();
  }

  /// Builds a postage-stamp silhouette with symmetrical semicircular notches
  /// cut along all four edges of `0..w × 0..h`.
  void buildStampPath(ShapeSink s, double w, double h) {
    final pitch = math.max(w / 22.0, layout(w).m * 0.9);
    final nx = math.max(10, (w / pitch).round());
    final dx = w / nx;
    final ny = math.max(10, (h / dx).round());
    final dy = h / ny;

    final rx = dx * 0.34;
    final lx = (dx - 2 * rx) * 0.5;
    final ry = dy * 0.34;
    final ly = (dy - 2 * ry) * 0.5;

    s.moveTo(0, 0);
    for (var i = 0; i < nx; i++) {
      final x0 = i * dx;
      s.lineTo(x0 + lx, 0);
      s.arcTo(x0 + lx + 2 * rx, 0, rx, clockwise: false);
      s.lineTo(x0 + dx, 0);
    }
    for (var i = 0; i < ny; i++) {
      final y0 = i * dy;
      s.lineTo(w, y0 + ly);
      s.arcTo(w, y0 + ly + 2 * ry, ry, clockwise: false);
      s.lineTo(w, y0 + dy);
    }
    for (var i = nx - 1; i >= 0; i--) {
      final x1 = (i + 1) * dx;
      s.lineTo(x1 - lx, h);
      s.arcTo(x1 - lx - 2 * rx, h, rx, clockwise: false);
      s.lineTo(x1 - dx, h);
    }
    for (var i = ny - 1; i >= 0; i--) {
      final y1 = (i + 1) * dy;
      s.lineTo(0, y1 - ly);
      s.arcTo(0, y1 - ly - 2 * ry, ry, clockwise: false);
      s.lineTo(0, y1 - dy);
    }
    s.close();
  }

  QrLayout layout(double size) {
    final cw = cardWidth(size);
    final ch = cardHeight(size);
    if (!config.outlineEnabled) {
      return QrLayout(cw, matrix.size, config.quietZone);
    }
    final box = qrApertureRect(cw, ch);
    return QrLayout(
      box.width,
      matrix.size,
      config.quietZone,
      offsetX: box.left,
      offsetY: box.top,
    );
  }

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
      l.originX + r.left * l.m,
      l.originY + r.top * l.m,
      r.width * l.m,
      r.height * l.m,
    );
  }

  /// Subject outline bounds in canvas coordinates for [l], or null if off.
  Rect? subjectRect(QrLayout l) {
    if (!showWeave || config.subjectShape == SubjectShape.off) return null;
    final mr = l.matrixRect;
    final cx = mr.left + (0.5 + config.subjectX) * mr.width;
    final cy = mr.top + (0.5 + config.subjectY) * mr.height;
    return Rect.fromCenter(
      center: Offset(cx, cy),
      width: config.subjectWidth * mr.width,
      height: config.subjectHeight * mr.height,
    );
  }

  /// Cushion rectangle behind the QR matrix when a background image margin is enabled.
  Rect? bgMarginRect(QrLayout l, Rect cardRect) {
    if (!showBgImage || config.bgImageMargin <= 0) return null;
    final pad = l.m * config.bgImageMargin;
    return l.matrixRect.inflate(pad).intersect(cardRect);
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
    if (t && lf && isInk(r - 1, c - 1)) Shapes.fillet(s, x, y, 1, 1, f);
    if (t && rt && isInk(r - 1, c + 1)) Shapes.fillet(s, x + m, y, -1, 1, f);
    if (b && rt && isInk(r + 1, c + 1)) Shapes.fillet(s, x + m, y + m, -1, -1, f);
    if (b && lf && isInk(r + 1, c - 1)) Shapes.fillet(s, x, y + m, 1, -1, f);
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
        // Solid 1-module ring keeps the 1:1:3:1:1 finder ratio intact; the
        // second "ink pass" is a hairline echo drawn in the white separator.
        Shapes.rrectAll(s, o.inflate(m * 0.44), m * 0.75);
        Shapes.rrectAll(s, o.inflate(m * 0.30), m * 0.65);
        Shapes.rrectAll(s, o, m * 0.5);
        Shapes.rrectAll(s, inner, m * 0.2);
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
    final samples = img.sampleGrid(
      grid,
      zoom: config.imageZoom,
      offsetX: config.imageOffsetX,
      offsetY: config.imageOffsetY,
    );
    final adjust = config.imageAdjust;
    final m = l.m;
    final sub = m / 3;
    final mr = l.matrixRect;
    final s = config.matrixStrength;
    final dotMode =
        config.moduleShape == ModuleShape.circle || config.moduleShape == ModuleShape.halftone;
    final intensity = config.halftoneIntensity;
    final light = config.lightColor.toARGB32() | 0xFF000000;
    final centerFrac = 1 / 3 + s * 0.17;
    final hasSubject = config.subjectShape != SubjectShape.off;
    final sx = 0.5 + config.subjectX;
    final sy = 0.5 + config.subjectY;
    final hw = math.max(0.05, config.subjectWidth * 0.5);
    final hh = math.max(0.05, config.subjectHeight * 0.5);
    final edge = math.max(0.02, config.subjectSoftEdge * 0.85);
    final r0 = math.max(0.0, 1.0 - edge * 0.5);
    final r1 = 1.0 + edge * 0.5;

    double subjectWeight(int r, int c) {
      if (!hasSubject) return 0.0;
      final nx = (c + 0.5) / n;
      final ny = (r + 0.5) / n;
      final dx = (nx - sx).abs() / hw;
      final dy = (ny - sy).abs() / hh;
      final d = config.subjectShape == SubjectShape.ellipse
          ? math.sqrt(dx * dx + dy * dy)
          : math.max(dx, dy);
      final t = ((d - r0) / (r1 - r0)).clamp(0.0, 1.0);
      return 1.0 - t * t * (3.0 - 2.0 * t);
    }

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
        final w = subjectWeight(r, c);
        final dotWeight =
            (config.backgroundDots * (1.0 - w) + config.subjectDots * w).clamp(0.0, 1.0);
        final outerStrength = s * dotWeight;
        final darkMax = 1.0 - 0.75 * outerStrength;
        final lightMin = 0.78 * outerStrength;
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
        final centerStrength =
            (dotWeight + config.scanProtection * (1.0 - dotWeight)).clamp(0.0, 1.0);
        final cs = m * centerFrac * (0.55 + 0.45 * centerStrength);
        final cx = x + (m - cs) / 2, cy = y + (m - cs) / 2;
        final qrColor = dark ? config.moduleFill.colorAt(Offset(x + m / 2, y + m / 2), mr) : light;
        final cc = centerStrength >= 0.999
            ? qrColor
            : _lerpArgb(
                adjust.apply(samples[(r * 3 + 1) * grid + c * 3 + 1]),
                qrColor,
                centerStrength,
              );
        batch.add(cx, cy, cs, cc, dotMode);
      }
    }
    return batch;
  }

  static int _lerpArgb(int a, int b, double t) {
    final ar = (a >> 16) & 0xFF, ag = (a >> 8) & 0xFF, ab = a & 0xFF;
    final br = (b >> 16) & 0xFF, bg = (b >> 8) & 0xFF, bb = b & 0xFF;
    final r = (ar + (br - ar) * t).round().clamp(0, 255);
    final g = (ag + (bg - ag) * t).round().clamp(0, 255);
    final bl = (ab + (bb - ab) * t).round().clamp(0, 255);
    return 0xFF000000 | (r << 16) | (g << 8) | bl;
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
    final sh = sketchShadowOffset(size);
    final cw = cardWidth(size);
    final ch = cardHeight(size);
    final isSketch = config.frameStyle == QrFrameStyle.sketch;
    final clipped = config.frameStyle != QrFrameStyle.card;

    if (hasShadowFrame) {
      final shadowRadius = isSketch ? cw * 0.035 : cw * 0.022;
      final shadow = ui.Path();
      Shapes.rrectAll(
        UiPathSink(shadow),
        Rect.fromLTWH(sh, sh, cw, ch),
        shadowRadius,
      );
      if (config.transparentBackground) {
        final cardBody = ui.Path();
        Shapes.rrectAll(
          UiPathSink(cardBody),
          Rect.fromLTWH(0, 0, cw, ch),
          shadowRadius,
        );
        canvas.drawPath(
          ui.Path.combine(ui.PathOperation.difference, shadow, cardBody),
          Paint()..color = kInk,
        );
      } else {
        canvas.drawPath(shadow, Paint()..color = kInk);
      }
    }

    if (clipped) {
      final frame = ui.Path();
      buildFramePath(UiPathSink(frame), cw, ch);
      canvas.save();
      canvas.clipPath(frame);
    }

    final cardRect = Rect.fromLTWH(0, 0, cw, ch);
    if (config.outlineEnabled) {
      // Paint outer Outline bezel fill (completely separate from inner QR styling).
      final aperture = ui.Path();
      buildInnerAperturePath(UiPathSink(aperture), cw, ch);
      if (config.transparentBackground) {
        final full = ui.Path()..addRect(cardRect);
        final bezelOnly = ui.Path.combine(ui.PathOperation.difference, full, aperture);
        canvas.save();
        canvas.clipPath(bezelOnly);
        _paintOutlineBackground(canvas, cardRect);
        canvas.restore();
      } else {
        _paintOutlineBackground(canvas, cardRect);
      }

      // Clip & paint inner QR window independently.
      final qrRect = qrApertureRect(cw, ch);
      canvas.save();
      canvas.clipPath(aperture);
      if (!config.transparentBackground) {
        canvas.drawRect(aperture.getBounds(), config.effectiveBackgroundFill.paintFor(qrRect));
        if (showBgImage) {
          _drawCroppedImage(
            canvas,
            bgImage!,
            qrRect,
            Paint()
              ..filterQuality = FilterQuality.high
              ..isAntiAlias = true
              ..color = Color.fromRGBO(0, 0, 0, config.bgImageOpacity),
            zoom: config.bgImageZoom,
            offsetX: config.bgImageOffsetX,
            offsetY: config.bgImageOffsetY,
          );
          final margin = bgMarginRect(l, qrRect);
          if (margin != null) {
            canvas.drawRRect(
              RRect.fromRectAndRadius(margin, Radius.circular(l.m * 0.45)),
              Paint()..color = config.lightColor,
            );
          }
        }
      }
      _paintQrCodeLayer(canvas, l);
      canvas.restore();

      if (config.hasAboveSlot) {
        _paintOutlineSlot(
          canvas,
          rect: aboveBannerRect(cw, ch),
          slot: config.outlineAbove,
          slotImages: [aboveImage, aboveImage2],
          cw: cw,
          isStandeeSlot: slotHasBasicLabel(config, isTop: true),
        );
      }
      if (config.hasBeneathSlot) {
        _paintOutlineSlot(
          canvas,
          rect: beneathBannerRect(cw, ch),
          slot: config.outlineBeneath,
          slotImages: [beneathImage, beneathImage2],
          cw: cw,
          isStandeeSlot: slotHasBasicLabel(config, isTop: false),
        );
      }
    } else {
      if (!config.transparentBackground) {
        canvas.drawRect(cardRect, config.effectiveBackgroundFill.paintFor(cardRect));
        if (showBgImage) {
          _drawCroppedImage(
            canvas,
            bgImage!,
            cardRect,
            Paint()
              ..filterQuality = FilterQuality.high
              ..isAntiAlias = true
              ..color = Color.fromRGBO(0, 0, 0, config.bgImageOpacity),
            zoom: config.bgImageZoom,
            offsetX: config.bgImageOffsetX,
            offsetY: config.bgImageOffsetY,
          );
          final margin = bgMarginRect(l, cardRect);
          if (margin != null) {
            canvas.drawRRect(
              RRect.fromRectAndRadius(margin, Radius.circular(l.m * 0.45)),
              Paint()..color = config.lightColor,
            );
          }
        }
      }
      _paintQrCodeLayer(canvas, l);
    }

    if (clipped) canvas.restore();

    _paintFrameDecoration(canvas, cw, ch);
  }

  void _paintOutlineBackground(Canvas canvas, Rect cardRect) {
    canvas.drawRect(cardRect, config.effectiveOutlineFill.paintFor(cardRect));
    if (showOutlineImage) {
      _drawCroppedImage(
        canvas,
        outlineImage!,
        cardRect,
        Paint()
          ..filterQuality = FilterQuality.high
          ..isAntiAlias = true
          ..color = Color.fromRGBO(0, 0, 0, config.outlineImageOpacity),
        zoom: config.outlineImageZoom,
        offsetX: config.outlineImageOffsetX,
        offsetY: config.outlineImageOffsetY,
      );
    }
  }

  void _paintQrCodeLayer(Canvas canvas, QrLayout l) {
    if (showWeave) {
      if (!showBgImage && config.backgroundMode != BackgroundMode.gradient) {
        canvas.drawRect(l.matrixRect, Paint()..color = config.lightColor);
      }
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

  void _paintFrameDecoration(Canvas canvas, double cw, double ch) {
    final inkFine = math.max(1.0, cw * 0.003);
    switch (config.frameStyle) {
      case QrFrameStyle.card:
      case QrFrameStyle.rounded:
      case QrFrameStyle.stamp:
      case QrFrameStyle.ticket:
      case QrFrameStyle.bubble:
        return;
      case QrFrameStyle.sketch:
        final bw = cw * 0.009;
        final border = ui.Path();
        Shapes.rrectAll(
          UiPathSink(border),
          Rect.fromLTWH(bw * 0.5, bw * 0.5, cw - bw, ch - bw),
          math.max(0, cw * 0.035 - bw * 0.5),
        );
        canvas.drawPath(
          border,
          Paint()
            ..color = kInk
            ..style = PaintingStyle.stroke
            ..strokeWidth = bw,
        );
        final inset = cw * 0.022;
        final inner = ui.Path();
        Shapes.rrectAll(
          UiPathSink(inner),
          Rect.fromLTWH(inset, inset, cw - inset * 2, ch - inset * 2),
          math.max(0, cw * 0.035 - inset),
        );
        canvas.drawPath(
          inner,
          Paint()
            ..color = kInk.withValues(alpha: 0.16)
            ..style = PaintingStyle.stroke
            ..strokeWidth = inkFine,
        );
      case QrFrameStyle.chamfer:
        final bw = cw * 0.008;
        final outer = ui.Path();
        buildChamferPath(UiPathSink(outer), cw, ch, inset: bw * 0.5);
        canvas.drawPath(
          outer,
          Paint()
            ..color = kInk
            ..style = PaintingStyle.stroke
            ..strokeWidth = bw,
        );
        final inner = ui.Path();
        buildChamferPath(UiPathSink(inner), cw, ch, inset: cw * 0.019);
        canvas.drawPath(
          inner,
          Paint()
            ..color = kInk.withValues(alpha: 0.28)
            ..style = PaintingStyle.stroke
            ..strokeWidth = inkFine,
        );
        final studD = cw * 0.038;
        final studR = cw * 0.0065;
        final rivets = ui.Path();
        for (final (sx, sy) in [
          (studD, studD),
          (cw - studD, studD),
          (cw - studD, ch - studD),
          (studD, ch - studD),
        ]) {
          Shapes.diamond(UiPathSink(rivets), sx, sy, studR);
        }
        canvas.drawPath(rivets, Paint()..color = kInk.withValues(alpha: 0.72));
      case QrFrameStyle.scallop:
        final bw = cw * 0.007;
        final outer = ui.Path();
        buildScallopPath(UiPathSink(outer), cw, ch, inset: bw * 0.5);
        canvas.drawPath(
          outer,
          Paint()
            ..color = kInk
            ..style = PaintingStyle.stroke
            ..strokeWidth = bw,
        );
        final inset = cw * 0.032;
        final inner = ui.Path();
        Shapes.rrectAll(
          UiPathSink(inner),
          Rect.fromLTWH(inset, inset, cw - inset * 2, ch - inset * 2),
          cw * 0.022,
        );
        canvas.drawPath(
          inner,
          Paint()
            ..color = kInk.withValues(alpha: 0.25)
            ..style = PaintingStyle.stroke
            ..strokeWidth = inkFine,
        );
      case QrFrameStyle.plaque:
        final bw = cw * 0.0085;
        final outer = ui.Path();
        buildPlaquePath(UiPathSink(outer), cw, ch, inset: bw * 0.5);
        canvas.drawPath(
          outer,
          Paint()
            ..color = kInk
            ..style = PaintingStyle.stroke
            ..strokeWidth = bw,
        );
        final inner = ui.Path();
        buildPlaquePath(UiPathSink(inner), cw, ch, inset: cw * 0.019);
        canvas.drawPath(
          inner,
          Paint()
            ..color = kInk.withValues(alpha: 0.28)
            ..style = PaintingStyle.stroke
            ..strokeWidth = inkFine,
        );
        final dotOff = cw * 0.044;
        final dotR = cw * 0.0065;
        final studs = ui.Path();
        for (final (sx, sy) in [
          (dotOff, dotOff),
          (cw - dotOff, dotOff),
          (cw - dotOff, ch - dotOff),
          (dotOff, ch - dotOff),
        ]) {
          Shapes.circle(UiPathSink(studs), sx, sy, dotR);
        }
        canvas.drawPath(studs, Paint()..color = kInk);
      case QrFrameStyle.polaroid:
        final bw = cw * 0.008;
        final outer = ui.Path();
        Shapes.rrectAll(
          UiPathSink(outer),
          Rect.fromLTWH(bw * 0.5, bw * 0.5, cw - bw, ch - bw),
          math.max(0, cw * 0.022 - bw * 0.5),
        );
        canvas.drawPath(
          outer,
          Paint()
            ..color = kInk
            ..style = PaintingStyle.stroke
            ..strokeWidth = bw,
        );
        final winInset = cw * 0.026;
        final qrBox = qrApertureRect(cw, ch);
        final winRect = config.outlineEnabled
            ? qrBox.deflate(cw * 0.006)
            : Rect.fromLTWH(winInset, winInset, cw - winInset * 2, cw - winInset * 2);
        final win = ui.Path();
        Shapes.rrectAll(UiPathSink(win), winRect, cw * 0.012);
        canvas.drawPath(
          win,
          Paint()
            ..color = kInk.withValues(alpha: 0.22)
            ..style = PaintingStyle.stroke
            ..strokeWidth = inkFine,
        );
    }
  }

  /// Computes exact target rectangle for banner image [imgCfg] inside [slotRect].
  Rect? slotImageRectFor(
    QrOutlineBannerImage imgCfg,
    Rect slotRect,
    QrSourceImage? slotImg,
  ) {
    if (slotImg == null) return null;
    final baseH = slotRect.height * 0.62 * imgCfg.scale;
    final imgH = (baseH * imgCfg.heightScale).clamp(12.0, slotRect.height * 0.96);
    final aspect = slotImg.width / math.max(1, slotImg.height);
    final imgW = (baseH * aspect * imgCfg.widthScale).clamp(12.0, slotRect.width * 0.94);
    final cx = slotRect.center.dx + imgCfg.offsetX * (slotRect.width * 0.36);
    final cy = slotRect.center.dy + imgCfg.offsetY * (slotRect.height * 0.24);
    return Rect.fromCenter(center: Offset(cx, cy), width: imgW, height: imgH);
  }

  /// Computes exact target rectangle for an Outline slot's primary banner image.
  Rect? slotImageRect(QrOutlineSlot slot, Rect slotRect, QrSourceImage? slotImg) =>
      slotImageRectFor(slot.imageConfig(0), slotRect, slotImg);

  void _paintOutlineSlot(
    Canvas canvas, {
    required Rect rect,
    required QrOutlineSlot slot,
    required List<QrSourceImage?> slotImages,
    required double cw,
    required bool isStandeeSlot,
  }) {
    for (var i = 0; i < QrOutlineSlot.maxBannerImages; i++) {
      final slotImg = i < slotImages.length ? slotImages[i] : null;
      final imgDst = slotImageRectFor(slot.imageConfig(i), rect, slotImg);
      if (slotImg == null || imgDst == null) continue;
      final r = Radius.circular(imgDst.height * 0.16);
      canvas.save();
      canvas.clipRRect(RRect.fromRectAndRadius(imgDst, r));
      canvas.drawImageRect(
        slotImg.image,
        Rect.fromLTWH(0, 0, slotImg.width.toDouble(), slotImg.height.toDouble()),
        imgDst,
        Paint()
          ..filterQuality = FilterQuality.high
          ..isAntiAlias = true,
      );
      canvas.restore();
    }

    if (isStandeeSlot) {
      _paintStandee(canvas, cw, rect, slot);
      return;
    }

    final text = slot.text.trim();
    if (text.isEmpty) return;

    final fontSize = (cw * 0.056 * slot.textScale).clamp(cw * 0.024, rect.height * 0.68);
    final padX = cw * 0.03;
    final maxW = math.max(20.0, rect.width - padX * 2);
    final baseStyle = TextStyle(
      fontSize: fontSize,
      fontWeight: slot.bold ? FontWeight.w800 : FontWeight.w500,
      fontStyle: slot.italic ? FontStyle.italic : FontStyle.normal,
      fontFamily: slot.sketchStyle ? 'monospace' : null,
      fontFamilyFallback: slot.sketchStyle ? const ['Menlo', 'Consolas', 'Courier New'] : null,
      letterSpacing: slot.sketchStyle ? fontSize * 0.04 : 0.4,
    );

    final measure = TextPainter(
      text: TextSpan(text: text, style: baseStyle.copyWith(color: slot.textFill.primary)),
      maxLines: 1,
      ellipsis: '…',
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxW);

    final baseAnchorX = switch (slot.align) {
      OutlineAlign.left => rect.left + padX,
      OutlineAlign.center => rect.center.dx - measure.width / 2,
      OutlineAlign.right => rect.right - padX - measure.width,
    };
    final tx = baseAnchorX + slot.textOffsetX * (rect.width * 0.30);
    final ty = rect.center.dy - measure.height / 2 + slot.textOffsetY * (rect.height * 0.25);
    final textBounds = Rect.fromLTWH(tx, ty, measure.width, measure.height);

    if (slot.sketchStyle) {
      final pill = RRect.fromRectAndRadius(
        textBounds.inflate(fontSize * 0.36),
        Radius.circular(cw * 0.014),
      );
      final lightText = relativeLuminance(slot.textFill.primary.toARGB32()) > 0.65;
      final fillColor = lightText ? kInk : const Color(0xFFFAF7F0);
      final strokeColor = lightText ? const Color(0xFFFFE66D) : kInk;
      final shOff = math.max(1.5, cw * 0.008);
      canvas.drawRRect(pill.shift(Offset(shOff, shOff)), Paint()..color = strokeColor);
      canvas.drawRRect(pill, Paint()..color = fillColor);
      canvas.drawRRect(
        pill,
        Paint()
          ..color = strokeColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.2, cw * 0.004),
      );
    }

    final TextPainter paintTp;
    if (slot.textFill.isGradient) {
      paintTp = TextPainter(
        text: TextSpan(
          text: text,
          style: baseStyle.copyWith(foreground: slot.textFill.paintFor(textBounds)),
        ),
        maxLines: 1,
        ellipsis: '…',
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: maxW);
    } else {
      paintTp = measure;
    }
    paintTp.paint(canvas, Offset(tx, ty));
    if (paintTp != measure) paintTp.dispose();
    measure.dispose();
  }

  void _paintStandee(Canvas canvas, double w, Rect rect, QrOutlineSlot slot) {
    final card = footerCard;
    if (card == null) return;
    final h = rect.height;
    final scale = slot.textScale.clamp(0.6, 1.6);
    final padX = w * 0.06;
    final maxW = math.max(20.0, rect.width - padX * 2);
    final textAlign = switch (slot.align) {
      OutlineAlign.left => TextAlign.left,
      OutlineAlign.center => TextAlign.center,
      OutlineAlign.right => TextAlign.right,
    };
    final fontStyle = slot.italic ? FontStyle.italic : FontStyle.normal;
    final titleWeight = slot.bold ? FontWeight.w800 : FontWeight.w600;
    final subWeight = slot.bold ? FontWeight.w600 : FontWeight.w400;
    final capWeight = slot.bold ? FontWeight.w700 : FontWeight.w500;

    final titleSize = (w * 0.048 * scale).clamp(w * 0.022, h * 0.36);
    final subSize = (w * 0.033 * scale).clamp(w * 0.016, h * 0.24);
    final capSize = (w * 0.025 * scale).clamp(w * 0.014, h * 0.20);
    final badgeSize = (w * 0.036 * scale).clamp(w * 0.018, h * 0.28);

    TextPainter makeText(
      String text,
      double fontSize,
      FontWeight weight, {
      Color? color,
      Paint? foreground,
      String? family,
    }) {
      return TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: foreground == null ? color : null,
            foreground: foreground,
            fontSize: fontSize,
            fontWeight: weight,
            fontStyle: fontStyle,
            fontFamily: family,
            fontFamilyFallback: family == 'monospace'
                ? const ['Menlo', 'Consolas', 'Courier New']
                : null,
          ),
        ),
        textAlign: textAlign,
        maxLines: 1,
        ellipsis: '…',
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: maxW);
    }

    final baseColor = slot.textFill.primary;
    final mutedColor = baseColor.withValues(alpha: 0.78);
    final hasBadge = card.badge != null;

    final mName = makeText(card.title, titleSize, titleWeight, color: baseColor);
    final mId = card.subtitle != null
        ? makeText(card.subtitle!, subSize, subWeight, color: mutedColor, family: 'monospace')
        : null;
    final mCap = hasBadge
        ? makeText(card.badge!, badgeSize, titleWeight, color: kInk, family: 'monospace')
        : makeText(card.caption, capSize, capWeight, color: mutedColor, family: 'monospace');

    final gap1 = h * 0.06;
    final gap2 = h * 0.09;
    final badgePadY = hasBadge ? h * 0.05 : 0.0;
    final badgePadX = hasBadge ? w * 0.038 : 0.0;
    final contentH = mName.height +
        (mId != null ? gap1 + mId.height : 0.0) +
        gap2 +
        mCap.height +
        badgePadY * 2;
    final dx = slot.textOffsetX * (rect.width * 0.24);
    final dy = slot.textOffsetY * (rect.height * 0.20);
    final startY = rect.center.dy - contentH / 2 + dy;

    double alignX(double itemWidth) {
      final base = switch (slot.align) {
        OutlineAlign.left => rect.left + padX,
        OutlineAlign.center => rect.center.dx - itemWidth / 2,
        OutlineAlign.right => rect.right - padX - itemWidth,
      };
      return base + dx;
    }

    final nameX = alignX(mName.width);
    final idX = mId != null ? alignX(mId.width) : 0.0;
    final capBoxW = mCap.width + badgePadX * 2;
    final capBoxX = alignX(capBoxW);

    final minX = math.min(
      nameX,
      math.min(mId != null ? idX : nameX, capBoxX),
    );
    final maxX = math.max(
      nameX + mName.width,
      math.max(mId != null ? idX + mId.width : nameX + mName.width, capBoxX + capBoxW),
    );
    final blockBounds = Rect.fromLTWH(minX, startY, math.max(10.0, maxX - minX), contentH);

    if (slot.sketchStyle) {
      final pill = RRect.fromRectAndRadius(
        blockBounds.inflate(w * 0.022),
        Radius.circular(w * 0.018),
      );
      final lightText = relativeLuminance(baseColor.toARGB32()) > 0.65;
      final fillColor = lightText ? kInk : const Color(0xFFFAF7F0);
      final strokeColor = lightText ? const Color(0xFFFFE66D) : kInk;
      final shOff = math.max(1.5, w * 0.008);
      canvas.drawRRect(pill.shift(Offset(shOff, shOff)), Paint()..color = strokeColor);
      canvas.drawRRect(pill, Paint()..color = fillColor);
      canvas.drawRRect(
        pill,
        Paint()
          ..color = strokeColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.2, w * 0.004),
      );
    }

    final TextPainter nameTp;
    final TextPainter? idTp;
    final TextPainter capTp;
    if (slot.textFill.isGradient) {
      final gradPaint = slot.textFill.paintFor(blockBounds);
      nameTp = makeText(card.title, titleSize, titleWeight, foreground: gradPaint);
      idTp = card.subtitle != null
          ? makeText(card.subtitle!, subSize, subWeight, foreground: gradPaint, family: 'monospace')
          : null;
      capTp = hasBadge
          ? mCap
          : makeText(card.caption, capSize, capWeight, foreground: gradPaint, family: 'monospace');
    } else {
      nameTp = mName;
      idTp = mId;
      capTp = mCap;
    }

    var y = startY;
    nameTp.paint(canvas, Offset(nameX, y));
    y += nameTp.height;

    if (idTp != null) {
      y += gap1;
      idTp.paint(canvas, Offset(idX, y));
      y += idTp.height;
    }

    y += gap2;
    if (hasBadge) {
      final badgePill = RRect.fromRectAndRadius(
        Rect.fromLTWH(capBoxX, y, capBoxW, capTp.height + badgePadY * 2),
        Radius.circular(w * 0.015),
      );
      canvas.drawRRect(badgePill, Paint()..color = const Color(0xFFFFE66D));
      canvas.drawRRect(
        badgePill,
        Paint()
          ..color = kInk
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.0, w * 0.004),
      );
      capTp.paint(canvas, Offset(capBoxX + badgePadX, y + badgePadY));
    } else {
      capTp.paint(canvas, Offset(capBoxX, y));
    }

    if (nameTp != mName) nameTp.dispose();
    if (idTp != null && idTp != mId) idTp.dispose();
    if (capTp != mCap) capTp.dispose();
    mName.dispose();
    mId?.dispose();
    mCap.dispose();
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
    _drawCroppedImage(
      canvas,
      img,
      lr,
      paint,
      zoom: config.imageZoom,
      offsetX: config.imageOffsetX,
      offsetY: config.imageOffsetY,
    );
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

  void _drawCroppedImage(
    Canvas canvas,
    QrSourceImage img,
    Rect dst,
    Paint paint, {
    required double zoom,
    required double offsetX,
    required double offsetY,
  }) {
    final src = img.cropRect(zoom: zoom, offsetX: offsetX, offsetY: offsetY);
    final imgBounds = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
    final visSrc = src.intersect(imgBounds);
    if (visSrc.isEmpty) return;
    final sx = dst.width / src.width;
    final sy = dst.height / src.height;
    final visDst = Rect.fromLTWH(
      dst.left + (visSrc.left - src.left) * sx,
      dst.top + (visSrc.top - src.top) * sy,
      visSrc.width * sx,
      visSrc.height * sy,
    );
    canvas.drawImageRect(img.image, visSrc, visDst, paint);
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
    this.bgImage,
    this.outlineImage,
    this.aboveImage,
    this.aboveImage2,
    this.beneathImage,
    this.beneathImage2,
    this.message,
  });

  final QrDesignConfig config;
  final QrMatrix? matrix;
  final QrSourceImage? image;
  final QrSourceImage? bgImage;
  final QrSourceImage? outlineImage;
  final QrSourceImage? aboveImage;
  final QrSourceImage? aboveImage2;
  final QrSourceImage? beneathImage;
  final QrSourceImage? beneathImage2;

  /// Shown when there is no matrix (empty or invalid content).
  final String? message;

  @override
  void paint(Canvas canvas, Size size) {
    final mtx = matrix;
    if (mtx == null) {
      final side = size.shortestSide;
      canvas.save();
      canvas.translate((size.width - side) / 2, (size.height - side) / 2);
      _paintEmpty(canvas, side);
      canvas.restore();
      return;
    }
    final renderer = QrArtRenderer(
      config: config,
      matrix: mtx,
      image: image,
      bgImage: bgImage,
      outlineImage: outlineImage,
      aboveImage: aboveImage,
      aboveImage2: aboveImage2,
      beneathImage: beneathImage,
      beneathImage2: beneathImage2,
    );
    final aspect = QrArtRenderer.aspectRatioFor(config);
    final w = math.min(size.width, size.height * aspect);
    final h = renderer.totalHeight(w);
    canvas.save();
    canvas.translate((size.width - w) / 2, (size.height - h) / 2);
    canvas.clipRect(Rect.fromLTWH(0, 0, w, h));
    renderer.paint(canvas, w);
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
      old.bgImage != bgImage ||
      old.outlineImage != outlineImage ||
      old.aboveImage != aboveImage ||
      old.aboveImage2 != aboveImage2 ||
      old.beneathImage != beneathImage ||
      old.beneathImage2 != beneathImage2 ||
      old.message != message;
}
