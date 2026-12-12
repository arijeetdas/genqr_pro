import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show immutable;
import 'package:zxing2/qrcode.dart';

import '../models/qr_design_config.dart';

enum QrCloneStatus {
  noneFound,
  multipleFound,
  singleFound,
}

@immutable
class QrDecodedPayload {
  const QrDecodedPayload({
    required this.rawBytes,
    required this.rawText,
    this.eci,
    this.version,
    this.ecLevel,
  });

  /// Exact payload bytes extracted without UTF-8 loss or re-encoding changes.
  final Uint8List rawBytes;

  /// ZXing text interpretation (may contain replacement characters for binary).
  final String rawText;

  /// Extended Channel Interpretation value if explicitly set in the symbol.
  final int? eci;

  final int? version;
  final String? ecLevel;

  /// True when [rawBytes] decodes cleanly as printable UTF-8 text.
  bool get isPrintableUtf8 {
    if (rawBytes.isEmpty) return false;
    try {
      final decoded = utf8.decode(rawBytes, allowMalformed: false);
      return decoded.runes.every(
        (r) => r == 9 || r == 10 || r == 13 || (r >= 32 && r != 127),
      );
    } catch (_) {
      return false;
    }
  }

  String get displayText => QrContent.formatRawBytesPreview(rawBytes);
}

@immutable
class QrCloneAnalysis {
  const QrCloneAnalysis({
    required this.status,
    required this.detectedCount,
    this.payload,
    this.suggestedContent,
  });

  final QrCloneStatus status;
  final int detectedCount;
  final QrDecodedPayload? payload;
  final QrContent? suggestedContent;
}

/// Offline QR Clone pre-import scanner, multi-QR detector, raw-byte bitstream
/// extractor, and content auto-classifier.
abstract final class QrCloneService {
  static const String _alphaNumTable =
      r'0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ $%*+-./:';

  /// Decodes arbitrary image bytes (PNG, JPEG, WebP, etc.) and verifies that
  /// the image contains exactly one QR code before importing its raw bytes.
  static Future<QrCloneAnalysis> analyzeImageBytes(
    Uint8List imageBytes, {
    bool allowProTypes = true,
  }) async {
    final primary = await _decodeImagePixels(imageBytes, maxSide: 1800);
    if (primary == null) {
      return const QrCloneAnalysis(status: QrCloneStatus.noneFound, detectedCount: 0);
    }

    var analysis = analyzeRgba(
      primary.rgba,
      primary.width,
      primary.height,
      allowProTypes: allowProTypes,
    );

    // If downscaled pass missed a small/dense QR on a huge photo, retry once
    // at native resolution (capped only at 3200px to guard memory).
    if (analysis.status == QrCloneStatus.noneFound && primary.wasScaled) {
      final full = await _decodeImagePixels(imageBytes, maxSide: 3200);
      if (full != null) {
        analysis = analyzeRgba(
          full.rgba,
          full.width,
          full.height,
          allowProTypes: allowProTypes,
        );
      }
    }
    return analysis;
  }

  static Future<({Uint8List rgba, int width, int height, bool wasScaled})?>
      _decodeImagePixels(Uint8List bytes, {required int maxSide}) async {
    try {
      final probe = await ui.instantiateImageCodec(bytes);
      final probeFrame = await probe.getNextFrame();
      final srcW = probeFrame.image.width;
      final srcH = probeFrame.image.height;
      final longest = math.max(srcW, srcH);

      ui.Image img = probeFrame.image;
      var wasScaled = false;
      probe.dispose();

      if (longest > maxSide && srcW > 0 && srcH > 0) {
        img.dispose();
        wasScaled = true;
        final codec = await ui.instantiateImageCodec(
          bytes,
          targetWidth: srcW >= srcH ? maxSide : null,
          targetHeight: srcH > srcW ? maxSide : null,
        );
        final frame = await codec.getNextFrame();
        img = frame.image;
        codec.dispose();
      }

      final w = img.width;
      final h = img.height;
      final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      img.dispose();
      if (data == null) return null;
      return (rgba: data.buffer.asUint8List(), width: w, height: h, wasScaled: wasScaled);
    } catch (_) {
      return null;
    }
  }

