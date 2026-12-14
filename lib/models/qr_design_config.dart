import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import '../config/app_brand.dart';
import '../engine/image_sampler.dart';
import '../engine/qr_matrix_service.dart';

export '../engine/qr_matrix_service.dart' show QrEcc;

// ---------------------------------------------------------------------------
// Enums
// ---------------------------------------------------------------------------

enum QrContentType {
  url('URL'),
  text('Text'),
  wifi('Wi-Fi'),
  email('Email'),
  phone('Phone'),
  upi('UPI'),
  sms('SMS', isPro: true),
  vcard('Contact', isPro: true),
  others('Others', isPro: true);

  const QrContentType(this.label, {this.isPro = false});
  final String label;
  final bool isPro;
}

enum WifiSecurity {
  wpa('WPA/WPA2', 'WPA'),
  wep('WEP', 'WEP'),
  none('None', 'nopass');

  const WifiSecurity(this.label, this.code);
  final String label;
  final String code;
}

enum ModuleShape {
  square('Square'),
  rounded('Rounded'),
  circle('Dots', isPro: true),
  diamond('Diamond', isPro: true),
  liquid('Liquid', isPro: true),
  halftone('Micro-Dot', isPro: true);

  const ModuleShape(this.label, {this.isPro = false});
  final String label;
  final bool isPro;
}

enum EyeShape {
  square('Square'),
  rounded('Rounded'),
  circle('Circle', isPro: true),
  leaf('Leaf', isPro: true),
  doubleInk('Double-Ink', isPro: true);

  const EyeShape(this.label, {this.isPro = false});
  final String label;
  final bool isPro;
}

enum FillKind {
  solid('Solid'),
  linear('Linear', isPro: true),
  radial('Radial', isPro: true);

  const FillKind(this.label, {this.isPro = false});
  final String label;
  final bool isPro;
}

enum ImageMode {
  none('None'),
  logo('Center Logo'),
  photoWeave('Photo-Weave', isPro: true);

  const ImageMode(this.label, {this.isPro = false});
  final String label;
  final bool isPro;
}

enum LogoMask {
  square('Square'),
  rounded('Rounded', isPro: true),
  circle('Circle', isPro: true);

  const LogoMask(this.label, {this.isPro = false});
  final String label;
  final bool isPro;
}

enum SubjectShape {
  ellipse('Ellipse'),
  rectangle('Rectangle'),
  off('Off');

  const SubjectShape(this.label);
  final String label;
}

enum ExportFormat {
  png('PNG'),
  svg('SVG', isPro: true);

  const ExportFormat(this.label, {this.isPro = false});
  final String label;
  final bool isPro;
}

enum QrFrameStyle {
  card('Card'),
  rounded('Rounded'),
  stamp('Stamp'),
  ticket('Ticket'),
  sketch('Sketch'),
  chamfer('Chamfer', isPro: true),
  polaroid('Polaroid', isPro: true),
  scallop('Scallop', isPro: true),
  plaque('Plaque', isPro: true),
  bubble('Bubble', isPro: true);

  const QrFrameStyle(this.label, {this.isPro = false});
  final String label;
  final bool isPro;
}

enum OutlinePlacement {
  beneath('Beneath'),
  above('Above'),
  both('Both');

  const OutlinePlacement(this.label);
  final String label;
}

enum OutlineAlign {
  left('Left'),
  center('Center'),
  right('Right');

  const OutlineAlign(this.label);
  final String label;
}

enum BackgroundMode {
  color('Solid'),
  gradient('Gradient', isPro: true),
  image('Image', isPro: true);

  const BackgroundMode(this.label, {this.isPro = false});
  final String label;
  final bool isPro;
}

// ---------------------------------------------------------------------------
// Content
// ---------------------------------------------------------------------------

@immutable
class QrContent {
  const QrContent({
    this.type = QrContentType.url,
    this.url = 'https://example.com',
    this.text = '',
    this.wifiSsid = '',
    this.wifiPassword = '',
    this.wifiSecurity = WifiSecurity.wpa,
    this.wifiHidden = false,
    this.emailTo = '',
    this.emailSubject = '',
    this.emailBody = '',
    this.phone = '',
    this.phoneIncludeTel = true,
    this.upiId = '',
    this.upiPayeeName = '',
    this.upiAmount = '',
    this.upiNote = '',
    this.smsNumber = '',
    this.smsMessage = '',
    this.vcFirstName = '',
    this.vcLastName = '',
    this.vcOrg = '',
    this.vcTitle = '',
    this.vcPhone = '',
    this.vcEmail = '',
    this.vcUrl = '',
    this.vcAddress = '',
    this.rawBytes,
    this.rawEci,
  });

  final QrContentType type;
  final String url;
  final String text;
  final String wifiSsid;
  final String wifiPassword;
  final WifiSecurity wifiSecurity;
  final bool wifiHidden;
  final String emailTo;
  final String emailSubject;
  final String emailBody;
  final String phone;
  final bool phoneIncludeTel;
  final String upiId;
  final String upiPayeeName;
  final String upiAmount;
  final String upiNote;
  final String smsNumber;
  final String smsMessage;
  final String vcFirstName;
  final String vcLastName;
  final String vcOrg;
  final String vcTitle;
  final String vcPhone;
  final String vcEmail;
  final String vcUrl;
  final String vcAddress;

  /// Exact raw byte payload preserved from QR Clone so arbitrary / encrypted
  /// bytes are never modified or lost by UTF-8 re-encoding.
  final Uint8List? rawBytes;

  /// Optional ECI designator associated with [rawBytes] (null = none / raw binary).
  final int? rawEci;

  bool get hasRawBytes => rawBytes != null && rawBytes!.isNotEmpty;
  bool get hasPayload => hasRawBytes || encode().isNotEmpty;

  QrContent copyWith({
    QrContentType? type,
    String? url,
    String? text,
    String? wifiSsid,
    String? wifiPassword,
    WifiSecurity? wifiSecurity,
    bool? wifiHidden,
    String? emailTo,
    String? emailSubject,
    String? emailBody,
    String? phone,
    bool? phoneIncludeTel,
    String? upiId,
    String? upiPayeeName,
    String? upiAmount,
    String? upiNote,
    String? smsNumber,
    String? smsMessage,
    String? vcFirstName,
    String? vcLastName,
    String? vcOrg,
    String? vcTitle,
    String? vcPhone,
    String? vcEmail,
    String? vcUrl,
    String? vcAddress,
    Uint8List? rawBytes,
    int? rawEci,
    bool clearRawBytes = false,
  }) {
    return QrContent(
      type: type ?? this.type,
      url: url ?? this.url,
      text: text ?? this.text,
      wifiSsid: wifiSsid ?? this.wifiSsid,
      wifiPassword: wifiPassword ?? this.wifiPassword,
      wifiSecurity: wifiSecurity ?? this.wifiSecurity,
      wifiHidden: wifiHidden ?? this.wifiHidden,
      emailTo: emailTo ?? this.emailTo,
      emailSubject: emailSubject ?? this.emailSubject,
      emailBody: emailBody ?? this.emailBody,
      phone: phone ?? this.phone,
      phoneIncludeTel: phoneIncludeTel ?? this.phoneIncludeTel,
      upiId: upiId ?? this.upiId,
      upiPayeeName: upiPayeeName ?? this.upiPayeeName,
      upiAmount: upiAmount ?? this.upiAmount,
      upiNote: upiNote ?? this.upiNote,
      smsNumber: smsNumber ?? this.smsNumber,
      smsMessage: smsMessage ?? this.smsMessage,
      vcFirstName: vcFirstName ?? this.vcFirstName,
      vcLastName: vcLastName ?? this.vcLastName,
      vcOrg: vcOrg ?? this.vcOrg,
      vcTitle: vcTitle ?? this.vcTitle,
      vcPhone: vcPhone ?? this.vcPhone,
      vcEmail: vcEmail ?? this.vcEmail,
      vcUrl: vcUrl ?? this.vcUrl,
      vcAddress: vcAddress ?? this.vcAddress,
      rawBytes: clearRawBytes ? null : (rawBytes ?? this.rawBytes),
      rawEci: clearRawBytes ? null : (rawEci ?? this.rawEci),
    );
  }

