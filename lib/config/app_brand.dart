import 'package:flutter/foundation.dart' show kIsWeb;

/// Features that exist only in the full mobile studio (GenQR Pro).
enum ProFeature {
  photoWeave(
    'Photo-Weave & Subject art',
    'Blend a photo into the QR matrix with Subject masking & dot control.',
  ),
  advancedShapes(
    'Advanced shapes',
    'Dots, diamonds, liquid modules, leaf & double-ink eyes.',
  ),
  gradients(
    'Multi-stop gradients',
    'Linear & radial gradients for modules, eyes & background.',
  ),
  transparentBackground('Transparent background', 'Export with an alpha background.'),
  advancedImage(
    'Advanced image controls',
    'Background image, zoom, pan, masks, cutout padding, border, brightness & contrast.',
  ),
  highResExport('2048 & 4096 px exports', 'Print-ready high-resolution PNG.'),
  svgExport('SVG vector export', 'Infinitely scalable vector output.'),
  presets('Artistic presets', 'One-tap offline style presets.'),
  extraContentTypes(
    'vCard, SMS & Others codes',
    'Contact cards, pre-filled SMS, and custom raw-byte payloads.',
  ),
  qrClone(
    'QR Clone & raw byte cloning',
    'Import any QR image to copy exact raw bytes (including encrypted data) and auto-fill fields.',
  ),
  premiumFrames(
    'Premium export frames',
    'Collector Chamfer, Scallop, Plaque, Polaroid, and Bubble pointer frames.',
  ),
  outlineStudio(
    'Custom Outline studio',
    'Custom outline colors, gradients, images, Above/Beneath slots, text gradients, and banner graphics.',
  ),
  smartScanCheck(
    'Smart scan check & auto-optimise',
    'Scans exported QR pixels to verify your payload and optimise readability in one click.',
  ),
  history('Saved QR history', 'View, re-save, multi-select, and manage your saved single and batch exports.'),
  bulkQr('Bulk QR generator', 'Generate, edit, and name batches of QR codes in one guided flow.');

  const ProFeature(this.label, this.description);

  final String label;
  final String description;
}

/// Platform-driven branding and feature flags.
///
/// * Web  -> **GenQR** (essential free tier)
/// * Android / iOS -> **GenQR Pro** (full studio)
///
/// For local testing the tier can be forced with
/// `--dart-define=GENQR_FORCE_PRO=true` or `--dart-define=GENQR_FORCE_FREE=true`.
abstract final class AppBrand {
  static const bool _forcePro = bool.fromEnvironment('GENQR_FORCE_PRO');
  static const bool _forceFree = bool.fromEnvironment('GENQR_FORCE_FREE');

  /// Test hook: overrides the tier when non-null.
  static bool? debugOverridePro;

  /// Whether the full studio is unlocked on this platform.
  static bool get isPro {
    final override = debugOverridePro;
    if (override != null) return override;
    if (_forceFree) return false;
    if (_forcePro) return true;
    return !kIsWeb;
  }

  /// Display name: "GenQR" on the web, "GenQR Pro" on mobile.
  static String get name => kIsWeb ? 'GenQR' : 'GenQR Pro';

  static String get tagline => isPro
      ? 'Artistic QR studio · photo-weave · vector'
      : 'Clean, free QR codes in your browser';

  static const String proName = 'GenQR Pro';

  static const String releasesUrl = 'https://github.com/arijeetdas/genqr_pro/releases';
  static const String githubSiteUrl = 'https://git-genqr.arijeet.in';

  /// Test hook: intercepts external URL launches when non-null.
  static void Function(String url)? debugOnOpenUrl;

  /// Whether a given Pro feature is usable on this platform.
  static bool allows(ProFeature feature) => isPro;

  /// Export sizes available on this tier.
  static List<int> get exportSizes => const [512, 1024, 2048, 4096];

  static bool isExportSizeAllowed(int size) => isPro || size <= 1024;
}