  /// Synchronous pixel-level analysis used both by image import and unit tests.
  /// Detects 0, 1, or multiple (2+) QR codes inside an image even alongside
  /// non-QR artwork or text.
  static QrCloneAnalysis analyzeRgba(
    Uint8List rgba,
    int width,
    int height, {
    bool allowProTypes = true,
  }) {
    if (width <= 0 || height <= 0 || rgba.length < width * height * 4) {
      return const QrCloneAnalysis(status: QrCloneStatus.noneFound, detectedCount: 0);
    }

    final px = rgbaToLuminancePixels(rgba, width, height);
    final workPx = Int32List.fromList(px);
    final found = <Result>[];

    // 1. Full-frame iterative pass: finds primary QR, masks its oriented quad,
    //    then probes remaining canvas for a second QR (normal or inverted).
    while (found.length < 2) {
      final res = decodePixels(
        workPx,
        width,
        height,
        tryInverted: true,
      );
      if (res == null) break;
      found.add(res);
      if (found.length >= 2) {
        return QrCloneAnalysis(
          status: QrCloneStatus.multipleFound,
          detectedCount: found.length,
        );
      }
      _maskQrRegion(workPx, width, height, res);
    }

    // 2. Overlapping tile sweep: catches small QRs inside posters, collage
    //    screenshots, or second QRs hidden beside larger codes.
    //    Because any already-found QR is wiped out of `workPx`, tiles cannot
    //    double-count it.
    if (width >= 120 && height >= 120) {
      const rois = <(double, double, double, double)>[
        (0.00, 0.00, 0.62, 0.62),
        (0.38, 0.00, 1.00, 0.62),
        (0.00, 0.38, 0.62, 1.00),
        (0.38, 0.38, 1.00, 1.00),
        (0.18, 0.18, 0.82, 0.82),
      ];
      for (final (x0f, y0f, x1f, y1f) in rois) {
        final x0 = (x0f * width).floor().clamp(0, width - 1);
        final y0 = (y0f * height).floor().clamp(0, height - 1);
        final x1 = (x1f * width).ceil().clamp(x0 + 1, width);
        final y1 = (y1f * height).ceil().clamp(y0 + 1, height);
        final tw = x1 - x0;
        final th = y1 - y0;
        if (tw < 48 || th < 48) continue;

        // Up to 2 checks per tile so two small codes sharing one quadrant are caught.
        for (var pass = 0; pass < 2; pass++) {
          final tile = _slicePixels(workPx, width, x0, y0, tw, th);
          if (_isUniform(tile)) break;
          final res = decodePixels(tile, tw, th, tryInverted: true);
          if (res == null) break;

          final shifted = _shiftResultPoints(res, x0.toDouble(), y0.toDouble());
          found.add(shifted);
          if (found.length >= 2) {
            return QrCloneAnalysis(
              status: QrCloneStatus.multipleFound,
              detectedCount: found.length,
            );
          }
          _maskQrRegion(workPx, width, height, shifted);
        }
      }
    }

    if (found.isEmpty) {
      return const QrCloneAnalysis(status: QrCloneStatus.noneFound, detectedCount: 0);
    }

    final payload = extractDecodedPayload(found.single);
    if (payload.rawBytes.isEmpty) {
      return const QrCloneAnalysis(status: QrCloneStatus.noneFound, detectedCount: 0);
    }

    final suggested = classifyAndPopulate(payload, allowProTypes: allowProTypes);
    return QrCloneAnalysis(
      status: QrCloneStatus.singleFound,
      detectedCount: 1,
      payload: payload,
      suggestedContent: suggested,
    );
  }

