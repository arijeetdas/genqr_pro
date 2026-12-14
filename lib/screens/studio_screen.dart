import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../config/app_brand.dart';
import '../engine/image_sampler.dart';
import '../engine/qr_art_painter.dart';
import '../engine/qr_clone_service.dart';
import '../engine/qr_exporter.dart';
import '../engine/qr_scan_verifier.dart';
import '../models/qr_design_config.dart';
import '../services/history_service.dart';
import '../theme/sketch_theme.dart';
import '../widgets/sketch_widgets.dart';
import 'bulk_qr_screen.dart';
import 'history_screen.dart';

/// The drafting-table studio: sticky QR canvas + tabbed controls on phones,
/// side-by-side split on tablets and the web.
class StudioScreen extends StatefulWidget {
  const StudioScreen({super.key, required this.controller, this.onBackToLanding});

  final QrStudioController controller;
  final VoidCallback? onBackToLanding;

  /// Optional test hook overriding native gallery image selection.
  static Future<Uint8List?> Function()? debugPickImageBytes;

  @override
  State<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends State<StudioScreen> {
  static const _tabs = [
    SketchTab('Content', Icons.edit_note),
    SketchTab('Shape', Icons.grid_view),
    SketchTab('Color', Icons.palette_outlined),
    SketchTab('Image', Icons.image_outlined),
    SketchTab('Frame', Icons.filter_frames_outlined),
  ];

  int _tab = 0;
  bool _bannerDismissed = false;
  final _exportButtonKey = GlobalKey();

  QrStudioController get c => widget.controller;
  bool get isPro => c.isPro;

  void _locked(ProFeature feature) => showProUpgradeDialog(context, feature: feature);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SketchColors.paper,
      body: SketchPaperBackground(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              final wide = box.maxWidth >= 900;
              return wide ? _buildWide(box) : _buildNarrow(box);
            },
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- layout --

  Widget _buildWide(BoxConstraints box) {
    final leftWidth = (box.maxWidth * 0.42).clamp(380.0, 600.0);
    return Column(
      children: [
        _Header(
          controller: c,
          isPro: isPro,
          onGetPro: () => showProUpgradeDialog(context),
          onReset: _resetAll,
          onOpenExport: _showExportDialog,
          exportButtonKey: _exportButtonKey,
          onOpenHistory: _openHistory,
          onOpenBulkQr: _openBulkQr,
          onOpenAbout: () => showAboutGenQrDialog(context),
          onBrandTap: widget.onBackToLanding,
        ),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: leftWidth,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 16, 20),
                  child: RepaintBoundary(
                    child: ListenableBuilder(
                      listenable: c,
                      builder: (context, _) => LayoutBuilder(
                        builder: (context, panelBox) {
                          final tight = panelBox.maxHeight < 480;
                          final ultraTight = panelBox.maxHeight < 380;
                          return Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Flexible(
                                child: _PreviewCard(
                                  controller: c,
                                  compact: tight,
                                  fitParent: true,
                                ),
                              ),
                              SizedBox(height: tight ? 8 : 14),
                              SizedBox(
                                width: panelBox.maxWidth,
                                child: SketchCard(
                                  padding: EdgeInsets.all(tight ? 10 : 16),
                                  child: ScannabilityMeter(
                                    report: c.scanReport,
                                    compact: ultraTight,
                                  ),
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
              Container(width: SketchMetrics.border, color: SketchColors.ink.withValues(alpha: 0.15)),
              Expanded(
                child: Column(
                  children: [
                    const SizedBox(height: 8),
                    SketchTabBar(tabs: _tabs, index: _tab, onChanged: (i) => setState(() => _tab = i)),
                    Expanded(
                      child: RepaintBoundary(
                        child: ListenableBuilder(
                          listenable: c,
                          builder: (context, _) => _tabBody(maxWidth: 720),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildNarrow(BoxConstraints box) {
    final side = (box.maxHeight * 0.34).clamp(130.0, 340.0).clamp(0.0, box.maxWidth - 40);
    return Column(
      children: [
        _Header(
          controller: c,
          isPro: isPro,
          compact: true,
          onGetPro: () => showProUpgradeDialog(context),
          onReset: _resetAll,
          onOpenExport: _showExportDialog,
          exportButtonKey: _exportButtonKey,
          onOpenHistory: _openHistory,
          onOpenBulkQr: _openBulkQr,
          onOpenAbout: () => showAboutGenQrDialog(context),
          onBrandTap: widget.onBackToLanding,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
          child: RepaintBoundary(
            child: ListenableBuilder(
              listenable: c,
              builder: (context, _) {
                final previewWidth = (side + 30) * QrArtRenderer.aspectRatioFor(c.config);
                return Column(
                  children: [
                    SizedBox(width: previewWidth, child: _PreviewCard(controller: c, compact: true)),
                    const SizedBox(height: 8),
                    ScannabilityMeter(report: c.scanReport, compact: true),
                  ],
                );
              },
            ),
          ),
        ),
        SketchTabBar(tabs: _tabs, index: _tab, onChanged: (i) => setState(() => _tab = i)),
        Expanded(
          child: RepaintBoundary(
            child: ListenableBuilder(
              listenable: c,
              builder: (context, _) => _tabBody(),
            ),
          ),
        ),
      ],
    );
  }

  Widget _tabBody({double? maxWidth}) {
    final sections = switch (_tab) {
      0 => [_ContentForm(controller: c, onLocked: _locked, onCloneQr: _cloneFromQrImage)],
      1 => _shapeTab(),
      2 => _colorTab(),
      3 => _imageTab(),
      _ => _frameTab(),
    };
    final showBanner = !isPro && !_bannerDismissed;
    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth ?? double.infinity),
        child: ListView(
          key: PageStorageKey('tab$_tab'),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          children: [
            if (showBanner) ...[
              ProUpgradeBanner(
                onDismiss: () => setState(() => _bannerDismissed = true),
                onLearnMore: () => showProUpgradeDialog(context),
              ),
              const SizedBox(height: 16),
            ],
            for (final s in sections) ...[s, const SizedBox(height: 16)],
          ],
        ),
      ),
    );
  }

  // ----------------------------------------------------------------- shape --

  List<Widget> _shapeTab() {
    final cfg = c.config;
    return [
      SketchCard(
        title: 'Data modules',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SketchChoiceChips<ModuleShape>(
              options: ModuleShape.values,
              selected: cfg.moduleShape,
              labelOf: (s) => s.label,
              leadingOf: (s) => _ShapeGlyph.module(s),
              isLocked: (s) => s.isPro && !isPro,
              onLockedTap: () => _locked(ProFeature.advancedShapes),
              onSelected: (s) => c.update((x) => x.copyWith(moduleShape: s)),
            ),
            if (cfg.moduleShape == ModuleShape.halftone) ...[
              const SizedBox(height: 12),
              SketchSlider(
                label: 'Halftone dot intensity',
                value: cfg.halftoneIntensity,
                format: _pct,
                onChanged: (v) => c.update((x) => x.copyWith(halftoneIntensity: v)),
              ),
            ],
          ],
        ),
      ),
      SketchCard(
        title: 'Finder eyes',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _label('Outer frame'),
            SketchChoiceChips<EyeShape>(
              options: EyeShape.values,
              selected: cfg.eyeFrameShape,
              labelOf: (s) => s.label,
              leadingOf: (s) => _ShapeGlyph.frame(s),
              isLocked: (s) => s.isPro && !isPro,
              onLockedTap: () => _locked(ProFeature.advancedShapes),
              onSelected: (s) => c.update((x) => x.copyWith(eyeFrameShape: s)),
            ),
            const SizedBox(height: 14),
            _label('Inner pupil'),
            SketchChoiceChips<EyeShape>(
              options: EyeShape.values,
              selected: cfg.eyePupilShape,
              labelOf: (s) => s.label,
              leadingOf: (s) => _ShapeGlyph.pupil(s),
              isLocked: (s) => s.isPro && !isPro,
              onLockedTap: () => _locked(ProFeature.advancedShapes),
              onSelected: (s) => c.update((x) => x.copyWith(eyePupilShape: s)),
            ),
          ],
        ),
      ),
      SketchCard(
        title: 'Error correction',
        trailing: c.eccLocked ? const _LockNote('Locked to H') : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SketchChoiceChips<QrEcc>(
              options: QrEcc.values,
              selected: c.effectiveEcc,
              enabled: !c.eccLocked,
              labelOf: (e) => '${e.letter} · ${e.recovery}',
              onSelected: (e) => c.update((x) => x.copyWith(ecc: e)),
            ),
            const SizedBox(height: 8),
            Text(
              c.eccLocked
                  ? (cfg.content.type == QrContentType.upi
                      ? 'UPI payment codes pin error correction to H (30%) for instant scanning.'
                      : 'An image is blended in, so error correction is pinned to H (30%) to keep the code readable.')
                  : 'Higher levels survive damage and logos but make the code denser.',
              style: Theme.of(context).textTheme.bodySmall!.copyWith(color: SketchColors.inkSoft),
            ),
          ],
        ),
      ),
      SketchCard(
        title: 'Quiet zone',
        child: SketchSlider(
          label: 'Margin',
          value: cfg.quietZone.toDouble(),
          max: 8,
          divisions: 8,
          format: (v) => '${v.round()} modules',
          onChanged: (v) => c.update((x) => x.copyWith(quietZone: v.round())),
        ),
      ),
    ];
  }

  // ----------------------------------------------------------------- color --

  List<Widget> _colorTab() {
    final cfg = c.config;
    return [
      SketchCard(
        title: 'Artistic presets',
        trailing: isPro ? null : const SketchPadlockBadge(size: 16),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in QrPreset.all)
              _PresetChip(
                preset: p,
                locked: !isPro,
                onTap: () => isPro ? c.applyPreset(p) : _locked(ProFeature.presets),
              ),
          ],
        ),
      ),
      _FillEditor(
        title: 'Modules',
        fill: cfg.moduleFill,
        isPro: isPro,
        onLocked: () => _locked(ProFeature.gradients),
        onChanged: (f) => c.update((x) => x.copyWith(moduleFill: f)),
      ),
      _FillEditor(
        title: 'Eye frames',
        fill: cfg.eyeFrameFill,
        isPro: isPro,
        onLocked: () => _locked(ProFeature.gradients),
        onChanged: (f) => c.update((x) => x.copyWith(eyeFrameFill: f)),
        action: SketchButton(
          label: 'Match modules',
          compact: true,
          color: Colors.white,
          onPressed: () => c.update(
            (x) => x.copyWith(eyeFrameFill: x.moduleFill, eyePupilFill: x.moduleFill),
          ),
        ),
      ),
      _FillEditor(
        title: 'Eye pupils',
        fill: cfg.eyePupilFill,
        isPro: isPro,
        onLocked: () => _locked(ProFeature.gradients),
        onChanged: (f) => c.update((x) => x.copyWith(eyePupilFill: f)),
      ),
      _backgroundCard(),
      SketchCard(
        title: 'Scannability',
        child: ScannabilityMeter(report: c.scanReport),
      ),
    ];
  }

  // ----------------------------------------------------------------- image --

  Future<void> _pickImageBytes(
    Future<void> Function(Uint8List bytes) onBytes, {
    bool fullResolution = false,
    String? cropTitle,
  }) async {
    try {
      Uint8List? bytes;
      final testHook = StudioScreen.debugPickImageBytes;
      if (testHook != null) {
        bytes = await testHook();
      } else {
        final file = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          maxWidth: fullResolution ? null : 2048,
          maxHeight: fullResolution ? null : 2048,
          imageQuality: fullResolution ? null : 92,
        );
        if (file == null) return;
        bytes = await file.readAsBytes();
      }
      if (bytes == null || !mounted) return;
      if (cropTitle != null) {
        final cropped = await showSketchCropDialog(context, bytes, title: cropTitle);
        if (cropped == null || !mounted) return;
        bytes = cropped;
      }
      c.setBusy(true);
      await onBytes(bytes);
    } catch (e) {
      if (mounted) showSketchToast(context, 'Could not load that image ($e)', error: true);
    } finally {
      c.setBusy(false);
    }
  }

  Future<void> _pickImage() => _pickImageBytes(c.setImageBytes);
  Future<void> _pickBgImage() => _pickImageBytes(c.setBgImageBytes);
  Future<void> _pickOutlineImage() => _pickImageBytes(
        c.setOutlineImageBytes,
        cropTitle: 'Crop outline image',
      );
  Future<void> _pickAboveImage(int index) => _pickImageBytes(
        (bytes) => c.setAboveSlotImageBytes(index, bytes),
        cropTitle: index == 0 ? 'Crop above banner image' : 'Crop above banner image ${index + 1}',
      );
  Future<void> _pickBeneathImage(int index) => _pickImageBytes(
        (bytes) => c.setBeneathSlotImageBytes(index, bytes),
        cropTitle: index == 0 ? 'Crop beneath banner image' : 'Crop beneath banner image ${index + 1}',
      );

  Future<void> _cloneFromQrImage() async {
    if (!isPro) {
      _locked(ProFeature.qrClone);
      return;
    }
    await _pickImageBytes(
      (bytes) async {
        final analysis = await QrCloneService.analyzeImageBytes(
          bytes,
          allowProTypes: isPro,
        );
        if (!mounted) return;
        switch (analysis.status) {
          case QrCloneStatus.noneFound:
            final retry = await _showClonePrecheckDialog(
              icon: Icons.search_off,
              title: 'No QR code found',
              message:
                  'Could not detect a readable QR code inside this image. Please select a clearer image containing one QR code.',
              retryLabel: 'Pick Another Image',
              accentColor: SketchColors.paper,
            );
            if (retry == true && mounted) {
              await _cloneFromQrImage();
            }
            return;
          case QrCloneStatus.multipleFound:
            final retry = await _showClonePrecheckDialog(
              icon: Icons.filter_2_outlined,
              title: 'Multiple QR codes detected',
              message:
                  'This image contains multiple (${analysis.detectedCount}) QR codes. Please import an image that has only one QR code.',
              retryLabel: 'Import Single-QR Image',
              accentColor: SketchColors.yellow,
            );
            if (retry == true && mounted) {
              await _cloneFromQrImage();
            }
            return;
          case QrCloneStatus.singleFound:
            final cloned = analysis.suggestedContent;
            final payload = analysis.payload;
            if (cloned == null || payload == null) return;
            c.updateContent((_) => cloned);
            showSketchToast(
              context,
              'Cloned as ${cloned.type.label} · ${payload.rawBytes.length} raw bytes preserved',
            );
            return;
        }
      },
      fullResolution: true,
    );
  }

  Future<bool?> _showClonePrecheckDialog({
    required IconData icon,
    required String title,
    required String message,
    required String retryLabel,
    required Color accentColor,
  }) {
    return showSketchDialog<bool>(context, (ctx) {
      final theme = Theme.of(ctx).textTheme;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 22, color: SketchColors.ink),
              const SizedBox(width: 10),
              Expanded(child: Text(title, style: theme.titleLarge)),
            ],
          ),
          const SizedBox(height: 10),
          Text(message, style: theme.bodyMedium),
          const SizedBox(height: 18),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.end,
            children: [
              SketchButton(
                label: 'Cancel',
                color: Colors.white,
                compact: true,
                onPressed: () => Navigator.of(ctx).pop(false),
              ),
              SketchButton(
                label: retryLabel,
                icon: Icons.upload_file_outlined,
                color: accentColor,
                compact: true,
                onPressed: () => Navigator.of(ctx).pop(true),
              ),
            ],
          ),
        ],
      );
    });
  }

  List<Widget> _imageTab() {
    final cfg = c.config;
    final img = c.image;
    final adjustLocked = !isPro;
    return [
      SketchCard(
        title: 'Image mode',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SketchChoiceChips<ImageMode>(
              options: ImageMode.values,
              selected: cfg.imageMode,
              labelOf: (m) => m.label,
              isLocked: (m) => m.isPro && !isPro,
              onLockedTap: () => _locked(ProFeature.photoWeave),
              onSelected: (m) => c.update((x) => x.copyWith(imageMode: m)),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                if (img != null) ...[
                  Container(
                    width: 64,
                    height: 64,
                    decoration: sketchBox(shadow: const Offset(2, 2), radius: 3),
                    clipBehavior: Clip.antiAlias,
                    child: RawImage(image: img.image, fit: BoxFit.cover),
                  ),
                  const SizedBox(width: 14),
                ],
                Expanded(
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      SketchButton(
                        label: img == null ? 'Choose image' : 'Replace',
                        icon: Icons.add_photo_alternate_outlined,
                        compact: true,
                        busy: c.busy,
                        onPressed: _pickImage,
                      ),
                      if (img != null)
                        SketchButton(
                          label: 'Remove',
                          icon: Icons.delete_outline,
                          compact: true,
                          color: Colors.white,
                          onPressed: c.clearImage,
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (img != null && cfg.imageMode != ImageMode.none) ...[
              const SizedBox(height: 10),
              const _LockNote('ECC auto-locked to H while an image is active'),
            ],
          ],
        ),
      ),
      if (img != null && cfg.imageMode == ImageMode.logo)
        SketchCard(
          title: 'Center logo',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SketchSlider(
                label: 'Scale',
                value: cfg.logoScale,
                min: 0.10,
                max: 0.30,
                divisions: 20,
                format: _pct,
                onChanged: (v) => c.update((x) => x.copyWith(logoScale: v)),
              ),
              const SizedBox(height: 6),
              _label('Mask'),
              SketchChoiceChips<LogoMask>(
                options: LogoMask.values,
                selected: cfg.logoMask,
                labelOf: (m) => m.label,
                isLocked: (m) => m.isPro && !isPro,
                onLockedTap: () => _locked(ProFeature.advancedImage),
                onSelected: (m) => c.update((x) => x.copyWith(logoMask: m)),
              ),
              const SizedBox(height: 10),
              SketchSlider(
                label: 'Cutout padding',
                value: cfg.logoPadding,
                max: 3,
                divisions: 12,
                format: (v) => '${v.toStringAsFixed(2)} mod',
                locked: adjustLocked,
                onLockedTap: () => _locked(ProFeature.advancedImage),
                onChanged: (v) => c.update((x) => x.copyWith(logoPadding: v)),
              ),
              SketchSlider(
                label: 'Opacity',
                value: cfg.logoOpacity,
                format: _pct,
                locked: adjustLocked,
                onLockedTap: () => _locked(ProFeature.advancedImage),
                onChanged: (v) => c.update((x) => x.copyWith(logoOpacity: v)),
              ),
              SketchToggle(
                label: 'Ink border',
                value: cfg.logoBorder,
                locked: adjustLocked,
                onLockedTap: () => _locked(ProFeature.advancedImage),
                onChanged: (v) => c.update((x) => x.copyWith(logoBorder: v)),
              ),
            ],
          ),
        ),
      if (img != null && cfg.imageMode == ImageMode.photoWeave)
        SketchCard(
          title: 'Photo-weave',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Each module is split 3×3: the centre keeps the true QR bit, the '
                'outer eight carry your photo. Finders, timing & alignment stay crisp.',
                style: Theme.of(context).textTheme.bodySmall!.copyWith(color: SketchColors.inkSoft),
              ),
              const SizedBox(height: 10),
              SketchSlider(
                label: 'QR-matrix strength',
                value: cfg.matrixStrength,
                format: _pct,
                onChanged: (v) => c.update((x) => x.copyWith(matrixStrength: v)),
              ),
              _label('Sub-pixel style'),
              SketchChoiceChips<ModuleShape>(
                options: const [ModuleShape.square, ModuleShape.halftone],
                selected: cfg.moduleShape == ModuleShape.halftone || cfg.moduleShape == ModuleShape.circle
                    ? ModuleShape.halftone
                    : ModuleShape.square,
                labelOf: (s) => s == ModuleShape.square ? 'Pixels' : 'Halftone dots',
                onSelected: (s) => c.update((x) => x.copyWith(moduleShape: s)),
              ),
              const SizedBox(height: 8),
              SketchSlider(
                label: 'Halftone dot intensity',
                value: cfg.halftoneIntensity,
                format: _pct,
                enabled: cfg.moduleShape == ModuleShape.halftone || cfg.moduleShape == ModuleShape.circle,
                onChanged: (v) => c.update((x) => x.copyWith(halftoneIntensity: v)),
              ),
            ],
          ),
        ),
      if (img != null && cfg.imageMode == ImageMode.photoWeave)
        SketchCard(
          title: 'Subject',
          trailing: SketchButton(
            label: 'Reset',
            compact: true,
            color: Colors.white,
            onPressed: () => c.update(
              (x) => x.copyWith(
                subjectX: 0.0,
                subjectY: 0.0,
                subjectWidth: 0.58,
                subjectHeight: 0.80,
                subjectSoftEdge: 0.35,
                subjectDots: 0.40,
                backgroundDots: 1.0,
                scanProtection: 0.50,
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Mark the part of your image that matters most. The dots get lighter '
                'there, so it stays visible. Drag the outline on the preview to move it.',
                style: Theme.of(context).textTheme.bodySmall!.copyWith(color: SketchColors.inkSoft),
              ),
              const SizedBox(height: 10),
              _label('Area'),
              SketchChoiceChips<SubjectShape>(
                options: SubjectShape.values,
                selected: cfg.subjectShape,
                labelOf: (s) => s.label,
                onSelected: (s) => c.update((x) => x.copyWith(subjectShape: s)),
              ),
              if (cfg.subjectShape != SubjectShape.off) ...[
                const SizedBox(height: 8),
                SketchToggle(
                  label: 'Show outline',
                  subtitle: 'Preview only — never exported',
                  value: cfg.subjectShowOutline,
                  onChanged: (v) => c.update((x) => x.copyWith(subjectShowOutline: v)),
                ),
                const SizedBox(height: 6),
                _label('Position'),
                SketchSlider(
                  label: 'Horizontal',
                  value: cfg.subjectX,
                  min: -0.5,
                  max: 0.5,
                  format: _signedPct,
                  onChanged: (v) => c.update((x) => x.copyWith(subjectX: v)),
                ),
                SketchSlider(
                  label: 'Vertical',
                  value: cfg.subjectY,
                  min: -0.5,
                  max: 0.5,
                  format: _signedPct,
                  onChanged: (v) => c.update((x) => x.copyWith(subjectY: v)),
                ),
                const SizedBox(height: 6),
                _label('Size'),
                SketchSlider(
                  label: 'Width',
                  value: cfg.subjectWidth,
                  min: 0.1,
                  max: 1.0,
                  format: _pct,
                  onChanged: (v) => c.update((x) => x.copyWith(subjectWidth: v)),
                ),
                SketchSlider(
                  label: 'Height',
                  value: cfg.subjectHeight,
                  min: 0.1,
                  max: 1.0,
                  format: _pct,
                  onChanged: (v) => c.update((x) => x.copyWith(subjectHeight: v)),
                ),
                SketchSlider(
                  label: 'Soft edge',
                  value: cfg.subjectSoftEdge,
                  min: 0.0,
                  max: 1.0,
                  format: _pct,
                  onChanged: (v) => c.update((x) => x.copyWith(subjectSoftEdge: v)),
                ),
                const SizedBox(height: 6),
                _label('Dots'),
                SketchSlider(
                  label: 'On the subject',
                  value: cfg.subjectDots,
                  min: 0.0,
                  max: 1.0,
                  format: _pct,
                  onChanged: (v) => c.update((x) => x.copyWith(subjectDots: v)),
                ),
                SketchSlider(
                  label: 'On the background',
                  value: cfg.backgroundDots,
                  min: 0.0,
                  max: 1.0,
                  format: _pct,
                  onChanged: (v) => c.update((x) => x.copyWith(backgroundDots: v)),
                ),
                SketchSlider(
                  label: 'Scan protection',
                  value: cfg.scanProtection,
                  min: 0.0,
                  max: 1.0,
                  format: _pct,
                  onChanged: (v) => c.update((x) => x.copyWith(scanProtection: v)),
                ),
              ],
            ],
          ),
        ),
      if (img != null && cfg.imageMode != ImageMode.none)
        SketchCard(
          title: 'Image adjustments',
          trailing: adjustLocked
              ? const SketchPadlockBadge(size: 16)
              : SketchButton(
                  label: 'Reset',
                  compact: true,
                  color: Colors.white,
                  onPressed: () => c.update(
                    (x) => x.copyWith(
                      imageZoom: 1.0,
                      imageOffsetX: 0.0,
                      imageOffsetY: 0.0,
                      imageBrightness: 0,
                      imageContrast: 0,
                      imageSaturation: 1,
                    ),
                  ),
                ),
          child: Column(
            children: [
              SketchSlider(
                label: 'Zoom',
                value: cfg.imageZoom,
                min: 0.5,
                max: 3.0,
                format: (v) => '${v.toStringAsFixed(2)}×',
                locked: adjustLocked,
                onLockedTap: () => _locked(ProFeature.advancedImage),
                onChanged: (v) => c.update((x) => x.copyWith(imageZoom: v)),
              ),
              SketchSlider(
                label: 'Position X',
                value: cfg.imageOffsetX,
                min: -1.0,
                max: 1.0,
                format: _signedPct,
                locked: adjustLocked,
                onLockedTap: () => _locked(ProFeature.advancedImage),
                onChanged: (v) => c.update((x) => x.copyWith(imageOffsetX: v)),
              ),
              SketchSlider(
                label: 'Position Y',
                value: cfg.imageOffsetY,
                min: -1.0,
                max: 1.0,
                format: _signedPct,
                locked: adjustLocked,
                onLockedTap: () => _locked(ProFeature.advancedImage),
                onChanged: (v) => c.update((x) => x.copyWith(imageOffsetY: v)),
              ),
              SketchSlider(
                label: 'Brightness',
                value: cfg.imageBrightness,
                min: -1,
                format: _signedPct,
                locked: adjustLocked,
                onLockedTap: () => _locked(ProFeature.advancedImage),
                onChanged: (v) => c.update((x) => x.copyWith(imageBrightness: v)),
              ),
              SketchSlider(
                label: 'Contrast',
                value: cfg.imageContrast,
                min: -1,
                format: _signedPct,
                locked: adjustLocked,
                onLockedTap: () => _locked(ProFeature.advancedImage),
                onChanged: (v) => c.update((x) => x.copyWith(imageContrast: v)),
              ),
              SketchSlider(
                label: 'Saturation',
                value: cfg.imageSaturation,
                max: 2,
                format: _pct,
                locked: adjustLocked,
                onLockedTap: () => _locked(ProFeature.advancedImage),
                onChanged: (v) => c.update((x) => x.copyWith(imageSaturation: v)),
              ),
            ],
          ),
        ),
      if (img == null)
        SketchCard(
          color: SketchColors.paper,
          child: Text(
            isPro
                ? 'Upload a logo for a centre overlay, or a full photo for Photo-Weave art.'
                : 'Upload a logo to place it in the centre of your code.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
    ];
  }

  Widget _backgroundCard() {
    final cfg = c.config;
    final bgImg = c.bgImage;
    return SketchCard(
      title: 'Background',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SketchChoiceChips<BackgroundMode>(
            options: BackgroundMode.values,
            selected: cfg.backgroundMode,
            labelOf: (m) => m.label,
            isLocked: (m) => m.isPro && !isPro,
            onLockedOption: (m) => _locked(
              m == BackgroundMode.image ? ProFeature.advancedImage : ProFeature.gradients,
            ),
            onSelected: (m) {
              if (m == BackgroundMode.gradient && !cfg.backgroundFill.isGradient) {
                final second = Color.lerp(cfg.backgroundColor, SketchColors.cyan, 0.25)!;
                c.update(
                  (x) => x.copyWith(
                    backgroundMode: m,
                    transparentBackground: false,
                    backgroundFill: QrFill(
                      kind: FillKind.linear,
                      colors: [x.backgroundColor, second],
                      angle: 45,
                    ),
                  ),
                );
              } else {
                c.update(
                  (x) => x.copyWith(
                    backgroundMode: m,
                    transparentBackground: m == BackgroundMode.color ? x.transparentBackground : false,
                  ),
                );
              }
            },
          ),
          const SizedBox(height: 12),
          if (cfg.backgroundMode == BackgroundMode.color)
            Opacity(
              opacity: cfg.transparentBackground ? 0.4 : 1,
              child: SketchColorSwatches(
                value: cfg.backgroundColor,
                onChanged: (v) => c.update((x) => x.copyWith(backgroundColor: v)),
              ),
            ),
          if (cfg.backgroundMode == BackgroundMode.gradient)
            _FillControls(
              fill: cfg.effectiveBackgroundFill,
              isPro: isPro,
              kinds: const [FillKind.linear, FillKind.radial],
              onLocked: () => _locked(ProFeature.gradients),
              onChanged: (f) => c.update(
                (x) => x.copyWith(
                  backgroundMode: BackgroundMode.gradient,
                  backgroundFill: f,
                  backgroundColor: f.primary,
                  transparentBackground: false,
                ),
              ),
            ),
          if (cfg.backgroundMode == BackgroundMode.image) ...[
            Row(
              children: [
                if (bgImg != null) ...[
                  Container(
                    width: 64,
                    height: 64,
                    decoration: sketchBox(shadow: const Offset(2, 2), radius: 3),
                    clipBehavior: Clip.antiAlias,
                    child: RawImage(image: bgImg.image, fit: BoxFit.cover),
                  ),
                  const SizedBox(width: 14),
                ],
                Expanded(
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      SketchButton(
                        label: bgImg == null ? 'Choose background' : 'Replace',
                        icon: Icons.wallpaper,
                        compact: true,
                        busy: c.busy,
                        onPressed: _pickBgImage,
                      ),
                      if (c.image != null && bgImg == null)
                        SketchButton(
                          label: 'Use QR image',
                          icon: Icons.copy_all_outlined,
                          compact: true,
                          color: Colors.white,
                          onPressed: c.useForegroundAsBgImage,
                        ),
                      if (bgImg != null)
                        SketchButton(
                          label: 'Remove',
                          icon: Icons.delete_outline,
                          compact: true,
                          color: Colors.white,
                          onPressed: c.clearBgImage,
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (bgImg != null) ...[
              const SizedBox(height: 12),
              SketchSlider(
                label: 'Opacity',
                value: cfg.bgImageOpacity,
                min: 0.1,
                max: 1.0,
                format: _pct,
                onChanged: (v) => c.update((x) => x.copyWith(bgImageOpacity: v)),
              ),
              SketchSlider(
                label: 'Zoom',
                value: cfg.bgImageZoom,
                min: 0.5,
                max: 3.0,
                format: (v) => '${v.toStringAsFixed(2)}×',
                onChanged: (v) => c.update((x) => x.copyWith(bgImageZoom: v)),
              ),
              SketchSlider(
                label: 'Position X',
                value: cfg.bgImageOffsetX,
                min: -1.0,
                max: 1.0,
                format: _signedPct,
                onChanged: (v) => c.update((x) => x.copyWith(bgImageOffsetX: v)),
              ),
              SketchSlider(
                label: 'Position Y',
                value: cfg.bgImageOffsetY,
                min: -1.0,
                max: 1.0,
                format: _signedPct,
                onChanged: (v) => c.update((x) => x.copyWith(bgImageOffsetY: v)),
              ),
              SketchToggle(
                label: 'Code margin',
                subtitle: 'Add a quiet cushion behind the QR over the background image',
                value: cfg.bgImageMargin > 0,
                onChanged: (v) => c.update((x) => x.copyWith(bgImageMargin: v ? 0.8 : 0.0)),
              ),
              if (cfg.bgImageMargin > 0)
                SketchSlider(
                  label: 'Margin thickness',
                  value: cfg.bgImageMargin,
                  min: 0.2,
                  max: 2.5,
                  format: (v) => '${v.toStringAsFixed(1)} mod',
                  onChanged: (v) => c.update((x) => x.copyWith(bgImageMargin: v)),
                ),
              const SizedBox(height: 6),
              _label('Base color'),
              SketchColorSwatches(
                value: cfg.backgroundColor,
                onChanged: (v) => c.update((x) => x.copyWith(backgroundColor: v)),
              ),
            ],
          ],
          const SizedBox(height: 8),
          SketchToggle(
            label: 'Transparent background',
            subtitle: 'PNG & SVG keep an alpha background',
            value: cfg.transparentBackground,
            locked: !isPro,
            onLockedTap: () => _locked(ProFeature.transparentBackground),
            onChanged: (v) => c.update((x) => x.copyWith(transparentBackground: v)),
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------------- frame --

  void _selectFrame(QrFrameStyle f) {
    c.update((x) {
      var next = x.copyWith(frameStyle: f);
      if ((f == QrFrameStyle.polaroid || f == QrFrameStyle.bubble) && !x.outlineEnabled) {
        final isBubble = f == QrFrameStyle.bubble;
        final curText = x.outlineBeneath.text.trim();
        final fill = QrFill.solid(isBubble ? kWhite : kInk);
        next = next.copyWith(
          outlineEnabled: true,
          outlinePlacement: OutlinePlacement.beneath,
          outlineFillMode: BackgroundMode.color,
          outlineColor: isBubble ? const ui.Color(0xFFA42616) : kWhite,
          outlineAbove: x.outlineAbove.copyWith(textFill: fill),
          outlineBeneath: x.outlineBeneath.copyWith(
            text: curText.isEmpty ? 'SCAN ME' : curText,
            bold: true,
            textFill: fill,
          ),
        );
      }
      return next;
    });
  }

  List<Widget> _frameTab() {
    final cfg = c.config;
    final textStyle = Theme.of(context).textTheme.bodySmall!;
    final supportsBasicFooter =
        cfg.content.type == QrContentType.upi || cfg.content.type == QrContentType.wifi;
    final outlineToggleLocked = !isPro && !supportsBasicFooter;
    final outlineCustomizeLocked = !isPro;

    Widget lockedOverlay(Widget child) => outlineCustomizeLocked
        ? GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _locked(ProFeature.outlineStudio),
            child: AbsorbPointer(
              child: Opacity(opacity: 0.62, child: child),
            ),
          )
        : child;

    return [
      SketchCard(
        title: 'Frame',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _label('Style'),
            SketchChoiceChips<QrFrameStyle>(
              options: QrFrameStyle.values,
              selected: cfg.frameStyle,
              labelOf: (f) => f.label,
              isLocked: (f) => f.isPro && !isPro,
              onLockedTap: () => _locked(ProFeature.premiumFrames),
              onSelected: _selectFrame,
            ),
            if (cfg.frameStyle == QrFrameStyle.bubble) ...[
              const SizedBox(height: 12),
              SketchSlider(
                label: 'Pointer position',
                value: cfg.pointerPosition,
                min: -1.0,
                max: 1.0,
                format: _signedPct,
                locked: !isPro,
                onLockedTap: () => _locked(ProFeature.premiumFrames),
                onChanged: (v) => c.update((x) => x.copyWith(pointerPosition: v)),
              ),
            ],
            const SizedBox(height: 10),
            Text(
              '${cfg.frameStyle.label} frame'
              '${cfg.outlineEnabled ? ' · outline on (${cfg.outlinePlacement.label.toLowerCase()})' : ''}',
              style: textStyle.copyWith(color: SketchColors.inkSoft),
            ),
          ],
        ),
      ),
      SketchCard(
        title: 'Outline',
        trailing: !isPro ? const SketchPadlockBadge(size: 16) : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SketchToggle(
              label: 'Outline',
              subtitle: supportsBasicFooter
                  ? 'Enable outer frame & label area (required for UPI / Wi-Fi label)'
                  : 'Add colored outer bezel, custom text, gradients & images',
              value: cfg.outlineEnabled,
              locked: outlineToggleLocked,
              onLockedTap: () => _locked(ProFeature.outlineStudio),
              onChanged: (v) => c.update((x) {
                var next = x.copyWith(outlineEnabled: v);
                if (v && !isPro && supportsBasicFooter) {
                  if (x.content.type == QrContentType.upi) {
                    next = next.copyWith(upiStandeeLabel: true);
                  } else if (x.content.type == QrContentType.wifi) {
                    next = next.copyWith(wifiLabel: true);
                  }
                }
                return next;
              }),
            ),
            if (cfg.outlineEnabled) ...[
              if (cfg.content.type == QrContentType.upi) ...[
                const SizedBox(height: 8),
                SketchToggle(
                  label: 'Payment Card / Standee Label',
                  subtitle: 'Print Payee Name, UPI ID & fixed amount beneath the QR',
                  value: cfg.upiStandeeLabel,
                  onChanged: (v) => c.update((x) => x.copyWith(upiStandeeLabel: v)),
                ),
              ],
              if (cfg.content.type == QrContentType.wifi) ...[
                const SizedBox(height: 8),
                SketchToggle(
                  label: 'Show Wi-Fi Name (SSID)',
                  subtitle: 'Print the network name cleanly beneath the QR',
                  value: cfg.wifiLabel,
                  onChanged: (v) => c.update((x) => x.copyWith(wifiLabel: v)),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: _label('Outline fill')),
                  if (outlineCustomizeLocked) const SketchPadlockBadge(size: 14),
                ],
              ),
              SketchChoiceChips<BackgroundMode>(
                options: BackgroundMode.values,
                selected: cfg.outlineFillMode,
                labelOf: (m) => m.label,
                isLocked: (_) => outlineCustomizeLocked,
                onLockedTap: () => _locked(ProFeature.outlineStudio),
                onSelected: (m) {
                  if (m == BackgroundMode.gradient && !cfg.outlineFill.isGradient) {
                    c.update(
                      (x) => x.copyWith(
                        outlineFillMode: m,
                        outlineFill: QrFill(
                          kind: FillKind.linear,
                          colors: [x.outlineColor, const ui.Color(0xFF1F6F8B)],
                          angle: 45,
                        ),
                      ),
                    );
                  } else {
                    c.update((x) => x.copyWith(outlineFillMode: m));
                  }
                },
              ),
              const SizedBox(height: 10),
              if (cfg.outlineFillMode == BackgroundMode.color)
                lockedOverlay(
                  SketchColorSwatches(
                    value: cfg.outlineColor,
                    onChanged: (v) => c.update((x) => x.copyWith(outlineColor: v)),
                  ),
                ),
              if (cfg.outlineFillMode == BackgroundMode.gradient)
                lockedOverlay(
                  _FillControls(
                    fill: cfg.effectiveOutlineFill,
                    isPro: isPro,
                    kinds: const [FillKind.linear, FillKind.radial],
                    onLocked: () => _locked(ProFeature.outlineStudio),
                    onChanged: (f) => c.update(
                      (x) => x.copyWith(
                        outlineFillMode: BackgroundMode.gradient,
                        outlineFill: f,
                        outlineColor: f.primary,
                      ),
                    ),
                  ),
                ),
              if (cfg.outlineFillMode == BackgroundMode.image)
                lockedOverlay(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          if (c.outlineImage != null) ...[
                            Container(
                              width: 56,
                              height: 56,
                              decoration: sketchBox(shadow: const Offset(2, 2), radius: 3),
                              clipBehavior: Clip.antiAlias,
                              child: RawImage(image: c.outlineImage!.image, fit: BoxFit.cover),
                            ),
                            const SizedBox(width: 12),
                          ],
                          Expanded(
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                SketchButton(
                                  label: c.outlineImage == null ? 'Choose outline image' : 'Replace',
                                  icon: Icons.wallpaper,
                                  compact: true,
                                  busy: c.busy,
                                  onPressed: _pickOutlineImage,
                                ),
                                if (c.outlineImage != null)
                                  SketchButton(
                                    label: 'Remove',
                                    icon: Icons.delete_outline,
                                    compact: true,
                                    color: Colors.white,
                                    onPressed: c.clearOutlineImage,
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (c.outlineImage != null) ...[
                        const SizedBox(height: 10),
                        SketchSlider(
                          label: 'Opacity',
                          value: cfg.outlineImageOpacity,
                          min: 0.1,
                          max: 1.0,
                          format: _pct,
                          onChanged: (v) => c.update((x) => x.copyWith(outlineImageOpacity: v)),
                        ),
                        SketchSlider(
                          label: 'Zoom',
                          value: cfg.outlineImageZoom,
                          min: 0.5,
                          max: 3.0,
                          format: (v) => '${v.toStringAsFixed(2)}×',
                          onChanged: (v) => c.update((x) => x.copyWith(outlineImageZoom: v)),
                        ),
                        SketchSlider(
                          label: 'Position X',
                          value: cfg.outlineImageOffsetX,
                          min: -1.0,
                          max: 1.0,
                          format: _signedPct,
                          onChanged: (v) => c.update((x) => x.copyWith(outlineImageOffsetX: v)),
                        ),
                        SketchSlider(
                          label: 'Position Y',
                          value: cfg.outlineImageOffsetY,
                          min: -1.0,
                          max: 1.0,
                          format: _signedPct,
                          onChanged: (v) => c.update((x) => x.copyWith(outlineImageOffsetY: v)),
                        ),
                      ],
                    ],
                  ),
                ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(child: _label('Banner placement')),
                  if (outlineCustomizeLocked) const SketchPadlockBadge(size: 14),
                ],
              ),
              SketchChoiceChips<OutlinePlacement>(
                options: OutlinePlacement.values,
                selected: cfg.outlinePlacement,
                labelOf: (p) => p.label,
                isLocked: (_) => outlineCustomizeLocked,
                onLockedTap: () => _locked(ProFeature.outlineStudio),
                onSelected: (p) => c.update((x) => x.copyWith(outlinePlacement: p)),
              ),
              if (cfg.hasAboveSlot) ...[
                const SizedBox(height: 14),
                lockedOverlay(
                  _OutlineSlotEditor(
                    key: const ValueKey('outline_above'),
                    title: 'Above QR Banner',
                    slot: cfg.outlineAbove,
                    slotImages: c.aboveImages,
                    isPro: isPro,
                    busy: c.busy,
                    standeeActive: QrArtRenderer.slotHasBasicLabel(cfg, isTop: true),
                    onPickImage: _pickAboveImage,
                    onClearImage: c.clearAboveSlotImage,
                    onLocked: () => _locked(ProFeature.outlineStudio),
                    onChanged: (s) => c.update((x) => x.copyWith(outlineAbove: s)),
                  ),
                ),
              ],
              if (cfg.hasBeneathSlot) ...[
                const SizedBox(height: 14),
                lockedOverlay(
                  _OutlineSlotEditor(
                    key: const ValueKey('outline_beneath'),
                    title: 'Beneath QR Banner',
                    slot: cfg.outlineBeneath,
                    slotImages: c.beneathImages,
                    isPro: isPro,
                    busy: c.busy,
                    standeeActive: QrArtRenderer.slotHasBasicLabel(cfg, isTop: false),
                    onPickImage: _pickBeneathImage,
                    onClearImage: c.clearBeneathSlotImage,
                    onLocked: () => _locked(ProFeature.outlineStudio),
                    onChanged: (s) => c.update((x) => x.copyWith(outlineBeneath: s)),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    ];
  }

  Future<void> _showExportDialog() async {
    final shouldExport = await showSketchDialog<bool>(
      context,
      barrierDismissible: false,
      (ctx) => ListenableBuilder(
        listenable: c,
        builder: (ctx, _) {
          final cfg = c.config;
          final m = c.matrix;
          final theme = Theme.of(ctx).textTheme;
          final cm = cfg.exportSize / 300 * 2.54;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.download_outlined, size: 22, color: SketchColors.ink),
                  const SizedBox(width: 10),
                  Expanded(child: Text('Export QR', style: theme.titleLarge)),
                  SketchButton(
                    label: '',
                    icon: Icons.close,
                    color: Colors.white,
                    compact: true,
                    tooltip: 'Close export dialog',
                    onPressed: () => Navigator.of(ctx).pop(false),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _label('Format'),
              SketchChoiceChips<ExportFormat>(
                options: ExportFormat.values,
                selected: cfg.exportFormat,
                labelOf: (f) => f.label,
                isLocked: (f) => f.isPro && !isPro,
                onLockedTap: () => _locked(ProFeature.svgExport),
                onSelected: (f) => c.update((x) => x.copyWith(exportFormat: f)),
              ),
              const SizedBox(height: 12),
              _label(cfg.exportFormat == ExportFormat.svg ? 'Canvas size' : 'Resolution'),
              SketchChoiceChips<int>(
                options: AppBrand.exportSizes,
                selected: cfg.exportSize,
                labelOf: (s) => '$s px',
                isLocked: (s) => !isPro && !AppBrand.isExportSizeAllowed(s),
                onLockedTap: () => _locked(ProFeature.highResExport),
                onSelected: (s) => c.update((x) => x.copyWith(exportSize: s)),
              ),
              const SizedBox(height: 10),
              Text(
                cfg.exportFormat == ExportFormat.svg
                    ? 'Vector · scales to any print size'
                          '${cfg.frameStyle != QrFrameStyle.card ? ' · ${cfg.frameStyle.label.toLowerCase()}' : ''}'
                          '${QrArtRenderer.hasFooterCard(cfg) ? ' · card label' : ''}'
                    : '${cfg.exportSize}×${(cfg.exportSize * (1 + QrArtRenderer.extraBottomFraction(cfg))).round()} px · ≈ ${cm.toStringAsFixed(1)} cm at 300 dpi'
                          '${cfg.frameStyle != QrFrameStyle.card ? ' · ${cfg.frameStyle.label.toLowerCase()}' : ''}'
                          '${cfg.transparentBackground ? ' · transparent' : ''}',
                style: theme.bodySmall!.copyWith(color: SketchColors.inkSoft),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  SketchButton(
                    label: kIsWeb ? 'Download ${cfg.exportFormat.label}' : 'Save & share ${cfg.exportFormat.label}',
                    icon: kIsWeb ? Icons.download : Icons.ios_share,
                    color: SketchColors.yellow,
                    busy: c.busy,
                    onPressed: m == null ? null : () => Navigator.of(ctx).pop(true),
                  ),
                  SketchButton(
                    label: 'Copy data',
                    icon: Icons.copy,
                    color: Colors.white,
                    onPressed: m == null
                        ? null
                        : () async {
                            await Clipboard.setData(ClipboardData(text: m.data));
                            if (mounted) showSketchToast(context, 'QR content copied');
                          },
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
    if (shouldExport == true && mounted) {
      await _export();
    }
  }

  void _resetAll() {
    c.resetAll();
    showSketchToast(context, 'Everything reset');
  }

  void _openHistory() {
    if (!isPro) {
      _locked(ProFeature.history);
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const HistoryScreen()));
  }

  void _openBulkQr() {
    if (!isPro) {
      _locked(ProFeature.bulkQr);
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BulkQrScreen()));
  }

  Future<void> _export() async {
    final m = c.matrix;
    if (m == null) return;

    final shouldSave = await _showExportCheckDialog();
    if (shouldSave != true || !mounted) return;

    final fileName = await _promptSaveFileName();
    if (fileName == null || !mounted) return;

    final activeMatrix = c.matrix;
    if (activeMatrix == null) return;

    c.setBusy(true);
    try {
      final file = await QrExporter.export(
        config: c.config,
        matrix: activeMatrix,
        image: c.image,
        bgImage: c.bgImage,
        outlineImage: c.outlineImage,
        aboveImage: c.aboveImage,
        aboveImage2: c.aboveImage2,
        beneathImage: c.beneathImage,
        beneathImage2: c.beneathImage2,
        fileName: fileName,
      );
      if (isPro) {
        await HistoryService.instance.recordSingle(
          title: fileName,
          file: file,
          config: c.config,
          matrix: activeMatrix,
          image: c.image,
          bgImage: c.bgImage,
          outlineImage: c.outlineImage,
          aboveImage: c.aboveImage,
          aboveImage2: c.aboveImage2,
          beneathImage: c.beneathImage,
          beneathImage2: c.beneathImage2,
        );
      }
      ui.Rect? origin;
      final box = (_exportButtonKey.currentContext ?? context).findRenderObject();
      if (box is RenderBox && box.hasSize) {
        origin = box.localToGlobal(Offset.zero) & box.size;
      }
      final message = await QrExporter.saveOrShare(file, shareOrigin: origin);
      if (mounted) showSketchToast(context, message);
    } catch (e) {
      if (mounted) showSketchToast(context, 'Export failed: $e', error: true);
    } finally {
      c.setBusy(false);
    }
  }

  Future<bool?> _showExportCheckDialog() {
    var checking = false;
    var optimising = false;
    ScanVerifyResult? verifyResult;
    ScanOptimizeResult? optimizeResult;

    return showSketchDialog<bool>(context, (ctx) {
      return StatefulBuilder(
        builder: (ctx, setModal) {
          final theme = Theme.of(ctx).textTheme;

          Future<void> runVerify() async {
            if (!isPro) {
              Navigator.of(ctx).pop(false);
              _locked(ProFeature.smartScanCheck);
              return;
            }
            setModal(() {
              checking = true;
              optimizeResult = null;
            });
            final res = await QrScanVerifier.verify(
              c.config,
              image: c.image,
              bgImage: c.bgImage,
              outlineImage: c.outlineImage,
              aboveImage: c.aboveImage,
              aboveImage2: c.aboveImage2,
              beneathImage: c.beneathImage,
              beneathImage2: c.beneathImage2,
            );
            if (!ctx.mounted) return;
            setModal(() {
              checking = false;
              verifyResult = res;
            });
          }

          Future<void> runOptimize() async {
            setModal(() => optimising = true);
            final opt = await QrScanVerifier.optimize(
              config: c.config,
              image: c.image,
              bgImage: c.bgImage,
              outlineImage: c.outlineImage,
              aboveImage: c.aboveImage,
              aboveImage2: c.aboveImage2,
              beneathImage: c.beneathImage,
              beneathImage2: c.beneathImage2,
            );
            if (!ctx.mounted) return;
            if (opt.succeeded) {
              c.update((_) => opt.config);
            }
            setModal(() {
              optimising = false;
              optimizeResult = opt;
              verifyResult = opt.verification;
            });
          }

          final verifiedOk = verifyResult?.matched == true;
          final verifiedFail = verifyResult != null && !verifiedOk;

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.qr_code_scanner, size: 22, color: SketchColors.ink),
                  const SizedBox(width: 10),
                  Expanded(child: Text('Ready to export?', style: theme.titleLarge)),
                  if (!isPro) const ProStamp(),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Scan your rendered QR pixels to verify it decodes your exact content before saving, or save right away.',
                style: theme.bodySmall,
              ),
              if (checking || optimising) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        optimising ? 'Optimising & verifying QR scan...' : 'Scanning rendered QR code...',
                        style: theme.labelLarge!.copyWith(fontSize: 12.5),
                      ),
                    ),
                  ],
                ),
              ],
              if (verifiedOk) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: sketchBox(color: const Color(0xFFE5F8F6), shadow: const Offset(2, 2), radius: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.verified_outlined, size: 18, color: SketchColors.ink),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              optimizeResult != null && optimizeResult!.changes.isNotEmpty
                                  ? 'Optimised & Verified (${verifyResult!.report.ratio.toStringAsFixed(1)}:1)'
                                  : (c.config.content.hasRawBytes || verifyResult!.byteExact)
                                      ? 'Verified · Exact raw bytes (${verifyResult!.expectedBytes?.length ?? 0} B · ${verifyResult!.report.ratio.toStringAsFixed(1)}:1)'
                                      : 'Verified · Exact data match (${verifyResult!.report.ratio.toStringAsFixed(1)}:1)',
                              style: theme.labelLarge!.copyWith(fontSize: 12.5),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Scanned: ${verifyResult!.decodedData}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: SketchFonts.monoStyle.copyWith(fontSize: 11, color: SketchColors.inkSoft),
                      ),
                      if (optimizeResult != null && optimizeResult!.changes.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        for (final ch in optimizeResult!.changes)
                          Text('• $ch', style: theme.bodySmall!.copyWith(fontSize: 11.5)),
                      ],
                    ],
                  ),
                ),
              ],
              if (verifiedFail) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: sketchBox(color: const Color(0xFFFFE5E5), shadow: const Offset(2, 2), radius: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        verifyResult!.unreadable
                            ? 'Scan check failed: could not decode QR pixels.'
                            : c.config.content.hasRawBytes
                                ? 'Mismatch: decoded bytes (${verifyResult!.decodedBytes?.length ?? 0} B) did not match preserved raw bytes (${verifyResult!.expectedBytes?.length ?? 0} B).'
                                : 'Mismatch: decoded "${verifyResult!.decodedData}" instead of expected payload.',
                        style: theme.labelLarge!.copyWith(fontSize: 12.5, color: SketchColors.ink),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Use one-click Optimise to keep your design as close as possible while making all details readable.',
                        style: theme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.end,
                children: [
                  SketchButton(
                    label: 'Cancel',
                    color: Colors.white,
                    compact: true,
                    onPressed: checking || optimising ? null : () => Navigator.of(ctx).pop(false),
                  ),
                  if (verifiedFail)
                    SketchButton(
                      label: 'Optimise QR',
                      icon: Icons.auto_fix_high,
                      color: SketchColors.yellow,
                      compact: true,
                      busy: optimising,
                      onPressed: checking || optimising ? null : runOptimize,
                    ),
                  if (!verifiedOk)
                    SketchButton(
                      label: 'Save Anyway',
                      icon: Icons.download_outlined,
                      color: verifiedFail ? Colors.white : SketchColors.paper,
                      compact: true,
                      onPressed: checking || optimising ? null : () => Navigator.of(ctx).pop(true),
                    ),
                  if (verifiedOk)
                    SketchButton(
                      label: 'Continue to Save',
                      icon: Icons.arrow_forward,
                      color: SketchColors.yellow,
                      compact: true,
                      onPressed: () => Navigator.of(ctx).pop(true),
                    )
                  else if (!verifiedFail)
                    SketchButton(
                      label: 'Check Scan Safety',
                      icon: isPro ? Icons.qr_code_scanner : Icons.lock_outline,
                      color: SketchColors.cyan,
                      compact: true,
                      busy: checking,
                      onPressed: checking || optimising ? null : runVerify,
                    ),
                ],
              ),
            ],
          );
        },
      );
    });
  }

  Future<String?> _promptSaveFileName() {
    final ext = c.config.exportFormat == ExportFormat.svg ? 'svg' : 'png';
    return showSketchDialog<String>(
      context,
      (ctx) => _ExportFileNameDialog(ext: ext),
    );
  }

  // --------------------------------------------------------------- helpers --

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(text, style: Theme.of(context).textTheme.labelMedium),
  );

  static String _pct(double v) => '${(v * 100).round()}%';
  static String _signedPct(double v) => '${v > 0 ? '+' : ''}${(v * 100).round()}%';
}

