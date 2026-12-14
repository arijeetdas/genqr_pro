import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Brightness / contrast / saturation adjustments shared by the live painter
/// (via [ui.ColorFilter.matrix]), the photo-weave sampler (per pixel) and the
/// SVG exporter (via `feColorMatrix`).
class ImageAdjust {
  const ImageAdjust({
    this.brightness = 0,
    this.contrast = 0,
    this.saturation = 1,
  });

  /// -1..1
  final double brightness;

  /// -1..1 (0 = unchanged)
  final double contrast;

  /// 0..2 (1 = unchanged)
  final double saturation;

  bool get isIdentity => brightness == 0 && contrast == 0 && saturation == 1;

  static const _lr = 0.2126, _lg = 0.7152, _lb = 0.0722;

  double get _c => 1 + contrast;
  double get _offset255 => 128 * (1 - _c) + brightness * 128;

  /// 4x5 matrix in Flutter's convention (offsets in 0..255).
  List<double> get matrix {
    final s = saturation, c = _c, o = _offset255;
    final ir = _lr * (1 - s), ig = _lg * (1 - s), ib = _lb * (1 - s);
    return <double>[
      c * (ir + s), c * ig, c * ib, 0, o, //
      c * ir, c * (ig + s), c * ib, 0, o, //
      c * ir, c * ig, c * (ib + s), 0, o, //
      0, 0, 0, 1, 0, //
    ];
  }

  /// Same matrix with offsets normalised to 0..1 for SVG `feColorMatrix`.
  List<double> get svgMatrix {
    final m = matrix;
    return [for (var i = 0; i < 20; i++) (i % 5 == 4) ? m[i] / 255 : m[i]];
  }

  ui.ColorFilter? get colorFilter =>
      isIdentity ? null : ui.ColorFilter.matrix(matrix);

  /// Applies the adjustment to an opaque 0xAARRGGBB colour.
  int apply(int argb) {
    if (isIdentity) return argb;
    final r = (argb >> 16) & 0xFF, g = (argb >> 8) & 0xFF, b = argb & 0xFF;
    final s = saturation, c = _c, o = _offset255;
    final l = _lr * r + _lg * g + _lb * b;
    final sr = l + (r - l) * s, sg = l + (g - l) * s, sb = l + (b - l) * s;
    int ch(double v) => (c * v + o).round().clamp(0, 255);
    return (argb & 0xFF000000) | (ch(sr) << 16) | (ch(sg) << 8) | ch(sb);
  }
}

/// A user-supplied picture, decoded once with `dart:ui` and kept as raw RGBA
/// for luminance sampling.
class QrSourceImage {
  QrSourceImage._(this.image, this.rgba, this.width, this.height, this.id);

  final ui.Image image;
  final Uint8List rgba;
  final int width;
  final int height;

  /// Unique per decode; used for cache invalidation.
  final int id;

  static int _nextId = 1;

  final Map<(int, double, double, double), Uint32List> _gridCache = {};
  Uint8List? _png;

