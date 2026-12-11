import 'package:flutter_test/flutter_test.dart';
import 'package:genqr_pro/config/app_brand.dart';
import 'package:genqr_pro/main.dart';
import 'package:genqr_pro/models/qr_design_config.dart';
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
    for (final frame in QrFrameStyle.values) {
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

    expect(opened, [
      'https://github.com/arijeetdas/genqr_pro/releases',
      'https://github.com/arijeetdas/genqr_pro/releases',
    ]);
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

    await tester.tap(find.text('CLOSE ×').last);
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
  });
}
