import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../models/qr_design_config.dart';
import 'image_sampler.dart';
import 'platform/file_saver.dart' as saver;
import 'qr_art_painter.dart';
import 'qr_matrix_service.dart';

/// A finished export, ready to save or share.
class QrExportFile {
  const QrExportFile({required this.bytes, required this.fileName, required this.mimeType});

  final Uint8List bytes;
  final String fileName;
  final String mimeType;
}

/// Off-screen rendering and file output.
abstract final class QrExporter {
  /// Renders the design at width [size] (and height [size], or taller when a
  /// UPI Payment Card / Standee label is enabled) as PNG.
  static Future<Uint8List> renderPng({
    required QrDesignConfig config,
    required QrMatrix matrix,
    QrSourceImage? image,
    QrSourceImage? bgImage,
    required int size,
  }) async {
    final renderer = QrArtRenderer(
      config: config,
      matrix: matrix,
      image: image,
      bgImage: bgImage,
    );
    final height = renderer.exportHeight(size);
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(
      recorder,
      ui.Rect.fromLTWH(0, 0, size.toDouble(), height.toDouble()),
    );
    renderer.paint(canvas, size.toDouble());
    final picture = recorder.endRecording();
    final rendered = await picture.toImage(size, height);
    picture.dispose();
    final data = await rendered.toByteData(format: ui.ImageByteFormat.png);
    rendered.dispose();
    if (data == null) throw StateError('PNG encoding failed.');
    return data.buffer.asUint8List();
  }