// ===========================================================================
// Header
// ===========================================================================

enum _StudioMenuAction { history, bulkQr, about }

class _Header extends StatelessWidget {
  const _Header({
    required this.controller,
    required this.isPro,
    required this.onGetPro,
    required this.onReset,
    required this.onOpenExport,
    required this.exportButtonKey,
    required this.onOpenHistory,
    required this.onOpenBulkQr,
    required this.onOpenAbout,
    this.onBrandTap,
    this.compact = false,
  });

  final QrStudioController controller;
  final bool isPro;
  final bool compact;
  final VoidCallback onGetPro;
  final VoidCallback onReset;
  final VoidCallback onOpenExport;
  final GlobalKey exportButtonKey;
  final VoidCallback onOpenHistory;
  final VoidCallback onOpenBulkQr;
  final VoidCallback onOpenAbout;
  final VoidCallback? onBrandTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    Widget brand = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        GenQrLogoMark(size: compact ? 32 : 40, isPro: isPro),
        const SizedBox(width: 12),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                AppBrand.name,
                style: (compact ? theme.titleLarge : theme.headlineSmall),
                overflow: TextOverflow.ellipsis,
              ),
              if (!compact)
                Text(AppBrand.tagline, style: theme.bodySmall!.copyWith(color: SketchColors.inkSoft)),
            ],
          ),
        ),
      ],
    );
    if (onBrandTap != null) {
      brand = Tooltip(
        message: 'Back to gallery',
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(onTap: onBrandTap, child: brand),
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(compact ? 16 : 24, compact ? 8 : 14, compact ? 12 : 24, compact ? 6 : 10),
      child: Row(
        children: [
          Expanded(child: Align(alignment: Alignment.centerLeft, child: brand)),
          if (!isPro) ...[
            SketchButton(
              label: compact ? 'Pro' : 'Get ${AppBrand.proName}',
              icon: Icons.lock_open,
              compact: true,
              color: SketchColors.cyan,
              onPressed: onGetPro,
            ),
            const SizedBox(width: 8),
          ],
          SketchButton(
            label: compact ? '' : 'Reset',
            icon: Icons.restart_alt,
            compact: true,
            color: Colors.white,
            tooltip: 'Reset everything',
            onPressed: onReset,
          ),
          const SizedBox(width: 8),
          ListenableBuilder(
            listenable: controller,
            builder: (context, _) => KeyedSubtree(
              key: exportButtonKey,
              child: SketchButton(
                label: compact ? '' : 'Export',
                icon: kIsWeb ? Icons.download : Icons.ios_share,
                compact: true,
                color: SketchColors.yellow,
                busy: controller.busy,
                tooltip: 'Export & Save QR',
                onPressed: controller.matrix == null ? null : onOpenExport,
              ),
            ),
          ),
          const SizedBox(width: 8),
          _SketchMoreMenu(
            isPro: isPro,
            onSelected: (action) {
              switch (action) {
                case _StudioMenuAction.history:
                  onOpenHistory();
                case _StudioMenuAction.bulkQr:
                  onOpenBulkQr();
                case _StudioMenuAction.about:
                  onOpenAbout();
              }
            },
          ),
        ],
      ),
    );
  }
}

