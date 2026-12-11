import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../config/app_brand.dart';
import '../engine/qr_art_painter.dart';
import '../engine/qr_matrix_service.dart';
import '../models/qr_design_config.dart';
import '../theme/sketch_theme.dart';
import '../widgets/sketch_widgets.dart';

enum _GalleryMode { spiral, orbit }

class _SampleCardData {
  _SampleCardData({
    required this.title,
    required this.config,
    required this.matrix,
  });

  final String title;
  final QrDesignConfig config;
  final QrMatrix matrix;
}

/// Interactive single-viewport Sketch UI landing gallery shown on the web
/// before entering the QR studio.
class LandingScreen extends StatefulWidget {
  const LandingScreen({super.key, required this.onEnter});

  /// Called when the user clicks "Make yours" (`null`) or picks a sample card.
  final ValueChanged<QrDesignConfig?> onEnter;

  @override
  State<LandingScreen> createState() => _LandingScreenState();
}

class _LandingScreenState extends State<LandingScreen> with TickerProviderStateMixin {
  late final AnimationController _drift;
  late final AnimationController _morph;
  late final List<_SampleCardData> _samples;

  _GalleryMode _mode = _GalleryMode.spiral;
  final ValueNotifier<double> _scrollPhase = ValueNotifier<double>(0.0);
  final ValueNotifier<int?> _hovered = ValueNotifier<int?>(null);
  bool _aboutOpen = false;

  @override
  void initState() {
    super.initState();
    _drift = AnimationController(vsync: this, duration: const Duration(seconds: 40))..repeat();
    _morph = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
    _samples = _buildSamples();
  }

  List<_SampleCardData> _buildSamples() {
    final configs = <(String, QrDesignConfig)>[
      (
        'Liquid Mint',
        QrPreset.all[3].apply(const QrDesignConfig(frameStyle: QrFrameStyle.stamp), hasImage: false),
      ),
      (
        'Coral Pop',
        QrPreset.all[2].apply(const QrDesignConfig(frameStyle: QrFrameStyle.rounded), hasImage: false),
      ),
      (
        'Blueprint',
        QrPreset.all[1].apply(const QrDesignConfig(frameStyle: QrFrameStyle.sketch), hasImage: false),
      ),
      (
        'Midnight Leaf',
        QrPreset.all[4].apply(const QrDesignConfig(frameStyle: QrFrameStyle.ticket), hasImage: false),
      ),
      (
        'Double Ink',
        QrPreset.all[5].apply(const QrDesignConfig(frameStyle: QrFrameStyle.sketch), hasImage: false),
      ),
      (
        'Halftone',
        QrPreset.all[6].apply(const QrDesignConfig(frameStyle: QrFrameStyle.stamp), hasImage: false),
      ),
      (
        'Ink & Paper',
        QrPreset.all[0].apply(const QrDesignConfig(frameStyle: QrFrameStyle.card), hasImage: false),
      ),
      (
        'UPI Standee',
        const QrDesignConfig(
          content: QrContent(
            type: QrContentType.upi,
            upiId: 'studio@upi',
            upiPayeeName: 'GenQR Cafe',
            upiAmount: '250',
          ),
          moduleShape: ModuleShape.rounded,
          eyeFrameShape: EyeShape.rounded,
          frameStyle: QrFrameStyle.sketch,
          upiStandeeLabel: true,
        ),
      ),
      (
        'Wi-Fi Ticket',
        const QrDesignConfig(
          content: QrContent(
            type: QrContentType.wifi,
            wifiSsid: 'Studio_5G',
            wifiPassword: 'sketch-password',
          ),
          moduleFill: QrFill.solid(Color(0xFF14365A)),
          eyeFrameFill: QrFill.solid(Color(0xFF14365A)),
          eyePupilFill: QrFill.solid(Color(0xFF0B6E4F)),
          frameStyle: QrFrameStyle.ticket,
          wifiLabel: true,
        ),
      ),
      (
        'Emerald Gradient',
        const QrDesignConfig(
          moduleShape: ModuleShape.liquid,
          eyeFrameShape: EyeShape.leaf,
          eyePupilShape: EyeShape.circle,
          moduleFill: QrFill(
            kind: FillKind.linear,
            colors: [Color(0xFF0B6E4F), Color(0xFF1F6F8B)],
            angle: 135,
          ),
          eyeFrameFill: QrFill.solid(Color(0xFF0B6E4F)),
          eyePupilFill: QrFill.solid(Color(0xFFFF6B6B)),
          backgroundColor: Color(0xFFF2FBF7),
          frameStyle: QrFrameStyle.rounded,
        ),
      ),
      (
        'Amber Stamp',
        const QrDesignConfig(
          moduleShape: ModuleShape.diamond,
          eyeFrameShape: EyeShape.doubleInk,
          eyePupilShape: EyeShape.circle,
          moduleFill: QrFill.solid(Color(0xFF6B3E00)),
          eyeFrameFill: QrFill.solid(Color(0xFF6B3E00)),
          eyePupilFill: QrFill.solid(Color(0xFFB0302A)),
          backgroundColor: Color(0xFFFFF7D6),
          frameStyle: QrFrameStyle.stamp,
        ),
      ),
      (
        'Plum Dots',
        const QrDesignConfig(
          moduleShape: ModuleShape.circle,
          eyeFrameShape: EyeShape.circle,
          eyePupilShape: EyeShape.circle,
          moduleFill: QrFill(
            kind: FillKind.radial,
            colors: [Color(0xFF5B2A86), Color(0xFF2D1E5F)],
          ),
          eyeFrameFill: QrFill.solid(Color(0xFF2D1E5F)),
          eyePupilFill: QrFill.solid(Color(0xFFC0392B)),
          backgroundColor: Color(0xFFFDF6FF),
          frameStyle: QrFrameStyle.ticket,
        ),
      ),
    ];

    return [
      for (var i = 0; i < configs.length; i++)
        _SampleCardData(
          title: configs[i].$1,
          config: configs[i].$2,
          matrix: QrMatrixService.encode(
            configs[i].$2.content.type == QrContentType.url
                ? 'https://github.com/arijeetdas/genqr_pro?style=$i'
                : configs[i].$2.content.encode(),
            configs[i].$2.effectiveEcc(hasImage: false),
          ),
        ),
    ];
  }

