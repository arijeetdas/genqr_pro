import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_test/flutter_test.dart';
import 'package:genqr_pro/engine/image_sampler.dart';
import 'package:genqr_pro/engine/qr_art_painter.dart';
import 'package:genqr_pro/engine/qr_clone_service.dart';
import 'package:genqr_pro/engine/qr_exporter.dart';
import 'package:genqr_pro/engine/qr_matrix_service.dart';
import 'package:genqr_pro/engine/qr_scan_verifier.dart';
import 'package:genqr_pro/models/qr_design_config.dart';
import 'package:genqr_pro/services/history_service.dart';
import 'package:zxing2/qrcode.dart';

/// Decodes a PNG with the pure-Dart ZXing port (dev dependency only).
Future<String?> decodeQrPng(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  final frame = await codec.getNextFrame();
  final image = frame.image;
  final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
  final w = image.width, h = image.height;
  final px = Int32List(w * h);
  for (var i = 0; i < w * h; i++) {
    final a = data[i * 4 + 3] / 255;
    int ch(int v) => (v * a + 255 * (1 - a)).round();
    px[i] = (0xFF << 24) | (ch(data[i * 4]) << 16) | (ch(data[i * 4 + 1]) << 8) | ch(data[i * 4 + 2]);
  }
  try {
    final result = QRCodeReader().decode(
      BinaryBitmap(HybridBinarizer(RGBLuminanceSource(w, h, px))),
      hints: DecodeHints()..put(DecodeHintType.tryHarder),
    );
    return result.text;
  } on ReaderException {
    return null;
  }
}