  /// Composites RGBA bytes onto white into packed ARGB ints expected by ZXing.
  static Int32List rgbaToLuminancePixels(Uint8List rgba, int width, int height) {
    final count = width * height;
    final px = Int32List(count);
    for (var i = 0; i < count; i++) {
      final base = i * 4;
      final a = rgba[base + 3];
      if (a == 255) {
        px[i] = (0xFF << 24) |
            (rgba[base] << 16) |
            (rgba[base + 1] << 8) |
            rgba[base + 2];
      } else {
        final af = a / 255.0;
        int ch(int v) => (v * af + 255.0 * (1.0 - af)).round();
        px[i] = (0xFF << 24) |
            (ch(rgba[base]) << 16) |
            (ch(rgba[base + 1]) << 8) |
            ch(rgba[base + 2]);
      }
    }
    return px;
  }

  /// Decodes a single QR code `Result` from ARGB pixels using ZXing.
  static Result? decodePixels(
    Int32List px,
    int width,
    int height, {
    bool tryInverted = false,
  }) {
    final source = RGBLuminanceSource(width, height, px);
    final hints = DecodeHints()..put(DecodeHintType.tryHarder);
    final reader = QRCodeReader();

    Result? trySource(LuminanceSource src) {
      try {
        return reader.decode(BinaryBitmap(HybridBinarizer(src)), hints: hints);
      } on ReaderException {
        try {
          return reader.decode(
            BinaryBitmap(GlobalHistogramBinarizer(src)),
            hints: hints,
          );
        } on ReaderException {
          return null;
        }
      }
    }

    final normal = trySource(source);
    if (normal != null || !tryInverted) return normal;
    return trySource(InvertedLuminanceSource(source));
  }

  /// Convenience decoder returning [QrDecodedPayload] directly from RGBA pixels.
  static QrDecodedPayload? decodePayloadRgba(
    Uint8List rgba,
    int width,
    int height, {
    bool tryInverted = false,
  }) {
    final px = rgbaToLuminancePixels(rgba, width, height);
    final res = decodePixels(px, width, height, tryInverted: tryInverted);
    if (res == null) return null;
    return extractDecodedPayload(res);
  }

  /// Extracts exact unmodified payload bytes from ZXing's decoded [Result] by
  /// parsing ISO-18004 data segments directly from [Result.rawBytes].
  static QrDecodedPayload extractDecodedPayload(Result result) {
    final ecLevel = result.resultMetadata[ResultMetadataType.errorCorrectionLevel]?.toString();
    final version = result.version;
    final codewordInt8 = result.rawBytes;

    if (codewordInt8 != null && version != null && version >= 1 && version <= 40) {
      final parsed = _parseBitstreamSegments(codewordInt8, version);
      if (parsed != null && parsed.bytes.isNotEmpty) {
        return QrDecodedPayload(
          rawBytes: parsed.bytes,
          rawText: result.text,
          eci: parsed.eci,
          version: version,
          ecLevel: ecLevel,
        );
      }
    }

    // Fallback when bitstream metadata isn't available or uses Kanji/Hanzi modes.
    final byteSegs = result.resultMetadata[ResultMetadataType.byteSegments];
    if (byteSegs is List && byteSegs.isNotEmpty) {
      final builder = BytesBuilder(copy: false);
      for (final seg in byteSegs) {
        if (seg is List<int>) {
          for (final b in seg) {
            builder.addByte(b & 0xFF);
          }
        }
      }
      final combined = builder.toBytes();
      if (combined.isNotEmpty && result.text.length <= combined.length + 4) {
        return QrDecodedPayload(
          rawBytes: combined,
          rawText: result.text,
          version: version,
          ecLevel: ecLevel,
        );
      }
    }

    return QrDecodedPayload(
      rawBytes: Uint8List.fromList(utf8.encode(result.text)),
      rawText: result.text,
      version: version,
      ecLevel: ecLevel,
    );
  }