  /// Builds a standalone SVG document with a `size` x `height` viewBox.
  static Future<String> buildSvg({
    required QrDesignConfig config,
    required QrMatrix matrix,
    QrSourceImage? image,
    QrSourceImage? bgImage,
    required int size,
  }) async {
    final renderer = QrArtRenderer(
      config: config,
      matrix: matrix,
      image: image,
      bgImage: bgImage,
    );
    final s = size.toDouble();
    final totalH = renderer.exportHeight(size);
    final l = renderer.layout(s);
    String n(double v) => SvgPathSink.n(v);

    final defs = StringBuffer();
    final body = StringBuffer();
    var gradId = 0;

    String fillAttr(QrFill fill, ui.Rect area) {
      if (!fill.isGradient) return 'fill="${_hex(fill.primary.toARGB32())}"';
      final id = 'g${gradId++}';
      final stops = fill.stops;
      final stopTags = StringBuffer();
      for (var i = 0; i < stops.length; i++) {
        final off = stops.length == 1 ? 0.0 : i / (stops.length - 1);
        stopTags.write('<stop offset="${n(off)}" stop-color="${_hex(stops[i].toARGB32())}"/>');
      }
      if (fill.kind == FillKind.linear) {
        final (a, b) = fill.linearEnds(area);
        defs.write(
          '<linearGradient id="$id" gradientUnits="userSpaceOnUse" '
          'x1="${n(a.dx)}" y1="${n(a.dy)}" x2="${n(b.dx)}" y2="${n(b.dy)}">$stopTags</linearGradient>',
        );
      } else {
        defs.write(
          '<radialGradient id="$id" gradientUnits="userSpaceOnUse" '
          'cx="${n(area.center.dx)}" cy="${n(area.center.dy)}" r="${n(fill.radialRadius(area))}">'
          '$stopTags</radialGradient>',
        );
      }
      return 'fill="url(#$id)"';
    }

    final sh = renderer.sketchShadowOffset(s);
    final cw = renderer.cardWidth(s);
    final ch = renderer.cardHeight(s);
    final isSketch = config.frameStyle == QrFrameStyle.sketch;
    final isPolaroid = config.frameStyle == QrFrameStyle.polaroid;
    final clipped = config.frameStyle != QrFrameStyle.card;
    final clipId = '${config.frameStyle.name}Clip';
    if (clipped) {
      final frame = SvgPathSink();
      renderer.buildFramePath(frame, cw, ch);
      defs.write('<clipPath id="$clipId"><path d="$frame"/></clipPath>');
    }

    if (!config.transparentBackground) {
      final cardRect = ui.Rect.fromLTWH(0, 0, cw, ch);
      body.write('<rect width="${n(cw)}" height="${n(ch)}" ${fillAttr(config.effectiveBackgroundFill, cardRect)}/>');
      if (renderer.showBgImage) {
        final bg = bgImage!;
        final src = bg.cropRect(
          zoom: config.bgImageZoom,
          offsetX: config.bgImageOffsetX,
          offsetY: config.bgImageOffsetY,
        );
        final scaleX = cw / src.width;
        final scaleY = ch / src.height;
        final ix = -src.left * scaleX;
        final iy = -src.top * scaleY;
        final iw = bg.width * scaleX;
        final ih = bg.height * scaleY;
        final bgPng = base64Encode(await bg.pngBytes());
        body.write(
          '<image x="${n(ix)}" y="${n(iy)}" width="${n(iw)}" height="${n(ih)}" '
          'preserveAspectRatio="none" opacity="${n(config.bgImageOpacity)}" '
          'href="data:image/png;base64,$bgPng"/>',
        );
        final margin = renderer.bgMarginRect(l, cardRect);
        if (margin != null) {
          body.write(
            '<rect x="${n(margin.left)}" y="${n(margin.top)}" width="${n(margin.width)}" '
            'height="${n(margin.height)}" rx="${n(l.m * 0.45)}" fill="${_hex(config.lightColor.toARGB32())}"/>',
          );
        }
      }
    }

    if (renderer.showWeave) {
      final mr = l.matrixRect;
      if (!renderer.showBgImage && config.backgroundMode != BackgroundMode.gradient) {
        body.write(
          '<rect x="${n(mr.left)}" y="${n(mr.top)}" width="${n(mr.width)}" height="${n(mr.height)}" '
          'fill="${_hex(config.lightColor.toARGB32())}"/>',
        );
      }
      final batch = renderer.buildWeave(l);
      body.write('<g shape-rendering="crispEdges">');
      for (var i = 0; i < batch.count; i++) {
        final x = batch.geometry[i * 3], y = batch.geometry[i * 3 + 1], d = batch.geometry[i * 3 + 2];
        final c = _hex(batch.colors[i]);
        if (batch.dots[i] == 1) {
          body.write('<circle cx="${n(x + d / 2)}" cy="${n(y + d / 2)}" r="${n(d / 2)}" fill="$c"/>');
        } else {
          body.write('<rect x="${n(x)}" y="${n(y)}" width="${n(d)}" height="${n(d)}" fill="$c"/>');
        }
      }
      body.write('</g>');
    } else {
      final modules = SvgPathSink();
      renderer.buildModules(modules, l);
      if (!modules.isEmpty) {
        body.write('<path d="$modules" ${fillAttr(config.moduleFill, l.matrixRect)}/>');
      }
    }

    for (var i = 0; i < 3; i++) {
      final rect = renderer.eyeRect(l, i);
      final frame = SvgPathSink();
      renderer.buildEyeFrame(frame, l, i);
      body.write('<path d="$frame" fill-rule="evenodd" ${fillAttr(config.eyeFrameFill, rect)}/>');
      final pupil = SvgPathSink();
      renderer.buildEyePupil(pupil, l, i);
      body.write('<path d="$pupil" ${fillAttr(config.eyePupilFill, rect)}/>');
    }

    if (renderer.showLogo && image != null) {
      final lr = renderer.logoRect(l)!;
      if (!config.transparentBackground && config.logoPadding > 0) {
        final cut = SvgPathSink();
        renderer.buildMask(cut, lr.inflate(config.logoPadding * l.m * 0.85), config.logoMask);
        body.write('<path d="$cut" fill="${_hex(config.backgroundColor.toARGB32())}"/>');
      }
      final clip = SvgPathSink();
      renderer.buildMask(clip, lr, config.logoMask);
      defs.write('<clipPath id="logoClip"><path d="$clip"/></clipPath>');
      final adjust = config.imageAdjust;
      var filterAttr = '';
      if (!adjust.isIdentity) {
        final values = adjust.svgMatrix.map((v) => v.toStringAsFixed(4)).join(' ');
        defs.write(
          '<filter id="logoAdjust" color-interpolation-filters="sRGB">'
          '<feColorMatrix type="matrix" values="$values"/></filter>',
        );
        filterAttr = ' filter="url(#logoAdjust)"';
      }
      final src = image.cropRect(
        zoom: config.imageZoom,
        offsetX: config.imageOffsetX,
        offsetY: config.imageOffsetY,
      );
      final scaleX = lr.width / src.width;
      final scaleY = lr.height / src.height;
      final ix = lr.left - src.left * scaleX;
      final iy = lr.top - src.top * scaleY;
      final iw = image.width * scaleX;
      final ih = image.height * scaleY;
      final png = base64Encode(await image.pngBytes());
      body.write(
        '<g clip-path="url(#logoClip)"><image x="${n(ix)}" y="${n(iy)}" '
        'width="${n(iw)}" height="${n(ih)}" preserveAspectRatio="none" '
        'opacity="${n(config.logoOpacity)}"$filterAttr href="data:image/png;base64,$png"/></g>',
      );
      if (config.logoBorder) {
        final w = l.m * 0.24;
        final border = SvgPathSink();
        renderer.buildMask(border, lr.deflate(w / 2), config.logoMask);
        body.write(
          '<path d="$border" fill="none" stroke="${_hex(config.moduleFill.primary.toARGB32())}" '
          'stroke-width="${n(w)}"/>',
        );
      }
    }

    final card = renderer.footerCard;
    if (card != null) {
      final h = ch - cw;
      final isLightBg = config.transparentBackground ||
          relativeLuminance(config.backgroundColor.toARGB32()) > 0.35;
      final fgHex = isLightBg ? '#1E1E1E' : '#FFFFFF';
      final padX = cw * 0.08;
      final cx = n(cw / 2);
      body.write(
        '<line x1="${n(padX)}" y1="${n(cw - cw * 0.01)}" x2="${n(cw - padX)}" y2="${n(cw - cw * 0.01)}" '
        'stroke="$fgHex" stroke-opacity="0.18" stroke-width="${n(cw * 0.003)}"/>',
      );
      var y = cw + h * 0.24;
      body.write(
        '<text x="$cx" y="${n(y)}" text-anchor="middle" font-family="sans-serif" '
        'font-size="${n(cw * 0.048)}" font-weight="800" fill="$fgHex">${_xmlEscape(card.title)}</text>',
      );
      if (card.subtitle != null) {
        y += h * 0.24;
        body.write(
          '<text x="$cx" y="${n(y)}" text-anchor="middle" font-family="monospace" '
          'font-size="${n(cw * 0.033)}" font-weight="600" fill="$fgHex" fill-opacity="0.72">'
          '${_xmlEscape(card.subtitle!)}</text>',
        );
      }
      if (card.badge != null) {
        final pillW = cw * 0.34;
        final pillH = h * 0.26;
        final pillY = cw + h * 0.62;
        body.write(
          '<rect x="${n((cw - pillW) / 2)}" y="${n(pillY)}" width="${n(pillW)}" height="${n(pillH)}" '
          'rx="${n(cw * 0.015)}" fill="#FFE66D" stroke="#1E1E1E" stroke-width="${n(cw * 0.004)}"/>',
        );
        body.write(
          '<text x="$cx" y="${n(pillY + pillH * 0.68)}" text-anchor="middle" font-family="monospace" '
          'font-size="${n(cw * 0.036)}" font-weight="800" fill="#1E1E1E">${_xmlEscape(card.badge!)}</text>',
        );
      } else {
        body.write(
          '<text x="$cx" y="${n(cw + h * 0.78)}" text-anchor="middle" font-family="monospace" '
          'font-size="${n(cw * 0.025)}" font-weight="700" fill="$fgHex" fill-opacity="0.72">'
          '${_xmlEscape(card.caption)}</text>',
        );
      }
    } else if (isPolaroid) {
      final h = ch - cw;
      final isLightBg = config.transparentBackground ||
          relativeLuminance(config.backgroundColor.toARGB32()) > 0.35;
      final fgHex = isLightBg ? '#1E1E1E' : '#FFFFFF';
      final cy = cw + h * 0.48;
      body.write(
        '<text x="${n(cw / 2)}" y="${n(cy)}" dominant-baseline="central" text-anchor="middle" '
        'font-family="monospace" font-size="${n(cw * 0.028)}" font-weight="700" '
        'letter-spacing="${n(cw * 0.005)}" fill="$fgHex" fill-opacity="0.72">SCAN QR CODE</text>',
      );
    }

    final out = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8"?>\n')
      ..write(
        '<svg xmlns="http://www.w3.org/2000/svg" width="$size" height="$totalH" '
        'viewBox="0 0 $size $totalH" shape-rendering="geometricPrecision">',
      )
      ..write('<!-- QR v${matrix.version} · ECC ${matrix.ecc.letter} · ${matrix.size}x${matrix.size} modules -->');
    if (defs.isNotEmpty) out.write('<defs>$defs</defs>');
    if (renderer.hasShadowFrame) {
      final rx = isSketch ? cw * 0.035 : cw * 0.022;
      out.write(
        '<rect x="${n(sh)}" y="${n(sh)}" width="${n(cw)}" height="${n(ch)}" '
        'rx="${n(rx)}" fill="#1E1E1E"/>',
      );
    }
    if (clipped) out.write('<g clip-path="url(#$clipId)">');
    out.write(body);
    if (clipped) out.write('</g>');
    _writeSvgFrameDecoration(out, renderer, cw, ch, n);
    out.write('</svg>\n');
    return out.toString();
  }

