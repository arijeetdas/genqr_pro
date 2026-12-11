import 'dart:convert';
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
  /// Renders the design at exactly [size] x [size] pixels as PNG.
  static Future<Uint8List> renderPng({
    required QrDesignConfig config,
    required QrMatrix matrix,
    QrSourceImage? image,
    required int size,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(
      recorder,
      ui.Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()),
    );
    QrArtRenderer(config: config, matrix: matrix, image: image).paint(canvas, size.toDouble());
    final picture = recorder.endRecording();
    final rendered = await picture.toImage(size, size);
    picture.dispose();
    final data = await rendered.toByteData(format: ui.ImageByteFormat.png);
    rendered.dispose();
    if (data == null) throw StateError('PNG encoding failed.');
    return data.buffer.asUint8List();
  }

  /// Builds a standalone SVG document with a `size` x `size` viewBox.
  static Future<String> buildSvg({
    required QrDesignConfig config,
    required QrMatrix matrix,
    QrSourceImage? image,
    required int size,
  }) async {
    final renderer = QrArtRenderer(config: config, matrix: matrix, image: image);
    final s = size.toDouble();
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

    if (!config.transparentBackground) {
      body.write('<rect width="$size" height="$size" fill="${_hex(config.backgroundColor.toARGB32())}"/>');
    }

    if (renderer.showWeave) {
      final mr = l.matrixRect;
      body.write(
        '<rect x="${n(mr.left)}" y="${n(mr.top)}" width="${n(mr.width)}" height="${n(mr.height)}" '
        'fill="${_hex(config.lightColor.toARGB32())}"/>',
      );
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
      final png = base64Encode(await image.pngBytes());
      body.write(
        '<g clip-path="url(#logoClip)"><image x="${n(lr.left)}" y="${n(lr.top)}" '
        'width="${n(lr.width)}" height="${n(lr.height)}" preserveAspectRatio="xMidYMid slice" '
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

    final out = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8"?>\n')
      ..write(
        '<svg xmlns="http://www.w3.org/2000/svg" width="$size" height="$size" '
        'viewBox="0 0 $size $size" shape-rendering="geometricPrecision">',
      )
      ..write('<!-- QR v${matrix.version} · ECC ${matrix.ecc.letter} · ${matrix.size}x${matrix.size} modules -->');
    if (defs.isNotEmpty) out.write('<defs>$defs</defs>');
    out
      ..write(body)
      ..write('</svg>\n');
    return out.toString();
  }

  /// Renders the requested format.
  static Future<QrExportFile> export({
    required QrDesignConfig config,
    required QrMatrix matrix,
    QrSourceImage? image,
  }) async {
    final stamp = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final base = 'genqr_${stamp.year}${two(stamp.month)}${two(stamp.day)}_'
        '${two(stamp.hour)}${two(stamp.minute)}${two(stamp.second)}';
    switch (config.exportFormat) {
      case ExportFormat.png:
        final bytes = await renderPng(
          config: config,
          matrix: matrix,
          image: image,
          size: config.exportSize,
        );
        return QrExportFile(bytes: bytes, fileName: '${base}_${config.exportSize}.png', mimeType: 'image/png');
      case ExportFormat.svg:
        final svg = await buildSvg(
          config: config,
          matrix: matrix,
          image: image,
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

  static String _hex(int argb) =>
      '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
}
