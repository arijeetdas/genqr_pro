import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show immutable, listEquals;

import '../models/qr_design_config.dart';
import 'image_sampler.dart';
import 'qr_art_painter.dart';
import 'qr_clone_service.dart';
import 'qr_matrix_service.dart';

@immutable
class ScanVerifyResult {
  const ScanVerifyResult({
    required this.expectedData,
    required this.decodedData,
    required this.matched,
    required this.report,
    this.expectedBytes,
    this.decodedBytes,
    this.byteExact = false,
    this.error,
  });

  final String expectedData;
  final String? decodedData;
  final Uint8List? expectedBytes;
  final Uint8List? decodedBytes;
  final bool matched;
  final bool byteExact;
  final ScanSafetyReport report;
  final String? error;

  bool get unreadable => decodedData == null && decodedBytes == null;
}

@immutable
class ScanOptimizeResult {
  const ScanOptimizeResult({
    required this.config,
    required this.verification,
    required this.changes,
  });

  final QrDesignConfig config;
  final ScanVerifyResult verification;
  final List<String> changes;

  bool get succeeded => verification.matched;
}

/// Pure-Dart offline QR scanner and minimal-diff scan optimiser powered by
/// [QrArtRenderer] + `zxing2`.
abstract final class QrScanVerifier {
  /// Renders [config] off-screen at a lightweight probe resolution directly to
  /// RGBA pixels and decodes it with ZXing, verifying preserved raw payload
  /// bytes byte-for-byte when [QrContent.hasRawBytes] is true (as well as
  /// matching encoded payloads).
  static Future<ScanVerifyResult> verify(
    QrDesignConfig config, {
    QrSourceImage? image,
    QrSourceImage? bgImage,
    QrSourceImage? outlineImage,
    QrSourceImage? aboveImage,
    QrSourceImage? aboveImage2,
    QrSourceImage? beneathImage,
    QrSourceImage? beneathImage2,
    int probeSize = 384,
  }) async {
    final hasRaw = config.content.hasRawBytes;
    final expectedBytes = config.content.resolvedRawBytes();
    final expectedText = config.content.encode();
    final expectedPreview =
        hasRaw ? QrContent.formatRawBytesPreview(expectedBytes) : expectedText;
    final hasImg = image != null;

    if (expectedBytes.isEmpty) {
      return ScanVerifyResult(
        expectedData: '',
        decodedData: null,
        expectedBytes: expectedBytes,
        matched: false,
        report: ScanSafetyReport.evaluate(config, hasImage: hasImg),
        error: 'Content is empty.',
      );
    }

    late final QrMatrix matrix;
    try {
      matrix = config.content.encodeMatrix(
        config.effectiveEcc(hasImage: hasImg && config.imageMode != ImageMode.none),
      );
    } on QrEncodeException catch (e) {
      return ScanVerifyResult(
        expectedData: expectedPreview,
        decodedData: null,
        expectedBytes: expectedBytes,
        matched: false,
        report: ScanSafetyReport.evaluate(config, hasImage: hasImg),
        error: e.message,
      );
    }

    final report = ScanSafetyReport.evaluate(
      config,
      hasImage: hasImg,
      matrixSize: matrix.size,
    );

    // Ensure at least ~8 px per module so dense matrices scan reliably too.
    final width = math.min(680, math.max(probeSize, (matrix.size + 8) * 8));
    final renderer = QrArtRenderer(
      config: config,
      matrix: matrix,
      image: image,
      bgImage: bgImage,
      outlineImage: outlineImage,
      aboveImage: aboveImage,
      aboveImage2: aboveImage2,
      beneathImage: beneathImage,
      beneathImage2: beneathImage2,
    );
    final height = renderer.exportHeight(width);

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(
      recorder,
      ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    );
    // Composite over white just as light screens / printed paper present it.
    canvas.drawRect(
      ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
      ui.Paint()..color = kWhite,
    );
    renderer.paint(canvas, width.toDouble());
    final picture = recorder.endRecording();
    final rendered = await picture.toImage(width, height);
    picture.dispose();
    final byteData = await rendered.toByteData(format: ui.ImageByteFormat.rawRgba);
    rendered.dispose();
    if (byteData == null) {
      return ScanVerifyResult(
        expectedData: expectedPreview,
        decodedData: null,
        expectedBytes: expectedBytes,
        matched: false,
        report: report,
        error: 'Could not sample rendered QR pixels.',
      );
    }

    final decoded = QrCloneService.decodePayloadRgba(
      byteData.buffer.asUint8List(),
      width,
      height,
    );
    final decodedBytes = decoded?.rawBytes;
    final byteExact =
        decodedBytes != null && listEquals(decodedBytes, expectedBytes);
    final decodedPreview = decoded == null
        ? null
        : (hasRaw ? decoded.displayText : decoded.rawText);
    final matched = hasRaw
        ? byteExact
        : (byteExact || (decoded != null && decoded.rawText == expectedText));

    return ScanVerifyResult(
      expectedData: expectedPreview,
      decodedData: decodedPreview,
      expectedBytes: expectedBytes,
      decodedBytes: decodedBytes,
      matched: matched,
      byteExact: byteExact,
      report: report,
    );
  }