  static void _writeSvgFrameDecoration(
    StringBuffer out,
    QrArtRenderer renderer,
    double cw,
    double ch,
    String Function(double v) n,
  ) {
    final fineW = n(math.max(1.0, cw * 0.003));
    switch (renderer.config.frameStyle) {
      case QrFrameStyle.card:
      case QrFrameStyle.rounded:
      case QrFrameStyle.stamp:
      case QrFrameStyle.ticket:
        return;
      case QrFrameStyle.sketch:
        final bw = cw * 0.009;
        final inset = cw * 0.022;
        out.write(
          '<rect x="${n(bw * 0.5)}" y="${n(bw * 0.5)}" width="${n(cw - bw)}" height="${n(ch - bw)}" '
          'rx="${n(math.max(0, cw * 0.035 - bw * 0.5))}" fill="none" stroke="#1E1E1E" stroke-width="${n(bw)}"/>',
        );
        out.write(
          '<rect x="${n(inset)}" y="${n(inset)}" width="${n(cw - inset * 2)}" height="${n(ch - inset * 2)}" '
          'rx="${n(math.max(0, cw * 0.035 - inset))}" fill="none" stroke="#1E1E1E" stroke-opacity="0.16" '
          'stroke-width="$fineW"/>',
        );
      case QrFrameStyle.chamfer:
        final bw = cw * 0.008;
        final outer = SvgPathSink();
        renderer.buildChamferPath(outer, cw, ch, inset: bw * 0.5);
        out.write('<path d="$outer" fill="none" stroke="#1E1E1E" stroke-width="${n(bw)}"/>');
        final inner = SvgPathSink();
        renderer.buildChamferPath(inner, cw, ch, inset: cw * 0.019);
        out.write('<path d="$inner" fill="none" stroke="#1E1E1E" stroke-opacity="0.28" stroke-width="$fineW"/>');
        final studD = cw * 0.038;
        final studR = cw * 0.0065;
        final rivets = SvgPathSink();
        for (final (sx, sy) in [
          (studD, studD),
          (cw - studD, studD),
          (cw - studD, ch - studD),
          (studD, ch - studD),
        ]) {
          Shapes.diamond(rivets, sx, sy, studR);
        }
        out.write('<path d="$rivets" fill="#1E1E1E" fill-opacity="0.72"/>');
      case QrFrameStyle.scallop:
        final bw = cw * 0.007;
        final outer = SvgPathSink();
        renderer.buildScallopPath(outer, cw, ch, inset: bw * 0.5);
        out.write('<path d="$outer" fill="none" stroke="#1E1E1E" stroke-width="${n(bw)}"/>');
        final inset = cw * 0.032;
        out.write(
          '<rect x="${n(inset)}" y="${n(inset)}" width="${n(cw - inset * 2)}" height="${n(ch - inset * 2)}" '
          'rx="${n(cw * 0.022)}" fill="none" stroke="#1E1E1E" stroke-opacity="0.25" stroke-width="$fineW"/>',
        );
      case QrFrameStyle.plaque:
        final bw = cw * 0.0085;
        final outer = SvgPathSink();
        renderer.buildPlaquePath(outer, cw, ch, inset: bw * 0.5);
        out.write('<path d="$outer" fill="none" stroke="#1E1E1E" stroke-width="${n(bw)}"/>');
        final inner = SvgPathSink();
        renderer.buildPlaquePath(inner, cw, ch, inset: cw * 0.019);
        out.write('<path d="$inner" fill="none" stroke="#1E1E1E" stroke-opacity="0.28" stroke-width="$fineW"/>');
        final dotOff = cw * 0.044;
        final dotR = n(cw * 0.0065);
        for (final (sx, sy) in [
          (dotOff, dotOff),
          (cw - dotOff, dotOff),
          (cw - dotOff, ch - dotOff),
          (dotOff, ch - dotOff),
        ]) {
          out.write('<circle cx="${n(sx)}" cy="${n(sy)}" r="$dotR" fill="#1E1E1E"/>');
        }
      case QrFrameStyle.polaroid:
        final bw = cw * 0.008;
        out.write(
          '<rect x="${n(bw * 0.5)}" y="${n(bw * 0.5)}" width="${n(cw - bw)}" height="${n(ch - bw)}" '
          'rx="${n(math.max(0, cw * 0.022 - bw * 0.5))}" fill="none" stroke="#1E1E1E" stroke-width="${n(bw)}"/>',
        );
        final winInset = cw * 0.026;
        out.write(
          '<rect x="${n(winInset)}" y="${n(winInset)}" width="${n(cw - winInset * 2)}" height="${n(cw - winInset * 2)}" '
          'rx="${n(cw * 0.012)}" fill="none" stroke="#1E1E1E" stroke-opacity="0.22" stroke-width="$fineW"/>',
        );
    }
  }