  static ({Uint8List bytes, int? eci})? _parseBitstreamSegments(
    Int8List signedCodewords,
    int version,
  ) {
    final codewords = Uint8List(signedCodewords.length);
    for (var i = 0; i < signedCodewords.length; i++) {
      codewords[i] = signedCodewords[i] & 0xFF;
    }

    final reader = _BitReader(codewords);
    final builder = BytesBuilder(copy: false);
    int? activeEci;
    final eciValues = <int>{};

    int countBitsFor(int modeBits) {
      final tier = version <= 9 ? 0 : (version <= 26 ? 1 : 2);
      return switch (modeBits) {
        0x1 => const [10, 12, 14][tier], // Numeric
        0x2 => const [9, 11, 13][tier], // Alphanumeric
        0x4 => const [8, 16, 16][tier], // Byte
        0x8 || 0xD => const [8, 10, 12][tier], // Kanji / Hanzi
        _ => 0,
      };
    }

    try {
      while (reader.available >= 4) {
        final mode = reader.readBits(4);
        if (mode == 0x0) break; // Terminator

        switch (mode) {
          case 0x3: // Structured append: skip 16 bits
            if (reader.available < 16) return null;
            reader.readBits(16);
            break;
          case 0x5: // FNC1 1st
          case 0x9: // FNC1 2nd
            break;
          case 0x7: // ECI
            final eci = _readEci(reader);
            if (eci == null) return null;
            activeEci = eci;
            eciValues.add(eci);
            break;
          case 0x1: // Numeric
            final cBits = countBitsFor(mode);
            if (reader.available < cBits) return null;
            var count = reader.readBits(cBits);
            while (count >= 3) {
              if (reader.available < 10) return null;
              final v = reader.readBits(10);
              if (v >= 1000) return null;
              builder.addByte(0x30 + (v ~/ 100));
              builder.addByte(0x30 + ((v ~/ 10) % 10));
              builder.addByte(0x30 + (v % 10));
              count -= 3;
            }
            if (count == 2) {
              if (reader.available < 7) return null;
              final v = reader.readBits(7);
              if (v >= 100) return null;
              builder.addByte(0x30 + (v ~/ 10));
              builder.addByte(0x30 + (v % 10));
            } else if (count == 1) {
              if (reader.available < 4) return null;
              final v = reader.readBits(4);
              if (v >= 10) return null;
              builder.addByte(0x30 + v);
            }
            break;
          case 0x2: // Alphanumeric
            final cBits = countBitsFor(mode);
            if (reader.available < cBits) return null;
            var count = reader.readBits(cBits);
            while (count > 1) {
              if (reader.available < 11) return null;
              final v = reader.readBits(11);
              final a = v ~/ 45;
              final b = v % 45;
              if (a >= _alphaNumTable.length || b >= _alphaNumTable.length) return null;
              builder.addByte(_alphaNumTable.codeUnitAt(a));
              builder.addByte(_alphaNumTable.codeUnitAt(b));
              count -= 2;
            }
            if (count == 1) {
              if (reader.available < 6) return null;
              final v = reader.readBits(6);
              if (v >= _alphaNumTable.length) return null;
              builder.addByte(_alphaNumTable.codeUnitAt(v));
            }
            break;
          case 0x4: // Byte (exact 8-bit payload)
            final cBits = countBitsFor(mode);
            if (reader.available < cBits) return null;
            final count = reader.readBits(cBits);
            if (reader.available < count * 8) return null;
            for (var i = 0; i < count; i++) {
              builder.addByte(reader.readBits(8));
            }
            break;
          case 0x8: // Kanji
          case 0xD: // Hanzi
            // Kanji / Hanzi rely on Shift_JIS / GB18030 tables; let fallback use result.text.
            return null;
          default:
            return null;
        }
      }
      final out = builder.toBytes();
      if (out.isEmpty) return null;
      return (bytes: out, eci: eciValues.length == 1 ? activeEci : null);
    } catch (_) {
      return null;
    }
  }

  static int? _readEci(_BitReader reader) {
    if (reader.available < 8) return null;
    final first = reader.readBits(8);
    if ((first & 0x80) == 0) return first & 0x7F;
    if ((first & 0xC0) == 0x80) {
      if (reader.available < 8) return null;
      return ((first & 0x3F) << 8) | reader.readBits(8);
    }
    if ((first & 0xE0) == 0xC0) {
      if (reader.available < 16) return null;
      return ((first & 0x1F) << 16) | reader.readBits(16);
    }
    return null;
  }

