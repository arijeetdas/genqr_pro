import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show PointMode;

import 'package:material_ui/material_ui.dart';

/// Drafting-paper palette.
abstract final class SketchColors {
  static const paper = Color(0xFFFAF7F0);
  static const paperDeep = Color(0xFFF2ECDF);
  static const card = Color(0xFFFFFDF8);
  static const ink = Color(0xFF1E1E1E);
  static const inkSoft = Color(0xFF5B5750);
  static const inkFaint = Color(0x331E1E1E);
  static const gridDot = Color(0x2E1E1E1E);
  static const blueprint = Color(0x144ECDC4);
  static const yellow = Color(0xFFFFE66D);
  static const cyan = Color(0xFF4ECDC4);
  static const coral = Color(0xFFFF6B6B);
  static const marginRed = Color(0x40FF6B6B);
}

/// Line weights and offsets for the ink style.
abstract final class SketchMetrics {
  static const double border = 1.75;
  static const double thinRule = 0.8;
  static const Offset shadow = Offset(3, 3);
  static const double radius = 4;
  static const double gridSpacing = 22;
}

/// System fonts only: no bundled font files.
abstract final class SketchFonts {
  static const String mono = 'monospace';
  static const List<String> monoFallback = [
    'Menlo',
    'SF Mono',
    'Consolas',
    'Roboto Mono',
    'Droid Sans Mono',
    'Courier New',
    'monospace',
  ];

  static const TextStyle monoStyle = TextStyle(
    fontFamily: mono,
    fontFamilyFallback: monoFallback,
  );
}

abstract final class SketchTheme {
  static ThemeData build() {
    final scheme = ColorScheme.fromSeed(
      seedColor: SketchColors.cyan,
      brightness: Brightness.light,
    ).copyWith(
      primary: SketchColors.ink,
      onPrimary: SketchColors.paper,
      secondary: SketchColors.cyan,
      onSecondary: SketchColors.ink,
      tertiary: SketchColors.yellow,
      error: SketchColors.coral,
      surface: SketchColors.card,
      onSurface: SketchColors.ink,
    );

    const inkBorder = BorderSide(color: SketchColors.ink, width: SketchMetrics.border);
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: SketchColors.paper,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      visualDensity: VisualDensity.standard,
    );

    final text = base.textTheme.apply(
      bodyColor: SketchColors.ink,
      displayColor: SketchColors.ink,
    );

    TextStyle? mono(TextStyle? s, {FontWeight? weight, double? spacing}) => s?.copyWith(
      fontFamily: SketchFonts.mono,
      fontFamilyFallback: SketchFonts.monoFallback,
      fontWeight: weight,
      letterSpacing: spacing,
    );

    return base.copyWith(
      textTheme: text.copyWith(
        headlineSmall: mono(text.headlineSmall, weight: FontWeight.w700, spacing: -0.5),
        titleLarge: mono(text.titleLarge, weight: FontWeight.w700, spacing: -0.3),
        titleMedium: mono(text.titleMedium, weight: FontWeight.w700),
        titleSmall: mono(text.titleSmall, weight: FontWeight.w700, spacing: 0.4),
        labelLarge: mono(text.labelLarge, weight: FontWeight.w700),
        labelMedium: mono(text.labelMedium, weight: FontWeight.w600),
        labelSmall: mono(text.labelSmall, weight: FontWeight.w600, spacing: 0.6),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        labelStyle: const TextStyle(color: SketchColors.inkSoft),
        floatingLabelStyle: SketchFonts.monoStyle.copyWith(
          color: SketchColors.ink,
          fontWeight: FontWeight.w700,
        ),
        enabledBorder: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(SketchMetrics.radius)),
          borderSide: inkBorder,
        ),
        focusedBorder: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(SketchMetrics.radius)),
          borderSide: BorderSide(color: SketchColors.ink, width: 2.5),
        ),
        border: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(SketchMetrics.radius)),
          borderSide: inkBorder,
        ),
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: SketchColors.ink,
        selectionColor: Color(0x80FFE66D),
        selectionHandleColor: SketchColors.ink,
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: SketchColors.ink,
          borderRadius: BorderRadius.circular(SketchMetrics.radius),
        ),
        textStyle: SketchFonts.monoStyle.copyWith(color: SketchColors.paper, fontSize: 12),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: SketchColors.ink),
    );
  }
}

/// Procedural drafting paper: cream sheet, dot grid, faint blueprint
/// cross-hatch every 5th line and a red margin rule. Painted at runtime.
class SketchPaperPainter extends CustomPainter {
  const SketchPaperPainter({this.showMargin = true});

  final bool showMargin;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = SketchColors.paper);

    const g = SketchMetrics.gridSpacing;
    final major = Paint()
      ..color = SketchColors.blueprint
      ..strokeWidth = 1;
    for (var x = g * 5; x < size.width; x += g * 5) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), major);
    }
    for (var y = g * 5; y < size.height; y += g * 5) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), major);
    }

    final dot = Paint()
      ..color = SketchColors.gridDot
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final cols = ((size.width - g) / g).floor().clamp(0, 500);
    final rows = ((size.height - g) / g).floor().clamp(0, 500);
    if (cols > 0 && rows > 0) {
      final raw = Float32List(cols * rows * 2);
      var idx = 0;
      for (var r = 1; r <= rows; r++) {
        final y = r * g;
        for (var c = 1; c <= cols; c++) {
          raw[idx++] = c * g;
          raw[idx++] = y;
        }
      }
      canvas.drawRawPoints(PointMode.points, raw, dot);
    }

    if (showMargin && size.width > 520) {
      final margin = Paint()
        ..color = SketchColors.marginRed
        ..strokeWidth = 1.2;
      canvas.drawLine(const Offset(36, 0), Offset(36, size.height), margin);
      canvas.drawLine(const Offset(40, 0), Offset(40, size.height), margin);
    }

    // Soft pencil smudge in a corner for an analogue feel (deterministic).
    final rnd = math.Random(7);
    final smudge = Paint()..color = const Color(0x081E1E1E);
    for (var i = 0; i < 26; i++) {
      final dx = size.width - 30 - rnd.nextDouble() * 120;
      final dy = size.height - 20 - rnd.nextDouble() * 60;
      canvas.drawLine(Offset(dx, dy), Offset(dx + 18 + rnd.nextDouble() * 18, dy - 8), smudge..strokeWidth = 1);
    }
  }

  @override
  bool shouldRepaint(SketchPaperPainter oldDelegate) => oldDelegate.showMargin != showMargin;
}