  @override
  void dispose() {
    _drift.dispose();
    _morph.dispose();
    _scrollPhase.dispose();
    _hovered.dispose();
    super.dispose();
  }

  void _setMode(_GalleryMode mode) {
    if (_mode == mode) return;
    setState(() => _mode = mode);
    if (mode == _GalleryMode.orbit) {
      _morph.forward();
    } else {
      _morph.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SketchColors.paper,
      body: SketchPaperBackground(
        child: SafeArea(
          child: Listener(
            onPointerSignal: (event) {
              if (event is PointerScrollEvent) {
                _scrollPhase.value += event.scrollDelta.dy * 0.0012;
              }
            },
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onPanUpdate: (d) {
                _scrollPhase.value -= (d.delta.dx + d.delta.dy) * 0.0018;
              },
              onTap: _aboutOpen ? () => setState(() => _aboutOpen = false) : null,
              child: LayoutBuilder(
                builder: (context, box) {
                  final compact = box.maxWidth < 720;
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      _GalleryLayer(
                        samples: _samples,
                        drift: _drift,
                        morph: _morph,
                        phase: _scrollPhase,
                        hovered: _hovered,
                        compact: compact,
                        onSelect: (cfg) => widget.onEnter(cfg),
                      ),
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: _TopBar(
                          compact: compact,
                          mode: _mode,
                          onModeChanged: _setMode,
                          onMakeYours: () => widget.onEnter(null),
                        ),
                      ),
                      Positioned(
                        bottom: 0,
                        left: 0,
                        right: 0,
                        child: _BottomBar(
                          compact: compact,
                          aboutOpen: _aboutOpen,
                          onToggleAbout: () => setState(() => _aboutOpen = !_aboutOpen),
                          onOpenPro: () => showProUpgradeDialog(context),
                        ),
                      ),
                      if (_aboutOpen)
                        Positioned(
                          right: compact ? 16 : 24,
                          bottom: 64,
                          left: compact ? 16 : null,
                          child: _AboutPopover(
                            onClose: () => setState(() => _aboutOpen = false),
                            onMakeYours: () => widget.onEnter(null),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GalleryLayer extends StatefulWidget {
  const _GalleryLayer({
    required this.samples,
    required this.drift,
    required this.morph,
    required this.phase,
    required this.hovered,
    required this.compact,
    required this.onSelect,
  });

  final List<_SampleCardData> samples;
  final Animation<double> drift;
  final Animation<double> morph;
  final ValueNotifier<double> phase;
  final ValueNotifier<int?> hovered;
  final bool compact;
  final ValueChanged<QrDesignConfig> onSelect;

  @override
  State<_GalleryLayer> createState() => _GalleryLayerState();
}

class _GalleryLayerState extends State<_GalleryLayer> {
  late final Listenable _animation = Listenable.merge([
    widget.drift,
    widget.morph,
    widget.phase,
    widget.hovered,
  ]);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        final h = box.maxHeight;
        final baseCard = (math.min(w, h) * (widget.compact ? 0.28 : 0.22)).clamp(108.0, 210.0);
        final tiles = [
          for (var i = 0; i < widget.samples.length; i++)
            _SampleQrTile(
              index: i,
              sample: widget.samples[i],
              hovered: widget.hovered,
              onTap: () => widget.onSelect(widget.samples[i].config),
            ),
        ];

        return AnimatedBuilder(
          animation: _animation,
          child: Center(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: widget.compact ? 20 : 48),
              child: _HeroHeadline(compact: widget.compact),
            ),
          ),
          builder: (context, heroChild) {
            final tMorph = Curves.easeInOutCubic.transform(widget.morph.value);
            final tDrift = widget.drift.value + widget.phase.value;
            final hoveredIdx = widget.hovered.value;
            final n = widget.samples.length;

            final entries = <({int i, double x, double y, double z, double scale})>[];
            for (var i = 0; i < n; i++) {
              // Spiral position (wrapping continuously along 0..1)
              final rawU = (i / n + tDrift) % 1.0;
              final u = rawU < 0 ? rawU + 1.0 : rawU;
              final helixAngle = u * math.pi * 4.0;
              final sx = (u - 0.5) * w * 0.86 +
                  math.sin(helixAngle) * w * (widget.compact ? 0.14 : 0.17);
              final sy = (u - 0.5) * h * 0.64 + math.cos(helixAngle) * h * 0.12;
              final sz = math.sin(helixAngle + 0.6); // -1..1
              final edgeFade = math.sin(u * math.pi).clamp(0.15, 1.0);
              final sScale = (0.58 + 0.44 * ((sz + 1) * 0.5)) * (0.72 + 0.28 * edgeFade);

              // Orbit position (elliptical 3D ring centered around hero headline)
              final orbitAngle = (i / n) * math.pi * 2.0 + tDrift * math.pi * 2.0;
              final ox = math.cos(orbitAngle) * w * (widget.compact ? 0.34 : 0.33);
              final oy = math.sin(orbitAngle) * h * (widget.compact ? 0.26 : 0.25);
              final oz = math.sin(orbitAngle);
              final oScale = 0.62 + 0.46 * ((oz + 1) * 0.5);

              entries.add((
                i: i,
                x: sx + (ox - sx) * tMorph,
                y: sy + (oy - sy) * tMorph,
                z: sz + (oz - sz) * tMorph,
                scale: sScale + (oScale - sScale) * tMorph,
              ));
            }
            entries.sort((a, b) => a.z.compareTo(b.z));

            final back = entries.where((e) => e.z < 0.15);
            final front = entries.where((e) => e.z >= 0.15);

            Widget buildCard(({int i, double x, double y, double z, double scale}) e) {
              final s = widget.samples[e.i];
              final isHovered = hoveredIdx == e.i;
              final aspect = QrArtRenderer.aspectRatioFor(s.config);
              final fixedW = baseCard;
              final fixedH = fixedW / aspect;
              final scale = e.scale * (isHovered ? 1.08 : 1.0);
              return Positioned(
                key: ValueKey(e.i),
                left: (w - fixedW) / 2,
                top: (h - fixedH) / 2,
                width: fixedW,
                height: fixedH,
                child: Transform(
                  transform: Matrix4.identity()
                    ..translateByDouble(e.x, e.y, 0.0, 1.0)
                    ..scaleByDouble(scale, scale, 1.0, 1.0),
                  alignment: Alignment.center,
                  child: tiles[e.i],
                ),
              );
            }

            return Stack(
              clipBehavior: Clip.none,
              children: [
                for (final e in back) buildCard(e),
                heroChild!,
                for (final e in front) buildCard(e),
              ],
            );
          },
        );
      },
    );
  }
}

class _HeroHeadline extends StatelessWidget {
  const _HeroHeadline({required this.compact});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final size = compact ? 34.0 : 58.0;
    return IgnorePointer(
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 24, vertical: compact ? 10 : 14),
        decoration: BoxDecoration(
          color: SketchColors.paper.withValues(alpha: 0.78),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Draft bold QR codes',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineMedium!.copyWith(
                fontSize: size,
                height: 1.08,
                fontWeight: FontWeight.w800,
                letterSpacing: -1.1,
              ),
            ),
            const SizedBox(height: 2),
            CustomPaint(
              painter: _HeroHighlightPainter(),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                child: Text(
                  'with soul.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium!.copyWith(
                    fontSize: size,
                    height: 1.08,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.1,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroHighlightPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Path()
      ..moveTo(0, size.height * 0.56)
      ..lineTo(size.width, size.height * 0.46)
      ..lineTo(size.width - 4, size.height * 0.94)
      ..lineTo(4, size.height * 0.98)
      ..close();
    canvas.drawPath(p, Paint()..color = SketchColors.yellow.withValues(alpha: 0.92));
  }

  @override
  bool shouldRepaint(_HeroHighlightPainter oldDelegate) => false;
}

class _SampleQrTile extends StatelessWidget {
  const _SampleQrTile({
    required this.index,
    required this.sample,
    required this.hovered,
    required this.onTap,
  });

  final int index;
  final _SampleCardData sample;
  final ValueNotifier<int?> hovered;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Try ${sample.title} QR style in studio',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => hovered.value = index,
        onExit: (_) {
          if (hovered.value == index) hovered.value = null;
        },
        child: GestureDetector(
          onTap: onTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: sketchBox(
                    color: Colors.white,
                    shadow: const Offset(3, 3),
                    border: 1.5,
                    radius: 5,
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (sample.config.frameStyle != QrFrameStyle.card)
                        const ColoredBox(color: SketchColors.paperDeep),
                      CustomPaint(
                        painter: QrArtPainter(config: sample.config, matrix: sample.matrix),
                        isComplex: true,
                        willChange: false,
                      ),
                    ],
                  ),
                ),
              ),
              ValueListenableBuilder<int?>(
                valueListenable: hovered,
                builder: (context, active, _) {
                  if (active != index) return const SizedBox.shrink();
                  return Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: sketchBox(
                        color: SketchColors.ink,
                        borderColor: SketchColors.ink,
                        shadow: const Offset(2, 2),
                        radius: 4,
                      ),
                      child: Text(
                        'TRY STYLE',
                        style: SketchFonts.monoStyle.copyWith(
                          color: SketchColors.yellow,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.compact,
    required this.mode,
    required this.onModeChanged,
    required this.onMakeYours,
  });

  final bool compact;
  final _GalleryMode mode;
  final ValueChanged<_GalleryMode> onModeChanged;
  final VoidCallback onMakeYours;

  @override
  Widget build(BuildContext context) {
    final modeButtons = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _ModeLink(
          label: 'SPIRAL',
          active: mode == _GalleryMode.spiral,
          onTap: () => onModeChanged(_GalleryMode.spiral),
        ),
        const SizedBox(width: 14),
        _ModeLink(
          label: 'ORBIT',
          active: mode == _GalleryMode.orbit,
          onTap: () => onModeChanged(_GalleryMode.orbit),
        ),
      ],
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(compact ? 16 : 24, 14, compact ? 16 : 24, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const GenQrLogoMark(size: 32),
              const SizedBox(width: 10),
              Text(
                AppBrand.name.toUpperCase(),
                style: SketchFonts.monoStyle.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
              if (!compact) ...[
                const Spacer(),
                modeButtons,
                const Spacer(),
              ] else
                const Spacer(),
              SketchButton(
                label: 'Enter Studio',
                icon: Icons.arrow_forward,
                compact: true,
                onPressed: onMakeYours,
              ),
            ],
          ),
          if (compact) ...[
            const SizedBox(height: 8),
            modeButtons,
          ],
        ],
      ),
    );
  }
}