  /// Automatically identifies if decoded bytes represent an app-supported type
  /// (pre-filling its fields while preserving exact [rawBytes] and [rawEci]),
  /// or categorizes encrypted / binary / custom payloads as [QrContentType.others].
  static QrContent classifyAndPopulate(
    QrDecodedPayload payload, {
    bool allowProTypes = true,
  }) {
    final raw = payload.rawBytes;
    final eci = payload.eci;

    if (!payload.isPrintableUtf8) {
      return QrContent(
        type: QrContentType.others,
        rawBytes: raw,
        rawEci: eci,
      );
    }

    final text = utf8.decode(raw, allowMalformed: false);

    // 1. Wi-Fi (WIFI:T:...;S:...;P:...;H:...;;)
    final wifi = _tryParseWifi(text, raw, eci);
    if (wifi != null) return wifi;

    // 2. UPI Payment (upi://pay?pa=...)
    final upi = _tryParseUpi(text, raw, eci);
    if (upi != null) return upi;

    // 3. vCard Contact (BEGIN:VCARD ...)
    if (text.trimLeft().toUpperCase().startsWith('BEGIN:VCARD')) {
      if (!allowProTypes) {
        return QrContent(type: QrContentType.others, rawBytes: raw, rawEci: eci);
      }
      final vc = _tryParseVCard(text, raw, eci);
      if (vc != null) return vc;
    }

    // 4. SMS (SMSTO:num:msg or sms:num?body=msg)
    final lower = text.toLowerCase();
    if (lower.startsWith('smsto:') || lower.startsWith('sms:')) {
      if (!allowProTypes) {
        return QrContent(type: QrContentType.others, rawBytes: raw, rawEci: eci);
      }
      final sms = _tryParseSms(text, raw, eci);
      if (sms != null) return sms;
    }

    // 5. Email (mailto:... or MATMSG:...)
    final email = _tryParseEmail(text, raw, eci);
    if (email != null) return email;

    // 6. Phone (tel:...)
    if (lower.startsWith('tel:')) {
      final numPart = text.substring(4).trim();
      if (numPart.isNotEmpty) {
        return QrContent(
          type: QrContentType.phone,
          phone: numPart,
          phoneIncludeTel: true,
          rawBytes: raw,
          rawEci: eci,
        );
      }
    }

    // 7. Web URL (http:// or https://)
    final trimmed = text.trim();
    if (!trimmed.contains('\n') && !trimmed.contains('\r')) {
      final uri = Uri.tryParse(trimmed);
      if (uri != null &&
          (uri.scheme.toLowerCase() == 'http' || uri.scheme.toLowerCase() == 'https') &&
          uri.host.isNotEmpty) {
        return QrContent(
          type: QrContentType.url,
          url: trimmed,
          rawBytes: raw,
          rawEci: eci,
        );
      }
    }

    // 8. Printable UTF-8 Text
    return QrContent(
      type: QrContentType.text,
      text: text,
      rawBytes: raw,
      rawEci: eci,
    );
  }

  static QrContent? _tryParseWifi(String text, Uint8List raw, int? eci) {
    if (!text.toUpperCase().startsWith('WIFI:')) return null;
    final body = text.substring(5);
    final fields = <String, String>{};
    var i = 0;
    while (i < body.length) {
      final colon = body.indexOf(':', i);
      if (colon == -1) break;
      final key = body.substring(i, colon).trim().toUpperCase();
      final valBuf = StringBuffer();
      var j = colon + 1;
      while (j < body.length) {
        final ch = body[j];
        if (ch == r'\' && j + 1 < body.length) {
          valBuf.write(body[j + 1]);
          j += 2;
        } else if (ch == ';') {
          j++;
          break;
        } else {
          valBuf.write(ch);
          j++;
        }
      }
      if (key.isNotEmpty) {
        fields[key] = valBuf.toString();
      }
      i = j;
    }

    final ssid = fields['S'] ?? '';
    if (ssid.isEmpty) return null;
    final secRaw = (fields['T'] ?? '').toUpperCase();
    final sec = switch (secRaw) {
      'WEP' => WifiSecurity.wep,
      'NOPASS' || '' => WifiSecurity.none,
      _ => WifiSecurity.wpa,
    };
    final hidden = (fields['H'] ?? '').toLowerCase() == 'true' || fields['H'] == '1';
    return QrContent(
      type: QrContentType.wifi,
      wifiSsid: ssid,
      wifiPassword: fields['P'] ?? '',
      wifiSecurity: sec,
      wifiHidden: hidden,
      rawBytes: raw,
      rawEci: eci,
    );
  }

