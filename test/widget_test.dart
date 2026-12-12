import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:genqr_pro/config/app_brand.dart';
import 'package:genqr_pro/engine/qr_exporter.dart';
import 'package:genqr_pro/engine/qr_matrix_service.dart';
import 'package:genqr_pro/main.dart';
import 'package:genqr_pro/models/qr_design_config.dart';
import 'package:genqr_pro/screens/history_screen.dart';
import 'package:genqr_pro/services/history_service.dart';
import 'package:material_ui/material_ui.dart';

import 'engine_test.dart' show syntheticPhoto;

void main() {
  tearDown(() {
    AppBrand.debugOverridePro = null;
    AppBrand.debugOnOpenUrl = null;
  });

  Future<QrStudioController> pumpStudio(
    WidgetTester tester, {
    required bool pro,
    Size? size,
    Key? appKey,
  }) async {
    AppBrand.debugOverridePro = pro;
    if (size != null) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }
    final controller = QrStudioController(isPro: pro);
    await tester.pumpWidget(GenQrApp(key: appKey, controller: controller));
    await tester.pump();
    return controller;
  }

  testWidgets('Pro studio: mobile branding, live shape switching', (tester) async {
    final c = await pumpStudio(tester, pro: true, size: const Size(420, 900));
    expect(find.text('GenQR Pro'), findsOneWidget);
    expect(c.matrix, isNotNull);

    await tester.tap(find.text('Shape'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Liquid'));
    await tester.pump();
    expect(c.config.moduleShape, ModuleShape.liquid);

    await tester.tap(find.text('Export'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SVG'));
    await tester.pump();
    expect(c.config.exportFormat, ExportFormat.svg);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Free tier: Pro options are locked behind the upgrade dialog', (tester) async {
    final c = await pumpStudio(tester, pro: false, size: const Size(420, 900));
    expect(find.text('Weave photos into your QR'), findsOneWidget);

    await tester.tap(find.text('Shape'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Liquid'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Liquid'));
    await tester.pumpAndSettle();
    expect(c.config.moduleShape, ModuleShape.square);
    expect(find.text('Advanced shapes'), findsWidgets);
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();

    // Back to a fresh tab (scrolled to top) and dismiss the banner.
    await tester.tap(find.text('Color'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Dismiss'));
    await tester.pumpAndSettle();
    expect(find.text('Weave photos into your QR'), findsNothing);
  });

  testWidgets('Content edits re-encode the matrix', (tester) async {
    final c = await pumpStudio(tester, pro: true, size: const Size(420, 900));
    final v1 = c.matrix!.data;
    await tester.enterText(find.byType(TextField).first, 'genqr.example/very/long/path/to/grow');
    await tester.pump();
    expect(c.matrix!.data, isNot(v1));
    expect(c.matrix!.data, startsWith('https://genqr.example'));
  });

  testWidgets('Wide split layout fits without scrolling or export card on any size', (tester) async {
    for (final size in const [Size(1400, 900), Size(1100, 500), Size(920, 420)]) {
      final c = await pumpStudio(tester, pro: false, size: size, appKey: ValueKey(size));
      // Left panel shows preview + scan meter, no export card when Content tab is active.
      expect(find.text('Download PNG'), findsNothing, reason: '$size');
      expect(find.text('Save & share PNG'), findsNothing, reason: '$size');
      final meterFinder = find.textContaining('Scan-safe');
      expect(meterFinder, findsOneWidget, reason: '$size');
      expect(
        find.ancestor(of: meterFinder, matching: find.byType(SingleChildScrollView)),
        findsNothing,
        reason: 'Left panel should not be scrollable at $size',
      );
      for (final tab in ['Content', 'Shape', 'Color', 'Image', 'Export']) {
        await tester.tap(find.text(tab).last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$size $tab');
      }
      // Verify Export tab still shows download/save button and Pro dialog uses Apple icon.
      expect(find.text('Save & share PNG'), findsOneWidget);
      await tester.tap(find.text('Get GenQR Pro'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.apple), findsOneWidget);
      expect(find.byIcon(Icons.phone_iphone), findsNothing);
      await tester.ensureVisible(find.text('Got it'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Got it'));
      await tester.pumpAndSettle();
      expect(c.matrix, isNotNull);
    }
  });

  testWidgets('Phone tab can omit tel: prefix', (tester) async {
    final c = await pumpStudio(tester, pro: true, size: const Size(1200, 800));
    await tester.tap(find.text('Phone'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '+91 98765 43210');
    await tester.pump();
    expect(c.matrix!.data, 'tel:+919876543210');

    await tester.tap(find.text('Include tel: prefix'));
    await tester.pump();
    expect(c.matrix!.data, '+919876543210');
  });

  testWidgets('Image tab exposes Zoom/Position and Photo-weave Subject controls + draggable outline', (tester) async {
    final c = await pumpStudio(tester, pro: true, size: const Size(1280, 900));
    final bytes = await tester.runAsync(() => syntheticPhoto(size: 300));
    await tester.runAsync(() => c.setImageBytes(bytes!));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Image'));
    await tester.pumpAndSettle();

    // Zoom and Position X/Y are shown in Image adjustments.
    expect(find.text('Zoom'), findsOneWidget);
    expect(find.text('Position X'), findsOneWidget);
    expect(find.text('Position Y'), findsOneWidget);

    // Switch to Photo-Weave to reveal Subject card.
    await tester.tap(find.text('Photo-Weave'));
    await tester.pumpAndSettle();

    expect(find.text('SUBJECT'), findsOneWidget);
    expect(find.text('Ellipse'), findsOneWidget);
    expect(find.text('Rectangle'), findsOneWidget);
    expect(find.text('Off'), findsOneWidget);

    await tester.tap(find.text('Ellipse'));
    await tester.pumpAndSettle();

    expect(c.config.subjectShape, SubjectShape.ellipse);
    expect(find.text('Show outline'), findsOneWidget);
    expect(find.text('Horizontal'), findsOneWidget);
    expect(find.text('Vertical'), findsOneWidget);
    expect(find.text('Soft edge'), findsOneWidget);
    expect(find.text('On the subject'), findsOneWidget);
    expect(find.text('On the background'), findsOneWidget);
    expect(find.text('Scan protection'), findsOneWidget);

    // Dragging the outline on the preview updates subjectX / subjectY.
    final prevX = c.config.subjectX;
    final preview = find.byType(CustomPaint).first;
    await tester.drag(find.bySemanticsLabel(RegExp('QR code preview')), const Offset(40, 25));
    await tester.pump();
    expect(c.config.subjectX, greaterThan(prevX));
    expect(c.config.subjectY, greaterThan(0));
    expect(preview, findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('UPI mode supports quick amount chips, ECC H lock, and Standee export toggle', (tester) async {
    final c = await pumpStudio(tester, pro: false, size: const Size(1280, 900));
    await tester.tap(find.text('UPI'));
    await tester.pumpAndSettle();

    expect(c.effectiveEcc, QrEcc.high);
    expect(c.eccLocked, isTrue);

    await tester.enterText(find.byType(TextField).at(0), 'cafe@upi');
    await tester.enterText(find.byType(TextField).at(1), 'Acme Cafe');
    await tester.pump();
    expect(c.matrix!.data, 'upi://pay?pa=cafe%40upi&pn=Acme+Cafe&cu=INR');

    await tester.tap(find.text('₹500'));
    await tester.pump();
    expect(c.matrix!.data, 'upi://pay?pa=cafe%40upi&pn=Acme+Cafe&am=500&cu=INR');

    await tester.tap(find.text('Open'));
    await tester.pump();
    expect(c.matrix!.data, 'upi://pay?pa=cafe%40upi&pn=Acme+Cafe&cu=INR');

    await tester.tap(find.text('Export').last);
    await tester.pumpAndSettle();
    for (final frame in QrFrameStyle.values.where((f) => !f.isPro)) {
      await tester.tap(find.text(frame.label));
      await tester.pump();
      expect(c.config.frameStyle, frame);
    }
    await tester.tap(find.text('Payment Card / Standee Label'));
    await tester.pumpAndSettle();
    expect(c.config.upiStandeeLabel, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Wi-Fi export offers Show Wi-Fi Name (SSID) toggle', (tester) async {
    final c = await pumpStudio(tester, pro: false, size: const Size(1280, 900));
    await tester.tap(find.text('Wi-Fi'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'StudioGuest5G');
    await tester.pump();
    expect(c.matrix!.data, contains('S:StudioGuest5G'));

    await tester.tap(find.text('Export').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show Wi-Fi Name (SSID)'));
    await tester.pumpAndSettle();
    expect(c.config.wifiLabel, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Image tab offers Background Color, Gradient, and Image modes', (tester) async {
    final c = await pumpStudio(tester, pro: true, size: const Size(1280, 900));
    await tester.tap(find.text('Image'));
    await tester.pumpAndSettle();

    expect(find.text('BACKGROUND'), findsOneWidget);
    expect(find.text('Color'), findsWidgets);
    expect(find.text('Gradient'), findsOneWidget);
    expect(find.text('Image'), findsWidgets);

    await tester.tap(find.text('Gradient'));
    await tester.pumpAndSettle();
    expect(c.config.backgroundMode, BackgroundMode.gradient);
    expect(c.config.effectiveBackgroundFill.isGradient, isTrue);

    await tester.tap(find.text('Image').last);
    await tester.pumpAndSettle();
    expect(c.config.backgroundMode, BackgroundMode.image);
    expect(find.text('Choose background'), findsOneWidget);

    final bytes = await tester.runAsync(() => syntheticPhoto(size: 200));
    await tester.runAsync(() => c.setBgImageBytes(bytes!));
    await tester.pumpAndSettle();
    expect(c.hasBgImage, isTrue);
    expect(find.text('Opacity'), findsOneWidget);
    expect(find.text('Base color'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Pro dialog Android and iOS buttons open GitHub releases URL', (tester) async {
    final opened = <String>[];
    AppBrand.debugOnOpenUrl = opened.add;
    await pumpStudio(tester, pro: false, size: const Size(1280, 900));
    await tester.tap(find.text('Get GenQR Pro'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('GenQR Pro · Android'));
    await tester.pump();
    await tester.tap(find.text('GenQR Pro · iOS'));
    await tester.pump();

    const freeNote =
        'GenQR Pro is completely free of cost and is currently available for the above platforms.';
    expect(find.text(freeNote), findsOneWidget);
    final noteWidget = tester.widget<Text>(find.text(freeNote));
    expect(noteWidget.style?.fontWeight, FontWeight.w800);
    expect(
      tester.getTopLeft(find.text(freeNote)).dy,
      greaterThan(tester.getBottomLeft(find.text('GenQR Pro · Android')).dy),
    );

    expect(opened, [
      'https://github.com/arijeetdas/genqr_pro/releases',
      'https://github.com/arijeetdas/genqr_pro/releases',
    ]);
  });

  testWidgets('Free tier locks QR Clone, Others, and premium export frames', (tester) async {
    final c = await pumpStudio(tester, pro: false, size: const Size(1280, 900));

    // Locked QR Clone button triggers Pro dialog.
    await tester.tap(find.text('QR Clone'));
    await tester.pumpAndSettle();
    expect(find.text('QR Clone & raw byte cloning'), findsWidgets);
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();

    // Locked Others chip triggers Pro dialog instead of switching content type.
    await tester.tap(find.text('Others'));
    await tester.pumpAndSettle();
    expect(find.text('QR Clone & raw byte cloning'), findsWidgets);
    expect(c.config.content.type, QrContentType.url);
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();

    // Locked premium frame triggers Pro dialog.
    await tester.tap(find.text('Export').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chamfer'));
    await tester.pumpAndSettle();
    expect(find.text('Premium export frames'), findsWidgets);
    expect(c.config.frameStyle, QrFrameStyle.card);
  });

  testWidgets('LandingScreen renders, toggles modes/about, enters studio and returns', (tester) async {
    Future<QrStudioController> pumpLanding(Size size) async {
      AppBrand.debugOverridePro = false;
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final controller = QrStudioController(isPro: false);
      await tester.pumpWidget(
        GenQrApp(key: UniqueKey(), controller: controller, showLanding: true),
      );
      await tester.pump();
      return controller;
    }

    await pumpLanding(const Size(1366, 860));

    expect(find.text('Draft bold QR codes'), findsOneWidget);
    expect(find.text('with soul.'), findsOneWidget);
    expect(find.text('SPIRAL'), findsOneWidget);
    expect(find.text('ORBIT'), findsOneWidget);
    expect(find.text('Enter Studio'), findsOneWidget);
    expect(find.text('GET PRO APP'), findsOneWidget);
    expect(find.text('ABOUT'), findsOneWidget);

    await tester.tap(find.text('ORBIT'));
    await tester.pump(const Duration(milliseconds: 600));

    await tester.tap(find.text('ABOUT'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('ABOUT — THE PROJECT'), findsOneWidget);
    // Only the bottom bar toggle shows CLOSE × (none inside the About popover).
    expect(find.text('CLOSE ×'), findsOneWidget);

    await tester.tap(find.text('CLOSE ×'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('ABOUT — THE PROJECT'), findsNothing);

    await tester.tap(find.text('Enter Studio'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Website URL'), findsOneWidget);

    await tester.tap(find.byTooltip('Back to gallery'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Draft bold QR codes'), findsOneWidget);

    final controller = await pumpLanding(const Size(412, 880));
    expect(find.text('Draft bold QR codes'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Try UPI Standee QR style in studio'));
    await tester.pump(const Duration(milliseconds: 350));

    expect(controller.config.content.type, QrContentType.upi);
    expect(controller.config.frameStyle, QrFrameStyle.sketch);

    // Selecting a showcase card on the free web tier preserves shapes and gradients too.
    final cSample = await pumpLanding(const Size(1366, 860));
    await tester.tap(find.bySemanticsLabel('Try Liquid Mint QR style in studio'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(cSample.config.moduleShape, ModuleShape.liquid);
    expect(cSample.config.moduleFill.isGradient, isTrue);
    expect(cSample.config.frameStyle, QrFrameStyle.stamp);
  });

  testWidgets('Smart Scan Check verifies, optimises unreadable QRs, and supports Random export name', (tester) async {
    final c = await pumpStudio(tester, pro: true, size: const Size(1280, 900));
    c.update(
      (x) => x.copyWith(
        moduleFill: const QrFill.solid(Color(0xFFF2F2F2)),
        eyeFrameFill: const QrFill.solid(Color(0xFFF2F2F2)),
        eyePupilFill: const QrFill.solid(Color(0xFFF2F2F2)),
        backgroundColor: kWhite,
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Export'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save & share PNG'));
    await tester.pumpAndSettle();

    expect(find.text('Check Scan Safety'), findsOneWidget);
    expect(find.text('Save Anyway'), findsOneWidget);

    await tester.tap(find.text('Check Scan Safety'));
    await tester.pump();
    for (var i = 0; i < 20 && find.text('Optimise QR').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('Optimise QR'), findsOneWidget);

    await tester.tap(find.text('Optimise QR'));
    await tester.pump();
    for (var i = 0; i < 30 && find.text('Continue to Save').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('Continue to Save'), findsOneWidget);

    await tester.tap(find.text('Continue to Save'));
    await tester.pumpAndSettle();
    expect(find.text('Name your export'), findsOneWidget);
    await tester.tap(find.text('Random'));
    await tester.pump();
    final nameField = tester.widget<TextField>(find.byType(TextField).last);
    expect(nameField.controller!.text, startsWith('GenQR-'));

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });

  testWidgets('Free tier locks Smart Check, History, Bulk QR; About opens GitHub link; Reset resets all', (tester) async {
    final opened = <String>[];
    AppBrand.debugOnOpenUrl = opened.add;

    final c = await pumpStudio(tester, pro: false, size: const Size(1280, 900));
    await tester.enterText(find.byType(TextField).first, 'https://custom-reset-check.dev');
    await tester.pump();
    expect(c.config.content.url, 'https://custom-reset-check.dev');

    // Sketched Reset button clears content & customisation back to defaults.
    await tester.tap(find.byTooltip('Reset everything'));
    await tester.pumpAndSettle();
    expect(c.config.content.url, 'https://example.com');
    expect(tester.widget<TextField>(find.byType(TextField).first).controller!.text, 'https://example.com');

    // Free Export check locks Check Scan Safety behind Pro upgrade dialog.
    await tester.tap(find.text('Export'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save & share PNG'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check Scan Safety'));
    await tester.pumpAndSettle();
    expect(find.text('Smart scan check & auto-optimise'), findsWidgets);
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();

    // Three-dots menu: History locked, About opens FOSS + sketched GitHub button.
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('Saved QR history'), findsWidgets);
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('About'));
    await tester.pumpAndSettle();
    expect(find.text('FOSS'), findsOneWidget);
    await tester.tap(find.text('GitHub'));
    await tester.pump();
    expect(opened, ['https://git-genqr.arijeet.in']);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
  });

  testWidgets('Pro menu opens History and Bulk QR wizard + bg image margin slider works', (tester) async {
    final c = await pumpStudio(tester, pro: true, size: const Size(1280, 900));
    final bytes = await tester.runAsync(() => syntheticPhoto(size: 200));
    await tester.runAsync(() => c.setBgImageBytes(bytes!));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Image'));
    await tester.pumpAndSettle();
    final marginToggle = find.text('Code margin');
    await tester.ensureVisible(marginToggle);
    await tester.tap(marginToggle);
    await tester.pumpAndSettle();
    expect(c.config.bgImageMargin, greaterThan(0));
    expect(find.text('Margin thickness'), findsOneWidget);

    // Open History from three-dots menu.
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('History'));
    await tester.pump(const Duration(milliseconds: 160));
    for (var i = 0; i < 20 && find.text('No saved QR exports yet').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 30));
    }
    await tester.pumpAndSettle();
    expect(find.text('History'), findsWidgets);
    await tester.tap(find.byTooltip('Back to studio'));
    await tester.pumpAndSettle();

    // Walk Bulk QR wizard Setup -> Details -> Style -> Grid.
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bulk QR'));
    await tester.pumpAndSettle();
    expect(find.text('HOW MANY QR CODES?'), findsOneWidget);
    await tester.tap(find.text('3 codes'));
    await tester.pump();
    await tester.tap(find.text('Next: Enter details'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Preview #1'));
    await tester.pumpAndSettle();
    expect(find.text('PREVIEW · QR #1'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close).last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Next: Style all'));
    await tester.pumpAndSettle();
    expect(find.text('STYLE APPLIED TO ALL 3 CODES'), findsOneWidget);

    await tester.tap(find.text('Next: Review grid'));
    await tester.pumpAndSettle();
    expect(find.text('#1'), findsOneWidget);
    expect(find.text('#3'), findsOneWidget);

    await tester.tap(find.text('#2'));
    await tester.pumpAndSettle();
    expect(find.text('EDIT QR #2'), findsOneWidget);
    expect(find.byIcon(Icons.close), findsNothing);
    expect(
      tester.getTopLeft(find.text('1024 px')).dy,
      greaterThan(tester.getBottomLeft(find.text('PNG')).dy),
    );
    await tester.tap(find.text('Save #2'));
    await tester.pumpAndSettle();
  });

  testWidgets('HistoryScreen places name above type chips above action buttons', (tester) async {
    tester.view.physicalSize = const Size(420, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final history = HistoryService(memoryOnly: true);
    const cfg = QrDesignConfig(
      content: QrContent(type: QrContentType.url, url: 'https://genqr.pro/hist'),
      exportSize: 512,
    );
    final mtx = QrMatrixService.encode(cfg.content.encode(), cfg.ecc);
    await tester.runAsync(() async {
      final f = await QrExporter.export(config: cfg, matrix: mtx, fileName: 'MySavedCode');
      await history.recordSingle(title: 'MySavedCode', file: f, config: cfg, matrix: mtx);
    });

    await tester.pumpWidget(MaterialApp(home: HistoryScreen(service: history)));
    await tester.pump();
    for (var i = 0; i < 15 && find.text('MySavedCode').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();

    final titleY = tester.getBottomLeft(find.text('MySavedCode')).dy;
    final chipY = tester.getTopLeft(find.text('URL')).dy;
    final chipBottom = tester.getBottomLeft(find.text('URL')).dy;
    final saveY = tester.getTopLeft(find.text('Save')).dy;

    expect(chipY, greaterThan(titleY));
    expect(saveY, greaterThan(chipBottom));
    expect(find.text('Delete'), findsOneWidget);
  });

  testWidgets('Studio Content tab exposes QR Clone button and Others raw bytes mode', (tester) async {
    final c = await pumpStudio(tester, pro: true, size: const Size(1280, 900));
    expect(find.text('QR Clone'), findsOneWidget);
    expect(find.text('Others'), findsOneWidget);

    await tester.tap(find.text('Others'));
    await tester.pumpAndSettle();
    expect(find.text('No raw payload loaded yet'), findsOneWidget);
    expect(find.text('Import QR Image'), findsOneWidget);

    c.updateContent(
      (_) => QrContent(
        type: QrContentType.others,
        rawBytes: Uint8List.fromList([0xDE, 0xAD, 0xBE, 0xEF, 0x00, 0xFF]),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('RAW 6 B'), findsOneWidget);
    expect(find.text('RAW PAYLOAD (PRESERVED)'), findsOneWidget);
    expect(find.textContaining('DE AD BE EF 00 FF'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