  /// Decodes [bytes] (PNG/JPEG/WebP/GIF…) and downsizes it so the longest
  /// edge is at most [maxDimension] pixels.
  static Future<QrSourceImage> decode(
    Uint8List bytes, {
    int maxDimension = 1024,
  }) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    // Use instantiateImageCodecWithSize instead of ImageDescriptor.width/height,
    // which throw UnsupportedError on Flutter Web.
    final codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (w, h) {
        final longest = math.max(w, h);
        if (longest <= maxDimension) {
          return ui.TargetImageSize(width: w, height: h);
        }
        final scale = maxDimension / longest;
        return ui.TargetImageSize(
          width: math.max(1, (w * scale).round()),
          height: math.max(1, (h * scale).round()),
        );
      },
    );
    final frame = await codec.getNextFrame();
    codec.dispose();
    final image = frame.image;
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) {
      image.dispose();
      throw StateError('Could not read image pixels.');
    }
    return QrSourceImage._(
      image,
      data.buffer.asUint8List(),
      image.width,
      image.height,
      _nextId++,
    );
  }

  /// Centred square crop in source pixel coordinates ("cover" fit).
  ui.Rect get squareCrop => cropRect();

  /// Square crop in source pixel coordinates adjusted by [zoom] (`0.5..3.0`)
  /// and pan offsets [offsetX] / [offsetY] (`-1..1`).
  ui.Rect cropRect({double zoom = 1.0, double offsetX = 0.0, double offsetY = 0.0}) {
    final base = math.min(width, height).toDouble();
    final side = base / zoom.clamp(0.25, 4.0);
    final cx = width / 2.0 - offsetX * side * 0.5;
    final cy = height / 2.0 - offsetY * side * 0.5;
    return ui.Rect.fromCenter(center: ui.Offset(cx, cy), width: side, height: side);
  }

  /// Box-averaged opaque ARGB colours for a [grid] x [grid] division of the
  /// cropped source area (transparent or out-of-bounds pixels composite over white).
  Uint32List sampleGrid(
    int grid, {
    double zoom = 1.0,
    double offsetX = 0.0,
    double offsetY = 0.0,
  }) {
    final key = (grid, zoom, offsetX, offsetY);
    final cached = _gridCache[key];
    if (cached != null) return cached;
    final out = Uint32List(grid * grid);
    final crop = cropRect(zoom: zoom, offsetX: offsetX, offsetY: offsetY);
    final cell = crop.width / grid;
    // At most 3x3 taps per cell keeps this fast even for version-40 codes.
    final taps = math.max(1, math.min(3, cell.floor()));
    for (var gy = 0; gy < grid; gy++) {
      for (var gx = 0; gx < grid; gx++) {
        var r = 0.0, g = 0.0, b = 0.0;
        for (var ty = 0; ty < taps; ty++) {
          final py = (crop.top + (gy + (ty + 0.5) / taps) * cell).floor();
          for (var tx = 0; tx < taps; tx++) {
            final px = (crop.left + (gx + (tx + 0.5) / taps) * cell).floor();
            if (px < 0 || px >= width || py < 0 || py >= height) {
              r += 255;
              g += 255;
              b += 255;
              continue;
            }
            final i = (py * width + px) * 4;
            final a = rgba[i + 3] / 255.0;
            r += rgba[i] * a + 255 * (1 - a);
            g += rgba[i + 1] * a + 255 * (1 - a);
            b += rgba[i + 2] * a + 255 * (1 - a);
          }
        }
        final n = taps * taps;
        out[gy * grid + gx] = 0xFF000000 |
            ((r / n).round() << 16) |
            ((g / n).round() << 8) |
            (b / n).round();
      }
    }
    if (_gridCache.length > 6) _gridCache.clear();
    _gridCache[key] = out;
    return out;
  }

  /// PNG encoding of the decoded (downsized) image, used for SVG embedding.
  Future<Uint8List> pngBytes() async {
    final existing = _png;
    if (existing != null) return existing;
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw StateError('Could not encode image as PNG.');
    return _png = data.buffer.asUint8List();
  }

  /// Renders the normalized crop region [normalizedCrop] (`0..1` along width &
  /// height) into a crisp PNG byte buffer while preserving transparency.
  Future<Uint8List> cropToPngBytes(ui.Rect normalizedCrop) async {
    final normL = normalizedCrop.left.clamp(0.0, 0.98);
    final normT = normalizedCrop.top.clamp(0.0, 0.98);
    final normW = normalizedCrop.width.clamp(0.02, 1.0 - normL);
    final normH = normalizedCrop.height.clamp(0.02, 1.0 - normT);

    final srcL = (normL * width).floorToDouble().clamp(0.0, math.max(0, width - 1).toDouble());
    final srcT = (normT * height).floorToDouble().clamp(0.0, math.max(0, height - 1).toDouble());
    final outW = math.max(1, (normW * width).round().clamp(1, width - srcL.round()));
    final outH = math.max(1, (normH * height).round().clamp(1, height - srcT.round()));

    final srcRect = ui.Rect.fromLTWH(srcL, srcT, outW.toDouble(), outH.toDouble());
    final dstRect = ui.Rect.fromLTWH(0, 0, outW.toDouble(), outH.toDouble());

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder, dstRect);
    canvas.drawImageRect(
      image,
      srcRect,
      dstRect,
      ui.Paint()
        ..filterQuality = ui.FilterQuality.high
        ..isAntiAlias = true,
    );
    final picture = recorder.endRecording();
    final cropped = await picture.toImage(outW, outH);
    picture.dispose();
    final data = await cropped.toByteData(format: ui.ImageByteFormat.png);
    cropped.dispose();
    if (data == null) throw StateError('Could not encode cropped image as PNG.');
    return data.buffer.asUint8List();
  }

  void dispose() => image.dispose();
}

/// WCAG relative luminance of an opaque ARGB colour (0..1).
double relativeLuminance(int argb) {
  double lin(int v) {
    final c = v / 255.0;
    return c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * lin((argb >> 16) & 0xFF) +
      0.7152 * lin((argb >> 8) & 0xFF) +
      0.0722 * lin(argb & 0xFF);
}

/// Perceptual (gamma-space) luma, 0..1, cheap enough for per-pixel use.
double luma(int argb) =>
    (0.299 * ((argb >> 16) & 0xFF) +
        0.587 * ((argb >> 8) & 0xFF) +
        0.114 * (argb & 0xFF)) /
    255.0;

/// WCAG contrast ratio between two opaque colours (1..21).
double contrastRatio(int a, int b) {
  final la = relativeLuminance(a), lb = relativeLuminance(b);
  final hi = math.max(la, lb), lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}