  static QrContent? _tryParseUpi(String text, Uint8List raw, int? eci) {
    final uri = Uri.tryParse(text.trim());
    if (uri == null ||
        uri.scheme.toLowerCase() != 'upi' ||
        uri.host.toLowerCase() != 'pay') {
      return null;
    }
    final pa = (uri.queryParameters['pa'] ?? '').trim();
    if (pa.isEmpty) return null;
    return QrContent(
      type: QrContentType.upi,
      upiId: pa,
      upiPayeeName: uri.queryParameters['pn'] ?? '',
      upiAmount: uri.queryParameters['am'] ?? '',
      upiNote: uri.queryParameters['tn'] ?? '',
      rawBytes: raw,
      rawEci: eci,
    );
  }

  static QrContent? _tryParseVCard(String text, Uint8List raw, int? eci) {
    final unfolded = text.replaceAll('\r\n ', '').replaceAll('\r\n\t', '');
    final lines = unfolded.split(RegExp(r'\r\n|\n|\r'));
    String firstName = '';
    String lastName = '';
    String fullName = '';
    String org = '';
    String title = '';
    String phone = '';
    String email = '';
    String url = '';
    String address = '';

    String unesc(String s) => s
        .replaceAll(r'\n', '\n')
        .replaceAll(r'\N', '\n')
        .replaceAll(r'\,', ',')
        .replaceAll(r'\;', ';')
        .replaceAll(r'\\', r'\');

    for (final line in lines) {
      final sep = line.indexOf(':');
      if (sep <= 0) continue;
      final prop = line.substring(0, sep).toUpperCase();
      final val = line.substring(sep + 1);
      final name = prop.split(';').first;
      switch (name) {
        case 'N':
          final parts = val.split(';');
          if (parts.isNotEmpty) lastName = unesc(parts[0]).trim();
          if (parts.length > 1) firstName = unesc(parts[1]).trim();
          break;
        case 'FN':
          fullName = unesc(val).trim();
          break;
        case 'ORG':
          org = unesc(val.replaceAll(';', ' ')).trim();
          break;
        case 'TITLE':
          title = unesc(val).trim();
          break;
        case 'TEL':
          if (phone.isEmpty) phone = val.trim();
          break;
        case 'EMAIL':
          if (email.isEmpty) email = val.trim();
          break;
        case 'URL':
          if (url.isEmpty) url = val.trim();
          break;
        case 'ADR':
          if (address.isEmpty) {
            final clean = val
                .split(';')
                .map(unesc)
                .map((p) => p.trim())
                .where((p) => p.isNotEmpty)
                .join(', ');
            address = clean;
          }
          break;
      }
    }

    if (firstName.isEmpty && lastName.isEmpty && fullName.isNotEmpty) {
      final parts = fullName.split(RegExp(r'\s+'));
      firstName = parts.first;
      if (parts.length > 1) lastName = parts.sublist(1).join(' ');
    }

    return QrContent(
      type: QrContentType.vcard,
      vcFirstName: firstName,
      vcLastName: lastName,
      vcOrg: org,
      vcTitle: title,
      vcPhone: phone,
      vcEmail: email,
      vcUrl: url,
      vcAddress: address,
      rawBytes: raw,
      rawEci: eci,
    );
  }

  static QrContent? _tryParseSms(String text, Uint8List raw, int? eci) {
    final lower = text.toLowerCase();
    if (lower.startsWith('smsto:')) {
      final rest = text.substring(6);
      final sep = rest.indexOf(':');
      final num = (sep == -1 ? rest : rest.substring(0, sep)).trim();
      if (num.isEmpty) return null;
      return QrContent(
        type: QrContentType.sms,
        smsNumber: num,
        smsMessage: sep == -1 ? '' : rest.substring(sep + 1),
        rawBytes: raw,
        rawEci: eci,
      );
    }
    if (lower.startsWith('sms:')) {
      final uri = Uri.tryParse(text);
      final num = uri?.path ?? text.substring(4).split('?').first;
      if (num.trim().isEmpty) return null;
      return QrContent(
        type: QrContentType.sms,
        smsNumber: num.trim(),
        smsMessage: uri?.queryParameters['body'] ?? '',
        rawBytes: raw,
        rawEci: eci,
      );
    }
    return null;
  }

  static QrContent? _tryParseEmail(String text, Uint8List raw, int? eci) {
    final lower = text.toLowerCase();
    if (lower.startsWith('mailto:')) {
      final uri = Uri.tryParse(text);
      final to = (uri != null && uri.path.isNotEmpty)
          ? uri.path
          : text.substring(7).split('?').first;
      if (to.trim().isEmpty) return null;
      return QrContent(
        type: QrContentType.email,
        emailTo: to.trim(),
        emailSubject: uri?.queryParameters['subject'] ?? '',
        emailBody: uri?.queryParameters['body'] ?? '',
        rawBytes: raw,
        rawEci: eci,
      );
    }
    if (text.toUpperCase().startsWith('MATMSG:')) {
      final mTo = RegExp(r'TO:([^;]*)', caseSensitive: false).firstMatch(text)?.group(1)?.trim() ?? '';
      if (mTo.isEmpty) return null;
      final mSub = RegExp(r'SUB:([^;]*)', caseSensitive: false).firstMatch(text)?.group(1) ?? '';
      final mBody = RegExp(r'BODY:([^;]*)', caseSensitive: false).firstMatch(text)?.group(1) ?? '';
      return QrContent(
        type: QrContentType.email,
        emailTo: mTo,
        emailSubject: mSub,
        emailBody: mBody,
        rawBytes: raw,
        rawEci: eci,
      );
    }
    return null;
  }

  // -------------------------------------------------------------------------
  // Spatial masking & tile utilities for reliable multi-QR detection
  // -------------------------------------------------------------------------

  static void _maskQrRegion(Int32List px, int w, int h, Result r) {
    final pts = r.resultPoints;
    if (pts.isEmpty) return;

    // QR finder centres returned by ZXing are ordered [bottomLeft, topLeft, topRight(, alignment)].
    if (pts.length >= 3) {
      final bl = pts[0];
      final tl = pts[1];
      final tr = pts[2];
      final dim = ((r.version ?? 3) * 4 + 17).clamp(21, 177);
      final spanMods = math.max(14, dim - 7).toDouble();

      final ux = tr.x - tl.x;
      final uy = tr.y - tl.y;
      final vx = bl.x - tl.x;
      final vy = bl.y - tl.y;
      final det = ux * vy - uy * vx;

      if (det.abs() > 1e-3) {
        // Expand outward past the 3.5-module finder half-width + quiet margin.
        final margin = 4.6 / spanMods;
        final lo = -margin;
        final hi = 1.0 + margin + (1.2 / spanMods);

        final corners = <(double, double)>[
          (tl.x + lo * ux + lo * vx, tl.y + lo * uy + lo * vy),
          (tl.x + hi * ux + lo * vx, tl.y + hi * uy + lo * vy),
          (tl.x + lo * ux + hi * vx, tl.y + lo * uy + hi * vy),
          (tl.x + hi * ux + hi * vx, tl.y + hi * uy + hi * vy),
        ];
        final minX = corners.map((c) => c.$1).reduce(math.min).floor().clamp(0, w - 1);
        final maxX = corners.map((c) => c.$1).reduce(math.max).ceil().clamp(0, w - 1);
        final minY = corners.map((c) => c.$2).reduce(math.min).floor().clamp(0, h - 1);
        final maxY = corners.map((c) => c.$2).reduce(math.max).ceil().clamp(0, h - 1);

        final invDet = 1.0 / det;
        for (var y = minY; y <= maxY; y++) {
          final dy = y - tl.y;
          final rowOff = y * w;
          for (var x = minX; x <= maxX; x++) {
            final dx = x - tl.x;
            final alpha = (dx * vy - dy * vx) * invDet;
            final beta = (ux * dy - uy * dx) * invDet;
            if (alpha >= lo && alpha <= hi && beta >= lo && beta <= hi) {
              px[rowOff + x] = 0xFFFFFFFF;
            }
          }
        }
        return;
      }
    }

    // Fallback axis-aligned bounding mask.
    var minX = pts.first.x;
    var maxX = pts.first.x;
    var minY = pts.first.y;
    var maxY = pts.first.y;
    for (final p in pts) {
      minX = math.min(minX, p.x);
      maxX = math.max(maxX, p.x);
      minY = math.min(minY, p.y);
      maxY = math.max(maxY, p.y);
    }
    final padX = math.max(16.0, (maxX - minX) * 0.25);
    final padY = math.max(16.0, (maxY - minY) * 0.25);
    final x0 = (minX - padX).floor().clamp(0, w - 1);
    final x1 = (maxX + padX).ceil().clamp(0, w - 1);
    final y0 = (minY - padY).floor().clamp(0, h - 1);
    final y1 = (maxY + padY).ceil().clamp(0, h - 1);
    for (var y = y0; y <= y1; y++) {
      final rowOff = y * w;
      for (var x = x0; x <= x1; x++) {
        px[rowOff + x] = 0xFFFFFFFF;
      }
    }
  }

  static Int32List _slicePixels(
    Int32List src,
    int srcW,
    int x0,
    int y0,
    int w,
    int h,
  ) {
    final out = Int32List(w * h);
    for (var y = 0; y < h; y++) {
      final srcStart = (y0 + y) * srcW + x0;
      out.setRange(y * w, (y + 1) * w, src, srcStart);
    }
    return out;
  }

  static bool _isUniform(Int32List px) {
    if (px.isEmpty) return true;
    final first = px[0];
    final step = math.max(1, px.length ~/ 64);
    for (var i = step; i < px.length; i += step) {
      if (px[i] != first) return false;
    }
    return true;
  }

  static Result _shiftResultPoints(Result src, double dx, double dy) {
    final shifted = Result(
      src.text,
      src.rawBytes,
      src.format,
      points: [for (final p in src.resultPoints) ResultPoint(p.x + dx, p.y + dy)],
      numBits: src.numBits,
      time: src.time,
      version: src.version,
    );
    shifted.putAllMetadata(src.resultMetadata);
    return shifted;
  }
}

class _BitReader {
  _BitReader(this._bytes);