class _SketchMoreMenu extends StatefulWidget {
  const _SketchMoreMenu({required this.isPro, required this.onSelected});

  final bool isPro;
  final ValueChanged<_StudioMenuAction> onSelected;

  @override
  State<_SketchMoreMenu> createState() => _SketchMoreMenuState();
}

class _SketchMoreMenuState extends State<_SketchMoreMenu> with SingleTickerProviderStateMixin {
  final _portal = OverlayPortalController();
  final _link = LayerLink();
  late final AnimationController _anim;
  late final Animation<double> _opacity;
  late final Animation<double> _scale;
  late final Animation<double> _slideY;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 165),
      reverseDuration: const Duration(milliseconds: 115),
    );
    _opacity = CurvedAnimation(
      parent: _anim,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _scale = Tween<double>(begin: 0.90, end: 1.0).animate(
      CurvedAnimation(
        parent: _anim,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeInCubic,
      ),
    );
    _slideY = Tween<double>(begin: -8.0, end: 0.0).animate(_opacity);
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  void _open() {
    if (_portal.isShowing) return;
    _portal.show();
    _anim.forward(from: 0);
    setState(() {});
  }

  Future<void> _close() async {
    if (!_portal.isShowing) return;
    await _anim.reverse();
    if (!mounted) return;
    if (_portal.isShowing) _portal.hide();
    setState(() {});
  }

  Future<void> _select(_StudioMenuAction action) async {
    await _close();
    if (mounted) widget.onSelected(action);
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: (context) => Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _close,
              ),
            ),
            CompositedTransformFollower(
              link: _link,
              targetAnchor: Alignment.bottomRight,
              followerAnchor: Alignment.topRight,
              offset: const Offset(0, 6),
              child: RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _anim,
                  builder: (context, child) => Transform.translate(
                    offset: Offset(0, _slideY.value),
                    child: FadeTransition(
                      opacity: _opacity,
                      child: ScaleTransition(
                        scale: _scale,
                        alignment: Alignment.topRight,
                        child: child,
                      ),
                    ),
                  ),
                  child: SizedBox(
                    width: 236,
                    child: SketchCard(
                      color: SketchColors.paper,
                      padding: const EdgeInsets.all(8),
                      shadow: const Offset(4, 4),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
                            child: Text(
                              'STUDIO MENU',
                              style: SketchFonts.monoStyle.copyWith(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.0,
                                color: SketchColors.inkSoft,
                              ),
                            ),
                          ),
                          _SketchMenuRow(
                            icon: Icons.history,
                            accent: SketchColors.cyan,
                            label: 'History',
                            subtitle: 'Saved codes & batches',
                            locked: !widget.isPro,
                            onTap: () => _select(_StudioMenuAction.history),
                          ),
                          const SizedBox(height: 4),
                          _SketchMenuRow(
                            icon: Icons.grid_view_rounded,
                            accent: SketchColors.yellow,
                            label: 'Bulk QR',
                            subtitle: 'Create a batch grid',
                            locked: !widget.isPro,
                            onTap: () => _select(_StudioMenuAction.bulkQr),
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 6),
                            child: Divider(height: 1, thickness: 1.2, color: SketchColors.inkFaint),
                          ),
                          _SketchMenuRow(
                            icon: Icons.info_outline,
                            accent: SketchColors.paperDeep,
                            label: 'About',
                            subtitle: 'Open source & info',
                            onTap: () => _select(_StudioMenuAction.about),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        child: SketchButton(
          label: '',
          icon: _portal.isShowing ? Icons.close : Icons.more_vert,
          compact: true,
          color: _portal.isShowing ? SketchColors.yellow : Colors.white,
          tooltip: 'More options',
          onPressed: _portal.isShowing ? _close : _open,
        ),
      ),
    );
  }
}