  /// Decodes raw RGBA pixel buffer via pure-Dart ZXing.
  static String? decodeRgba(Uint8List rgba, int width, int height) {
    final px = QrCloneService.rgbaToLuminancePixels(rgba, width, height);
    return QrCloneService.decodePixels(px, width, height)?.text;
  }

  /// Progressively applies the smallest changes needed to make [config] scan
  /// and match the user's exact payload, keeping visual styling as close as
  /// possible and stopping as soon as verification passes.
  static Future<ScanOptimizeResult> optimize({
    required QrDesignConfig config,
    QrSourceImage? image,
    QrSourceImage? bgImage,
    QrSourceImage? outlineImage,
    QrSourceImage? aboveImage,
    QrSourceImage? aboveImage2,
    QrSourceImage? beneathImage,
    QrSourceImage? beneathImage2,
  }) async {
    final hasFg = image != null && config.imageMode != ImageMode.none;
    final hasBg = bgImage != null && config.backgroundMode == BackgroundMode.image;
    final isUpi = config.content.type == QrContentType.upi;
    final minContrast = isUpi ? 7.0 : 4.8;

    final steps = <({String label, QrDesignConfig Function(QrDesignConfig c) apply})>[
      // Step 1: ECC H + safe quiet zone (+ slight weave scan protection).
      (
        label: 'Boosted error correction & quiet margin',
        apply: (c) => c.copyWith(
          ecc: QrEcc.high,
          quietZone: math.max(c.quietZone, 2),
          scanProtection: c.imageMode == ImageMode.photoWeave
              ? math.max(c.scanProtection, 0.78)
              : c.scanProtection,
        ),
      ),
      // Step 2: Preserve hues while lifting contrast / fixing inverted polarity.
      (
        label: 'Boosted ink-to-background contrast',
        apply: (c) => _tuneContrast(c, minRatio: minContrast),
      ),
      // Step 3: If background image interferes, add protective QR cushion.
      if (hasBg)
        (
          label: 'Added protective Code margin over background image',
          apply: (c) => c.copyWith(
            bgImageMargin: math.max(c.bgImageMargin, 1.0),
            bgImageOpacity: math.min(c.bgImageOpacity, 0.45),
          ),
        ),
      // Step 4: If centre logo is too large/padded, trim slightly.
      if (hasFg && config.imageMode == ImageMode.logo)
        (
          label: 'Trimmed centre logo cutout for data clarity',
          apply: (c) => c.copyWith(
            logoScale: math.min(c.logoScale, 0.20),
            logoPadding: math.min(c.logoPadding, 0.65),
          ),
        ),
      // Step 5: If Photo-Weave softens modules too much, strengthen QR push.
      if (hasFg && config.imageMode == ImageMode.photoWeave)
        (
          label: 'Strengthened Photo-Weave scan modules',
          apply: (c) => c.copyWith(
            matrixStrength: math.max(c.matrixStrength, 0.85),
            scanProtection: math.max(c.scanProtection, 0.92),
            subjectDots: math.min(c.subjectDots, 0.68),
            backgroundDots: math.max(c.backgroundDots, 0.78),
          ),
        ),
      // Step 6: Stronger contrast + solid non-transparent background + 3-mod quiet zone.
      (
        label: 'Locked crisp ink contrast & 3-module quiet zone',
        apply: (c) => _tuneContrast(
          c.copyWith(
            transparentBackground: false,
            quietZone: math.max(c.quietZone, 3),
            bgImageMargin: hasBg ? math.max(c.bgImageMargin, 1.4) : c.bgImageMargin,
          ),
          minRatio: 8.0,
        ),
      ),
      // Step 7: Final readability safeguard on geometry if dot/halftone style failed.
      (
        label: 'Smoothed module geometry for reliable decoding',
        apply: (c) => c.copyWith(
          moduleShape: c.moduleShape == ModuleShape.square ? ModuleShape.square : ModuleShape.rounded,
          eyeFrameShape: EyeShape.rounded,
          eyePupilShape: EyeShape.rounded,
          moduleFill: const QrFill.solid(kInk),
          eyeFrameFill: const QrFill.solid(kInk),
          eyePupilFill: const QrFill.solid(kInk),
          backgroundMode: hasBg ? BackgroundMode.image : BackgroundMode.color,
          backgroundColor: kWhite,
          backgroundFill: const QrFill.solid(kWhite),
          bgImageMargin: hasBg ? math.max(c.bgImageMargin, 1.6) : c.bgImageMargin,
          transparentBackground: false,
          imageMode: hasFg && c.imageMode == ImageMode.photoWeave ? ImageMode.logo : c.imageMode,
          logoScale: 0.18,
          logoPadding: 0.6,
          quietZone: 4,
          ecc: QrEcc.high,
        ),
      ),
    ];

    // Check current config first before mutating anything.
    final initial = await verify(
      config,
      image: image,
      bgImage: bgImage,
      outlineImage: outlineImage,
      aboveImage: aboveImage,
      aboveImage2: aboveImage2,
      beneathImage: beneathImage,
      beneathImage2: beneathImage2,
    );
    if (initial.matched) {
      return ScanOptimizeResult(config: config, verification: initial, changes: const []);
    }

    var candidate = config;
    final changes = <String>[];
    var latest = initial;

    for (final step in steps) {
      final next = step.apply(candidate);
      if (next == candidate) continue;
      candidate = next;
      changes.add(step.label);
      latest = await verify(
        candidate,
        image: image,
        bgImage: bgImage,
        outlineImage: outlineImage,
        aboveImage: aboveImage,
        beneathImage: beneathImage,
      );
      if (latest.matched) {
        return ScanOptimizeResult(config: candidate, verification: latest, changes: changes);
      }
    }

    return ScanOptimizeResult(config: candidate, verification: latest, changes: changes);
  }

