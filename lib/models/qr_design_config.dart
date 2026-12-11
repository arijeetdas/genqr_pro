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
  sms('SMS', isPro: true),
  vcard('Contact', isPro: true);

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

enum ExportFormat {
  png('PNG'),
  svg('SVG', isPro: true);

  const ExportFormat(this.label, {this.isPro = false});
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
        return p.isEmpty ? '' : 'tel:$p';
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
    }
  }

  static String _wifiEscape(String s) =>
      s.replaceAllMapped(RegExp(r'([\\;,:"])'), (m) => '\\${m[1]}');

  static String _vcEscape(String s) => s
      .replaceAll('\\', '\\\\')
      .replaceAll(',', '\\,')
      .replaceAll(';', '\\;')
      .replaceAll('\n', '\\n');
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
    this.matrixStrength = 0.55,
    this.halftoneIntensity = 0.6,
    this.exportSize = 1024,
    this.exportFormat = ExportFormat.png,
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

  /// How strongly the QR data pushes photo-weave sub-pixels (0..1).
  final double matrixStrength;

  /// Halftone dot modulation (0..1).
  final double halftoneIntensity;

  final int exportSize;
  final ExportFormat exportFormat;

  ImageAdjust get imageAdjust => ImageAdjust(
    brightness: imageBrightness,
    contrast: imageContrast,
    saturation: imageSaturation,
  );

  /// Light colour used where the code must read as "white".
  ui.Color get lightColor => transparentBackground ? kWhite : backgroundColor;

  /// ECC is forced to H whenever a logo or photo blend is active.
  QrEcc effectiveEcc({required bool hasImage}) =>
      hasImage && imageMode != ImageMode.none ? QrEcc.high : ecc;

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
    double? matrixStrength,
    double? halftoneIntensity,
    int? exportSize,
    ExportFormat? exportFormat,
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
      matrixStrength: (matrixStrength ?? this.matrixStrength).clamp(0.0, 1.0),
      halftoneIntensity: (halftoneIntensity ?? this.halftoneIntensity).clamp(0.0, 1.0),
      exportSize: exportSize ?? this.exportSize,
      exportFormat: exportFormat ?? this.exportFormat,
    );
  }

  /// Strips everything the free tier cannot use.
  QrDesignConfig gatedForFreeTier() {
    QrFill solid(QrFill f) => QrFill.solid(f.primary);
    return copyWith(
      content: content.type.isPro ? content.copyWith(type: QrContentType.url) : content,
      moduleShape: moduleShape.isPro ? ModuleShape.square : moduleShape,
      eyeFrameShape: eyeFrameShape.isPro ? EyeShape.square : eyeFrameShape,
      eyePupilShape: eyePupilShape.isPro ? EyeShape.square : eyePupilShape,
      moduleFill: solid(moduleFill),
      eyeFrameFill: solid(eyeFrameFill),
      eyePupilFill: solid(eyePupilFill),
      transparentBackground: false,
      imageMode: imageMode.isPro ? ImageMode.logo : imageMode,
      logoMask: logoMask.isPro ? LogoMask.square : logoMask,
      logoPadding: 1.0,
      logoBorder: false,
      logoOpacity: 1.0,
      imageBrightness: 0,
      imageContrast: 0,
      imageSaturation: 1,
      exportSize: exportSize > 1024 ? 1024 : exportSize,
      exportFormat: ExportFormat.png,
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
    final light = c.lightColor.toARGB32();
    final inks = [
      ...c.moduleFill.stops,
      ...c.eyeFrameFill.stops,
      ...c.eyePupilFill.stops,
    ].map((e) => e.toARGB32()).toList();

    var worst = 21.0;
    var inkLum = 0.0;
    for (final ink in inks) {
      worst = math.min(worst, contrastRatio(ink, light));
      inkLum += relativeLuminance(ink);
    }
    inkLum /= inks.length;
    final inverted = inkLum > relativeLuminance(light);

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

    if (worst < 3) {
      danger('Contrast ${worst.toStringAsFixed(1)}:1 is too low. Darken the ink or lighten the background.');
    } else if (worst < 4.5) {
      caution('Contrast is borderline. Aim for 4.5:1 or more.');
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
  bool get eccLocked => effectiveEcc != _config.ecc || (hasImage && _config.imageMode != ImageMode.none);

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

  void updateContent(QrContent Function(QrContent c) change) =>
      update((c) => c.copyWith(content: change(c.content)));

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

  void applyPreset(QrPreset preset) {
    if (!isPro) return;
    update((c) => preset.apply(c, hasImage: hasImage));
  }

  void resetStyle() => update(
    (c) => QrDesignConfig(
      content: c.content,
      imageMode: c.imageMode,
      exportSize: c.exportSize,
    ),
  );

  String _encodedData = '';
  QrEcc? _encodedEcc;

  void _refreshMatrix() {
    final data = _config.content.encode();
    final ecc = effectiveEcc;
    if (data == _encodedData && ecc == _encodedEcc && (_matrix != null || _encodeError != null)) {
      return;
    }
    _encodedData = data;
    _encodedEcc = ecc;
    try {
      _matrix = QrMatrixService.encode(data, ecc);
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
    super.dispose();
  }
}