  /// The exact string written into the QR symbol ('' when incomplete).
  String encode() {
    switch (type) {
      case QrContentType.url:
        final u = url.trim();
        if (u.isEmpty) return '';
        final hasScheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.\-]*:').hasMatch(u);
        return hasScheme ? u : 'https://$u';
      case QrContentType.text:
        return text;
      case QrContentType.wifi:
        if (wifiSsid.isEmpty) return '';
        final b = StringBuffer('WIFI:T:${wifiSecurity.code};S:${_wifiEscape(wifiSsid)};');
        if (wifiSecurity != WifiSecurity.none && wifiPassword.isNotEmpty) {
          b.write('P:${_wifiEscape(wifiPassword)};');
        }
        if (wifiHidden) b.write('H:true;');
        b.write(';');
        return b.toString();
      case QrContentType.email:
        final to = emailTo.trim();
        if (to.isEmpty) return '';
        final params = <String>[
          if (emailSubject.isNotEmpty) 'subject=${Uri.encodeComponent(emailSubject)}',
          if (emailBody.isNotEmpty) 'body=${Uri.encodeComponent(emailBody)}',
        ];
        return 'mailto:$to${params.isEmpty ? '' : '?${params.join('&')}'}';
      case QrContentType.phone:
        final p = phone.replaceAll(RegExp(r'[\s()\-]'), '');
        if (p.isEmpty) return '';
        return phoneIncludeTel ? 'tel:$p' : p;
      case QrContentType.upi:
        final pa = upiId.trim();
        if (pa.isEmpty) return '';
        final pn = upiPayeeName.trim();
        final am = normalizedUpiAmount;
        final tn = upiNote.trim();
        return Uri(
          scheme: 'upi',
          host: 'pay',
          queryParameters: {
            'pa': pa,
            if (pn.isNotEmpty) 'pn': pn,
            if (am.isNotEmpty) 'am': am,
            'cu': 'INR',
            if (tn.isNotEmpty) 'tn': tn,
          },
        ).toString();
      case QrContentType.sms:
        final n = smsNumber.replaceAll(RegExp(r'[\s()\-]'), '');
        if (n.isEmpty) return '';
        return 'SMSTO:$n:$smsMessage';
      case QrContentType.vcard:
        if ([vcFirstName, vcLastName, vcOrg, vcPhone, vcEmail]
            .every((s) => s.trim().isEmpty)) {
          return '';
        }
        final full = '$vcFirstName $vcLastName'.trim();
        final lines = <String>[
          'BEGIN:VCARD',
          'VERSION:3.0',
          'N:${_vcEscape(vcLastName)};${_vcEscape(vcFirstName)};;;',
          'FN:${_vcEscape(full.isEmpty ? vcOrg : full)}',
          if (vcOrg.isNotEmpty) 'ORG:${_vcEscape(vcOrg)}',
          if (vcTitle.isNotEmpty) 'TITLE:${_vcEscape(vcTitle)}',
          if (vcPhone.isNotEmpty) 'TEL;TYPE=CELL:${vcPhone.trim()}',
          if (vcEmail.isNotEmpty) 'EMAIL:${vcEmail.trim()}',
          if (vcUrl.isNotEmpty) 'URL:${vcUrl.trim()}',
          if (vcAddress.isNotEmpty) 'ADR;TYPE=WORK:;;${_vcEscape(vcAddress)};;;;',
          'END:VCARD',
        ];
        return lines.join('\r\n');
      case QrContentType.others:
        final b = rawBytes;
        if (b == null || b.isEmpty) return '';
        return formatRawBytesPreview(b);
    }
  }

  /// Exact byte payload to encode into the QR symbol (`rawBytes` when preserved,
  /// otherwise UTF-8 bytes of [encode]).
  Uint8List resolvedRawBytes() {
    final b = rawBytes;
    if (b != null && b.isNotEmpty) return b;
    final s = encode();
    if (s.isEmpty) return Uint8List(0);
    return Uint8List.fromList(utf8.encode(s));
  }

  /// Encodes this content into a [QrMatrix], preserving [rawBytes] bit-for-bit
  /// when present.
  QrMatrix encodeMatrix(QrEcc ecc) {
    final b = rawBytes;
    if (b != null && b.isNotEmpty) {
      return QrMatrixService.encodeBytes(
        b,
        ecc,
        eci: rawEci,
        label: encode(),
      );
    }
    return QrMatrixService.encode(encode(), ecc);
  }

  /// Readable safe preview of [bytes] (UTF-8 when printable, else compact hex).
  static String formatRawBytesPreview(Uint8List bytes) {
    if (bytes.isEmpty) return '';
    try {
      final decoded = utf8.decode(bytes, allowMalformed: false);
      final isPrintable = decoded.runes.every(
        (r) => r == 9 || r == 10 || r == 13 || (r >= 32 && r != 127),
      );
      if (isPrintable && decoded.isNotEmpty) return decoded;
    } catch (_) {
      // Binary / encrypted bytes -> fall through to hex preview.
    }
    final hex = bytes
        .take(48)
        .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
        .join(' ');
    return bytes.length > 48 ? '$hex … (${bytes.length} B)' : hex;
  }

  /// Normalized positive INR amount string for UPI (`''` for open amount).
  String get normalizedUpiAmount {
    final raw = upiAmount.trim().replaceAll(RegExp(r'[,\s₹]'), '');
    if (raw.isEmpty) return '';
    final parsed = double.tryParse(raw);
    if (parsed == null || parsed <= 0) return '';
    return RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(raw) ? raw : parsed.toStringAsFixed(2);
  }

  static String _wifiEscape(String s) =>
      s.replaceAllMapped(RegExp(r'([\\;,:"])'), (m) => '\\${m[1]}');

  static String _vcEscape(String s) => s
      .replaceAll('\\', '\\\\')
      .replaceAll(',', '\\,')
      .replaceAll(';', '\\;')
      .replaceAll('\n', '\\n');

  /// Short human-readable summary shown in History and Bulk QR grids.
  String get displaySummary {
    switch (type) {
      case QrContentType.url:
        return url.trim();
      case QrContentType.text:
        return text.trim();
      case QrContentType.wifi:
        return wifiSsid.trim().isEmpty ? 'Wi-Fi' : wifiSsid.trim();
      case QrContentType.email:
        return emailTo.trim();
      case QrContentType.phone:
        return phone.trim();
      case QrContentType.upi:
        return upiPayeeName.trim().isNotEmpty ? '${upiPayeeName.trim()} (${upiId.trim()})' : upiId.trim();
      case QrContentType.sms:
        return smsNumber.trim();
      case QrContentType.vcard:
        final n = '$vcFirstName $vcLastName'.trim();
        return n.isNotEmpty ? n : vcOrg.trim();
      case QrContentType.others:
        final b = rawBytes;
        return b == null || b.isEmpty ? 'Others' : '${b.length} raw bytes';
    }
  }

  Map<String, dynamic> toJson() => {
    'type': type.name,
    'url': url,
    'text': text,
    'wifiSsid': wifiSsid,
    'wifiPassword': wifiPassword,
    'wifiSecurity': wifiSecurity.name,
    'wifiHidden': wifiHidden,
    'emailTo': emailTo,
    'emailSubject': emailSubject,
    'emailBody': emailBody,
    'phone': phone,
    'phoneIncludeTel': phoneIncludeTel,
    'upiId': upiId,
    'upiPayeeName': upiPayeeName,
    'upiAmount': upiAmount,
    'upiNote': upiNote,
    'smsNumber': smsNumber,
    'smsMessage': smsMessage,
    'vcFirstName': vcFirstName,
    'vcLastName': vcLastName,
    'vcOrg': vcOrg,
    'vcTitle': vcTitle,
    'vcPhone': vcPhone,
    'vcEmail': vcEmail,
    'vcUrl': vcUrl,
    'vcAddress': vcAddress,
    if (rawBytes != null) 'rawBytes': base64Encode(rawBytes!),
    if (rawEci != null) 'rawEci': rawEci,
  };

  factory QrContent.fromJson(Map<String, dynamic> json) {
    Uint8List? raw;
    final rawB64 = json['rawBytes'];
    if (rawB64 is String && rawB64.isNotEmpty) {
      try {
        raw = Uint8List.fromList(base64Decode(rawB64));
      } catch (_) {}
    }
    return QrContent(
      type: QrContentType.values.firstWhere(
        (e) => e.name == json['type'],
        orElse: () => QrContentType.url,
      ),
      url: (json['url'] as String?) ?? 'https://example.com',
      text: (json['text'] as String?) ?? '',
      wifiSsid: (json['wifiSsid'] as String?) ?? '',
      wifiPassword: (json['wifiPassword'] as String?) ?? '',
      wifiSecurity: WifiSecurity.values.firstWhere(
        (e) => e.name == json['wifiSecurity'],
        orElse: () => WifiSecurity.wpa,
      ),
      wifiHidden: (json['wifiHidden'] as bool?) ?? false,
      emailTo: (json['emailTo'] as String?) ?? '',
      emailSubject: (json['emailSubject'] as String?) ?? '',
      emailBody: (json['emailBody'] as String?) ?? '',
      phone: (json['phone'] as String?) ?? '',
      phoneIncludeTel: (json['phoneIncludeTel'] as bool?) ?? true,
      upiId: (json['upiId'] as String?) ?? '',
      upiPayeeName: (json['upiPayeeName'] as String?) ?? '',
      upiAmount: (json['upiAmount'] as String?) ?? '',
      upiNote: (json['upiNote'] as String?) ?? '',
      smsNumber: (json['smsNumber'] as String?) ?? '',
      smsMessage: (json['smsMessage'] as String?) ?? '',
      vcFirstName: (json['vcFirstName'] as String?) ?? '',
      vcLastName: (json['vcLastName'] as String?) ?? '',
      vcOrg: (json['vcOrg'] as String?) ?? '',
      vcTitle: (json['vcTitle'] as String?) ?? '',
      vcPhone: (json['vcPhone'] as String?) ?? '',
      vcEmail: (json['vcEmail'] as String?) ?? '',
      vcUrl: (json['vcUrl'] as String?) ?? '',
      vcAddress: (json['vcAddress'] as String?) ?? '',
      rawBytes: raw,
      rawEci: (json['rawEci'] as num?)?.toInt(),
    );
  }
}

// ---------------------------------------------------------------------------
// Fills (solid / multi-stop gradients)
// ---------------------------------------------------------------------------

@immutable
class QrFill {
  /// [colors] holds 1..4 stops (only the first is used for solid fills).
  const QrFill({required this.kind, required this.colors, this.angle = 45})
    : _solid = null;

  const QrFill.solid(ui.Color color)
    : kind = FillKind.solid,
      colors = const [],
      angle = 45,
      _solid = color;

  final FillKind kind;
  final List<ui.Color> colors;

  /// Linear gradient direction in degrees (0 = left→right).
  final double angle;

  final ui.Color? _solid;

  /// Stops actually used (solid fills expose a single colour).
  List<ui.Color> get stops {
    final s = _solid;
    if (s != null) return [s];
    return kind == FillKind.solid ? [colors.first] : colors;
  }

  ui.Color get primary => stops.first;

  bool get isGradient => kind != FillKind.solid && stops.length > 1;

  QrFill copyWith({FillKind? kind, List<ui.Color>? colors, double? angle}) {
    var c = colors ?? stops;
    final k = kind ?? this.kind;
    if (k != FillKind.solid && c.length < 2) {
      c = [c.first, _shade(c.first)];
    }
    return QrFill(kind: k, colors: List.unmodifiable(c), angle: angle ?? this.angle);
  }

  List<double> get _stopPositions {
    final n = stops.length;
    return [for (var i = 0; i < n; i++) n == 1 ? 0 : i / (n - 1)];
  }

  (ui.Offset, ui.Offset) linearEnds(ui.Rect r) {
    final a = angle * math.pi / 180;
    final d = ui.Offset(math.cos(a), math.sin(a));
    final half = (r.width * d.dx.abs() + r.height * d.dy.abs()) / 2;
    return (r.center - d * half, r.center + d * half);
  }

  double radialRadius(ui.Rect r) => r.longestSide * 0.5 * math.sqrt2;