  static QrDesignConfig _tuneContrast(QrDesignConfig c, {required double minRatio}) {
    var bg = c.backgroundColor;
    var bgFill = c.backgroundFill;
    var modFill = c.moduleFill;
    var frameFill = c.eyeFrameFill;
    var pupilFill = c.eyePupilFill;
    var transparent = c.transparentBackground;

    // Flip inverted foreground/background polarity if ink is brighter than background.
    final inkLum = relativeLuminance(modFill.primary.toARGB32());
    final bgLum = relativeLuminance((transparent ? kWhite : bg).toARGB32());
    if (inkLum > bgLum) {
      final oldBg = transparent ? kInk : bg;
      final oldInk = modFill.primary;
      bg = relativeLuminance(oldInk.toARGB32()) > 0.45 ? oldInk : kWhite;
      bgFill = QrFill.solid(bg);
      modFill = QrFill.solid(relativeLuminance(oldBg.toARGB32()) < 0.25 ? oldBg : kInk);
      frameFill = modFill;
      pupilFill = modFill;
      transparent = false;
    }

    ui.Color lightenTowardWhite(ui.Color col, double t) => ui.Color.lerp(col, kWhite, t)!;
    ui.Color darkenTowardInk(ui.Color col, double t) => ui.Color.lerp(col, kInk, t)!;

    QrFill mapStops(QrFill f, ui.Color Function(ui.Color) fn) {
      final stops = [for (final s in f.stops) fn(s)];
      return f.isGradient
          ? f.copyWith(colors: List.unmodifiable(stops))
          : QrFill.solid(stops.first);
    }

    // Lighten background up to 75% toward white and darken ink up to 85% toward ink.
    for (var step = 1; step <= 5; step++) {
      final checkBg = transparent ? kWhite : bg;
      final worst = [
        ...modFill.stops,
        ...frameFill.stops,
        ...pupilFill.stops,
      ].map((s) => contrastRatio(s.toARGB32(), checkBg.toARGB32())).reduce(math.min);
      if (worst >= minRatio) break;

      final t = step * 0.2;
      if (!transparent) {
        bg = lightenTowardWhite(bg, t.clamp(0.0, 0.85));
        bgFill = mapStops(bgFill, (s) => lightenTowardWhite(s, t.clamp(0.0, 0.85)));
      }
      modFill = mapStops(modFill, (s) => darkenTowardInk(s, t.clamp(0.0, 0.92)));
      frameFill = mapStops(frameFill, (s) => darkenTowardInk(s, t.clamp(0.0, 0.92)));
      pupilFill = mapStops(pupilFill, (s) => darkenTowardInk(s, t.clamp(0.0, 0.92)));
    }

    return c.copyWith(
      backgroundColor: bg,
      backgroundFill: bgFill,
      moduleFill: modFill,
      eyeFrameFill: frameFill,
      eyePupilFill: pupilFill,
      transparentBackground: transparent,
    );
  }
}