class _SketchMenuRow extends StatefulWidget {
  const _SketchMenuRow({
    required this.icon,
    required this.accent,
    required this.label,
    required this.subtitle,
    required this.onTap,
    this.locked = false,
  });

  final IconData icon;
  final Color accent;
  final String label;
  final String subtitle;
  final VoidCallback onTap;
  final bool locked;

  @override
  State<_SketchMenuRow> createState() => _SketchMenuRowState();
}

class _SketchMenuRowState extends State<_SketchMenuRow> {
  bool _hovered = false;
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final bg = _down
        ? Color.lerp(Colors.white, widget.accent, 0.55)!
        : _hovered
            ? Color.lerp(Colors.white, widget.accent, 0.24)!
            : Colors.white;
    return Semantics(
      button: true,
      label: widget.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _down = false;
        }),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _down = true),
          onTapCancel: () => setState(() => _down = false),
          onTapUp: (_) => setState(() => _down = false),
          onTap: widget.onTap,
          child: Padding(
            padding: const EdgeInsets.only(right: 2, bottom: 2),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 65),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: sketchBox(
                color: bg,
                borderColor: _hovered ? SketchColors.ink : SketchColors.inkFaint,
                shadow: _hovered && !_down ? const Offset(2, 2) : Offset.zero,
                border: 1.4,
                radius: 4,
              ),
              child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: sketchBox(
                    color: widget.accent,
                    shadow: Offset.zero,
                    border: 1.2,
                    radius: 3,
                  ),
                  child: Icon(widget.icon, size: 16, color: SketchColors.ink),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.label,
                        style: Theme.of(context).textTheme.labelLarge!.copyWith(fontSize: 13),
                      ),
                      Text(
                        widget.subtitle,
                        style: Theme.of(context).textTheme.bodySmall!.copyWith(
                          fontSize: 10.5,
                          color: SketchColors.inkSoft,
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.locked) const ProStamp(),
              ],
            ),
            ),
          ),
        ),
      ),
    );
  }
}