/// A colourful synthetic "photo" (gradient sky, sun, hills) as PNG bytes.
Future<Uint8List> syntheticPhoto({int size = 400}) async {
  final rec = ui.PictureRecorder();
  final canvas = ui.Canvas(rec);
  final s = size.toDouble();
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, s, s),
    ui.Paint()
      ..shader = ui.Gradient.linear(
        ui.Offset.zero,
        ui.Offset(0, s),
        const [ui.Color(0xFF3A7BD5), ui.Color(0xFFFFD6A5)],
      ),
  );
  canvas.drawCircle(ui.Offset(s * 0.7, s * 0.3), s * 0.15, ui.Paint()..color = const ui.Color(0xFFFF6B6B));
  canvas.drawOval(
    ui.Rect.fromLTWH(-s * 0.2, s * 0.6, s * 1.4, s * 0.8),
    ui.Paint()..color = const ui.Color(0xFF2E7D32),
  );
  final img = await rec.endRecording().toImage(size, size);
  final png = await img.toByteData(format: ui.ImageByteFormat.png);
  return png!.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('QrMatrixService', () {
    test('alignment positions follow the QR spec table', () {
      expect(QrMatrixService.alignmentPositions(1), isEmpty);
      expect(QrMatrixService.alignmentPositions(2), [6, 18]);
      expect(QrMatrixService.alignmentPositions(7), [6, 22, 38]);
      expect(QrMatrixService.alignmentPositions(32), [6, 34, 60, 86, 112, 138]);
      expect(QrMatrixService.alignmentPositions(40), [6, 30, 58, 86, 114, 142, 170]);
    });

    test('zones are annotated', () {
      final m = QrMatrixService.encode('https://example.com/a/longer/path?q=1', QrEcc.high);
      expect(m.size, m.version * 4 + 17);
      expect(m.zone(0, 0), QrZone.finder);
      expect(m.zone(7, 7), QrZone.separator);
      expect(m.zone(6, 10), QrZone.timing);
      expect(m.zone(8, 2), QrZone.format);
      expect(m.isDark(0, 0), isTrue);
      expect(m.isDark(1, 1), isFalse);
      // Dark module next to the bottom-left finder.
      expect(m.isDark(m.size - 8, 8), isTrue);
      final (ar, ac) = m.alignmentCenters.last;
      expect(m.zone(ar, ac), QrZone.alignment);
      expect(m.isDark(ar, ac), isTrue);
    });

    test('too much data reports a friendly error', () {
      expect(
        () => QrMatrixService.encode('x' * 4000, QrEcc.high),
        throwsA(isA<QrEncodeException>()),
      );
    });
  });

  group('QrContent', () {
    test('wifi escapes special characters', () {
      const c = QrContent(
        type: QrContentType.wifi,
        wifiSsid: 'My;Net',
        wifiPassword: r'p:a\ss',
        wifiHidden: true,
      );
      expect(c.encode(), r'WIFI:T:WPA;S:My\;Net;P:p\:a\\ss;H:true;;');
    });

    test('url gets a scheme, email and sms formats', () {
      expect(const QrContent(url: 'example.com').encode(), 'https://example.com');
      expect(
        const QrContent(type: QrContentType.email, emailTo: 'a@b.co', emailSubject: 'Hi there').encode(),
        'mailto:a@b.co?subject=Hi%20there',
      );
      expect(
        const QrContent(type: QrContentType.sms, smsNumber: '+1 (555) 010', smsMessage: 'yo').encode(),
        'SMSTO:+1555010:yo',
      );
      expect(
        const QrContent(type: QrContentType.phone, phone: '+91 98765 43210').encode(),
        'tel:+919876543210',
      );
      expect(
        const QrContent(
          type: QrContentType.phone,
          phone: '+91 98765 43210',
          phoneIncludeTel: false,
        ).encode(),
        '+919876543210',
      );
    });

    test('vcard', () {
      final v = const QrContent(
        type: QrContentType.vcard,
        vcFirstName: 'Ada',
        vcLastName: 'Lovelace',
        vcOrg: 'Engines, Ltd',
      ).encode();
      expect(v, startsWith('BEGIN:VCARD\r\nVERSION:3.0\r\nN:Lovelace;Ada;;;'));
      expect(v, contains(r'ORG:Engines\, Ltd'));
      expect(v, endsWith('END:VCARD'));
    });

    test('upi formats NPCI URI and omits empty am and tn', () {
      const openUpi = QrContent(
        type: QrContentType.upi,
        upiId: 'shop@upi',
        upiPayeeName: 'Acme Cafe',
      );
      final openUri = Uri.parse(openUpi.encode());
      expect(openUri.scheme, 'upi');
      expect(openUri.host, 'pay');
      expect(openUri.queryParameters['pa'], 'shop@upi');
      expect(openUri.queryParameters['pn'], 'Acme Cafe');
      expect(openUri.queryParameters['cu'], 'INR');
      expect(openUri.queryParameters.containsKey('am'), isFalse);
      expect(openUri.queryParameters.containsKey('tn'), isFalse);

      const fixedUpi = QrContent(
        type: QrContentType.upi,
        upiId: 'shop@upi',
        upiPayeeName: 'Acme Cafe',
        upiAmount: '500',
        upiNote: 'Table 4',
      );
      final fixedUri = Uri.parse(fixedUpi.encode());
      expect(fixedUri.queryParameters['am'], '500');
      expect(fixedUri.queryParameters['tn'], 'Table 4');
    });
  });

  group('QrFill & gating', () {
    test('gradient colorAt hits the stops at its ends', () {
      const fill = QrFill(
        kind: FillKind.linear,
        colors: [ui.Color(0xFF000000), ui.Color(0xFFFF0000), ui.Color(0xFF0000FF)],
        angle: 0,
      );
      const r = ui.Rect.fromLTWH(0, 0, 100, 100);
      expect(fill.colorAt(const ui.Offset(0, 50), r), 0xFF000000);
      expect(fill.colorAt(const ui.Offset(50, 50), r), 0xFFFF0000);
      expect(fill.colorAt(const ui.Offset(100, 50), r), 0xFF0000FF);
    });

    test('free tier strips Pro-only values', () {
      final pro = const QrDesignConfig().copyWith(
        moduleShape: ModuleShape.liquid,
        eyeFrameShape: EyeShape.leaf,
        moduleFill: const QrFill(kind: FillKind.radial, colors: [kInk, ui.Color(0xFF14365A)]),
        backgroundMode: BackgroundMode.gradient,
        backgroundFill: const QrFill(
          kind: FillKind.linear,
          colors: [kWhite, ui.Color(0xFFD9F3F0)],
        ),
        transparentBackground: true,
        imageMode: ImageMode.photoWeave,
        exportSize: 4096,
        exportFormat: ExportFormat.svg,
      );
      final free = pro.gatedForFreeTier();
      expect(free.moduleShape, ModuleShape.square);
      expect(free.eyeFrameShape, EyeShape.square);
      expect(free.moduleFill.isGradient, isFalse);
      expect(free.backgroundMode, BackgroundMode.color);
      expect(free.backgroundFill.isGradient, isFalse);
      expect(free.transparentBackground, isFalse);
      expect(free.imageMode, ImageMode.logo);
      expect(free.imageZoom, 1.0);
      expect(free.imageOffsetX, 0.0);
      expect(free.imageOffsetY, 0.0);
      expect(free.subjectShape, SubjectShape.off);
      expect(free.exportSize, 1024);
      expect(free.exportFormat, ExportFormat.png);
    });

    test('ECC locks to H with an image or UPI mode', () {
      const cfg = QrDesignConfig(ecc: QrEcc.low, imageMode: ImageMode.logo);
      expect(cfg.effectiveEcc(hasImage: true), QrEcc.high);
      expect(cfg.effectiveEcc(hasImage: false), QrEcc.low);
      const upiCfg = QrDesignConfig(
        ecc: QrEcc.low,
        content: QrContent(type: QrContentType.upi, upiId: 'shop@upi'),
      );
      expect(upiCfg.effectiveEcc(hasImage: false), QrEcc.high);
    });

    test('UPI scan safety enforces higher contrast threshold', () {
      // #767676 on white has ~4.54:1 contrast: safe for URL, caution (<7:1) for UPI.
      const midInk = ui.Color(0xFF767676);
      expect(
        ScanSafetyReport.evaluate(
          const QrDesignConfig(moduleFill: QrFill.solid(midInk)),
          hasImage: false,
        ).level,
        SafetyLevel.safe,
      );
      expect(
        ScanSafetyReport.evaluate(
          const QrDesignConfig(
            content: QrContent(type: QrContentType.upi, upiId: 'shop@upi'),
            moduleFill: QrFill.solid(midInk),
          ),
          hasImage: false,
        ).level,
        SafetyLevel.caution,
      );
      // #8F8F8F on white has ~3.26:1 contrast: caution for URL, danger (<4.5:1) for UPI.
      expect(
        ScanSafetyReport.evaluate(
          const QrDesignConfig(
            content: QrContent(type: QrContentType.upi, upiId: 'shop@upi'),
            moduleFill: QrFill.solid(ui.Color(0xFF8F8F8F)),
          ),
          hasImage: false,
        ).level,
        SafetyLevel.danger,
      );
    });

    test('scan safety flags low contrast and inversion', () {
      final low = ScanSafetyReport.evaluate(
        const QrDesignConfig(moduleFill: QrFill.solid(ui.Color(0xFFBBBBBB))),
        hasImage: false,
      );
      expect(low.level, SafetyLevel.danger);
      final inverted = ScanSafetyReport.evaluate(
        const QrDesignConfig(
          moduleFill: QrFill.solid(kWhite),
          eyeFrameFill: QrFill.solid(kWhite),
          eyePupilFill: QrFill.solid(kWhite),
          backgroundColor: kInk,
        ),
        hasImage: false,
      );
      expect(inverted.ratio, greaterThan(10));
      expect(inverted.level, SafetyLevel.danger);
      expect(
        ScanSafetyReport.evaluate(const QrDesignConfig(), hasImage: false).level,
        SafetyLevel.safe,
      );
      expect(
        ScanSafetyReport.evaluate(
          const QrDesignConfig(
            backgroundMode: BackgroundMode.image,
            bgImageOpacity: 0.80,
          ),
          hasImage: false,
        ).level,
        SafetyLevel.caution,
      );
    });

    test('image adjust matrix matches per-pixel apply', () {
      const adj = ImageAdjust(brightness: 0.2, contrast: 0.3, saturation: 0.5);
      final m = adj.matrix;
      const px = 0xFF4080C0;
      final r = 0x40, g = 0x80, b = 0xC0;
      final outR = (m[0] * r + m[1] * g + m[2] * b + m[4]).round().clamp(0, 255);
      expect((adj.apply(px) >> 16) & 0xFF, closeTo(outR, 1));
    });

    test('QrSourceImage.decode downsizes oversized images via instantiateImageCodecWithSize', () async {
      final bytes = await syntheticPhoto(size: 800);
      final decoded = await QrSourceImage.decode(bytes, maxDimension: 256);
      expect(decoded.width, 256);
      expect(decoded.height, 256);
      expect(decoded.rgba.length, 256 * 256 * 4);
      decoded.dispose();
    });

    test('QrSourceImage cropRect and sampleGrid respect zoom and pan', () async {
      final img = await QrSourceImage.decode(await syntheticPhoto(size: 400));
      final base = img.cropRect();
      final zoomed = img.cropRect(zoom: 2.0, offsetX: 0.5, offsetY: -0.5);
      expect(zoomed.width, closeTo(base.width / 2, 0.01));
      expect(zoomed.center.dx, lessThan(base.center.dx));
      expect(zoomed.center.dy, greaterThan(base.center.dy));
      final g1 = img.sampleGrid(9);
      final g2 = img.sampleGrid(9, zoom: 2.0, offsetX: 0.5, offsetY: -0.5);
      expect(g2, isNot(equals(g1)));
      img.dispose();
    });
  });

  group('Exports', () {
    const data = 'https://example.com/genqr';

    test('SVG is well-formed and carries gradients', () async {
      final cfg = const QrDesignConfig().copyWith(
        moduleShape: ModuleShape.liquid,
        eyeFrameShape: EyeShape.doubleInk,
        moduleFill: const QrFill(kind: FillKind.linear, colors: [kInk, ui.Color(0xFF14365A)]),
      );
      final m = QrMatrixService.encode(data, QrEcc.medium);
      final svg = await QrExporter.buildSvg(config: cfg, matrix: m, size: 1024);
      expect(svg, startsWith('<?xml'));
      expect(svg, contains('viewBox="0 0 1024 1024"'));
      expect(svg, contains('<linearGradient'));
      expect(svg, contains('fill-rule="evenodd"'));
      expect(svg.trim(), endsWith('</svg>'));
      expect(svg, isNot(contains('NaN')));
    });

    test('PNG renders at the exact requested size', () async {
      final m = QrMatrixService.encode(data, QrEcc.medium);
      final png = await QrExporter.renderPng(config: const QrDesignConfig(), matrix: m, size: 2048);
      final codec = await ui.instantiateImageCodec(png);
      final frame = await codec.getNextFrame();
      expect(frame.image.width, 2048);
      expect(frame.image.height, 2048);
    });

    test('UPI Payment Card / Standee Label renders cleanly in PNG and SVG and decodes', () async {
      const cfg = QrDesignConfig(
        content: QrContent(
          type: QrContentType.upi,
          upiId: 'merchant@upi',
          upiPayeeName: 'Acme Coffee',
          upiAmount: '500',
        ),
        outlineEnabled: true,
        upiStandeeLabel: true,
      );
      final encoded = cfg.content.encode();
      final m = QrMatrixService.encode(encoded, cfg.effectiveEcc(hasImage: false));
      final png = await QrExporter.renderPng(config: cfg, matrix: m, size: 600);
      final codec = await ui.instantiateImageCodec(png);
      final frame = await codec.getNextFrame();
      expect(frame.image.width, 600);
      expect(frame.image.height, greaterThan(600));
      expect(await decodeQrPng(png), encoded);

      final svg = await QrExporter.buildSvg(config: cfg, matrix: m, size: 600);
      expect(svg, contains('Acme Coffee'));
      expect(svg, contains('merchant@upi'));
      expect(svg, contains('PAY ₹500'));
    });

    test('Stamp frame cuts transparent edge perforations and stays scannable', () async {
      const cfg = QrDesignConfig(frameStyle: QrFrameStyle.stamp);
      final m = QrMatrixService.encode(data, QrEcc.medium);
      final png = await QrExporter.renderPng(config: cfg, matrix: m, size: 512);
      expect(await decodeQrPng(png), data);

      final codec = await ui.instantiateImageCodec(png);
      final frame = await codec.getNextFrame();
      final rgba = (await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba))!
          .buffer
          .asUint8List();
      // Top-left pixel (0,0) is opaque corner tab; notch midpoints along top row have alpha == 0.
      expect(rgba[3], 255);
      var transparentTopEdgePixels = 0;
      for (var x = 0; x < 512; x++) {
        if (rgba[(2 * 512 + x) * 4 + 3] == 0) transparentTopEdgePixels++;
      }
      expect(transparentTopEdgePixels, greaterThan(20));

      final svg = await QrExporter.buildSvg(config: cfg, matrix: m, size: 512);
      expect(svg, contains('clipPath id="stampClip"'));
      expect(svg, isNot(contains('NaN')));
    });

    test('Wi-Fi SSID label renders in PNG and SVG and decodes', () async {
      const cfg = QrDesignConfig(
        content: QrContent(
          type: QrContentType.wifi,
          wifiSsid: 'Studio Guest',
          wifiPassword: 'secret',
        ),
        outlineEnabled: true,
        wifiLabel: true,
      );
      final encoded = cfg.content.encode();
      final m = QrMatrixService.encode(encoded, QrEcc.medium);
      final png = await QrExporter.renderPng(config: cfg, matrix: m, size: 600);
      final codec = await ui.instantiateImageCodec(png);
      final frame = await codec.getNextFrame();
      expect(frame.image.width, 600);
      expect(frame.image.height, greaterThan(600));
      expect(await decodeQrPng(png), encoded);

      final svg = await QrExporter.buildSvg(config: cfg, matrix: m, size: 600);
      expect(svg, contains('Studio Guest'));
      expect(svg, contains('SCAN TO JOIN WI-FI'));
    });

    test('Wi-Fi & UPI labels follow Above / Beneath / Both placement rules and apply slot styling in PNG & SVG', () async {
      // 1. Above placement moves Wi-Fi SSID label to Top slot with full text styling.
      const wifiAbove = QrDesignConfig(
        content: QrContent(
          type: QrContentType.wifi,
          wifiSsid: 'RoofLounge',
          wifiPassword: 'guest-password',
        ),
        outlineEnabled: true,
        wifiLabel: true,
        outlinePlacement: OutlinePlacement.above,
        outlineAbove: QrOutlineSlot(
          align: OutlineAlign.left,
          bold: true,
          italic: true,
          sketchStyle: true,
          textFill: QrFill(
            kind: FillKind.linear,
            colors: [ui.Color(0xFF14365A), ui.Color(0xFF8B1E3F)],
          ),
          textScale: 1.15,
          textOffsetX: 0.15,
          textOffsetY: -0.1,
        ),
      );
      expect(QrArtRenderer.slotHasBasicLabel(wifiAbove, isTop: true), isTrue);
      expect(QrArtRenderer.slotHasBasicLabel(wifiAbove, isTop: false), isFalse);
      expect(QrArtRenderer.extraTopFraction(wifiAbove), greaterThan(0));
      expect(QrArtRenderer.extraBottomFraction(wifiAbove), 0.0);

      final mWifi = QrMatrixService.encode(wifiAbove.content.encode(), QrEcc.medium);
      final wifiPng = await QrExporter.renderPng(config: wifiAbove, matrix: mWifi, size: 600);
      expect(await decodeQrPng(wifiPng), wifiAbove.content.encode());
      final wifiSvg = await QrExporter.buildSvg(config: wifiAbove, matrix: mWifi, size: 600);
      expect(wifiSvg, contains('RoofLounge'));
      expect(wifiSvg, contains('font-style="italic"'));
      expect(wifiSvg, contains('text-anchor="start"'));
      expect(wifiSvg, contains('<linearGradient'));

      // 2. Both placement keeps UPI Standee in Beneath slot while Above stays independent custom banner.
      const upiBoth = QrDesignConfig(
        content: QrContent(
          type: QrContentType.upi,
          upiId: 'cafe@upi',
          upiPayeeName: 'Cafe Sol',
          upiAmount: '150',
        ),
        outlineEnabled: true,
        upiStandeeLabel: true,
        outlinePlacement: OutlinePlacement.both,
        outlineAbove: QrOutlineSlot(text: 'ORDER HERE'),
        outlineBeneath: QrOutlineSlot(
          align: OutlineAlign.right,
          sketchStyle: true,
          textFill: QrFill.solid(ui.Color(0xFF0E4D64)),
        ),
      );
      expect(QrArtRenderer.slotHasBasicLabel(upiBoth, isTop: true), isFalse);
      expect(QrArtRenderer.slotHasBasicLabel(upiBoth, isTop: false), isTrue);
      expect(QrArtRenderer.extraTopFraction(upiBoth), QrArtRenderer.outlineBandExtraFraction);
      expect(QrArtRenderer.extraBottomFraction(upiBoth), QrArtRenderer.standeeExtraFraction);

      final mUpi = QrMatrixService.encode(upiBoth.content.encode(), QrEcc.high);
      final upiPng = await QrExporter.renderPng(config: upiBoth, matrix: mUpi, size: 600);
      expect(await decodeQrPng(upiPng), upiBoth.content.encode());
      final upiSvg = await QrExporter.buildSvg(config: upiBoth, matrix: mUpi, size: 600);
      expect(upiSvg, contains('ORDER HERE'));
      expect(upiSvg, contains('Cafe Sol'));
      expect(upiSvg, contains('text-anchor="end"'));
      expect(upiSvg, contains('#0E4D64'));
    });

    test('Background gradient and background image export cleanly and scan', () async {
      const gradCfg = QrDesignConfig(
        backgroundMode: BackgroundMode.gradient,
        backgroundFill: QrFill(
          kind: FillKind.linear,
          colors: [kWhite, ui.Color(0xFFD9F3F0)],
          angle: 45,
        ),
      );
      final m = QrMatrixService.encode(data, QrEcc.medium);
      final gradPng = await QrExporter.renderPng(config: gradCfg, matrix: m, size: 512);
      expect(await decodeQrPng(gradPng), data);
      final gradSvg = await QrExporter.buildSvg(config: gradCfg, matrix: m, size: 512);
      expect(gradSvg, contains('<linearGradient'));

      final bgImg = await QrSourceImage.decode(await syntheticPhoto(size: 300));
      const imgCfg = QrDesignConfig(
        backgroundMode: BackgroundMode.image,
        bgImageOpacity: 0.30,
      );
      final imgPng = await QrExporter.renderPng(
        config: imgCfg,
        matrix: m,
        bgImage: bgImg,
        size: 512,
      );
      expect(await decodeQrPng(imgPng), data);
      final imgSvg = await QrExporter.buildSvg(
        config: imgCfg,
        matrix: m,
        bgImage: bgImg,
        size: 512,
      );
      expect(imgSvg, contains('<image'));
      bgImg.dispose();
    });

    for (final frame in [
      QrFrameStyle.rounded,
      QrFrameStyle.ticket,
      QrFrameStyle.sketch,
      QrFrameStyle.chamfer,
      QrFrameStyle.polaroid,
      QrFrameStyle.scallop,
      QrFrameStyle.plaque,
      QrFrameStyle.bubble,
    ]) {
      test('Frame style ${frame.name} exports cleanly in PNG and SVG and decodes', () async {
        final cfg = QrDesignConfig(
          frameStyle: frame,
          outlineEnabled: frame == QrFrameStyle.polaroid || frame == QrFrameStyle.bubble,
        );
        final m = QrMatrixService.encode(data, QrEcc.medium);
        final png = await QrExporter.renderPng(config: cfg, matrix: m, size: 512);
        expect(await decodeQrPng(png), data);
        final svg = await QrExporter.buildSvg(config: cfg, matrix: m, size: 512);
        expect(svg, contains('clipPath id="${frame.name}Clip"'));
        expect(svg, isNot(contains('NaN')));
      });
    }

    test('Bubble pointer + Both Outline placements + gradient/image fills + custom banner images export & scan', () async {
      final outlineTex = await QrSourceImage.decode(await syntheticPhoto(size: 160));
      final topLogo = await QrSourceImage.decode(await syntheticPhoto(size: 120));
      final botLogo = await QrSourceImage.decode(await syntheticPhoto(size: 120));

      final cfg = QrDesignConfig(
        frameStyle: QrFrameStyle.bubble,
        outlineEnabled: true,
        outlineFillMode: BackgroundMode.image,
        outlinePlacement: OutlinePlacement.both,
        pointerPosition: -0.5,
        outlineAbove: const QrOutlineSlot(
          text: 'GENQR TOP',
          align: OutlineAlign.right,
          bold: true,
          italic: true,
          sketchStyle: true,
          textFill: QrFill(
            kind: FillKind.linear,
            colors: [ui.Color(0xFFFFE66D), ui.Color(0xFF4ECDC4)],
          ),
          textOffsetX: -0.1,
          imageScale: 0.9,
          imageOffsetX: -0.65,
        ),
        outlineBeneath: const QrOutlineSlot(
          text: 'SCAN ME',
          align: OutlineAlign.center,
          bold: true,
          textFill: QrFill.solid(kWhite),
          textOffsetY: 0.1,
        ),
      );
      final m = QrMatrixService.encode(data, QrEcc.medium);
      final png = await QrExporter.renderPng(
        config: cfg,
        matrix: m,
        outlineImage: outlineTex,
        aboveImage: topLogo,
        beneathImage: botLogo,
        size: 640,
      );
      final codec = await ui.instantiateImageCodec(png);
      final frame = await codec.getNextFrame();
      expect(frame.image.height, greaterThan(frame.image.width));
      expect(await decodeQrPng(png), data);

      final svg = await QrExporter.buildSvg(
        config: cfg,
        matrix: m,
        outlineImage: outlineTex,
        aboveImage: topLogo,
        beneathImage: botLogo,
        size: 640,
      );
      expect(svg, contains('GENQR TOP'));
      expect(svg, contains('SCAN ME'));
      expect(svg, contains('data:image/png;base64,'));
      expect(svg, isNot(contains('NaN')));
      outlineTex.dispose();
      topLogo.dispose();
      botLogo.dispose();
    });

    test('QrSourceImage.cropToPngBytes crops normalized sub-regions cleanly', () async {
      final src = await QrSourceImage.decode(await syntheticPhoto(size: 200));
      final croppedPng = await src.cropToPngBytes(const ui.Rect.fromLTWH(0.25, 0.10, 0.50, 0.40));
      final croppedImg = await QrSourceImage.decode(croppedPng);
      expect(croppedImg.width, 100);
      expect(croppedImg.height, 80);
      src.dispose();
      croppedImg.dispose();
    });

    test('QrOutlineSlot imageWidthScale & imageHeightScale serialize and scale banner slot rect independently', () async {
      const slot = QrOutlineSlot(
        text: 'LOGO',
        imageScale: 1.0,
        imageWidthScale: 1.8,
        imageHeightScale: 0.7,
      );
      final roundTrip = QrOutlineSlot.fromJson(slot.toJson());
      expect(roundTrip, slot);
      expect(roundTrip.imageWidthScale, 1.8);
      expect(roundTrip.imageHeightScale, 0.7);

      final img = await QrSourceImage.decode(await syntheticPhoto(size: 120));
      final wideCfg = const QrDesignConfig(
        outlineEnabled: true,
        outlinePlacement: OutlinePlacement.beneath,
        outlineBeneath: slot,
      );
      const narrowCfg = QrDesignConfig(
        outlineEnabled: true,
        outlinePlacement: OutlinePlacement.beneath,
        outlineBeneath: QrOutlineSlot(text: 'LOGO', imageWidthScale: 0.5, imageHeightScale: 1.3),
      );
      final m = QrMatrixService.encode(data, QrEcc.medium);
      final wideRenderer = QrArtRenderer(config: wideCfg, matrix: m, beneathImage: img);
      final narrowRenderer = QrArtRenderer(config: narrowCfg, matrix: m, beneathImage: img);
      const bannerRect = ui.Rect.fromLTWH(20, 420, 560, 100);
      final wideBox = wideRenderer.slotImageRect(wideCfg.outlineBeneath, bannerRect, img)!;
      final narrowBox = narrowRenderer.slotImageRect(narrowCfg.outlineBeneath, bannerRect, img)!;
      expect(wideBox.width, greaterThan(narrowBox.width));
      expect(narrowBox.height, greaterThan(wideBox.height));

      final png = await QrExporter.renderPng(config: wideCfg, matrix: m, beneathImage: img, size: 600);
      expect(await decodeQrPng(png), data);
      img.dispose();
    });

    test('Each outline banner supports 2 images with independent transforms in PNG, SVG, & ZXing scan', () async {
      const topSlot = QrOutlineSlot(
        text: 'HEADER',
        imageScale: 0.9,
        imageWidthScale: 1.4,
        imageHeightScale: 0.8,
        imageOffsetX: -0.75,
        imageOffsetY: -0.2,
        image2Scale: 1.2,
        image2WidthScale: 0.7,
        image2HeightScale: 1.3,
        image2OffsetX: 0.75,
        image2OffsetY: 0.2,
      );
      const botSlot = QrOutlineSlot(
        text: 'FOOTER',
        imageScale: 1.1,
        imageWidthScale: 0.8,
        imageHeightScale: 1.1,
        imageOffsetX: -0.65,
        image2Scale: 0.85,
        image2WidthScale: 1.6,
        image2HeightScale: 0.75,
        image2OffsetX: 0.65,
      );
      final roundTrip = QrOutlineSlot.fromJson(topSlot.toJson());
      expect(roundTrip, topSlot);
      expect(roundTrip.imageConfig(0), isNot(roundTrip.imageConfig(1)));

      final img1 = await QrSourceImage.decode(await syntheticPhoto(size: 100));
      final img2 = await QrSourceImage.decode(await syntheticPhoto(size: 100));
      final cfg = const QrDesignConfig(
        frameStyle: QrFrameStyle.bubble,
        outlineEnabled: true,
        outlinePlacement: OutlinePlacement.both,
        outlineAbove: topSlot,
        outlineBeneath: botSlot,
      );
      final m = QrMatrixService.encode(data, QrEcc.medium);
      final renderer = QrArtRenderer(
        config: cfg,
        matrix: m,
        aboveImage: img1,
        aboveImage2: img2,
        beneathImage: img1,
        beneathImage2: img2,
      );
      const bannerRect = ui.Rect.fromLTWH(20, 420, 560, 100);
      final r1 = renderer.slotImageRectFor(topSlot.imageConfig(0), bannerRect, img1)!;
      final r2 = renderer.slotImageRectFor(topSlot.imageConfig(1), bannerRect, img2)!;
      expect(r1.center.dx, lessThan(r2.center.dx));
      expect(r1.width, greaterThan(r2.width));
      expect(r2.height, greaterThan(r1.height));

      final svg = await QrExporter.buildSvg(
        config: cfg,
        matrix: m,
        aboveImage: img1,
        aboveImage2: img2,
        beneathImage: img1,
        beneathImage2: img2,
        size: 600,
      );
      expect(svg, contains('aboveImg0Clip'));
      expect(svg, contains('aboveImg1Clip'));
      expect(svg, contains('beneathImg0Clip'));
      expect(svg, contains('beneathImg1Clip'));

      final png = await QrExporter.renderPng(
        config: cfg,
        matrix: m,
        aboveImage: img1,
        aboveImage2: img2,
        beneathImage: img1,
        beneathImage2: img2,
        size: 600,
      );
      expect(await decodeQrPng(png), data);
      img1.dispose();
      img2.dispose();
    });

    test('gatedForFreeTier strips Others, rawBytes, Pro frames, and custom Outline studio while keeping basic UPI/Wi-Fi label', () {
      final proOnly = QrDesignConfig(
        content: QrContent(
          type: QrContentType.others,
          rawBytes: Uint8List.fromList([0x01, 0x02, 0xFF]),
        ),
        frameStyle: QrFrameStyle.bubble,
        outlineEnabled: true,
        outlineFillMode: BackgroundMode.gradient,
        outlinePlacement: OutlinePlacement.both,
        outlineAbove: const QrOutlineSlot(text: 'CUSTOM TOP', sketchStyle: true),
      );
      final gated = proOnly.gatedForFreeTier();
      expect(gated.content.type, QrContentType.url);
      expect(gated.content.rawBytes, isNull);
      expect(gated.frameStyle, QrFrameStyle.card);
      expect(gated.outlineEnabled, isFalse);

      // Basic Wi-Fi label survives free-tier gating cleanly without custom fill/placement.
      const basicWifi = QrDesignConfig(
        content: QrContent(type: QrContentType.wifi, wifiSsid: 'Cafe'),
        wifiLabel: true,
        outlineEnabled: true,
        outlineFillMode: BackgroundMode.gradient,
        outlinePlacement: OutlinePlacement.above,
      );
      final gatedWifi = basicWifi.gatedForFreeTier();
      expect(gatedWifi.outlineEnabled, isTrue);
      expect(gatedWifi.wifiLabel, isTrue);
      expect(gatedWifi.outlineFillMode, BackgroundMode.color);
      expect(gatedWifi.outlinePlacement, OutlinePlacement.beneath);
    });

    for (final frame in [QrFrameStyle.sketch, QrFrameStyle.polaroid]) {
      test('Frame ${frame.name} keeps transparent interior when transparentBackground is enabled', () async {
        final cfg = QrDesignConfig(
          frameStyle: frame,
          transparentBackground: true,
        );
        final m = QrMatrixService.encode(data, QrEcc.medium);
        final png = await QrExporter.renderPng(config: cfg, matrix: m, size: 512);
        expect(await decodeQrPng(png), data);

        final codec = await ui.instantiateImageCodec(png);
        final img = (await codec.getNextFrame()).image;
        final rgba = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!
            .buffer
            .asUint8List();
        // Inside the quiet zone (x=32, y=32) must remain completely transparent (alpha == 0).
        final qzIdx = (32 * img.width + 32) * 4;
        expect(rgba[qzIdx + 3], 0);
        // Outside right edge in the hard drop shadow strip (x=506, y=200) must be opaque ink.
        final shIdx = (200 * img.width + 506) * 4;
        expect(rgba[shIdx + 3], 255);
        expect(rgba[shIdx], (kInk.r * 255).round());
        img.dispose();
        codec.dispose();

        final svg = await QrExporter.buildSvg(config: cfg, matrix: m, size: 512);
        expect(svg, contains('<mask id="shadowCut">'));
        expect(svg, contains('mask="url(#shadowCut)"'));
      });
    }
  });

  group('Scannability of every style (decoded with ZXing)', () {
    const data = 'https://example.com/genqr-pro?ref=test';

    Future<void> expectScans(QrDesignConfig cfg, {QrSourceImage? image, int size = 600}) async {
      final ecc = cfg.effectiveEcc(hasImage: image != null);
      final m = QrMatrixService.encode(data, ecc);
      final png = await QrExporter.renderPng(config: cfg, matrix: m, image: image, size: size);
      expect(await decodeQrPng(png), data);
    }

    for (final shape in ModuleShape.values) {
      test('module shape ${shape.name}', () => expectScans(QrDesignConfig(moduleShape: shape)));
    }
    for (final eye in EyeShape.values) {
      test(
        'eye ${eye.name}',
        () => expectScans(QrDesignConfig(eyeFrameShape: eye, eyePupilShape: eye)),
      );
    }

    test('multi-stop gradients', () {
      return expectScans(
        const QrDesignConfig(
          moduleShape: ModuleShape.rounded,
          moduleFill: QrFill(
            kind: FillKind.linear,
            colors: [ui.Color(0xFF2D1E5F), ui.Color(0xFF5B2A86), kInk],
            angle: 135,
          ),
          eyeFrameFill: QrFill(kind: FillKind.radial, colors: [ui.Color(0xFF6E1A36), kInk]),
          backgroundColor: ui.Color(0xFFFFFBEA),
        ),
      );
    });

    test('every preset', () async {
      for (final p in QrPreset.all) {
        await expectScans(p.apply(const QrDesignConfig(), hasImage: false));
      }
    });

    test('30% centre logo with border', () async {
      final img = await QrSourceImage.decode(await syntheticPhoto());
      await expectScans(
        const QrDesignConfig(
          imageMode: ImageMode.logo,
          logoScale: 0.30,
          logoMask: LogoMask.circle,
          logoBorder: true,
        ),
        image: img,
      );
    });

    test('photo-weave (pixels) builds 3x3 sub-modules and scans', () async {
      final img = await QrSourceImage.decode(await syntheticPhoto());
      const cfg = QrDesignConfig(imageMode: ImageMode.photoWeave, matrixStrength: 0.55);
      final m = QrMatrixService.encode(data, QrEcc.high);
      final r = QrArtRenderer(config: cfg, matrix: m, image: img);
      final batch = r.buildWeave(r.layout(600));
      expect(batch.count, greaterThan(m.size * m.size * 4));
      await expectScans(cfg, image: img, size: 900);
    });

    test('photo-weave (halftone dots) scans', () async {
      final img = await QrSourceImage.decode(await syntheticPhoto());
      await expectScans(
        const QrDesignConfig(
          imageMode: ImageMode.photoWeave,
          moduleShape: ModuleShape.halftone,
          matrixStrength: 0.6,
          halftoneIntensity: 0.7,
        ),
        image: img,
        size: 900,
      );
    });

    test('photo-weave with Ellipse Subject & Scan protection scans', () async {
      final img = await QrSourceImage.decode(await syntheticPhoto());
      await expectScans(
        const QrDesignConfig(
          imageMode: ImageMode.photoWeave,
          imageZoom: 1.4,
          imageOffsetX: 0.15,
          imageOffsetY: -0.1,
          subjectShape: SubjectShape.ellipse,
          subjectWidth: 0.58,
          subjectHeight: 0.80,
          subjectSoftEdge: 0.35,
          subjectDots: 0.40,
          backgroundDots: 1.0,
          scanProtection: 0.50,
          matrixStrength: 0.55,
        ),
        image: img,
        size: 900,
      );
    });

    test('photo-weave with Rectangle Subject scans', () async {
      final img = await QrSourceImage.decode(await syntheticPhoto());
      await expectScans(
        const QrDesignConfig(
          imageMode: ImageMode.photoWeave,
          moduleShape: ModuleShape.halftone,
          subjectShape: SubjectShape.rectangle,
          subjectDots: 0.40,
          backgroundDots: 1.0,
          scanProtection: 0.50,
          matrixStrength: 0.60,
        ),
        image: img,
        size: 900,
      );
    });
  });

  group('Smart Scan Check, Reset All, History & Bg Margin', () {
    test('QrScanVerifier verifies matching payloads and optimises unreadable codes', () async {
      const clean = QrDesignConfig(
        content: QrContent(type: QrContentType.url, url: 'https://genqr.pro/check'),
      );
      final pass = await QrScanVerifier.verify(clean);
      expect(pass.matched, isTrue);
      expect(pass.decodedData, 'https://genqr.pro/check');

      const broken = QrDesignConfig(
        content: QrContent(type: QrContentType.text, text: 'GENQR-CHECK-42'),
        moduleShape: ModuleShape.liquid,
        moduleFill: QrFill.solid(ui.Color(0xFFF0F0F0)),
        eyeFrameFill: QrFill.solid(ui.Color(0xFFF0F0F0)),
        eyePupilFill: QrFill.solid(ui.Color(0xFFF0F0F0)),
        backgroundColor: kWhite,
      );
      final fail = await QrScanVerifier.verify(broken);
      expect(fail.matched, isFalse);

      final opt = await QrScanVerifier.optimize(config: broken);
      expect(opt.succeeded, isTrue);
      expect(opt.verification.decodedData, 'GENQR-CHECK-42');
      expect(opt.changes, isNotEmpty);
    });

    test('bgImageMargin adds protective cushion in PNG and SVG and stays scannable', () async {
      final bg = await QrSourceImage.decode(await syntheticPhoto(size: 300));
      const cfg = QrDesignConfig(
        content: QrContent(type: QrContentType.url, url: 'https://genqr.pro/bg-margin'),
        backgroundMode: BackgroundMode.image,
        bgImageOpacity: 0.9,
        bgImageMargin: 1.2,
      );
      final m = QrMatrixService.encode(cfg.content.encode(), cfg.ecc);
      final png = await QrExporter.renderPng(config: cfg, matrix: m, bgImage: bg, size: 600);
      expect(await decodeQrPng(png), 'https://genqr.pro/bg-margin');

      final svg = await QrExporter.buildSvg(config: cfg, matrix: m, bgImage: bg, size: 600);
      expect(svg, contains('<image '));
      expect(svg, contains('<rect x="'));
    });

    test('QrStudioController.resetAll resets content, styling, and uploaded images', () async {
      final controller = QrStudioController(isPro: true);
      final photo = await syntheticPhoto(size: 200);
      await controller.setImageBytes(photo);
      await controller.setBgImageBytes(photo);
      controller.update(
        (c) => c.copyWith(
          content: const QrContent(type: QrContentType.text, text: 'Custom text'),
          moduleShape: ModuleShape.liquid,
          bgImageMargin: 1.5,
        ),
      );
      expect(controller.hasImage, isTrue);
      expect(controller.hasBgImage, isTrue);
      expect(controller.config.content.type, QrContentType.text);

      controller.resetAll();
      expect(controller.hasImage, isFalse);
      expect(controller.hasBgImage, isFalse);
      expect(controller.config, const QrDesignConfig());
      controller.dispose();
    });

    test('HistoryService records single and grouped batch entries and supports multi/all delete', () async {
      final history = HistoryService(memoryOnly: true);
      const singleCfg = QrDesignConfig(
        content: QrContent(type: QrContentType.url, url: 'https://genqr.pro/one'),
        exportSize: 512,
      );
      final singleMtx = QrMatrixService.encode(singleCfg.content.encode(), singleCfg.ecc);
      final singleFile = await QrExporter.export(
        config: singleCfg,
        matrix: singleMtx,
        fileName: 'SingleCode',
      );
      final singleEntry = await history.recordSingle(
        title: 'SingleCode',
        file: singleFile,
        config: singleCfg,
        matrix: singleMtx,
      );
      expect(singleEntry.isBatch, isFalse);

      final batchItems = <({QrExportFile file, QrDesignConfig config, QrMatrix matrix})>[];
      for (var i = 1; i <= 3; i++) {
        final c = QrDesignConfig(
          content: QrContent(type: QrContentType.url, url: 'https://genqr.pro/$i'),
          exportSize: 512,
        );
        final m = QrMatrixService.encode(c.content.encode(), c.ecc);
        final f = await QrExporter.export(config: c, matrix: m, fileName: 'Event-$i');
        batchItems.add((file: f, config: c, matrix: m));
      }
      final batchEntry = await history.recordBatch(
        batchName: 'Event',
        format: ExportFormat.png,
        contentTypeLabel: 'URL',
        items: batchItems,
      );

      expect(history.entries.length, 2);
      expect(batchEntry.isBatch, isTrue);
      expect(batchEntry.items.map((e) => e.fileName).toList(), [
        'Event-1.png',
        'Event-2.png',
        'Event-3.png',
      ]);

      await history.deleteEntries({singleEntry.id});
      expect(history.entries.length, 1);
      expect(history.entries.single.id, batchEntry.id);

      await history.deleteAll();
      expect(history.entries, isEmpty);
    });
  });

  group('QrCloneService & raw-byte preservation', () {
    test('preserves arbitrary binary / encrypted bytes without UTF-8 loss', () async {
      final raw = Uint8List.fromList([
        0x00, 0xFF, 0xFE, 0x80, 0x81, 0x9F, 0xC3, 0x28,
        0x1B, 0x7F, 0xA5, 0x5A, 0xDE, 0xAD, 0xBE, 0xEF,
      ]);
      final matrix = QrMatrixService.encodeBytes(raw, QrEcc.medium);
      final sourcePng = await QrExporter.renderPng(
        config: const QrDesignConfig(),
        matrix: matrix,
        size: 512,
      );

      final analysis = await QrCloneService.analyzeImageBytes(sourcePng);
      expect(analysis.status, QrCloneStatus.singleFound);
      expect(analysis.detectedCount, 1);
      final cloned = analysis.suggestedContent!;
      expect(cloned.type, QrContentType.others);
      expect(listEquals(cloned.rawBytes, raw), isTrue);

      // Restyle heavily while keeping exact raw bytes intact, then verify via safe check.
      final restyled = QrDesignConfig(
        content: cloned,
        moduleShape: ModuleShape.circle,
        eyeFrameShape: EyeShape.rounded,
        eyePupilShape: EyeShape.circle,
        moduleFill: const QrFill.solid(ui.Color(0xFF0D2B45)),
        eyeFrameFill: const QrFill.solid(ui.Color(0xFF0D2B45)),
        eyePupilFill: const QrFill.solid(ui.Color(0xFF0D2B45)),
        backgroundColor: const ui.Color(0xFFFAF7F0),
      );

      final verify = await QrScanVerifier.verify(restyled);
      expect(verify.matched, isTrue);
      expect(verify.byteExact, isTrue);
      expect(listEquals(verify.decodedBytes, raw), isTrue);

      // Serialization keeps rawBytes lossless too.
      final restored = QrContent.fromJson(cloned.toJson());
      expect(restored.type, QrContentType.others);
      expect(listEquals(restored.rawBytes, raw), isTrue);
    });

    test('pre-import detects 0 QR, 1 QR with clutter, and multiple QRs', () async {
      // 0 QRs: colorful synthetic artwork only.
      final artOnly = await syntheticPhoto(size: 360);
      final emptyRes = await QrCloneService.analyzeImageBytes(artOnly);
      expect(emptyRes.status, QrCloneStatus.noneFound);
      expect(emptyRes.detectedCount, 0);

      // Render two valid QR PNGs to composite onto a poster canvas.
      Future<ui.Image> makeQrImg(String text) async {
        final png = await QrExporter.renderPng(
          config: const QrDesignConfig(quietZone: 4),
          matrix: QrMatrixService.encode(text, QrEcc.medium),
          size: 320,
        );
        final codec = await ui.instantiateImageCodec(png);
        final frame = await codec.getNextFrame();
        return frame.image;
      }

      final qr1 = await makeQrImg('https://genqr.arijeet.in/one');
      final qr2 = await makeQrImg('https://genqr.arijeet.in/two');

      // Single QR embedded inside an image containing non-QR graphics.
      Future<Uint8List> composeScene(bool includeSecond) async {
        final rec = ui.PictureRecorder();
        final canvas = ui.Canvas(rec);
        canvas.drawRect(
          const ui.Rect.fromLTWH(0, 0, 900, 520),
          ui.Paint()..color = const ui.Color(0xFFF3EFE6),
        );
        // Non-QR geometric shapes & borders.
        canvas.drawRect(
          const ui.Rect.fromLTWH(30, 30, 180, 120),
          ui.Paint()..color = const ui.Color(0xFF3A7BD5),
        );
        canvas.drawCircle(
          const ui.Offset(450, 100),
          45,
          ui.Paint()..color = const ui.Color(0xFFFF6B6B),
        );
        canvas.drawImage(qr1, const ui.Offset(60, 160), ui.Paint());
        if (includeSecond) {
          canvas.drawImage(qr2, const ui.Offset(500, 160), ui.Paint());
        }
        final img = await rec.endRecording().toImage(900, 520);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        return png!.buffer.asUint8List();
      }

      final singleScene = await composeScene(false);
      final singleRes = await QrCloneService.analyzeImageBytes(singleScene);
      expect(singleRes.status, QrCloneStatus.singleFound);
      expect(singleRes.suggestedContent!.type, QrContentType.url);
      expect(singleRes.suggestedContent!.url, 'https://genqr.arijeet.in/one');

      final multiScene = await composeScene(true);
      final multiRes = await QrCloneService.analyzeImageBytes(multiScene);
      expect(multiRes.status, QrCloneStatus.multipleFound);
      expect(multiRes.detectedCount, greaterThanOrEqualTo(2));
    });

    test('auto-categorizes supported types, fills fields, and keeps exact raw bytes', () async {
      Future<QrCloneAnalysis> cloneText(String rawPayload, {bool pro = true}) async {
        final png = await QrExporter.renderPng(
          config: const QrDesignConfig(),
          matrix: QrMatrixService.encode(rawPayload, QrEcc.medium),
          size: 480,
        );
        return QrCloneService.analyzeImageBytes(png, allowProTypes: pro);
      }

      final wifi = await cloneText(r'WIFI:T:WPA;S:Studio\;5G;P:secret\:pass;H:true;;');
      expect(wifi.suggestedContent!.type, QrContentType.wifi);
      expect(wifi.suggestedContent!.wifiSsid, 'Studio;5G');
      expect(wifi.suggestedContent!.wifiPassword, 'secret:pass');
      expect(wifi.suggestedContent!.wifiHidden, isTrue);
      expect(wifi.suggestedContent!.hasRawBytes, isTrue);

      final upi = await cloneText('upi://pay?pa=shop@upi&pn=Tea%20House&am=250&tn=Chai');
      expect(upi.suggestedContent!.type, QrContentType.upi);
      expect(upi.suggestedContent!.upiId, 'shop@upi');
      expect(upi.suggestedContent!.upiPayeeName, 'Tea House');
      expect(upi.suggestedContent!.upiAmount, '250');
      expect(upi.suggestedContent!.upiNote, 'Chai');

      final smsPro = await cloneText('SMSTO:+15550199:Hello', pro: true);
      expect(smsPro.suggestedContent!.type, QrContentType.sms);
      expect(smsPro.suggestedContent!.smsNumber, '+15550199');
      expect(smsPro.suggestedContent!.smsMessage, 'Hello');

      final smsFree = await cloneText('SMSTO:+15550199:Hello', pro: false);
      expect(smsFree.suggestedContent!.type, QrContentType.others);
      expect(smsFree.suggestedContent!.hasRawBytes, isTrue);

      final vcardRaw = 'BEGIN:VCARD\nVERSION:3.0\nN:Das;Arijeet\nORG:GenQR\nEND:VCARD';
      final vc = await cloneText(vcardRaw, pro: true);
      expect(vc.suggestedContent!.type, QrContentType.vcard);
      expect(vc.suggestedContent!.vcFirstName, 'Arijeet');
      expect(vc.suggestedContent!.vcLastName, 'Das');
      expect(vc.suggestedContent!.vcOrg, 'GenQR');
      // Exact LF line endings preserved rather than forcing CRLF.
      expect(vc.suggestedContent!.rawBytes, Uint8List.fromList(vcardRaw.codeUnits));
    });
  });
}