  /// Strips path separators / invalid filename characters and any trailing `.png`/`.svg`.
  static String sanitizeBaseName(String raw, {String fallback = 'GenQR'}) {
    var s = raw.trim().replaceAll(RegExp(r'\.(png|svg)$', caseSensitive: false), '');
    s = s.replaceAll(RegExp(r'[\\/:*?"<>|]+'), '-').replaceAll(RegExp(r'\s+'), '-');
    s = s.replaceAll(RegExp(r'^-+|-+$'), '');
    return s.isEmpty ? fallback : s;
  }

  /// Generates a memorable random GenQR name (e.g. `GenQR-Mint-4821`).
  static String randomName({String prefix = 'GenQR'}) {
    const words = [
      'Sketch',
      'Mint',
      'Coral',
      'Liquid',
      'Stamp',
      'Ticket',
      'Weave',
      'Pixel',
      'Blueprint',
      'Ink',
      'Standee',
      'Draft',
    ];
    final rng = math.Random();
    final word = words[rng.nextInt(words.length)];
    final num = 1000 + rng.nextInt(9000);
    return '$prefix-$word-$num';
  }

  /// Renders the requested format. When [fileName] is supplied (without or with
  /// extension), it becomes `<sanitized>.<ext>`.
  static Future<QrExportFile> export({
    required QrDesignConfig config,
    required QrMatrix matrix,
    QrSourceImage? image,
    QrSourceImage? bgImage,
    String? fileName,
  }) async {
    final stamp = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final defaultBase = 'genqr_${stamp.year}${two(stamp.month)}${two(stamp.day)}_'
        '${two(stamp.hour)}${two(stamp.minute)}${two(stamp.second)}';
    final hasCustom = fileName != null && fileName.trim().isNotEmpty;
    final base = hasCustom ? sanitizeBaseName(fileName) : defaultBase;
    switch (config.exportFormat) {
      case ExportFormat.png:
        final bytes = await renderPng(
          config: config,
          matrix: matrix,
          image: image,
          bgImage: bgImage,
          size: config.exportSize,
        );
        final outName = hasCustom ? '$base.png' : '${base}_${config.exportSize}.png';
        return QrExportFile(bytes: bytes, fileName: outName, mimeType: 'image/png');
      case ExportFormat.svg:
        final svg = await buildSvg(
          config: config,
          matrix: matrix,
          image: image,
          bgImage: bgImage,
          size: config.exportSize,
        );
        return QrExportFile(
          bytes: Uint8List.fromList(utf8.encode(svg)),
          fileName: '$base.svg',
          mimeType: 'image/svg+xml',
        );
    }
  }

  /// Downloads (web) or saves + opens the share sheet (mobile).
  /// Returns a human-readable status line.
  static Future<String> saveOrShare(QrExportFile file, {ui.Rect? shareOrigin}) =>
      saver.saveBytes(file.bytes, file.fileName, file.mimeType, shareOrigin: shareOrigin);

  /// Saves/shares a batch of exported files together.
  static Future<String> saveOrShareMultiple(
    List<QrExportFile> files, {
    ui.Rect? shareOrigin,
  }) =>
      saver.saveMultipleBytes(
        [
          for (final f in files) (bytes: f.bytes, fileName: f.fileName, mimeType: f.mimeType),
        ],
        shareOrigin: shareOrigin,
      );

  static String _hex(int argb) =>
      '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  static String _xmlEscape(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');
}