  /// A [ui.Shader] spanning [r], or null for solid fills.
  ui.Shader? shader(ui.Rect r) {
    if (!isGradient) return null;
    if (kind == FillKind.linear) {
      final (a, b) = linearEnds(r);
      return ui.Gradient.linear(a, b, stops, _stopPositions);
    }
    return ui.Gradient.radial(r.center, radialRadius(r), stops, _stopPositions);
  }

  ui.Paint paintFor(ui.Rect r) {
    final p = ui.Paint()
      ..isAntiAlias = true
      ..color = primary;
    final s = shader(r);
    if (s != null) p.shader = s;
    return p;
  }

  /// Evaluates the fill at point [p] inside [r] (opaque ARGB) — used for
  /// per-cell colours in photo-weave and for scan-safety analysis.
  int colorAt(ui.Offset p, ui.Rect r) {
    final s = stops;
    if (!isGradient) return s.first.toARGB32();
    double t;
    if (kind == FillKind.linear) {
      final (a, b) = linearEnds(r);
      final d = b - a;
      final len2 = d.dx * d.dx + d.dy * d.dy;
      t = len2 == 0 ? 0 : ((p - a).dx * d.dx + (p - a).dy * d.dy) / len2;
    } else {
      t = (p - r.center).distance / radialRadius(r);
    }
    t = t.clamp(0.0, 1.0);
    final seg = t * (s.length - 1);
    final i = seg.floor().clamp(0, s.length - 2);
    return ui.Color.lerp(s[i], s[i + 1], seg - i)!.toARGB32();
  }