// ===========================================================================
// Preview
// ===========================================================================

class _PreviewCard extends StatelessWidget {
  const _PreviewCard({
    required this.controller,
    this.compact = false,
    this.fitParent = false,
  });

  final QrStudioController controller;
  final bool compact;
  final bool fitParent;

  @override
  Widget build(BuildContext context) {
    final pad = compact ? 10.0 : 16.0;
    if (!fitParent) return _buildCard(context, pad);
    final aspect = QrArtRenderer.aspectRatioFor(controller.config);
    return LayoutBuilder(
      builder: (context, box) {
        final extraH = compact ? 0.0 : 30.0;
        final side = box.hasBoundedHeight
            ? math.min(box.maxWidth, math.max(120.0, (box.maxHeight - extraH) * aspect))
            : box.maxWidth;
        return SizedBox(width: side, child: _buildCard(context, pad));
      },
    );
  }

  Widget _buildCard(BuildContext context, double pad) {
    final c = controller;
    final m = c.matrix;
    final cfg = c.config;
    final aspect = m == null ? 1.0 : QrArtRenderer.aspectRatioFor(cfg);
    final info = m == null
        ? (c.encodeError ?? 'Waiting for content')
        : 'v${m.version} · ${m.size}×${m.size} · ECC ${m.ecc.letter}${c.eccLocked ? ' (locked)' : ''}';
    return SketchCard(
      padding: EdgeInsets.all(pad),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: Center(
              child: AspectRatio(
                aspectRatio: aspect,
                child: Semantics(
                  image: true,
                  label: m == null ? 'Empty QR preview' : 'QR code preview for ${m.data}',
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (cfg.transparentBackground)
                        const CustomPaint(painter: CheckerboardPainter())
                      else if (cfg.frameStyle != QrFrameStyle.card)
                        const ColoredBox(color: SketchColors.paperDeep),
                      RepaintBoundary(
                        child: CustomPaint(
                          painter: QrArtPainter(
                            config: cfg,
                            matrix: m,
                            image: c.image,
                            bgImage: c.bgImage,
                            outlineImage: c.outlineImage,
                            aboveImage: c.aboveImage,
                            aboveImage2: c.aboveImage2,
                            beneathImage: c.beneathImage,
                            beneathImage2: c.beneathImage2,
                            message: c.encodeError,
                          ),
                        ),
                      ),
                      if (m != null &&
                          c.image != null &&
                          cfg.imageMode == ImageMode.photoWeave &&
                          cfg.subjectShape != SubjectShape.off &&
                          cfg.subjectShowOutline)
                        _SubjectOutlineOverlay(controller: c),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (!compact) ...[
            const SizedBox(height: 10),
            Text(
              info,
              textAlign: TextAlign.center,
              style: SketchFonts.monoStyle.copyWith(
                fontSize: 12,
                color: m == null && c.encodeError != null ? SketchColors.coral : SketchColors.inkSoft,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SubjectOutlineOverlay extends StatelessWidget {
  const _SubjectOutlineOverlay({required this.controller});

  final QrStudioController controller;

  @override
  Widget build(BuildContext context) {
    final m = controller.matrix;
    final img = controller.image;
    if (m == null || img == null) return const SizedBox.shrink();
    final cfg = controller.config;
    return LayoutBuilder(
      builder: (context, box) {
        final w = math.min(box.maxWidth, box.maxHeight * QrArtRenderer.aspectRatioFor(cfg));
        final renderer = QrArtRenderer(config: cfg, matrix: m, image: img);
        final layout = renderer.layout(w);
        final rect = renderer.subjectRect(layout);
        final matrixW = layout.matrixRect.width;
        if (rect == null || matrixW <= 0) return const SizedBox.shrink();
        return MouseRegion(
          cursor: SystemMouseCursors.grab,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanUpdate: (d) {
              final cur = controller.config;
              controller.update(
                (x) => x.copyWith(
                  subjectX: cur.subjectX + d.delta.dx / matrixW,
                  subjectY: cur.subjectY + d.delta.dy / matrixW,
                ),
              );
            },
            child: CustomPaint(
              painter: _SubjectOutlinePainter(rect: rect, shape: cfg.subjectShape),
            ),
          ),
        );
      },
    );
  }
}

class _SubjectOutlinePainter extends CustomPainter {
  const _SubjectOutlinePainter({required this.rect, required this.shape});

  final Rect rect;
  final SubjectShape shape;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = Path();
    if (shape == SubjectShape.ellipse) {
      outline.addOval(rect);
    } else if (shape == SubjectShape.rectangle) {
      outline.addRect(rect);
    } else {
      return;
    }

    final dashed = Path();
    const dash = 7.0;
    const gap = 5.0;
    for (final metric in outline.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += dash + gap) {
        dashed.addPath(
          metric.extractPath(d, math.min(d + dash, metric.length)),
          Offset.zero,
        );
      }
    }

    canvas.drawPath(
      dashed,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      dashed,
      Paint()
        ..color = SketchColors.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round,
    );

    final c = rect.center;
    canvas.drawCircle(c, 5.5, Paint()..color = SketchColors.cyan);
    canvas.drawCircle(
      c,
      5.5,
      Paint()
        ..color = SketchColors.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(_SubjectOutlinePainter old) => old.rect != rect || old.shape != shape;
}

// ===========================================================================
// Content form
// ===========================================================================

class _ContentForm extends StatefulWidget {
  const _ContentForm({
    required this.controller,
    required this.onLocked,
    this.onCloneQr,
  });

  final QrStudioController controller;
  final void Function(ProFeature) onLocked;
  final VoidCallback? onCloneQr;

  @override
  State<_ContentForm> createState() => _ContentFormState();
}

class _ContentFormState extends State<_ContentForm> {
  final Map<String, TextEditingController> _fields = {};
  bool _showPassword = false;

  QrStudioController get c => widget.controller;
  QrContent get content => c.config.content;

  TextEditingController _tc(String key, String initial) {
    final ctrl = _fields.putIfAbsent(key, () => TextEditingController(text: initial));
    if (ctrl.text != initial) {
      ctrl.value = TextEditingValue(
        text: initial,
        selection: TextSelection.collapsed(offset: initial.length),
      );
    }
    return ctrl;
  }

  @override
  void dispose() {
    for (final f in _fields.values) {
      f.dispose();
    }
    super.dispose();
  }

  Widget _field(
    String key,
    String label,
    String initial,
    QrContent Function(QrContent q, String v) apply, {
    String? hint,
    IconData? icon,
    TextInputType? keyboard,
    int maxLines = 1,
    bool obscure = false,
  }) {
    return SketchTextField(
      controller: _tc(key, initial),
      label: label,
      hint: hint,
      icon: icon,
      keyboardType: keyboard,
      maxLines: maxLines,
      obscure: obscure,
      onChanged: (v) => c.updateContent((q) => apply(q, v).copyWith(clearRawBytes: true)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = content;
    final theme = Theme.of(context).textTheme;
    final encoded = q.encode();
    final m = c.matrix;
    final byteCount = q.rawBytes?.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SketchCard(
          title: 'What should it open?',
          trailing: SketchButton(
            label: 'QR Clone',
            icon: c.isPro ? Icons.qr_code_scanner : Icons.lock_outline,
            color: c.isPro ? SketchColors.cyan : SketchColors.paperDeep,
            compact: true,
            busy: c.busy,
            onPressed: c.busy
                ? null
                : (c.isPro ? widget.onCloneQr : () => widget.onLocked(ProFeature.qrClone)),
          ),
          child: SketchChoiceChips<QrContentType>(
            options: QrContentType.values,
            selected: q.type,
            labelOf: (t) => t.label,
            isLocked: (t) => t.isPro && !c.isPro,
            onLockedOption: (t) => widget.onLocked(
              t == QrContentType.others ? ProFeature.qrClone : ProFeature.extraContentTypes,
            ),
            onSelected: (t) => c.updateContent(
              (x) => x.type == t ? x : x.copyWith(type: t, clearRawBytes: true),
            ),
          ),
        ),
        const SizedBox(height: 16),
        SketchCard(
          title: q.type.label,
          trailing: q.hasRawBytes
              ? GestureDetector(
                  onTap: () => c.updateContent(
                    (x) => x.type == QrContentType.others
                        ? const QrContent(type: QrContentType.others)
                        : x.copyWith(clearRawBytes: true),
                  ),
                  child: Tooltip(
                    message: 'Clear cloned raw bytes',
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: sketchBox(
                        color: const Color(0xFFE5F8F6),
                        shadow: Offset.zero,
                        radius: 3,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'RAW ${byteCount!} B',
                            style: SketchFonts.monoStyle.copyWith(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.close, size: 12, color: SketchColors.ink),
                        ],
                      ),
                    ),
                  ),
                )
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (q.hasRawBytes && q.type != QrContentType.others) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: sketchBox(color: const Color(0xFFE5F8F6), shadow: Offset.zero, radius: 3),
                  child: Row(
                    children: [
                      const Icon(Icons.lock_outline, size: 15, color: SketchColors.ink),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Exact raw bytes preserved (${byteCount!} B${q.rawEci != null ? ' · ECI ${q.rawEci}' : ''}). Editing a field above clears the byte lock.',
                          style: theme.bodySmall!.copyWith(fontSize: 11.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              ..._fieldsFor(q),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: SketchColors.paper,
                  border: Border.all(color: SketchColors.inkFaint),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      q.hasRawBytes ? 'RAW PAYLOAD (PRESERVED)' : 'PAYLOAD',
                      style: theme.labelSmall!.copyWith(color: SketchColors.inkSoft),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      encoded.isEmpty ? '—' : encoded,
                      maxLines: 6,
                      overflow: TextOverflow.ellipsis,
                      style: SketchFonts.monoStyle.copyWith(fontSize: 12),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      c.encodeError ??
                          '${q.hasRawBytes ? '${byteCount!} raw bytes' : '${encoded.length} chars'}${m == null ? '' : ' · version ${m.version} · ${m.size}×${m.size}'}',
                      style: SketchFonts.monoStyle.copyWith(
                        fontSize: 11,
                        color: c.encodeError != null && (encoded.isNotEmpty || q.hasRawBytes)
                            ? SketchColors.coral
                            : SketchColors.inkSoft,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _fieldsFor(QrContent q) {
    switch (q.type) {
      case QrContentType.url:
        return [
          _field('url', 'Website URL', q.url, (x, v) => x.copyWith(url: v),
              hint: 'https://example.com', icon: Icons.link, keyboard: TextInputType.url),
        ];
      case QrContentType.text:
        return [
          _field('text', 'Text', q.text, (x, v) => x.copyWith(text: v),
              hint: 'Anything you like…', icon: Icons.notes, maxLines: 5, keyboard: TextInputType.multiline),
        ];
      case QrContentType.wifi:
        return [
          _field('ssid', 'Network name (SSID)', q.wifiSsid, (x, v) => x.copyWith(wifiSsid: v), icon: Icons.wifi),
          if (q.wifiSecurity != WifiSecurity.none)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _field('wpass', 'Password', q.wifiPassword, (x, v) => x.copyWith(wifiPassword: v),
                      icon: Icons.key, obscure: !_showPassword),
                ),
                IconButton(
                  tooltip: _showPassword ? 'Hide password' : 'Show password',
                  onPressed: () => setState(() => _showPassword = !_showPassword),
                  icon: Icon(_showPassword ? Icons.visibility_off : Icons.visibility, color: SketchColors.ink),
                ),
              ],
            ),
          SketchChoiceChips<WifiSecurity>(
            options: WifiSecurity.values,
            selected: q.wifiSecurity,
            labelOf: (s) => s.label,
            onSelected: (s) => c.updateContent((x) => x.copyWith(wifiSecurity: s, clearRawBytes: true)),
          ),
          const SizedBox(height: 6),
          SketchToggle(
            label: 'Hidden network',
            value: q.wifiHidden,
            onChanged: (v) => c.updateContent((x) => x.copyWith(wifiHidden: v, clearRawBytes: true)),
          ),
          const SizedBox(height: 6),
        ];
      case QrContentType.email:
        return [
          _field('eto', 'To', q.emailTo, (x, v) => x.copyWith(emailTo: v),
              icon: Icons.alternate_email, keyboard: TextInputType.emailAddress),
          _field('esub', 'Subject', q.emailSubject, (x, v) => x.copyWith(emailSubject: v), icon: Icons.subject),
          _field('ebody', 'Message', q.emailBody, (x, v) => x.copyWith(emailBody: v),
              icon: Icons.notes, maxLines: 4, keyboard: TextInputType.multiline),
        ];
      case QrContentType.phone:
        return [
          _field('phone', 'Phone number', q.phone, (x, v) => x.copyWith(phone: v),
              hint: '+1 555 0100', icon: Icons.call, keyboard: TextInputType.phone),
          SketchToggle(
            label: 'Include tel: prefix',
            subtitle: 'Disable if your dialer converts "tel" into 835',
            value: q.phoneIncludeTel,
            onChanged: (v) => c.updateContent((x) => x.copyWith(phoneIncludeTel: v, clearRawBytes: true)),
          ),
          const SizedBox(height: 6),
        ];
      case QrContentType.upi:
        const presets = ['', '100', '500', '1000'];
        final normAm = q.normalizedUpiAmount;
        return [
          _field('upa', 'UPI ID (pa)', q.upiId, (x, v) => x.copyWith(upiId: v),
              hint: 'merchant@upi',
              icon: Icons.account_balance_wallet_outlined,
              keyboard: TextInputType.emailAddress),
          _field('upn', 'Payee Name (pn)', q.upiPayeeName, (x, v) => x.copyWith(upiPayeeName: v),
              hint: 'Acme Coffee', icon: Icons.storefront_outlined),
          _field('uam', 'Amount in INR (am)', q.upiAmount, (x, v) => x.copyWith(upiAmount: v),
              hint: 'Optional — leave empty for open amount',
              icon: Icons.currency_rupee,
              keyboard: const TextInputType.numberWithOptions(decimal: true)),
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SketchChoiceChips<String>(
              options: presets,
              selected: presets.contains(normAm) ? normAm : null,
              labelOf: (v) => v.isEmpty ? 'Open' : '₹$v',
              onSelected: (v) {
                final tc = _tc('uam', q.upiAmount);
                tc.value = TextEditingValue(
                  text: v,
                  selection: TextSelection.collapsed(offset: v.length),
                );
                c.updateContent((x) => x.copyWith(upiAmount: v, clearRawBytes: true));
              },
            ),
          ),
          _field('utn', 'Transaction Note (tn)', q.upiNote, (x, v) => x.copyWith(upiNote: v),
              hint: 'Optional note', icon: Icons.sticky_note_2_outlined),
          const _LockNote('ECC locked to H for instant payment scanning'),
          const SizedBox(height: 8),
        ];
      case QrContentType.sms:
        return [
          _field('snum', 'Phone number', q.smsNumber, (x, v) => x.copyWith(smsNumber: v),
              icon: Icons.sms_outlined, keyboard: TextInputType.phone),
          _field('smsg', 'Message', q.smsMessage, (x, v) => x.copyWith(smsMessage: v),
              icon: Icons.notes, maxLines: 4, keyboard: TextInputType.multiline),
        ];
      case QrContentType.vcard:
        return [
          Row(
            children: [
              Expanded(child: _field('vfn', 'First name', q.vcFirstName, (x, v) => x.copyWith(vcFirstName: v))),
              const SizedBox(width: 10),
              Expanded(child: _field('vln', 'Last name', q.vcLastName, (x, v) => x.copyWith(vcLastName: v))),
            ],
          ),
          _field('vorg', 'Organisation', q.vcOrg, (x, v) => x.copyWith(vcOrg: v), icon: Icons.business),
          _field('vtitle', 'Job title', q.vcTitle, (x, v) => x.copyWith(vcTitle: v), icon: Icons.badge_outlined),
          _field('vtel', 'Phone', q.vcPhone, (x, v) => x.copyWith(vcPhone: v),
              icon: Icons.call, keyboard: TextInputType.phone),
          _field('vmail', 'Email', q.vcEmail, (x, v) => x.copyWith(vcEmail: v),
              icon: Icons.alternate_email, keyboard: TextInputType.emailAddress),
          _field('vurl', 'Website', q.vcUrl, (x, v) => x.copyWith(vcUrl: v),
              icon: Icons.link, keyboard: TextInputType.url),
          _field('vadr', 'Address', q.vcAddress, (x, v) => x.copyWith(vcAddress: v),
              icon: Icons.place_outlined, maxLines: 2),
        ];
      case QrContentType.others:
        final raw = q.rawBytes;
        if (raw == null || raw.isEmpty) {
          return [
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: sketchBox(color: SketchColors.paper, shadow: Offset.zero, radius: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'No raw payload loaded yet',
                    style: Theme.of(context).textTheme.labelLarge!.copyWith(fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Import a QR code using QR Clone to preserve encrypted, binary, or unsupported custom QR data without losing a single byte.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 10),
                  SketchButton(
                    label: 'Import QR Image',
                    icon: c.isPro ? Icons.qr_code_scanner : Icons.lock_outline,
                    color: c.isPro ? SketchColors.cyan : SketchColors.paperDeep,
                    compact: true,
                    busy: c.busy,
                    onPressed: c.busy
                        ? null
                        : (c.isPro ? widget.onCloneQr : () => widget.onLocked(ProFeature.qrClone)),
                  ),
                ],
              ),
            ),
          ];
        }
        final hexDump = raw
            .take(64)
            .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
            .join(' ');
        return [
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(10),
            decoration: sketchBox(color: const Color(0xFFFFF8E1), shadow: Offset.zero, radius: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ENCRYPTED / RAW BYTES (${raw.length} BYTES${q.rawEci != null ? ' · ECI ${q.rawEci}' : ''})',
                  style: SketchFonts.monoStyle.copyWith(fontSize: 11, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  raw.length > 64 ? '$hexDump …' : hexDump,
                  style: SketchFonts.monoStyle.copyWith(fontSize: 11, color: SketchColors.inkSoft),
                ),
              ],
            ),
          ),
        ];
    }
  }
}

// ===========================================================================
// Fill editor (solid / multi-stop gradients)
// ===========================================================================

class _FillEditor extends StatelessWidget {
  const _FillEditor({
    required this.title,
    required this.fill,
    required this.isPro,
    required this.onChanged,
    required this.onLocked,
    this.action,
  });

  final String title;
  final QrFill fill;
  final bool isPro;
  final ValueChanged<QrFill> onChanged;
  final VoidCallback onLocked;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return SketchCard(
      title: title,
      trailing: action,
      child: _FillControls(
        fill: fill,
        isPro: isPro,
        onChanged: onChanged,
        onLocked: onLocked,
      ),
    );
  }
}

class _FillControls extends StatefulWidget {
  const _FillControls({
    required this.fill,
    required this.isPro,
    required this.onChanged,
    required this.onLocked,
    this.kinds = FillKind.values,
  });

  final QrFill fill;
  final bool isPro;
  final ValueChanged<QrFill> onChanged;
  final VoidCallback onLocked;
  final List<FillKind> kinds;

  @override
  State<_FillControls> createState() => _FillControlsState();
}

class _FillControlsState extends State<_FillControls> {
  int _stop = 0;

  @override
  Widget build(BuildContext context) {
    final fill = widget.fill;
    final stops = fill.stops;
    final stop = _stop.clamp(0, stops.length - 1);
    final gradient = fill.kind != FillKind.solid;

    void setStop(Color color) {
      final next = [...stops]..[stop] = color;
      widget.onChanged(fill.copyWith(colors: next));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SketchChoiceChips<FillKind>(
          options: widget.kinds,
          selected: fill.kind,
          labelOf: (k) => k.label,
          isLocked: (k) => k.isPro && !widget.isPro,
          onLockedTap: widget.onLocked,
          onSelected: (k) {
            setState(() => _stop = 0);
            widget.onChanged(fill.copyWith(kind: k));
          },
        ),
        if (gradient) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 26,
                  decoration: BoxDecoration(
                    gradient: fill.kind == FillKind.linear
                        ? LinearGradient(colors: stops)
                        : RadialGradient(colors: stops, radius: 2.2),
                    border: Border.all(color: SketchColors.ink, width: 1.5),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              for (var i = 0; i < stops.length; i++)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: GestureDetector(
                    onTap: () => setState(() => _stop = i),
                    child: Semantics(
                      button: true,
                      selected: i == stop,
                      label: 'Gradient stop ${i + 1}',
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: sketchBox(
                          color: stops[i],
                          radius: 12,
                          border: i == stop ? 2.5 : 1.2,
                          shadow: i == stop ? const Offset(2, 2) : Offset.zero,
                        ),
                      ),
                    ),
                  ),
                ),
              IconButton(
                tooltip: 'Add stop',
                visualDensity: VisualDensity.compact,
                onPressed: stops.length >= 4
                    ? null
                    : () {
                        final next = [...stops, Color.lerp(stops.last, Colors.black, 0.3)!];
                        setState(() => _stop = next.length - 1);
                        widget.onChanged(fill.copyWith(colors: next));
                      },
                icon: const Icon(Icons.add_box_outlined, size: 20),
              ),
              IconButton(
                tooltip: 'Remove stop',
                visualDensity: VisualDensity.compact,
                onPressed: stops.length <= 2
                    ? null
                    : () {
                        final next = [...stops]..removeAt(stop);
                        setState(() => _stop = 0);
                        widget.onChanged(fill.copyWith(colors: next));
                      },
                icon: const Icon(Icons.indeterminate_check_box_outlined, size: 20),
              ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        SketchColorSwatches(value: stops[stop], onChanged: setStop),
        if (fill.kind == FillKind.linear) ...[
          const SizedBox(height: 8),
          SketchSlider(
            label: 'Angle',
            value: fill.angle,
            max: 360,
            divisions: 24,
            format: (v) => '${v.round()}°',
            onChanged: (v) => widget.onChanged(fill.copyWith(angle: v)),
          ),
        ],
      ],
    );
  }
}

// ===========================================================================
// Small pieces
// ===========================================================================

class _LockNote extends StatelessWidget {
  const _LockNote(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.lock_outline, size: 14, color: SketchColors.inkSoft),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            style: SketchFonts.monoStyle.copyWith(fontSize: 11, color: SketchColors.inkSoft),
          ),
        ),
      ],
    );
  }
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({required this.preset, required this.locked, required this.onTap});

  final QrPreset preset;
  final bool locked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Preset ${preset.name}${locked ? ' (${AppBrand.proName})' : ''}',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            margin: const EdgeInsets.only(right: 2, bottom: 2),
            padding: const EdgeInsets.fromLTRB(6, 6, 10, 6),
            decoration: sketchBox(
              color: locked ? SketchColors.paperDeep : Colors.white,
              shadow: locked ? Offset.zero : const Offset(2, 2),
              border: 1.4,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final c in preset.swatch)
                  Container(
                    width: 14,
                    height: 22,
                    decoration: BoxDecoration(
                      color: c,
                      border: Border.all(color: SketchColors.ink, width: 1),
                    ),
                  ),
                const SizedBox(width: 8),
                Text(
                  preset.name,
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    color: locked ? SketchColors.inkSoft : SketchColors.ink,
                  ),
                ),
                if (locked) ...[const SizedBox(width: 6), const SketchPadlockBadge(size: 12)],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tiny glyph previews drawn with the real shape geometry.