class _ModeLink extends StatelessWidget {
  const _ModeLink({required this.label, required this.active, required this.onTap});

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: active,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: active
                ? sketchBox(color: SketchColors.yellow, shadow: const Offset(2, 2), radius: 3)
                : null,
            child: Text(
              label,
              style: SketchFonts.monoStyle.copyWith(
                fontSize: 12,
                fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                color: active ? SketchColors.ink : SketchColors.inkSoft,
                letterSpacing: 0.7,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.compact,
    required this.aboutOpen,
    required this.onToggleAbout,
    required this.onOpenPro,
  });

  final bool compact;
  final bool aboutOpen;
  final VoidCallback onToggleAbout;
  final VoidCallback onOpenPro;

  @override
  Widget build(BuildContext context) {
    final linkStyle = SketchFonts.monoStyle.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w700,
      color: SketchColors.ink,
      letterSpacing: 0.6,
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(compact ? 16 : 24, 8, compact ? 16 : 24, 16),
      child: Row(
        children: [
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: onOpenPro,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: sketchBox(color: SketchColors.cyan, shadow: const Offset(2, 2), radius: 3),
                child: Text('GET PRO APP', style: linkStyle),
              ),
            ),
          ),
          if (!compact) ...[
            const Spacer(),
            Text(
              'SCROLL OR DRAG TO EXPLORE',
              style: linkStyle.copyWith(color: SketchColors.inkSoft, fontSize: 11),
            ),
            const Spacer(),
          ] else
            const Spacer(),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: onToggleAbout,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: sketchBox(
                  color: aboutOpen ? SketchColors.yellow : Colors.white,
                  shadow: const Offset(2, 2),
                  radius: 3,
                ),
                child: Text(aboutOpen ? 'CLOSE ×' : 'ABOUT', style: linkStyle),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AboutPopover extends StatelessWidget {
  const _AboutPopover({required this.onClose, required this.onMakeYours});

  final VoidCallback onClose;
  final VoidCallback onMakeYours;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 400),
      child: SketchCard(
        color: SketchColors.ink,
        doubleRule: false,
        shadow: const Offset(4, 4),
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'ABOUT — THE PROJECT',
                    style: SketchFonts.monoStyle.copyWith(
                      color: SketchColors.yellow,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.7,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Semantics(
                  button: true,
                  label: 'Close about panel',
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: onClose,
                      child: Text(
                        'CLOSE ×',
                        style: SketchFonts.monoStyle.copyWith(
                          color: SketchColors.paper,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'WE WANTED TO BRING QR CODES TO LIFE: DIFFERENT FROM THE USUAL BLACK AND WHITE SQUARES.',
              style: SketchFonts.monoStyle.copyWith(
                color: SketchColors.paper,
                fontSize: 12.5,
                height: 1.45,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'EVERY CODE HERE IS SCANNABLE, GENERATED 100% OFFLINE WITH NO TRACKING OR WATERMARKS.',
              style: SketchFonts.monoStyle.copyWith(
                color: SketchColors.paper.withValues(alpha: 0.85),
                fontSize: 12,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerRight,
              child: SketchButton(
                label: 'Enter Studio',
                icon: Icons.arrow_forward,
                compact: true,
                onPressed: onMakeYours,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