  static ui.Color _shade(ui.Color c) => ui.Color.lerp(c, const ui.Color(0xFF000000), 0.45)!;

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'colors': [for (final c in stops) c.toARGB32()],
    'angle': angle,
  };

  factory QrFill.fromJson(Map<String, dynamic> json) {
    final k = FillKind.values.firstWhere(
      (e) => e.name == json['kind'],
      orElse: () => FillKind.solid,
    );
    final raw = (json['colors'] as List<dynamic>? ?? const [])
        .map((e) => ui.Color((e as num).toInt()))
        .toList();
    if (raw.isEmpty) return const QrFill.solid(kInk);
    if (k == FillKind.solid || raw.length == 1) return QrFill.solid(raw.first);
    return QrFill(
      kind: k,
      colors: List.unmodifiable(raw),
      angle: ((json['angle'] as num?) ?? 45).toDouble(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is QrFill &&
      other.kind == kind &&
      other.angle == angle &&
      listEquals(other.stops, stops);

  @override
  int get hashCode => Object.hash(kind, angle, Object.hashAll(stops));
}

// ---------------------------------------------------------------------------
// Outline banner slot (Above / Beneath QR)
// ---------------------------------------------------------------------------

/// Per-image transform parameters for an outline banner slot (above or beneath).
@immutable
class QrOutlineBannerImage {
  const QrOutlineBannerImage({
    this.scale = 1.0,
    this.widthScale = 1.0,
    this.heightScale = 1.0,
    this.offsetX = -0.70,
    this.offsetY = 0.0,
  });

  final double scale;
  final double widthScale;
  final double heightScale;
  final double offsetX;
  final double offsetY;

  QrOutlineBannerImage copyWith({
    double? scale,
    double? widthScale,
    double? heightScale,
    double? offsetX,
    double? offsetY,
  }) {
    return QrOutlineBannerImage(
      scale: (scale ?? this.scale).clamp(0.4, 1.8),
      widthScale: (widthScale ?? this.widthScale).clamp(0.3, 2.5),
      heightScale: (heightScale ?? this.heightScale).clamp(0.3, 1.6),
      offsetX: (offsetX ?? this.offsetX).clamp(-1.0, 1.0),
      offsetY: (offsetY ?? this.offsetY).clamp(-1.0, 1.0),
    );
  }

  Map<String, dynamic> toJson() => {
    'scale': scale,
    'widthScale': widthScale,
    'heightScale': heightScale,
    'offsetX': offsetX,
    'offsetY': offsetY,
  };

  factory QrOutlineBannerImage.fromJson(
    Map<String, dynamic> json, {
    double defaultOffsetX = -0.70,
  }) =>
      QrOutlineBannerImage(
        scale: ((json['scale'] as num?) ?? 1.0).toDouble().clamp(0.4, 1.8),
        widthScale: ((json['widthScale'] as num?) ?? 1.0).toDouble().clamp(0.3, 2.5),
        heightScale: ((json['heightScale'] as num?) ?? 1.0).toDouble().clamp(0.3, 1.6),
        offsetX: ((json['offsetX'] as num?) ?? defaultOffsetX).toDouble().clamp(-1.0, 1.0),
        offsetY: ((json['offsetY'] as num?) ?? 0.0).toDouble().clamp(-1.0, 1.0),
      );

  @override
  bool operator ==(Object other) =>
      other is QrOutlineBannerImage &&
      other.scale == scale &&
      other.widthScale == widthScale &&
      other.heightScale == heightScale &&
      other.offsetX == offsetX &&
      other.offsetY == offsetY;

  @override
  int get hashCode => Object.hash(scale, widthScale, heightScale, offsetX, offsetY);
}

@immutable
class QrOutlineSlot {
  static const int maxBannerImages = 2;

  const QrOutlineSlot({
    this.text = 'SCAN ME',
    this.align = OutlineAlign.center,
    this.bold = true,
    this.italic = false,
    this.sketchStyle = false,
    this.textFill = const QrFill.solid(kInk),
    this.textScale = 1.0,
    this.textOffsetX = 0.0,
    this.textOffsetY = 0.0,
    this.imageScale = 1.0,
    this.imageWidthScale = 1.0,
    this.imageHeightScale = 1.0,
    this.imageOffsetX = -0.70,
    this.imageOffsetY = 0.0,
    this.image2Scale = 1.0,
    this.image2WidthScale = 1.0,
    this.image2HeightScale = 1.0,
    this.image2OffsetX = 0.70,
    this.image2OffsetY = 0.0,
  });

  final String text;
  final OutlineAlign align;
  final bool bold;
  final bool italic;
  final bool sketchStyle;
  final QrFill textFill;
  final double textScale;
  final double textOffsetX;
  final double textOffsetY;
  final double imageScale;
  final double imageWidthScale;
  final double imageHeightScale;
  final double imageOffsetX;
  final double imageOffsetY;
  final double image2Scale;
  final double image2WidthScale;
  final double image2HeightScale;
  final double image2OffsetX;
  final double image2OffsetY;

  /// Returns transform parameters for banner image [index] (`0` or `1`).
  QrOutlineBannerImage imageConfig(int index) {
    assert(index == 0 || index == 1);
    return index == 0
        ? QrOutlineBannerImage(
            scale: imageScale,
            widthScale: imageWidthScale,
            heightScale: imageHeightScale,
            offsetX: imageOffsetX,
            offsetY: imageOffsetY,
          )
        : QrOutlineBannerImage(
            scale: image2Scale,
            widthScale: image2WidthScale,
            heightScale: image2HeightScale,
            offsetX: image2OffsetX,
            offsetY: image2OffsetY,
          );
  }

  /// Returns a copy with banner image [index] (`0` or `1`) updated to [cfg].
  QrOutlineSlot withImageConfig(int index, QrOutlineBannerImage cfg) {
    assert(index == 0 || index == 1);
    return index == 0
        ? copyWith(
            imageScale: cfg.scale,
            imageWidthScale: cfg.widthScale,
            imageHeightScale: cfg.heightScale,
            imageOffsetX: cfg.offsetX,
            imageOffsetY: cfg.offsetY,
          )
        : copyWith(
            image2Scale: cfg.scale,
            image2WidthScale: cfg.widthScale,
            image2HeightScale: cfg.heightScale,
            image2OffsetX: cfg.offsetX,
            image2OffsetY: cfg.offsetY,
          );
  }

  QrOutlineSlot copyWith({
    String? text,
    OutlineAlign? align,
    bool? bold,
    bool? italic,
    bool? sketchStyle,
    QrFill? textFill,
    double? textScale,
    double? textOffsetX,
    double? textOffsetY,
    double? imageScale,
    double? imageWidthScale,
    double? imageHeightScale,
    double? imageOffsetX,
    double? imageOffsetY,
    double? image2Scale,
    double? image2WidthScale,
    double? image2HeightScale,
    double? image2OffsetX,
    double? image2OffsetY,
  }) {
    return QrOutlineSlot(
      text: text ?? this.text,
      align: align ?? this.align,
      bold: bold ?? this.bold,
      italic: italic ?? this.italic,
      sketchStyle: sketchStyle ?? this.sketchStyle,
      textFill: textFill ?? this.textFill,
      textScale: (textScale ?? this.textScale).clamp(0.6, 1.6),
      textOffsetX: (textOffsetX ?? this.textOffsetX).clamp(-1.0, 1.0),
      textOffsetY: (textOffsetY ?? this.textOffsetY).clamp(-1.0, 1.0),
      imageScale: (imageScale ?? this.imageScale).clamp(0.4, 1.8),
      imageWidthScale: (imageWidthScale ?? this.imageWidthScale).clamp(0.3, 2.5),
      imageHeightScale: (imageHeightScale ?? this.imageHeightScale).clamp(0.3, 1.6),
      imageOffsetX: (imageOffsetX ?? this.imageOffsetX).clamp(-1.0, 1.0),
      imageOffsetY: (imageOffsetY ?? this.imageOffsetY).clamp(-1.0, 1.0),
      image2Scale: (image2Scale ?? this.image2Scale).clamp(0.4, 1.8),
      image2WidthScale: (image2WidthScale ?? this.image2WidthScale).clamp(0.3, 2.5),
      image2HeightScale: (image2HeightScale ?? this.image2HeightScale).clamp(0.3, 1.6),
      image2OffsetX: (image2OffsetX ?? this.image2OffsetX).clamp(-1.0, 1.0),
      image2OffsetY: (image2OffsetY ?? this.image2OffsetY).clamp(-1.0, 1.0),
    );
  }

  Map<String, dynamic> toJson() => {
    'text': text,
    'align': align.name,
    'bold': bold,
    'italic': italic,
    'sketchStyle': sketchStyle,
    'textFill': textFill.toJson(),
    'textScale': textScale,
    'textOffsetX': textOffsetX,
    'textOffsetY': textOffsetY,
    'imageScale': imageScale,
    'imageWidthScale': imageWidthScale,
    'imageHeightScale': imageHeightScale,
    'imageOffsetX': imageOffsetX,
    'imageOffsetY': imageOffsetY,
    'image2Scale': image2Scale,
    'image2WidthScale': image2WidthScale,
    'image2HeightScale': image2HeightScale,
    'image2OffsetX': image2OffsetX,
    'image2OffsetY': image2OffsetY,
  };

  factory QrOutlineSlot.fromJson(Map<String, dynamic> json) => QrOutlineSlot(
    text: (json['text'] as String?) ?? 'SCAN ME',
    align: OutlineAlign.values.firstWhere(
      (e) => e.name == json['align'],
      orElse: () => OutlineAlign.center,
    ),
    bold: (json['bold'] as bool?) ?? true,
    italic: (json['italic'] as bool?) ?? false,
    sketchStyle: (json['sketchStyle'] as bool?) ?? false,
    textFill: json['textFill'] is Map<String, dynamic>
        ? QrFill.fromJson(json['textFill'] as Map<String, dynamic>)
        : const QrFill.solid(kInk),
    textScale: ((json['textScale'] as num?) ?? 1.0).toDouble(),
    textOffsetX: ((json['textOffsetX'] as num?) ?? 0.0).toDouble(),
    textOffsetY: ((json['textOffsetY'] as num?) ?? 0.0).toDouble(),
    imageScale: ((json['imageScale'] as num?) ?? 1.0).toDouble(),
    imageWidthScale: ((json['imageWidthScale'] as num?) ?? 1.0).toDouble(),
    imageHeightScale: ((json['imageHeightScale'] as num?) ?? 1.0).toDouble(),
    imageOffsetX: ((json['imageOffsetX'] as num?) ?? -0.70).toDouble(),
    imageOffsetY: ((json['imageOffsetY'] as num?) ?? 0.0).toDouble(),
    image2Scale: ((json['image2Scale'] as num?) ?? 1.0).toDouble(),
    image2WidthScale: ((json['image2WidthScale'] as num?) ?? 1.0).toDouble(),
    image2HeightScale: ((json['image2HeightScale'] as num?) ?? 1.0).toDouble(),
    image2OffsetX: ((json['image2OffsetX'] as num?) ?? 0.70).toDouble(),
    image2OffsetY: ((json['image2OffsetY'] as num?) ?? 0.0).toDouble(),
  );

  @override
  bool operator ==(Object other) =>
      other is QrOutlineSlot &&
      other.text == text &&
      other.align == align &&
      other.bold == bold &&
      other.italic == italic &&
      other.sketchStyle == sketchStyle &&
      other.textFill == textFill &&
      other.textScale == textScale &&
      other.textOffsetX == textOffsetX &&
      other.textOffsetY == textOffsetY &&
      other.imageScale == imageScale &&
      other.imageWidthScale == imageWidthScale &&
      other.imageHeightScale == imageHeightScale &&
      other.imageOffsetX == imageOffsetX &&
      other.imageOffsetY == imageOffsetY &&
      other.image2Scale == image2Scale &&
      other.image2WidthScale == image2WidthScale &&
      other.image2HeightScale == image2HeightScale &&
      other.image2OffsetX == image2OffsetX &&
      other.image2OffsetY == image2OffsetY;

  @override
  int get hashCode => Object.hash(
    text,
    align,
    bold,
    italic,
    sketchStyle,
    textFill,
    textScale,
    textOffsetX,
    textOffsetY,
    imageConfig(0),
    imageConfig(1),
  );
}

// ---------------------------------------------------------------------------
// Design configuration (immutable)
// ---------------------------------------------------------------------------

const ui.Color kInk = ui.Color(0xFF1E1E1E);
const ui.Color kWhite = ui.Color(0xFFFFFFFF);

@immutable
class QrDesignConfig {
  const QrDesignConfig({
    this.content = const QrContent(),
    this.ecc = QrEcc.medium,
    this.moduleShape = ModuleShape.square,
    this.eyeFrameShape = EyeShape.square,
    this.eyePupilShape = EyeShape.square,
    this.moduleFill = const QrFill.solid(kInk),
    this.eyeFrameFill = const QrFill.solid(kInk),
    this.eyePupilFill = const QrFill.solid(kInk),
    this.backgroundColor = kWhite,
    this.backgroundMode = BackgroundMode.color,
    this.backgroundFill = const QrFill(
      kind: FillKind.linear,
      colors: [kWhite, ui.Color(0xFFEAF6F6)],
    ),
    this.bgImageOpacity = 0.35,
    this.bgImageZoom = 1.0,
    this.bgImageOffsetX = 0.0,
    this.bgImageOffsetY = 0.0,
    this.bgImageMargin = 0.0,
    this.transparentBackground = false,
    this.quietZone = 4,
    this.imageMode = ImageMode.none,
    this.logoScale = 0.22,
    this.logoMask = LogoMask.square,
    this.logoPadding = 1.0,
    this.logoBorder = false,
    this.logoOpacity = 1.0,
    this.imageBrightness = 0,
    this.imageContrast = 0,
    this.imageSaturation = 1,
    this.imageZoom = 1.0,
    this.imageOffsetX = 0.0,
    this.imageOffsetY = 0.0,
    this.matrixStrength = 0.55,
    this.halftoneIntensity = 0.6,
    this.subjectShape = SubjectShape.off,
    this.subjectShowOutline = true,
    this.subjectX = 0.0,
    this.subjectY = 0.0,
    this.subjectWidth = 0.58,
    this.subjectHeight = 0.80,
    this.subjectSoftEdge = 0.35,
    this.subjectDots = 0.40,
    this.backgroundDots = 1.0,
    this.scanProtection = 0.50,
    this.exportSize = 1024,
    this.exportFormat = ExportFormat.png,
    this.frameStyle = QrFrameStyle.card,
    this.upiStandeeLabel = false,
    this.wifiLabel = false,
    this.outlineEnabled = false,
    this.outlineFillMode = BackgroundMode.color,
    this.outlineColor = kWhite,
    this.outlineFill = const QrFill(
      kind: FillKind.linear,
      colors: [ui.Color(0xFF14365A), ui.Color(0xFF0B6E4F)],
    ),
    this.outlineImageOpacity = 1.0,
    this.outlineImageZoom = 1.0,
    this.outlineImageOffsetX = 0.0,
    this.outlineImageOffsetY = 0.0,
    this.outlinePlacement = OutlinePlacement.beneath,
    this.pointerPosition = 0.48,
    this.outlineAbove = const QrOutlineSlot(text: 'GENQR STUDIO'),
    this.outlineBeneath = const QrOutlineSlot(text: 'SCAN ME'),
  });

  final QrContent content;
  final QrEcc ecc;
  final ModuleShape moduleShape;
  final EyeShape eyeFrameShape;
  final EyeShape eyePupilShape;
  final QrFill moduleFill;
  final QrFill eyeFrameFill;
  final QrFill eyePupilFill;
  final ui.Color backgroundColor;
  final BackgroundMode backgroundMode;
  final QrFill backgroundFill;
  final double bgImageOpacity;
  final double bgImageZoom;
  final double bgImageOffsetX;
  final double bgImageOffsetY;
  /// Protective background cushion behind the QR matrix in modules when a
  /// background image is active (`0.0` = off, up to `2.5`).
  final double bgImageMargin;
  final bool transparentBackground;

  /// Quiet-zone margin in modules (0..8).
  final int quietZone;

  final ImageMode imageMode;

  /// Logo width as a fraction of the matrix width (0.10..0.30).
  final double logoScale;
  final LogoMask logoMask;

  /// Cleared margin around the logo, in modules (0..3).
  final double logoPadding;
  final bool logoBorder;
  final double logoOpacity;

  /// -1..1
  final double imageBrightness;

  /// -1..1
  final double imageContrast;

  /// 0..2
  final double imageSaturation;

  /// 0.5..3.0 (1.0 = cover fit)
  final double imageZoom;

  /// -1..1 horizontal image pan
  final double imageOffsetX;

  /// -1..1 vertical image pan
  final double imageOffsetY;

  /// How strongly the QR data pushes photo-weave sub-pixels (0..1).
  final double matrixStrength;

  /// Halftone dot modulation (0..1).
  final double halftoneIntensity;

  /// Photo-weave subject highlight region (Pro).
  final SubjectShape subjectShape;
  final bool subjectShowOutline;
  final double subjectX;
  final double subjectY;
  final double subjectWidth;
  final double subjectHeight;
  final double subjectSoftEdge;
  final double subjectDots;
  final double backgroundDots;
  final double scanProtection;

  final int exportSize;
  final ExportFormat exportFormat;
  final QrFrameStyle frameStyle;
  final bool upiStandeeLabel;
  final bool wifiLabel;

  /// Outer frame bezel & banner system (Above / Beneath / Both).
  final bool outlineEnabled;
  final BackgroundMode outlineFillMode;
  final ui.Color outlineColor;
  final QrFill outlineFill;
  final double outlineImageOpacity;
  final double outlineImageZoom;
  final double outlineImageOffsetX;
  final double outlineImageOffsetY;
  final OutlinePlacement outlinePlacement;
  /// Horizontal normalized pointer anchor for `QrFrameStyle.bubble` (`-1..1`).
  final double pointerPosition;
  final QrOutlineSlot outlineAbove;
  final QrOutlineSlot outlineBeneath;

  bool get isUpiStandeeActive =>
      outlineEnabled && content.type == QrContentType.upi && upiStandeeLabel;
  bool get isWifiLabelActive =>
      outlineEnabled && content.type == QrContentType.wifi && wifiLabel;
  bool get hasAboveSlot =>
      outlineEnabled &&
      (outlinePlacement == OutlinePlacement.above || outlinePlacement == OutlinePlacement.both);
  bool get hasBeneathSlot =>
      outlineEnabled &&
      (outlinePlacement == OutlinePlacement.beneath || outlinePlacement == OutlinePlacement.both);

  /// Active outline fill (gradient when [outlineFillMode] is gradient, else solid [outlineColor]).
  QrFill get effectiveOutlineFill =>
      outlineFillMode == BackgroundMode.gradient && outlineFill.isGradient
          ? outlineFill
          : QrFill.solid(outlineColor);

  ImageAdjust get imageAdjust => ImageAdjust(
    brightness: imageBrightness,
    contrast: imageContrast,
    saturation: imageSaturation,
  );

  /// Active background fill (gradient when [backgroundMode] is gradient, else solid [backgroundColor]).
  QrFill get effectiveBackgroundFill =>
      backgroundMode == BackgroundMode.gradient && backgroundFill.isGradient
          ? backgroundFill
          : QrFill.solid(backgroundColor);

  /// Light colour used where the code must read as "white".
  ui.Color get lightColor => transparentBackground
      ? kWhite
      : (backgroundMode == BackgroundMode.gradient ? effectiveBackgroundFill.primary : backgroundColor);

  /// ECC is forced to H whenever a logo, photo blend, or UPI payment code is active.
  QrEcc effectiveEcc({required bool hasImage}) =>
      content.type == QrContentType.upi || (hasImage && imageMode != ImageMode.none)
          ? QrEcc.high
          : ecc;

  QrDesignConfig copyWith({
    QrContent? content,
    QrEcc? ecc,
    ModuleShape? moduleShape,
    EyeShape? eyeFrameShape,
    EyeShape? eyePupilShape,
    QrFill? moduleFill,
    QrFill? eyeFrameFill,
    QrFill? eyePupilFill,
    ui.Color? backgroundColor,
    BackgroundMode? backgroundMode,
    QrFill? backgroundFill,
    double? bgImageOpacity,
    double? bgImageZoom,
    double? bgImageOffsetX,
    double? bgImageOffsetY,
    double? bgImageMargin,
    bool? transparentBackground,
    int? quietZone,
    ImageMode? imageMode,
    double? logoScale,
    LogoMask? logoMask,
    double? logoPadding,
    bool? logoBorder,
    double? logoOpacity,
    double? imageBrightness,
    double? imageContrast,
    double? imageSaturation,
    double? imageZoom,
    double? imageOffsetX,
    double? imageOffsetY,
    double? matrixStrength,
    double? halftoneIntensity,
    SubjectShape? subjectShape,
    bool? subjectShowOutline,
    double? subjectX,
    double? subjectY,
    double? subjectWidth,
    double? subjectHeight,
    double? subjectSoftEdge,
    double? subjectDots,
    double? backgroundDots,
    double? scanProtection,
    int? exportSize,
    ExportFormat? exportFormat,
    QrFrameStyle? frameStyle,
    bool? upiStandeeLabel,
    bool? wifiLabel,
    bool? outlineEnabled,
    BackgroundMode? outlineFillMode,
    ui.Color? outlineColor,
    QrFill? outlineFill,
    double? outlineImageOpacity,
    double? outlineImageZoom,
    double? outlineImageOffsetX,
    double? outlineImageOffsetY,
    OutlinePlacement? outlinePlacement,
    double? pointerPosition,
    QrOutlineSlot? outlineAbove,
    QrOutlineSlot? outlineBeneath,
  }) {
    return QrDesignConfig(
      content: content ?? this.content,
      ecc: ecc ?? this.ecc,
      moduleShape: moduleShape ?? this.moduleShape,
      eyeFrameShape: eyeFrameShape ?? this.eyeFrameShape,
      eyePupilShape: eyePupilShape ?? this.eyePupilShape,
      moduleFill: moduleFill ?? this.moduleFill,
      eyeFrameFill: eyeFrameFill ?? this.eyeFrameFill,
      eyePupilFill: eyePupilFill ?? this.eyePupilFill,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      backgroundMode: backgroundMode ?? this.backgroundMode,
      backgroundFill: backgroundFill ?? this.backgroundFill,
      bgImageOpacity: (bgImageOpacity ?? this.bgImageOpacity).clamp(0.10, 1.0),
      bgImageZoom: (bgImageZoom ?? this.bgImageZoom).clamp(0.5, 3.0),
      bgImageOffsetX: (bgImageOffsetX ?? this.bgImageOffsetX).clamp(-1.0, 1.0),
      bgImageOffsetY: (bgImageOffsetY ?? this.bgImageOffsetY).clamp(-1.0, 1.0),
      bgImageMargin: (bgImageMargin ?? this.bgImageMargin).clamp(0.0, 2.5),
      transparentBackground: transparentBackground ?? this.transparentBackground,
      quietZone: (quietZone ?? this.quietZone).clamp(0, 8),
      imageMode: imageMode ?? this.imageMode,
      logoScale: (logoScale ?? this.logoScale).clamp(0.10, 0.30),
      logoMask: logoMask ?? this.logoMask,
      logoPadding: (logoPadding ?? this.logoPadding).clamp(0.0, 3.0),
      logoBorder: logoBorder ?? this.logoBorder,
      logoOpacity: (logoOpacity ?? this.logoOpacity).clamp(0.0, 1.0),
      imageBrightness: (imageBrightness ?? this.imageBrightness).clamp(-1.0, 1.0),
      imageContrast: (imageContrast ?? this.imageContrast).clamp(-1.0, 1.0),
      imageSaturation: (imageSaturation ?? this.imageSaturation).clamp(0.0, 2.0),
      imageZoom: (imageZoom ?? this.imageZoom).clamp(0.5, 3.0),
      imageOffsetX: (imageOffsetX ?? this.imageOffsetX).clamp(-1.0, 1.0),
      imageOffsetY: (imageOffsetY ?? this.imageOffsetY).clamp(-1.0, 1.0),
      matrixStrength: (matrixStrength ?? this.matrixStrength).clamp(0.0, 1.0),
      halftoneIntensity: (halftoneIntensity ?? this.halftoneIntensity).clamp(0.0, 1.0),
      subjectShape: subjectShape ?? this.subjectShape,
      subjectShowOutline: subjectShowOutline ?? this.subjectShowOutline,
      subjectX: (subjectX ?? this.subjectX).clamp(-0.5, 0.5),
      subjectY: (subjectY ?? this.subjectY).clamp(-0.5, 0.5),
      subjectWidth: (subjectWidth ?? this.subjectWidth).clamp(0.10, 1.0),
      subjectHeight: (subjectHeight ?? this.subjectHeight).clamp(0.10, 1.0),
      subjectSoftEdge: (subjectSoftEdge ?? this.subjectSoftEdge).clamp(0.0, 1.0),
      subjectDots: (subjectDots ?? this.subjectDots).clamp(0.0, 1.0),
      backgroundDots: (backgroundDots ?? this.backgroundDots).clamp(0.0, 1.0),
      scanProtection: (scanProtection ?? this.scanProtection).clamp(0.0, 1.0),
      exportSize: exportSize ?? this.exportSize,
      exportFormat: exportFormat ?? this.exportFormat,
      frameStyle: frameStyle ?? this.frameStyle,
      upiStandeeLabel: upiStandeeLabel ?? this.upiStandeeLabel,
      wifiLabel: wifiLabel ?? this.wifiLabel,
      outlineEnabled: outlineEnabled ?? this.outlineEnabled,
      outlineFillMode: outlineFillMode ?? this.outlineFillMode,
      outlineColor: outlineColor ?? this.outlineColor,
      outlineFill: outlineFill ?? this.outlineFill,
      outlineImageOpacity: (outlineImageOpacity ?? this.outlineImageOpacity).clamp(0.10, 1.0),
      outlineImageZoom: (outlineImageZoom ?? this.outlineImageZoom).clamp(0.5, 3.0),
      outlineImageOffsetX: (outlineImageOffsetX ?? this.outlineImageOffsetX).clamp(-1.0, 1.0),
      outlineImageOffsetY: (outlineImageOffsetY ?? this.outlineImageOffsetY).clamp(-1.0, 1.0),
      outlinePlacement: outlinePlacement ?? this.outlinePlacement,
      pointerPosition: (pointerPosition ?? this.pointerPosition).clamp(-1.0, 1.0),
      outlineAbove: outlineAbove ?? this.outlineAbove,
      outlineBeneath: outlineBeneath ?? this.outlineBeneath,
    );
  }

  /// Strips everything the free tier cannot use.
  QrDesignConfig gatedForFreeTier() {
    QrFill solid(QrFill f) => QrFill.solid(f.primary);
    final freeContent = content.type.isPro
        ? content.copyWith(type: QrContentType.url, clearRawBytes: true)
        : content;
    final supportsBasicFooter =
        freeContent.type == QrContentType.upi || freeContent.type == QrContentType.wifi;
    final keepOutline = outlineEnabled && supportsBasicFooter;
    return copyWith(
      content: freeContent,
      moduleShape: moduleShape.isPro ? ModuleShape.square : moduleShape,
      eyeFrameShape: eyeFrameShape.isPro ? EyeShape.square : eyeFrameShape,
      eyePupilShape: eyePupilShape.isPro ? EyeShape.square : eyePupilShape,
      moduleFill: solid(moduleFill),
      eyeFrameFill: solid(eyeFrameFill),
      eyePupilFill: solid(eyePupilFill),
      backgroundMode: BackgroundMode.color,
      backgroundFill: QrFill.solid(backgroundColor),
      bgImageMargin: 0.0,
      transparentBackground: false,
      imageMode: imageMode.isPro ? ImageMode.logo : imageMode,
      logoMask: logoMask.isPro ? LogoMask.square : logoMask,
      logoPadding: 1.0,
      logoBorder: false,
      logoOpacity: 1.0,
      imageBrightness: 0,
      imageContrast: 0,
      imageSaturation: 1,
      imageZoom: 1.0,
      imageOffsetX: 0.0,
      imageOffsetY: 0.0,
      subjectShape: SubjectShape.off,
      exportSize: exportSize > 1024 ? 1024 : exportSize,
      exportFormat: ExportFormat.png,
      frameStyle: frameStyle.isPro ? QrFrameStyle.card : frameStyle,
      outlineEnabled: keepOutline,
      outlineFillMode: BackgroundMode.color,
      outlineColor: backgroundColor,
      outlineFill: QrFill.solid(backgroundColor),
      outlineImageOpacity: 1.0,
      outlineImageZoom: 1.0,
      outlineImageOffsetX: 0.0,
      outlineImageOffsetY: 0.0,
      outlinePlacement: OutlinePlacement.beneath,
      pointerPosition: 0.48,
      outlineAbove: const QrOutlineSlot(text: ''),
      outlineBeneath: const QrOutlineSlot(text: ''),
    );
  }

  Map<String, dynamic> toJson() => {
    'content': content.toJson(),
    'ecc': ecc.name,
    'moduleShape': moduleShape.name,
    'eyeFrameShape': eyeFrameShape.name,
    'eyePupilShape': eyePupilShape.name,
    'moduleFill': moduleFill.toJson(),
    'eyeFrameFill': eyeFrameFill.toJson(),
    'eyePupilFill': eyePupilFill.toJson(),
    'backgroundColor': backgroundColor.toARGB32(),
    'backgroundMode': backgroundMode.name,
    'backgroundFill': backgroundFill.toJson(),
    'bgImageOpacity': bgImageOpacity,
    'bgImageZoom': bgImageZoom,
    'bgImageOffsetX': bgImageOffsetX,
    'bgImageOffsetY': bgImageOffsetY,
    'bgImageMargin': bgImageMargin,
    'transparentBackground': transparentBackground,
    'quietZone': quietZone,
    'imageMode': imageMode.name,
    'logoScale': logoScale,
    'logoMask': logoMask.name,
    'logoPadding': logoPadding,
    'logoBorder': logoBorder,
    'logoOpacity': logoOpacity,
    'imageBrightness': imageBrightness,
    'imageContrast': imageContrast,
    'imageSaturation': imageSaturation,
    'imageZoom': imageZoom,
    'imageOffsetX': imageOffsetX,
    'imageOffsetY': imageOffsetY,
    'matrixStrength': matrixStrength,
    'halftoneIntensity': halftoneIntensity,
    'subjectShape': subjectShape.name,
    'subjectShowOutline': subjectShowOutline,
    'subjectX': subjectX,
    'subjectY': subjectY,
    'subjectWidth': subjectWidth,
    'subjectHeight': subjectHeight,
    'subjectSoftEdge': subjectSoftEdge,
    'subjectDots': subjectDots,
    'backgroundDots': backgroundDots,
    'scanProtection': scanProtection,
    'exportSize': exportSize,
    'exportFormat': exportFormat.name,
    'frameStyle': frameStyle.name,
    'upiStandeeLabel': upiStandeeLabel,
    'wifiLabel': wifiLabel,
    'outlineEnabled': outlineEnabled,
    'outlineFillMode': outlineFillMode.name,
    'outlineColor': outlineColor.toARGB32(),
    'outlineFill': outlineFill.toJson(),
    'outlineImageOpacity': outlineImageOpacity,
    'outlineImageZoom': outlineImageZoom,
    'outlineImageOffsetX': outlineImageOffsetX,
    'outlineImageOffsetY': outlineImageOffsetY,
    'outlinePlacement': outlinePlacement.name,
    'pointerPosition': pointerPosition,
    'outlineAbove': outlineAbove.toJson(),
    'outlineBeneath': outlineBeneath.toJson(),
  };

  factory QrDesignConfig.fromJson(Map<String, dynamic> json) {
    T enumOf<T extends Enum>(List<T> values, Object? raw, T fallback) =>
        values.firstWhere((e) => e.name == raw, orElse: () => fallback);
    final frame = enumOf(QrFrameStyle.values, json['frameStyle'], QrFrameStyle.card);
    final upiLbl = (json['upiStandeeLabel'] as bool?) ?? false;
    final wifiLbl = (json['wifiLabel'] as bool?) ?? false;
    return QrDesignConfig(
      content: json['content'] is Map<String, dynamic>
          ? QrContent.fromJson(json['content'] as Map<String, dynamic>)
          : const QrContent(),
      ecc: enumOf(QrEcc.values, json['ecc'], QrEcc.medium),
      moduleShape: enumOf(ModuleShape.values, json['moduleShape'], ModuleShape.square),
      eyeFrameShape: enumOf(EyeShape.values, json['eyeFrameShape'], EyeShape.square),
      eyePupilShape: enumOf(EyeShape.values, json['eyePupilShape'], EyeShape.square),
      moduleFill: json['moduleFill'] is Map<String, dynamic>
          ? QrFill.fromJson(json['moduleFill'] as Map<String, dynamic>)
          : const QrFill.solid(kInk),
      eyeFrameFill: json['eyeFrameFill'] is Map<String, dynamic>
          ? QrFill.fromJson(json['eyeFrameFill'] as Map<String, dynamic>)
          : const QrFill.solid(kInk),
      eyePupilFill: json['eyePupilFill'] is Map<String, dynamic>
          ? QrFill.fromJson(json['eyePupilFill'] as Map<String, dynamic>)
          : const QrFill.solid(kInk),
      backgroundColor: json['backgroundColor'] is num
          ? ui.Color((json['backgroundColor'] as num).toInt())
          : kWhite,
      backgroundMode: enumOf(BackgroundMode.values, json['backgroundMode'], BackgroundMode.color),
      backgroundFill: json['backgroundFill'] is Map<String, dynamic>
          ? QrFill.fromJson(json['backgroundFill'] as Map<String, dynamic>)
          : const QrFill(kind: FillKind.linear, colors: [kWhite, ui.Color(0xFFEAF6F6)]),
      bgImageOpacity: ((json['bgImageOpacity'] as num?) ?? 0.35).toDouble(),
      bgImageZoom: ((json['bgImageZoom'] as num?) ?? 1.0).toDouble(),
      bgImageOffsetX: ((json['bgImageOffsetX'] as num?) ?? 0.0).toDouble(),
      bgImageOffsetY: ((json['bgImageOffsetY'] as num?) ?? 0.0).toDouble(),
      bgImageMargin: ((json['bgImageMargin'] as num?) ?? 0.0).toDouble(),
      transparentBackground: (json['transparentBackground'] as bool?) ?? false,
      quietZone: ((json['quietZone'] as num?) ?? 4).toInt(),
      imageMode: enumOf(ImageMode.values, json['imageMode'], ImageMode.none),
      logoScale: ((json['logoScale'] as num?) ?? 0.22).toDouble(),
      logoMask: enumOf(LogoMask.values, json['logoMask'], LogoMask.square),
      logoPadding: ((json['logoPadding'] as num?) ?? 1.0).toDouble(),
      logoBorder: (json['logoBorder'] as bool?) ?? false,
      logoOpacity: ((json['logoOpacity'] as num?) ?? 1.0).toDouble(),
      imageBrightness: ((json['imageBrightness'] as num?) ?? 0).toDouble(),
      imageContrast: ((json['imageContrast'] as num?) ?? 0).toDouble(),
      imageSaturation: ((json['imageSaturation'] as num?) ?? 1).toDouble(),
      imageZoom: ((json['imageZoom'] as num?) ?? 1.0).toDouble(),
      imageOffsetX: ((json['imageOffsetX'] as num?) ?? 0.0).toDouble(),
      imageOffsetY: ((json['imageOffsetY'] as num?) ?? 0.0).toDouble(),
      matrixStrength: ((json['matrixStrength'] as num?) ?? 0.55).toDouble(),
      halftoneIntensity: ((json['halftoneIntensity'] as num?) ?? 0.6).toDouble(),
      subjectShape: enumOf(SubjectShape.values, json['subjectShape'], SubjectShape.off),
      subjectShowOutline: (json['subjectShowOutline'] as bool?) ?? true,
      subjectX: ((json['subjectX'] as num?) ?? 0.0).toDouble(),
      subjectY: ((json['subjectY'] as num?) ?? 0.0).toDouble(),
      subjectWidth: ((json['subjectWidth'] as num?) ?? 0.58).toDouble(),
      subjectHeight: ((json['subjectHeight'] as num?) ?? 0.80).toDouble(),
      subjectSoftEdge: ((json['subjectSoftEdge'] as num?) ?? 0.35).toDouble(),
      subjectDots: ((json['subjectDots'] as num?) ?? 0.40).toDouble(),
      backgroundDots: ((json['backgroundDots'] as num?) ?? 1.0).toDouble(),
      scanProtection: ((json['scanProtection'] as num?) ?? 0.50).toDouble(),
      exportSize: ((json['exportSize'] as num?) ?? 1024).toInt(),
      exportFormat: enumOf(ExportFormat.values, json['exportFormat'], ExportFormat.png),
      frameStyle: frame,
      upiStandeeLabel: upiLbl,
      wifiLabel: wifiLbl,
      outlineEnabled: (json['outlineEnabled'] as bool?) ??
          (upiLbl || wifiLbl || frame == QrFrameStyle.polaroid || frame == QrFrameStyle.bubble),
      outlineFillMode: enumOf(BackgroundMode.values, json['outlineFillMode'], BackgroundMode.color),
      outlineColor: json['outlineColor'] is num
          ? ui.Color((json['outlineColor'] as num).toInt())
          : kWhite,
      outlineFill: json['outlineFill'] is Map<String, dynamic>
          ? QrFill.fromJson(json['outlineFill'] as Map<String, dynamic>)
          : const QrFill(
              kind: FillKind.linear,
              colors: [ui.Color(0xFF14365A), ui.Color(0xFF0B6E4F)],
            ),
      outlineImageOpacity: ((json['outlineImageOpacity'] as num?) ?? 1.0).toDouble(),
      outlineImageZoom: ((json['outlineImageZoom'] as num?) ?? 1.0).toDouble(),
      outlineImageOffsetX: ((json['outlineImageOffsetX'] as num?) ?? 0.0).toDouble(),
      outlineImageOffsetY: ((json['outlineImageOffsetY'] as num?) ?? 0.0).toDouble(),
      outlinePlacement: enumOf(OutlinePlacement.values, json['outlinePlacement'], OutlinePlacement.beneath),
      pointerPosition: ((json['pointerPosition'] as num?) ?? 0.48).toDouble(),
      outlineAbove: json['outlineAbove'] is Map<String, dynamic>
          ? QrOutlineSlot.fromJson(json['outlineAbove'] as Map<String, dynamic>)
          : const QrOutlineSlot(text: 'GENQR STUDIO'),
      outlineBeneath: json['outlineBeneath'] is Map<String, dynamic>
          ? QrOutlineSlot.fromJson(json['outlineBeneath'] as Map<String, dynamic>)
          : const QrOutlineSlot(text: 'SCAN ME'),
    );
  }
}

// ---------------------------------------------------------------------------
// Scannability analysis
// ---------------------------------------------------------------------------

enum SafetyLevel { safe, caution, danger }

@immutable
class ScanSafetyReport {
  const ScanSafetyReport({
    required this.ratio,
    required this.level,
    required this.warnings,
  });

  /// Worst-case WCAG contrast between any ink colour and the light colour.
  final double ratio;
  final SafetyLevel level;
  final List<String> warnings;

  static ScanSafetyReport evaluate(
    QrDesignConfig c, {
    required bool hasImage,
    int? matrixSize,
  }) {
    final lights = c.transparentBackground
        ? [kWhite.toARGB32()]
        : c.effectiveBackgroundFill.stops.map((e) => e.toARGB32()).toList();
    final inks = [
      ...c.moduleFill.stops,
      ...c.eyeFrameFill.stops,
      ...c.eyePupilFill.stops,
    ].map((e) => e.toARGB32()).toList();

    var worst = 21.0;
    var inkLum = 0.0;
    for (final ink in inks) {
      inkLum += relativeLuminance(ink);
      for (final light in lights) {
        worst = math.min(worst, contrastRatio(ink, light));
      }
    }
    inkLum /= inks.length;
    var bgLum = 0.0;
    for (final light in lights) {
      bgLum += relativeLuminance(light);
    }
    bgLum /= lights.length;
    final inverted = inkLum > bgLum;

    final warnings = <String>[];
    var level = SafetyLevel.safe;
    void caution(String w) {
      warnings.add(w);
      if (level == SafetyLevel.safe) level = SafetyLevel.caution;
    }

    void danger(String w) {
      warnings.add(w);
      level = SafetyLevel.danger;
    }

    final isUpi = c.content.type == QrContentType.upi;
    if (worst < (isUpi ? 4.5 : 3)) {
      danger(
        isUpi
            ? 'Contrast ${worst.toStringAsFixed(1)}:1 is too low for UPI payment scanning (aim for 4.5:1+).'
            : 'Contrast ${worst.toStringAsFixed(1)}:1 is too low. Darken the ink or lighten the background.',
      );
    } else if (worst < (isUpi ? 7.0 : 4.5)) {
      caution(
        isUpi
            ? 'Aim for 7:1 or higher contrast for instant UPI payment scanning.'
            : 'Contrast is borderline. Aim for 4.5:1 or more.',
      );
    }
    if (inverted) {
      danger('Light ink on a dark background (inverted) fails on many scanners.');
    }
    if (c.transparentBackground) {
      caution('Transparent background: place the code on a light, plain surface.');
    }
    if (c.quietZone < 2) {
      caution('Quiet zone under 2 modules can break scanning on busy surfaces.');
    }
    if (c.frameStyle != QrFrameStyle.card && c.quietZone == 0) {
      caution('Quiet zone 0 with ${c.frameStyle.label} frame may clip outer modules.');
    }
    if (c.backgroundMode == BackgroundMode.image &&
        !c.transparentBackground &&
        c.bgImageMargin == 0 &&
        c.bgImageOpacity > 0.55) {
      caution('High background image opacity may lower contrast — add a Code margin or lower opacity.');
    }
    if (hasImage && c.imageMode == ImageMode.logo && matrixSize != null) {
      final side = c.logoScale * matrixSize + 2 * c.logoPadding;
      final coverage = (side * side) / (matrixSize * matrixSize);
      if (coverage > 0.14) {
        caution('Logo covers ${(coverage * 100).round()}% of the code. Test before printing.');
      }
    }
    if (hasImage && c.imageMode == ImageMode.photoWeave && c.matrixStrength < 0.35) {
      caution('Low matrix strength: the photo may overpower the code.');
    }
    if (hasImage &&
        c.imageMode == ImageMode.photoWeave &&
        c.subjectShape != SubjectShape.off &&
        c.subjectDots < 0.25 &&
        c.scanProtection < 0.35) {
      caution('Subject dots and scan protection are low — verify scan on a device.');
    }
    return ScanSafetyReport(ratio: worst, level: level, warnings: warnings);
  }
}

// ---------------------------------------------------------------------------
// Offline artistic presets (Pro)
// ---------------------------------------------------------------------------

@immutable
class QrPreset {
  const QrPreset({
    required this.name,
    required this.swatch,
    required this.apply,
  });

  final String name;

  /// Colours shown on the preset chip.
  final List<ui.Color> swatch;

  final QrDesignConfig Function(QrDesignConfig base, {required bool hasImage}) apply;

  static final List<QrPreset> all = [
    QrPreset(
      name: 'Ink & Paper',
      swatch: const [kInk, ui.Color(0xFFFAF7F0)],
      apply: (b, {required hasImage}) => b.copyWith(
        moduleShape: ModuleShape.square,
        eyeFrameShape: EyeShape.square,
        eyePupilShape: EyeShape.square,
        moduleFill: const QrFill.solid(kInk),
        eyeFrameFill: const QrFill.solid(kInk),
        eyePupilFill: const QrFill.solid(kInk),
        backgroundColor: const ui.Color(0xFFFAF7F0),
        transparentBackground: false,
      ),
    ),
    QrPreset(
      name: 'Blueprint',
      swatch: const [ui.Color(0xFF14365A), ui.Color(0xFF1F6F8B), ui.Color(0xFFEAF6F6)],
      apply: (b, {required hasImage}) => b.copyWith(
        moduleShape: ModuleShape.rounded,
        eyeFrameShape: EyeShape.rounded,
        eyePupilShape: EyeShape.square,
        moduleFill: const QrFill(
          kind: FillKind.linear,
          colors: [ui.Color(0xFF14365A), ui.Color(0xFF1F6F8B)],
          angle: 45,
        ),
        eyeFrameFill: const QrFill.solid(ui.Color(0xFF14365A)),
        eyePupilFill: const QrFill.solid(ui.Color(0xFFB83B3B)),
        backgroundColor: const ui.Color(0xFFEAF6F6),
        transparentBackground: false,
      ),
    ),
    QrPreset(
      name: 'Coral Pop',
      swatch: const [ui.Color(0xFFB0302A), ui.Color(0xFF6E1A36), ui.Color(0xFFFFF4E0)],
      apply: (b, {required hasImage}) => b.copyWith(
        moduleShape: ModuleShape.circle,
        eyeFrameShape: EyeShape.circle,
        eyePupilShape: EyeShape.circle,
        moduleFill: const QrFill(
          kind: FillKind.radial,
          colors: [ui.Color(0xFFB0302A), ui.Color(0xFF6E1A36)],
        ),
        eyeFrameFill: const QrFill.solid(ui.Color(0xFF6E1A36)),
        eyePupilFill: const QrFill.solid(ui.Color(0xFFB0302A)),
        backgroundColor: const ui.Color(0xFFFFF4E0),
        transparentBackground: false,
      ),
    ),
    QrPreset(
      name: 'Liquid Mint',
      swatch: const [ui.Color(0xFF0B6E4F), kInk, ui.Color(0xFFF2FBF7)],
      apply: (b, {required hasImage}) => b.copyWith(
        moduleShape: ModuleShape.liquid,
        eyeFrameShape: EyeShape.rounded,
        eyePupilShape: EyeShape.rounded,
        moduleFill: const QrFill(
          kind: FillKind.linear,
          colors: [ui.Color(0xFF0B6E4F), kInk],
          angle: 90,
        ),
        eyeFrameFill: const QrFill.solid(ui.Color(0xFF0B6E4F)),
        eyePupilFill: const QrFill.solid(kInk),
        backgroundColor: const ui.Color(0xFFF2FBF7),
        transparentBackground: false,
      ),
    ),
    QrPreset(
      name: 'Midnight Leaf',
      swatch: const [ui.Color(0xFF2D1E5F), ui.Color(0xFF5B2A86), ui.Color(0xFFFFFBEA)],
      apply: (b, {required hasImage}) => b.copyWith(
        moduleShape: ModuleShape.diamond,
        eyeFrameShape: EyeShape.leaf,
        eyePupilShape: EyeShape.leaf,
        moduleFill: const QrFill(
          kind: FillKind.linear,
          colors: [ui.Color(0xFF2D1E5F), ui.Color(0xFF5B2A86), kInk],
          angle: 135,
        ),
        eyeFrameFill: const QrFill(
          kind: FillKind.linear,
          colors: [ui.Color(0xFF5B2A86), ui.Color(0xFF2D1E5F)],
          angle: 45,
        ),
        eyePupilFill: const QrFill.solid(ui.Color(0xFF2D1E5F)),
        backgroundColor: const ui.Color(0xFFFFFBEA),
        transparentBackground: false,
      ),
    ),
    QrPreset(
      name: 'Double Ink',
      swatch: const [kInk, ui.Color(0xFFC0392B), ui.Color(0xFFFAF7F0)],
      apply: (b, {required hasImage}) => b.copyWith(
        moduleShape: ModuleShape.rounded,
        eyeFrameShape: EyeShape.doubleInk,
        eyePupilShape: EyeShape.doubleInk,
        moduleFill: const QrFill.solid(kInk),
        eyeFrameFill: const QrFill.solid(kInk),
        eyePupilFill: const QrFill.solid(ui.Color(0xFFC0392B)),
        backgroundColor: const ui.Color(0xFFFAF7F0),
        transparentBackground: false,
      ),
    ),
    QrPreset(
      name: 'Halftone Photo',
      swatch: const [kInk, ui.Color(0xFF4ECDC4), ui.Color(0xFFFFE66D)],
      apply: (b, {required hasImage}) => b.copyWith(
        moduleShape: ModuleShape.halftone,
        eyeFrameShape: EyeShape.rounded,
        eyePupilShape: EyeShape.circle,
        moduleFill: const QrFill.solid(kInk),
        eyeFrameFill: const QrFill.solid(kInk),
        eyePupilFill: const QrFill.solid(kInk),
        backgroundColor: kWhite,
        transparentBackground: false,
        imageMode: hasImage ? ImageMode.photoWeave : b.imageMode,
        matrixStrength: 0.6,
        halftoneIntensity: 0.7,
      ),
    ),
  ];
}

// ---------------------------------------------------------------------------
// Controller
// ---------------------------------------------------------------------------

/// Holds the current design, the encoded matrix and the uploaded image.
class QrStudioController extends ChangeNotifier {
  QrStudioController({QrDesignConfig initial = const QrDesignConfig(), bool? isPro})
    : isPro = isPro ?? AppBrand.isPro {
    _config = this.isPro ? initial : initial.gatedForFreeTier();
    _refreshMatrix();
  }

  final bool isPro;

  late QrDesignConfig _config;
  QrDesignConfig get config => _config;

  QrSourceImage? _image;
  QrSourceImage? get image => _image;
  bool get hasImage => _image != null;

  QrSourceImage? _bgImage;
  QrSourceImage? get bgImage => _bgImage;
  bool get hasBgImage => _bgImage != null;

  QrSourceImage? _outlineImage;
  QrSourceImage? get outlineImage => _outlineImage;
  bool get hasOutlineImage => _outlineImage != null;

  QrSourceImage? _aboveImage;
  QrSourceImage? get aboveImage => _aboveImage;
  bool get hasAboveImage => _aboveImage != null;

  QrSourceImage? _aboveImage2;
  QrSourceImage? get aboveImage2 => _aboveImage2;
  bool get hasAboveImage2 => _aboveImage2 != null;

  List<QrSourceImage?> get aboveImages => [_aboveImage, _aboveImage2];

  QrSourceImage? _beneathImage;
  QrSourceImage? get beneathImage => _beneathImage;
  bool get hasBeneathImage => _beneathImage != null;

  QrSourceImage? _beneathImage2;
  QrSourceImage? get beneathImage2 => _beneathImage2;
  bool get hasBeneathImage2 => _beneathImage2 != null;

  List<QrSourceImage?> get beneathImages => [_beneathImage, _beneathImage2];

  QrMatrix? _matrix;
  QrMatrix? get matrix => _matrix;

  String? _encodeError;
  String? get encodeError => _encodeError;

  bool _busy = false;
  bool get busy => _busy;

  ScanSafetyReport? _report;
  ScanSafetyReport get scanReport => _report ??= ScanSafetyReport.evaluate(
    _config,
    hasImage: hasImage,
    matrixSize: _matrix?.size,
  );

  QrEcc get effectiveEcc => _config.effectiveEcc(hasImage: hasImage);
  bool get eccLocked =>
      effectiveEcc != _config.ecc ||
      _config.content.type == QrContentType.upi ||
      (hasImage && _config.imageMode != ImageMode.none);

  bool allows(ProFeature feature) => isPro;

  /// Applies [change] to the design (Pro-only values are dropped on web).
  void update(QrDesignConfig Function(QrDesignConfig c) change) {
    var next = change(_config);
    if (!isPro) next = next.gatedForFreeTier();
    _config = next;
    _report = null;
    _refreshMatrix();
    notifyListeners();
  }

  void updateContent(QrContent Function(QrContent c) change) {
    final nextContent = change(_config.content);
    var next = _config.copyWith(
      content: !isPro && nextContent.type.isPro
          ? nextContent.copyWith(type: QrContentType.url, clearRawBytes: true)
          : nextContent,
    );
    if (!isPro) next = next.gatedForFreeTier();
    _config = next;
    _report = null;
    _refreshMatrix();
    notifyListeners();
  }

  /// Applies a curated gallery sample directly so all showcased shapes, eye
  /// styles, gradients, and frames appear accurately in the studio.
  void applySample(QrDesignConfig sample) {
    var next = sample;
    if (!isPro) {
      next = next.copyWith(
        content: next.content.type.isPro
            ? next.content.copyWith(type: QrContentType.url, clearRawBytes: true)
            : next.content,
        exportSize: next.exportSize > 1024 ? 1024 : next.exportSize,
        exportFormat: ExportFormat.png,
        frameStyle: next.frameStyle.isPro ? QrFrameStyle.card : next.frameStyle,
      );
      if (next.frameStyle.isPro || next.outlineFillMode != BackgroundMode.color) {
        next = next.gatedForFreeTier();
      }
    }
    _disposeOutlineAndBgImages();
    _image?.dispose();
    _image = null;
    _config = next;
    _report = null;
    _refreshMatrix();
    notifyListeners();
  }

  void _disposeOutlineAndBgImages() {
    _bgImage?.dispose();
    _bgImage = null;
    _outlineImage?.dispose();
    _outlineImage = null;
    _aboveImage?.dispose();
    _aboveImage = null;
    _aboveImage2?.dispose();
    _aboveImage2 = null;
    _beneathImage?.dispose();
    _beneathImage = null;
    _beneathImage2?.dispose();
    _beneathImage2 = null;
  }

  void setBusy(bool value) {
    if (_busy == value) return;
    _busy = value;
    notifyListeners();
  }

  /// Decodes and installs an uploaded picture.
  Future<void> setImageBytes(Uint8List bytes) async {
    final decoded = await QrSourceImage.decode(bytes);
    _image?.dispose();
    _image = decoded;
    if (_config.imageMode == ImageMode.none) {
      _config = _config.copyWith(imageMode: ImageMode.logo);
    }
    _report = null;
    _refreshMatrix();
    notifyListeners();
  }

  void clearImage() {
    _image?.dispose();
    _image = null;
    _config = _config.copyWith(imageMode: ImageMode.none);
    _report = null;
    _refreshMatrix();
    notifyListeners();
  }

  /// Decodes and installs a background image.
  Future<void> setBgImageBytes(Uint8List bytes) async {
    final decoded = await QrSourceImage.decode(bytes);
    _bgImage?.dispose();
    _bgImage = decoded;
    _config = _config.copyWith(
      backgroundMode: BackgroundMode.image,
      transparentBackground: false,
    );
    _report = null;
    notifyListeners();
  }

  Future<void> useForegroundAsBgImage() async {
    final src = _image;
    if (src == null) return;
    await setBgImageBytes(await src.pngBytes());
  }

  void clearBgImage() {
    _bgImage?.dispose();
    _bgImage = null;
    if (_config.backgroundMode == BackgroundMode.image) {
      _config = _config.copyWith(backgroundMode: BackgroundMode.color);
    }
    _report = null;
    notifyListeners();
  }

  Future<void> setOutlineImageBytes(Uint8List bytes) async {
    final decoded = await QrSourceImage.decode(bytes);
    _outlineImage?.dispose();
    _outlineImage = decoded;
    update((x) => x.copyWith(outlineEnabled: true, outlineFillMode: BackgroundMode.image));
  }

  void clearOutlineImage() {
    _outlineImage?.dispose();
    _outlineImage = null;
    if (_config.outlineFillMode == BackgroundMode.image) {
      update((x) => x.copyWith(outlineFillMode: BackgroundMode.color));
    } else {
      notifyListeners();
    }
  }

  Future<void> setAboveImageBytes(Uint8List bytes) => setAboveSlotImageBytes(0, bytes);

  Future<void> setAboveImage2Bytes(Uint8List bytes) => setAboveSlotImageBytes(1, bytes);

  Future<void> setAboveSlotImageBytes(int index, Uint8List bytes) async {
    assert(index == 0 || index == 1);
    final decoded = await QrSourceImage.decode(bytes);
    if (index == 0) {
      _aboveImage?.dispose();
      _aboveImage = decoded;
    } else {
      _aboveImage2?.dispose();
      _aboveImage2 = decoded;
    }
    notifyListeners();
  }

  void clearAboveImage() => clearAboveSlotImage(0);

  void clearAboveImage2() => clearAboveSlotImage(1);

  void clearAboveSlotImage(int index) {
    assert(index == 0 || index == 1);
    if (index == 0) {
      _aboveImage?.dispose();
      _aboveImage = null;
    } else {
      _aboveImage2?.dispose();
      _aboveImage2 = null;
    }
    notifyListeners();
  }

  Future<void> setBeneathImageBytes(Uint8List bytes) => setBeneathSlotImageBytes(0, bytes);

  Future<void> setBeneathImage2Bytes(Uint8List bytes) => setBeneathSlotImageBytes(1, bytes);

  Future<void> setBeneathSlotImageBytes(int index, Uint8List bytes) async {
    assert(index == 0 || index == 1);
    final decoded = await QrSourceImage.decode(bytes);
    if (index == 0) {
      _beneathImage?.dispose();
      _beneathImage = decoded;
    } else {
      _beneathImage2?.dispose();
      _beneathImage2 = decoded;
    }
    notifyListeners();
  }

  void clearBeneathImage() => clearBeneathSlotImage(0);

  void clearBeneathImage2() => clearBeneathSlotImage(1);

  void clearBeneathSlotImage(int index) {
    assert(index == 0 || index == 1);
    if (index == 0) {
      _beneathImage?.dispose();
      _beneathImage = null;
    } else {
      _beneathImage2?.dispose();
      _beneathImage2 = null;
    }
    notifyListeners();
  }

  void applyPreset(QrPreset preset) {
    if (!isPro) return;
    update((c) => preset.apply(c, hasImage: hasImage));
  }

  /// Resets everything: content, customisation, and uploaded images.
  void resetAll() {
    _image?.dispose();
    _image = null;
    _disposeOutlineAndBgImages();
    _config = isPro ? const QrDesignConfig() : const QrDesignConfig().gatedForFreeTier();
    _report = null;
    _refreshMatrix();
    notifyListeners();
  }

  void resetStyle() => resetAll();

  String _encodedData = '';
  Uint8List? _encodedRawBytes;
  int? _encodedRawEci;
  QrEcc? _encodedEcc;

  void _refreshMatrix() {
    final content = _config.content;
    final data = content.encode();
    final raw = content.rawBytes;
    final eci = content.rawEci;
    final ecc = effectiveEcc;
    if (data == _encodedData &&
        listEquals(raw, _encodedRawBytes) &&
        eci == _encodedRawEci &&
        ecc == _encodedEcc &&
        (_matrix != null || _encodeError != null)) {
      return;
    }
    _encodedData = data;
    _encodedRawBytes = raw == null ? null : Uint8List.fromList(raw);
    _encodedRawEci = eci;
    _encodedEcc = ecc;
    try {
      _matrix = content.encodeMatrix(ecc);
      _encodeError = null;
    } on QrEncodeException catch (e) {
      _matrix = null;
      _encodeError = e.message;
    }
    _report = null;
  }

  @override
  void dispose() {
    _image?.dispose();
    _disposeOutlineAndBgImages();
    super.dispose();
  }
}