  final Uint8List _bytes;
  int _byteOffset = 0;
  int _bitOffset = 0;

  int get available => (_bytes.length - _byteOffset) * 8 - _bitOffset;

  int readBits(int numBits) {
    if (numBits < 1 || numBits > 32 || numBits > available) {
      throw ArgumentError('Invalid bit read: $numBits (avail $available)');
    }
    var result = 0;
    var n = numBits;
    if (_bitOffset > 0) {
      final bitsLeft = 8 - _bitOffset;
      final toRead = n < bitsLeft ? n : bitsLeft;
      final bitsToNotRead = bitsLeft - toRead;
      final mask = (0xFF >> (8 - toRead)) << bitsToNotRead;
      result = (_bytes[_byteOffset] & mask) >> bitsToNotRead;
      n -= toRead;
      _bitOffset += toRead;
      if (_bitOffset == 8) {
        _bitOffset = 0;
        _byteOffset++;
      }
    }
    while (n >= 8) {
      result = (result << 8) | _bytes[_byteOffset];
      _byteOffset++;
      n -= 8;
    }
    if (n > 0) {
      final bitsToNotRead = 8 - n;
      final mask = (0xFF >> bitsToNotRead) << bitsToNotRead;
      result = (result << n) | ((_bytes[_byteOffset] & mask) >> bitsToNotRead);
      _bitOffset += n;
    }
    return result;
  }
}