class _ShapeGlyph extends StatelessWidget {
  const _ShapeGlyph._(this.kind, this.module, this.eye);

  factory _ShapeGlyph.module(ModuleShape s) => _ShapeGlyph._(0, s, null);
  factory _ShapeGlyph.frame(EyeShape s) => _ShapeGlyph._(1, null, s);
  factory _ShapeGlyph.pupil(EyeShape s) => _ShapeGlyph._(2, null, s);

  final int kind;
  final ModuleShape? module;
  final EyeShape? eye;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: const Size(16, 16), painter: _GlyphPainter(kind, module, eye));
  }
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.kind, this.module, this.eye);
  final int kind;
  final ModuleShape? module;
  final EyeShape? eye;

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()..color = SketchColors.ink;
    final path = Path();
    final sink = UiPathSink(path);
    final s = size.width;
    if (kind == 0) {
      // 2x2 cluster of modules (3 on) to show connectivity.
      final m = s / 2;
      final cells = [(0, 0), (0, 1), (1, 0)];
      bool on(int r, int c) => cells.contains((r, c));
      for (final (r, c) in cells) {
        final x = c * m, y = r * m;
        switch (module!) {
          case ModuleShape.square:
            Shapes.rect(sink, x, y, m, m);
          case ModuleShape.rounded:
            Shapes.rrectAll(sink, Rect.fromLTWH(x + 0.5, y + 0.5, m - 1, m - 1), m * 0.3);
          case ModuleShape.circle:
            Shapes.circle(sink, x + m / 2, y + m / 2, m * 0.44);
          case ModuleShape.diamond:
            Shapes.diamond(sink, x + m / 2, y + m / 2, m * 0.52);
          case ModuleShape.liquid:
            final t = on(r - 1, c), b = on(r + 1, c), l = on(r, c - 1), rt = on(r, c + 1);
            Shapes.rrect(
              sink,
              Rect.fromLTWH(x, y, m, m),
              tl: !t && !l ? m / 2 : 0,
              tr: !t && !rt ? m / 2 : 0,
              br: !b && !rt ? m / 2 : 0,
              bl: !b && !l ? m / 2 : 0,
            );
          case ModuleShape.halftone:
            for (var i = 0; i < 2; i++) {
              for (var j = 0; j < 2; j++) {
                Shapes.circle(sink, x + (j + 0.5) * m / 2, y + (i + 0.5) * m / 2, m * 0.18);
              }
            }
        }
      }
      canvas.drawPath(path, ink);
      return;
    }
    final r = Offset.zero & size;
    final m = s / 7;
    path.fillType = PathFillType.evenOdd;
    final e = eye!;
    if (kind == 1) {
      final inner = r.deflate(m * 1.2);
      switch (e) {
        case EyeShape.square:
          Shapes.rectR(sink, r);
          Shapes.rectR(sink, inner);
        case EyeShape.rounded:
          Shapes.rrectAll(sink, r, m * 2);
          Shapes.rrectAll(sink, inner, m * 1.1);
        case EyeShape.circle:
          Shapes.circle(sink, r.center.dx, r.center.dy, s / 2);
          Shapes.circle(sink, r.center.dx, r.center.dy, inner.width / 2);
        case EyeShape.leaf:
          Shapes.leaf(sink, r, m * 3.2, mainDiagonal: true);
          Shapes.leaf(sink, inner, m * 2.2, mainDiagonal: true);
        case EyeShape.doubleInk:
          Shapes.rrectAll(sink, r, m * 0.9);
          Shapes.rrectAll(sink, r.deflate(m * 0.35), m * 0.8);
          Shapes.rrectAll(sink, r.deflate(m * 0.8), m * 0.5);
          Shapes.rrectAll(sink, r.deflate(m * 1.8), m * 0.2);
      }
    } else {
      final p = r.deflate(m * 1.5);
      path.fillType = PathFillType.nonZero;
      switch (e) {
        case EyeShape.square:
          Shapes.rectR(sink, p);
        case EyeShape.rounded:
          Shapes.rrectAll(sink, p, m * 1.2);
        case EyeShape.circle:
          Shapes.circle(sink, p.center.dx, p.center.dy, p.width / 2);
        case EyeShape.leaf:
          Shapes.leaf(sink, p, m * 2, mainDiagonal: true);
        case EyeShape.doubleInk:
          Shapes.rrectAll(sink, p.shift(Offset(-m * 0.4, -m * 0.4)), m * 0.5);
          Shapes.rrectAll(sink, p.shift(Offset(m * 0.4, m * 0.4)), m * 0.5);
      }
      canvas.drawRect(
        r.deflate(0.5),
        Paint()
          ..color = SketchColors.ink.withValues(alpha: 0.35)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }
    canvas.drawPath(path, ink);
  }

  @override
  bool shouldRepaint(_GlyphPainter old) => old.kind != kind || old.module != module || old.eye != eye;
}

