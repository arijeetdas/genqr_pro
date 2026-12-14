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
    QrSourceImage? outlineImage,
    QrSourceImage? aboveImage,
    QrSourceImage? aboveImage2,
    QrSourceImage? beneathImage,
    QrSourceImage? beneathImage2,
    required int size,
  }) async {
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
    QrSourceImage? outlineImage,
    QrSourceImage? aboveImage,
    QrSourceImage? aboveImage2,
    QrSourceImage? beneathImage,
    QrSourceImage? beneathImage2,
    required int size,
  }) async {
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
    final clipped = config.frameStyle != QrFrameStyle.card;
    final clipId = '${config.frameStyle.name}Clip';
    if (clipped) {
      final frame = SvgPathSink();
      renderer.buildFramePath(frame, cw, ch);
      defs.write('<clipPath id="$clipId"><path d="$frame"/></clipPath>');
    }

    final cardRect = ui.Rect.fromLTWH(0, 0, cw, ch);
    final innerAperture = SvgPathSink();
    if (config.outlineEnabled) {
      renderer.buildInnerAperturePath(innerAperture, cw, ch);
      defs.write('<clipPath id="qrInnerClip"><path d="$innerAperture"/></clipPath>');
      if (config.transparentBackground) {
        defs.write(
          '<mask id="outlineTransparentCut">'
          '<rect x="0" y="0" width="$size" height="$totalH" fill="#FFFFFF"/>'
          '<path d="$innerAperture" fill="#000000"/>'
          '</mask>',
        );
      }

      if (config.transparentBackground) body.write('<g mask="url(#outlineTransparentCut)">');
      body.write('<rect width="${n(cw)}" height="${n(ch)}" ${fillAttr(config.effectiveOutlineFill, cardRect)}/>');
      if (renderer.showOutlineImage) {
        final oImg = outlineImage!;
        final src = oImg.cropRect(
          zoom: config.outlineImageZoom,
          offsetX: config.outlineImageOffsetX,
          offsetY: config.outlineImageOffsetY,
        );
        final scaleX = cw / src.width;
        final scaleY = ch / src.height;
        final ix = -src.left * scaleX;
        final iy = -src.top * scaleY;
        final iw = oImg.width * scaleX;
        final ih = oImg.height * scaleY;
        final oPng = base64Encode(await oImg.pngBytes());
        body.write(
          '<image x="${n(ix)}" y="${n(iy)}" width="${n(iw)}" height="${n(ih)}" '
          'preserveAspectRatio="none" opacity="${n(config.outlineImageOpacity)}" '
          'href="data:image/png;base64,$oPng"/>',
        );
      }
      if (config.transparentBackground) body.write('</g>');

      body.write('<g clip-path="url(#qrInnerClip)">');
    }

    final innerRect = config.outlineEnabled ? renderer.qrApertureRect(cw, ch) : cardRect;
    if (!config.transparentBackground) {
      final fillRect = config.outlineEnabled
          ? renderer.qrApertureRect(cw, ch).inflate(cw * 0.05)
          : cardRect;
      body.write(
        '<rect x="${n(fillRect.left)}" y="${n(fillRect.top)}" '
        'width="${n(fillRect.width)}" height="${n(fillRect.height)}" '
        '${fillAttr(config.effectiveBackgroundFill, innerRect)}/>',
      );
      if (renderer.showBgImage) {
        final bg = bgImage!;
        final src = bg.cropRect(
          zoom: config.bgImageZoom,
          offsetX: config.bgImageOffsetX,
          offsetY: config.bgImageOffsetY,
        );
        final scaleX = innerRect.width / src.width;
        final scaleY = innerRect.height / src.height;
        final ix = innerRect.left - src.left * scaleX;
        final iy = innerRect.top - src.top * scaleY;
        final iw = bg.width * scaleX;
        final ih = bg.height * scaleY;
        final bgPng = base64Encode(await bg.pngBytes());
        body.write(
          '<image x="${n(ix)}" y="${n(iy)}" width="${n(iw)}" height="${n(ih)}" '
          'preserveAspectRatio="none" opacity="${n(config.bgImageOpacity)}" '
          'href="data:image/png;base64,$bgPng"/>',
        );
        final margin = renderer.bgMarginRect(l, innerRect);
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

    if (config.outlineEnabled) {
      body.write('</g>');
      Future<void> writeSlot({
        required String idPrefix,
        required ui.Rect rect,
        required QrOutlineSlot slot,
        required List<QrSourceImage?> slotImgs,
        required bool isStandee,
      }) async {
        for (var i = 0; i < QrOutlineSlot.maxBannerImages; i++) {
          final slotImg = i < slotImgs.length ? slotImgs[i] : null;
          final imgDst = renderer.slotImageRectFor(slot.imageConfig(i), rect, slotImg);
          if (slotImg == null || imgDst == null) continue;
          final imgClipId = '${idPrefix}Img${i}Clip';
          final r = imgDst.height * 0.16;
          defs.write(
            '<clipPath id="$imgClipId"><rect x="${n(imgDst.left)}" y="${n(imgDst.top)}" '
            'width="${n(imgDst.width)}" height="${n(imgDst.height)}" rx="${n(r)}"/></clipPath>',
          );
          final png = base64Encode(await slotImg.pngBytes());
          body.write(
            '<g clip-path="url(#$imgClipId)"><image x="${n(imgDst.left)}" y="${n(imgDst.top)}" '
            'width="${n(imgDst.width)}" height="${n(imgDst.height)}" preserveAspectRatio="none" '
            'href="data:image/png;base64,$png"/></g>',
          );
        }

        final card = isStandee ? renderer.footerCard : null;
        if (card != null) {
          final h = rect.height;
          final scale = slot.textScale.clamp(0.6, 1.6);
          final padX = cw * 0.06;
          final anchor = switch (slot.align) {
            OutlineAlign.left => 'start',
            OutlineAlign.center => 'middle',
            OutlineAlign.right => 'end',
          };
          final baseX = switch (slot.align) {
            OutlineAlign.left => rect.left + padX,
            OutlineAlign.center => rect.center.dx,
            OutlineAlign.right => rect.right - padX,
          };
          final dx = slot.textOffsetX * (rect.width * 0.24);
          final dy = slot.textOffsetY * (rect.height * 0.20);
          final ax = baseX + dx;

          final titleSize = (cw * 0.048 * scale).clamp(cw * 0.022, h * 0.36);
          final subSize = (cw * 0.033 * scale).clamp(cw * 0.016, h * 0.24);
          final capSize = (cw * 0.025 * scale).clamp(cw * 0.014, h * 0.20);
          final badgeSize = (cw * 0.036 * scale).clamp(cw * 0.018, h * 0.28);

          final hasBadge = card.badge != null;
          final hasSub = card.subtitle != null;
          final contentH =
              titleSize + (hasSub ? h * 0.06 + subSize : 0.0) + h * 0.09 + (hasBadge ? badgeSize + h * 0.10 : capSize);
          final startY = rect.center.dy - contentH / 2 + dy;
          final maxTextW = math.min(
            rect.width - padX * 2,
            math.max(
              card.title.length * titleSize * 0.58,
              math.max(
                (card.subtitle?.length ?? 0) * subSize * 0.58,
                (hasBadge ? card.badge!.length * badgeSize * 0.62 + cw * 0.076 : card.caption.length * capSize * 0.58),
              ),
            ),
          );
          final leftBoxX = switch (slot.align) {
            OutlineAlign.left => ax,
            OutlineAlign.center => ax - maxTextW / 2,
            OutlineAlign.right => ax - maxTextW,
          };
          final blockBounds = ui.Rect.fromLTWH(leftBoxX, startY, maxTextW, contentH);

          if (slot.sketchStyle) {
            final box = blockBounds.inflate(cw * 0.022);
            final rx = cw * 0.018;
            final lightText = relativeLuminance(slot.textFill.primary.toARGB32()) > 0.65;
            final fillHex = lightText ? '#1E1E1E' : '#FAF7F0';
            final strokeHex = lightText ? '#FFE66D' : '#1E1E1E';
            final shOff = math.max(1.5, cw * 0.008);
            body.write(
              '<rect x="${n(box.left + shOff)}" y="${n(box.top + shOff)}" width="${n(box.width)}" '
              'height="${n(box.height)}" rx="${n(rx)}" fill="$strokeHex"/>',
            );
            body.write(
              '<rect x="${n(box.left)}" y="${n(box.top)}" width="${n(box.width)}" '
              'height="${n(box.height)}" rx="${n(rx)}" fill="$fillHex" stroke="$strokeHex" '
              'stroke-width="${n(math.max(1.2, cw * 0.004))}"/>',
            );
          }

          final textAttr = fillAttr(slot.textFill, blockBounds);
          final mutedAttr = slot.textFill.isGradient ? textAttr : '$textAttr fill-opacity="0.78"';
          final styleAttr = slot.italic ? ' font-style="italic"' : '';
          final titleWeight = slot.bold ? '800' : '600';
          final subWeight = slot.bold ? '600' : '400';
          final capWeight = slot.bold ? '700' : '500';

          var cy = startY + titleSize * 0.85;
          body.write(
            '<text x="${n(ax)}" y="${n(cy)}" text-anchor="$anchor" font-family="sans-serif" '
            'font-size="${n(titleSize)}" font-weight="$titleWeight"$styleAttr $textAttr>${_xmlEscape(card.title)}</text>',
          );
          if (hasSub) {
            cy += h * 0.06 + subSize;
            body.write(
              '<text x="${n(ax)}" y="${n(cy)}" text-anchor="$anchor" font-family="monospace" '
              'font-size="${n(subSize)}" font-weight="$subWeight"$styleAttr $mutedAttr>'
              '${_xmlEscape(card.subtitle!)}</text>',
            );
          }
          if (hasBadge) {
            final pillW = math.min(rect.width - padX * 2, cw * 0.34 * scale);
            final pillH = badgeSize + h * 0.10;
            final pillY = startY + contentH - pillH;
            final pillX = switch (slot.align) {
              OutlineAlign.left => ax,
              OutlineAlign.center => ax - pillW / 2,
              OutlineAlign.right => ax - pillW,
            };
            body.write(
              '<rect x="${n(pillX)}" y="${n(pillY)}" width="${n(pillW)}" height="${n(pillH)}" '
              'rx="${n(cw * 0.015)}" fill="#FFE66D" stroke="#1E1E1E" stroke-width="${n(cw * 0.004)}"/>',
            );
            body.write(
              '<text x="${n(pillX + pillW / 2)}" y="${n(pillY + pillH * 0.68)}" text-anchor="middle" '
              'font-family="monospace" font-size="${n(badgeSize)}" font-weight="$titleWeight"$styleAttr fill="#1E1E1E">'
              '${_xmlEscape(card.badge!)}</text>',
            );
          } else {
            cy = startY + contentH - capSize * 0.15;
            body.write(
              '<text x="${n(ax)}" y="${n(cy)}" text-anchor="$anchor" font-family="monospace" '
              'font-size="${n(capSize)}" font-weight="$capWeight"$styleAttr $mutedAttr>'
              '${_xmlEscape(card.caption)}</text>',
            );
          }
          return;
        }

        final text = slot.text.trim();
        if (text.isEmpty) return;
        final fontSize = (cw * 0.056 * slot.textScale).clamp(cw * 0.024, rect.height * 0.68);
        final padX = cw * 0.03;
        final anchor = switch (slot.align) {
          OutlineAlign.left => 'start',
          OutlineAlign.center => 'middle',
          OutlineAlign.right => 'end',
        };
        final baseX = switch (slot.align) {
          OutlineAlign.left => rect.left + padX,
          OutlineAlign.center => rect.center.dx,
          OutlineAlign.right => rect.right - padX,
        };
        final tx = baseX + slot.textOffsetX * (rect.width * 0.30);
        final ty = rect.center.dy + slot.textOffsetY * (rect.height * 0.25);
        final estW = math.min(rect.width - padX * 2, text.length * fontSize * 0.62);
        final leftBoxX = switch (slot.align) {
          OutlineAlign.left => tx,
          OutlineAlign.center => tx - estW / 2,
          OutlineAlign.right => tx - estW,
        };
        final textBounds = ui.Rect.fromCenter(
          center: ui.Offset(leftBoxX + estW / 2, ty),
          width: estW,
          height: fontSize * 1.15,
        );

        if (slot.sketchStyle) {
          final box = textBounds.inflate(fontSize * 0.32);
          final rx = cw * 0.014;
          final lightText = relativeLuminance(slot.textFill.primary.toARGB32()) > 0.65;
          final fillHex = lightText ? '#1E1E1E' : '#FAF7F0';
          final strokeHex = lightText ? '#FFE66D' : '#1E1E1E';
          final shOff = math.max(1.5, cw * 0.008);
          body.write(
            '<rect x="${n(box.left + shOff)}" y="${n(box.top + shOff)}" width="${n(box.width)}" '
            'height="${n(box.height)}" rx="${n(rx)}" fill="$strokeHex"/>',
          );
          body.write(
            '<rect x="${n(box.left)}" y="${n(box.top)}" width="${n(box.width)}" '
            'height="${n(box.height)}" rx="${n(rx)}" fill="$fillHex" stroke="$strokeHex" '
            'stroke-width="${n(math.max(1.2, cw * 0.004))}"/>',
          );
        }

        final family = slot.sketchStyle ? 'monospace' : 'sans-serif';
        final weight = slot.bold ? '800' : '500';
        final style = slot.italic ? ' font-style="italic"' : '';
        body.write(
          '<text x="${n(tx)}" y="${n(ty)}" dominant-baseline="central" text-anchor="$anchor" '
          'font-family="$family" font-size="${n(fontSize)}" font-weight="$weight"$style '
          '${fillAttr(slot.textFill, textBounds)}>${_xmlEscape(text)}</text>',
        );
      }

      if (config.hasAboveSlot) {
        await writeSlot(
          idPrefix: 'above',
          rect: renderer.aboveBannerRect(cw, ch),
          slot: config.outlineAbove,
          slotImgs: [aboveImage, aboveImage2],
          isStandee: QrArtRenderer.slotHasBasicLabel(config, isTop: true),
        );
      }
      if (config.hasBeneathSlot) {
        await writeSlot(
          idPrefix: 'beneath',
          rect: renderer.beneathBannerRect(cw, ch),
          slot: config.outlineBeneath,
          slotImgs: [beneathImage, beneathImage2],
          isStandee: QrArtRenderer.slotHasBasicLabel(config, isTop: false),
        );
      }
    }

    final out = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8"?>\n')
      ..write(
        '<svg xmlns="http://www.w3.org/2000/svg" width="$size" height="$totalH" '
        'viewBox="0 0 $size $totalH" shape-rendering="geometricPrecision">',
      )
      ..write('<!-- QR v${matrix.version} · ECC ${matrix.ecc.letter} · ${matrix.size}x${matrix.size} modules -->');
    if (renderer.hasShadowFrame && config.transparentBackground) {
      final rx = isSketch ? cw * 0.035 : cw * 0.022;
      defs.write(
        '<mask id="shadowCut">'
        '<rect x="0" y="0" width="$size" height="$totalH" fill="#FFFFFF"/>'
        '<rect x="0" y="0" width="${n(cw)}" height="${n(ch)}" rx="${n(rx)}" fill="#000000"/>'
        '</mask>',
      );
    }
    if (defs.isNotEmpty) out.write('<defs>$defs</defs>');
    if (renderer.hasShadowFrame) {
      final rx = isSketch ? cw * 0.035 : cw * 0.022;
      final maskAttr = config.transparentBackground ? ' mask="url(#shadowCut)"' : '';
      out.write(
        '<rect x="${n(sh)}" y="${n(sh)}" width="${n(cw)}" height="${n(ch)}" '
        'rx="${n(rx)}" fill="#1E1E1E"$maskAttr/>',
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
      case QrFrameStyle.bubble:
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
        final qrBox = renderer.qrApertureRect(cw, ch);
        final winRect = renderer.config.outlineEnabled
            ? qrBox.deflate(cw * 0.006)
            : ui.Rect.fromLTWH(winInset, winInset, cw - winInset * 2, cw - winInset * 2);
        out.write(
          '<rect x="${n(winRect.left)}" y="${n(winRect.top)}" width="${n(winRect.width)}" height="${n(winRect.height)}" '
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
    QrSourceImage? outlineImage,
    QrSourceImage? aboveImage,
    QrSourceImage? aboveImage2,
    QrSourceImage? beneathImage,
    QrSourceImage? beneathImage2,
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
          outlineImage: outlineImage,
          aboveImage: aboveImage,
          aboveImage2: aboveImage2,
          beneathImage: beneathImage,
          beneathImage2: beneathImage2,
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
          outlineImage: outlineImage,
          aboveImage: aboveImage,
          aboveImage2: aboveImage2,
          beneathImage: beneathImage,
          beneathImage2: beneathImage2,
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