class _OutlineSlotEditor extends StatefulWidget {
  const _OutlineSlotEditor({
    super.key,
    required this.title,
    required this.slot,
    required this.slotImages,
    required this.isPro,
    required this.busy,
    required this.standeeActive,
    required this.onPickImage,
    required this.onClearImage,
    required this.onLocked,
    required this.onChanged,
  });

  final String title;
  final QrOutlineSlot slot;
  final List<QrSourceImage?> slotImages;
  final bool isPro;
  final bool busy;
  final bool standeeActive;
  final ValueChanged<int> onPickImage;
  final ValueChanged<int> onClearImage;
  final VoidCallback onLocked;
  final ValueChanged<QrOutlineSlot> onChanged;

  @override
  State<_OutlineSlotEditor> createState() => _OutlineSlotEditorState();
}

class _OutlineSlotEditorState extends State<_OutlineSlotEditor> {
  late final TextEditingController _textCtrl;

  @override
  void initState() {
    super.initState();
    _textCtrl = TextEditingController(text: widget.slot.text);
  }

  @override
  void didUpdateWidget(covariant _OutlineSlotEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_textCtrl.text != widget.slot.text) {
      _textCtrl.value = TextEditingValue(
        text: widget.slot.text,
        selection: TextSelection.collapsed(offset: widget.slot.text.length),
      );
    }
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  String _fmtPct(double v) => '${(v * 100).round()}%';
  String _fmtSigned(double v) {
    final p = (v * 100).round();
    return p > 0 ? '+$p%' : '$p%';
  }

  Widget _stylePill(String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: sketchBox(
          color: active ? SketchColors.yellow : Colors.white,
          shadow: active ? const Offset(2, 2) : Offset.zero,
          radius: 4,
        ),
        child: Text(
          label,
          style: SketchFonts.monoStyle.copyWith(
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final slot = widget.slot;
    final theme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: sketchBox(color: SketchColors.paper, shadow: Offset.zero, radius: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SketchSectionLabel(widget.title, highlight: SketchColors.yellow),
          const SizedBox(height: 10),
          if (widget.standeeActive)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                'UPI Standee / Wi-Fi SSID label fills this banner. Customise its colour, alignment, style & position below.',
                style: theme.bodySmall!.copyWith(color: SketchColors.inkSoft),
              ),
            )
          else
            SketchTextField(
              controller: _textCtrl,
              label: 'Banner text',
              hint: 'SCAN ME',
              icon: Icons.text_fields,
              onChanged: (v) => widget.onChanged(slot.copyWith(text: v)),
            ),
          Text('Alignment & style', style: theme.labelMedium),
          const SizedBox(height: 6),
          SketchChoiceChips<OutlineAlign>(
            options: OutlineAlign.values,
            selected: slot.align,
            labelOf: (a) => a.label,
            onSelected: (a) => widget.onChanged(slot.copyWith(align: a)),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _stylePill('Bold', slot.bold, () => widget.onChanged(slot.copyWith(bold: !slot.bold))),
              _stylePill(
                'Italic',
                slot.italic,
                () => widget.onChanged(slot.copyWith(italic: !slot.italic)),
              ),
              _stylePill(
                'Sketch',
                slot.sketchStyle,
                () => widget.onChanged(slot.copyWith(sketchStyle: !slot.sketchStyle)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text('Text colour / gradient', style: theme.labelMedium),
          const SizedBox(height: 6),
          _FillControls(
            fill: slot.textFill,
            isPro: widget.isPro,
            onLocked: widget.onLocked,
            onChanged: (f) => widget.onChanged(slot.copyWith(textFill: f)),
          ),
          const SizedBox(height: 8),
          SketchSlider(
            label: 'Text size',
            value: slot.textScale,
            min: 0.6,
            max: 1.6,
            format: _fmtPct,
            onChanged: (v) => widget.onChanged(slot.copyWith(textScale: v)),
          ),
          SketchSlider(
            label: 'Text position X',
            value: slot.textOffsetX,
            min: -1.0,
            max: 1.0,
            format: _fmtSigned,
            onChanged: (v) => widget.onChanged(slot.copyWith(textOffsetX: v)),
          ),
          SketchSlider(
            label: 'Text position Y',
            value: slot.textOffsetY,
            min: -1.0,
            max: 1.0,
            format: _fmtSigned,
            onChanged: (v) => widget.onChanged(slot.copyWith(textOffsetY: v)),
          ),
          const SizedBox(height: 6),
          ..._buildBannerImagesSection(context, slot, theme),
        ],
      ),
    );
  }

  List<Widget> _buildBannerImagesSection(
    BuildContext context,
    QrOutlineSlot slot,
    TextTheme theme,
  ) {
    final images = widget.slotImages;
    final count = images.where((e) => e != null).length;
    final nextEmpty = images.indexWhere((e) => e == null);

    return [
      Row(
        children: [
          Expanded(
            child: Text(
              'Banner images ($count/${QrOutlineSlot.maxBannerImages})',
              style: theme.labelMedium,
            ),
          ),
          if (nextEmpty != -1)
            SketchButton(
              label: count == 0 ? 'Add image' : 'Add image 2',
              icon: Icons.add_photo_alternate_outlined,
              compact: true,
              busy: widget.busy,
              onPressed: () => widget.onPickImage(nextEmpty),
            ),
        ],
      ),
      for (var i = 0; i < QrOutlineSlot.maxBannerImages; i++)
        if (i < images.length && images[i] != null) ...[
          const SizedBox(height: 10),
          _buildBannerImageCard(slot, i, images[i]!, theme),
        ],
    ];
  }

  Widget _buildBannerImageCard(
    QrOutlineSlot slot,
    int index,
    QrSourceImage img,
    TextTheme theme,
  ) {
    final cfg = slot.imageConfig(index);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: sketchBox(shadow: const Offset(2, 2), color: Colors.white, radius: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Image ${index + 1}', style: theme.labelMedium),
          const SizedBox(height: 8),
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: sketchBox(shadow: const Offset(2, 2), radius: 3),
                clipBehavior: Clip.antiAlias,
                child: RawImage(image: img.image, fit: BoxFit.cover),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    SketchButton(
                      label: 'Replace',
                      icon: Icons.swap_horiz_rounded,
                      compact: true,
                      busy: widget.busy,
                      onPressed: () => widget.onPickImage(index),
                    ),
                    SketchButton(
                      label: 'Remove',
                      icon: Icons.delete_outline,
                      compact: true,
                      color: Colors.white,
                      onPressed: () => widget.onClearImage(index),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SketchSlider(
            label: 'Image size',
            value: cfg.scale,
            min: 0.4,
            max: 1.8,
            format: _fmtPct,
            onChanged: (v) => widget.onChanged(slot.withImageConfig(index, cfg.copyWith(scale: v))),
          ),
          SketchSlider(
            label: 'Image width',
            value: cfg.widthScale,
            min: 0.3,
            max: 2.5,
            format: _fmtPct,
            onChanged: (v) => widget.onChanged(slot.withImageConfig(index, cfg.copyWith(widthScale: v))),
          ),
          SketchSlider(
            label: 'Image height',
            value: cfg.heightScale,
            min: 0.3,
            max: 1.6,
            format: _fmtPct,
            onChanged: (v) => widget.onChanged(slot.withImageConfig(index, cfg.copyWith(heightScale: v))),
          ),
          SketchSlider(
            label: 'Image position X',
            value: cfg.offsetX,
            min: -1.0,
            max: 1.0,
            format: _fmtSigned,
            onChanged: (v) => widget.onChanged(slot.withImageConfig(index, cfg.copyWith(offsetX: v))),
          ),
          SketchSlider(
            label: 'Image position Y',
            value: cfg.offsetY,
            min: -1.0,
            max: 1.0,
            format: _fmtSigned,
            onChanged: (v) => widget.onChanged(slot.withImageConfig(index, cfg.copyWith(offsetY: v))),
          ),
        ],
      ),
    );
  }
}

/// Manages its own [TextEditingController] lifecycle inside dialog transitions
/// so closing animations never read a prematurely disposed controller.
class _ExportFileNameDialog extends StatefulWidget {
  const _ExportFileNameDialog({required this.ext});
  final String ext;

  @override
  State<_ExportFileNameDialog> createState() => _ExportFileNameDialogState();
}

class _ExportFileNameDialogState extends State<_ExportFileNameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: QrExporter.randomName(),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Name your export', style: theme.titleLarge),
        const SizedBox(height: 6),
        Text(
          'Choose a custom file name or tap Random (${widget.ext} will be added automatically).',
          style: theme.bodySmall,
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: SketchTextField(
                controller: _controller,
                label: 'File name',
                hint: 'GenQR-Mint-1234',
                icon: Icons.drive_file_rename_outline,
              ),
            ),
            const SizedBox(width: 8),
            SketchButton(
              label: 'Random',
              icon: Icons.shuffle,
              compact: true,
              color: SketchColors.cyan,
              onPressed: () => _controller.text = QrExporter.randomName(),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            SketchButton(
              label: 'Cancel',
              color: Colors.white,
              compact: true,
              onPressed: () => Navigator.of(context).pop(),
            ),
            const SizedBox(width: 10),
            SketchButton(
              label: 'Save ${widget.ext}',
              icon: Icons.check,
              compact: true,
              onPressed: () => Navigator.of(context).pop(
                QrExporter.sanitizeBaseName(_controller.text),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
