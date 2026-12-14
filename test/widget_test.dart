import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:genqr_pro/config/app_brand.dart';
import 'package:genqr_pro/engine/qr_exporter.dart';
import 'package:genqr_pro/engine/qr_matrix_service.dart';
import 'package:genqr_pro/main.dart';
import 'package:genqr_pro/models/qr_design_config.dart';
import 'package:genqr_pro/screens/history_screen.dart';
import 'package:genqr_pro/screens/studio_screen.dart';
import 'package:genqr_pro/services/history_service.dart';
import 'package:genqr_pro/widgets/sketch_widgets.dart';
import 'package:material_ui/material_ui.dart';

import 'engine_test.dart' show syntheticPhoto;

void main() {
  tearDown(() {
    AppBrand.debugOverridePro = null;
    AppBrand.debugOnOpenUrl = null;
    StudioScreen.debugPickImageBytes = null;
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
    expect(find.text('STUDIO'), findsNothing);
    expect(find.text('Export'), findsNothing);
    expect(find.byTooltip('Export & Save QR'), findsOneWidget);
    expect(c.matrix, isNotNull);

    await tester.tap(find.text('Shape'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Liquid'));
    await tester.pump();
    expect(c.config.moduleShape, ModuleShape.liquid);

    await tester.tap(find.byTooltip('Export & Save QR'));
    await tester.pumpAndSettle();
    expect(find.text('Export QR'), findsOneWidget);
    // Outside tap must not dismiss the Export popup.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('Export QR'), findsOneWidget);

    await tester.tap(find.text('SVG'));
    await tester.pump();
    expect(c.config.exportFormat, ExportFormat.svg);
    expect(find.text('Copy data'), findsOneWidget);

    await tester.tap(find.byTooltip('Close export dialog'));
    await tester.pumpAndSettle();
    expect(find.text('Export QR'), findsNothing);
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
      // Verify Export button sits cleanly between Reset and More options in header.
      final resetBox = tester.getRect(find.byTooltip('Reset everything'));
      final exportBox = tester.getRect(find.byTooltip('Export & Save QR'));
      final moreBox = tester.getRect(find.byTooltip('More options'));
      expect(exportBox.left, greaterThan(resetBox.right - 1));
      expect(moreBox.left, greaterThan(exportBox.right - 1));

      for (final tab in ['Content', 'Shape', 'Color', 'Image', 'Frame']) {
        await tester.tap(find.text(tab).last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$size $tab');
      }
      // Frame tab no longer shows Format, Resolution, Save, or Copy data buttons.
      expect(find.text('Save & share PNG'), findsNothing);
      expect(find.text('Copy data'), findsNothing);

      // Header Export button opens the popup with Save & share + Copy data.
      await tester.tap(find.byTooltip('Export & Save QR'));
      await tester.pumpAndSettle();
      expect(find.text('Save & share PNG'), findsOneWidget);
      expect(find.text('Copy data'), findsOneWidget);
      await tester.tap(find.byTooltip('Close export dialog'));
      await tester.pumpAndSettle();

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

    await tester.tap(find.text('Frame'));
    await tester.pumpAndSettle();
    expect(find.text('Save & share PNG'), findsNothing);
    expect(find.text('Copy data'), findsNothing);
    for (final frame in QrFrameStyle.values.where((f) => !f.isPro)) {
      await tester.tap(find.text(frame.label));
      await tester.pump();
      expect(c.config.frameStyle, frame);
    }
    // UPI standee toggle sits under the Outline switch on Free Web.
    await tester.tap(find.text('Outline'));
    await tester.pumpAndSettle();
    expect(c.config.outlineEnabled, isTrue);
    expect(c.config.upiStandeeLabel, isTrue);
    await tester.tap(find.text('Payment Card / Standee Label'));
    await tester.pumpAndSettle();
    expect(c.config.upiStandeeLabel, isFalse);
    await tester.tap(find.text('Payment Card / Standee Label'));
    await tester.pumpAndSettle();
    expect(c.config.upiStandeeLabel, isTrue);

    // Export popup omits UPI standee toggle cleanly.
    await tester.tap(find.byTooltip('Export & Save QR'));
    await tester.pumpAndSettle();
    expect(find.text('Save & share PNG'), findsOneWidget);
    await tester.tap(find.byTooltip('Close export dialog'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Wi-Fi Frame tab offers Show Wi-Fi Name (SSID) under Outline and locks customisations on Free tier', (tester) async {
    final c = await pumpStudio(tester, pro: false, size: const Size(1280, 900));
    await tester.tap(find.text('Wi-Fi'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'StudioGuest5G');
    await tester.pump();
    expect(c.matrix!.data, contains('S:StudioGuest5G'));

    await tester.tap(find.text('Frame'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Outline'));
    await tester.pumpAndSettle();
    expect(c.config.outlineEnabled, isTrue);
    expect(c.config.wifiLabel, isTrue);
    // Free user can toggle SSID label off/on cleanly.
    await tester.tap(find.text('Show Wi-Fi Name (SSID)'));
    await tester.pumpAndSettle();
    expect(c.config.wifiLabel, isFalse);
    await tester.tap(find.text('Show Wi-Fi Name (SSID)'));
    await tester.pumpAndSettle();
    expect(c.config.wifiLabel, isTrue);

    // Custom Outline controls (e.g. Banner placement 'Both') remain locked behind Pro dialog.
    final tabScroll = find.byType(Scrollable).last;
    await tester.scrollUntilVisible(find.text('Both'), 200, scrollable: tabScroll);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Both'));
    await tester.pumpAndSettle();
    expect(find.text('Custom Outline studio'), findsWidgets);
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Export & Save QR'));
    await tester.pumpAndSettle();
    expect(find.text('Save & share PNG'), findsOneWidget);
    await tester.tap(find.byTooltip('Close export dialog'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Pro Frame tab auto-enables Outline for Bubble & Polaroid and supports Both independent slots', (tester) async {
    final c = await pumpStudio(tester, pro: true, size: const Size(1280, 900));
    await tester.tap(find.text('Frame'));
    await tester.pumpAndSettle();
    expect(c.config.outlineEnabled, isFalse);

    await tester.tap(find.text('Bubble'));
    await tester.pumpAndSettle();
    expect(c.config.frameStyle, QrFrameStyle.bubble);
    expect(c.config.outlineEnabled, isTrue);
    expect(find.text('Pointer position'), findsOneWidget);

    final tabScroll = find.byType(Scrollable).last;
    await tester.scrollUntilVisible(find.text('Both'), 250, scrollable: tabScroll);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Both'));
    await tester.pumpAndSettle();
    expect(c.config.outlinePlacement, OutlinePlacement.both);
    expect(find.text('ABOVE QR BANNER'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('BENEATH QR BANNER'), 250, scrollable: tabScroll);
    await tester.pumpAndSettle();
    expect(find.text('BENEATH QR BANNER'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Pro Wi-Fi & UPI Outline slots route label across Above, Beneath, and Both with styling options', (
    tester,
  ) async {
    final c = await pumpStudio(tester, pro: true, size: const Size(1280, 900));
    await tester.tap(find.text('Wi-Fi'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'CafeNet');
    await tester.pump();

    await tester.tap(find.text('Frame'));
    await tester.pumpAndSettle();

    final tabScroll = find.byType(Scrollable).last;
    await tester.tap(find.text('Outline'));
    await tester.pumpAndSettle();

    // Turn on Show Wi-Fi Name (SSID).
    await tester.tap(find.text('Show Wi-Fi Name (SSID)'));
    await tester.pumpAndSettle();
    expect(c.config.wifiLabel, isTrue);

    // Default (Beneath): Beneath QR Banner hides Banner text field, keeps styling controls.
    final beneathEditor = find.byKey(const ValueKey('outline_beneath'));
    await tester.scrollUntilVisible(beneathEditor, 200, scrollable: tabScroll);
    await tester.pumpAndSettle();
    expect(find.descendant(of: beneathEditor, matching: find.text('Banner text')), findsNothing);
    expect(find.descendant(of: beneathEditor, matching: find.text('Alignment & style')), findsOneWidget);
    expect(find.descendant(of: beneathEditor, matching: find.text('Text colour / gradient')), findsOneWidget);

    // Switch placement to Above: Above QR Banner hides Banner text field and keeps styling controls.
    final aboveChip = find.text('Above');
    await tester.scrollUntilVisible(aboveChip, -200, scrollable: tabScroll);
    await tester.pumpAndSettle();
    await tester.tap(aboveChip);
    await tester.pumpAndSettle();
    expect(c.config.outlinePlacement, OutlinePlacement.above);
    final aboveEditor = find.byKey(const ValueKey('outline_above'));
    await tester.scrollUntilVisible(aboveEditor, 200, scrollable: tabScroll);
    await tester.pumpAndSettle();
    expect(find.descendant(of: aboveEditor, matching: find.text('Banner text')), findsNothing);
    expect(find.descendant(of: aboveEditor, matching: find.text('Alignment & style')), findsOneWidget);
    expect(find.byKey(const ValueKey('outline_beneath')), findsNothing);

    // Switch placement to Both: Above regains Banner text field, Beneath keeps SSID without Banner text field.
    final bothChip = find.text('Both');
    await tester.scrollUntilVisible(bothChip, -200, scrollable: tabScroll);
    await tester.pumpAndSettle();
    await tester.tap(bothChip);
    await tester.pumpAndSettle();
    expect(c.config.outlinePlacement, OutlinePlacement.both);
    await tester.scrollUntilVisible(aboveEditor, 200, scrollable: tabScroll);
    await tester.pumpAndSettle();
    expect(find.descendant(of: aboveEditor, matching: find.text('Banner text')), findsOneWidget);
    await tester.scrollUntilVisible(beneathEditor, 250, scrollable: tabScroll);
    await tester.pumpAndSettle();
    expect(find.descendant(of: beneathEditor, matching: find.text('Banner text')), findsNothing);
    expect(find.descendant(of: beneathEditor, matching: find.text('Alignment & style')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Outline image import opens Sketch crop popup (Cancel vs Use) and exposes banner width/height sliders', (
    tester,
  ) async {
    final c = await pumpStudio(tester, pro: true, size: const Size(1280, 900));
    StudioScreen.debugPickImageBytes = () => syntheticPhoto(size: 160);

    await tester.tap(find.text('Frame'));
    await tester.pumpAndSettle();

    final tabScroll = find.byType(Scrollable).last;
    await tester.tap(find.text('Outline'));
    await tester.pumpAndSettle();

    // 1. Tap Add image inside Beneath QR Banner -> opens Sketch Crop dialog -> Cancel aborts import.
    final beneathEditor = find.byKey(const ValueKey('outline_beneath'));
    final addImgBtn = find.descendant(of: beneathEditor, matching: find.text('Add image'));
    await tester.scrollUntilVisible(addImgBtn, 250, scrollable: tabScroll);
    await tester.pumpAndSettle();
    await tester.tap(addImgBtn);
    await tester.pump();
    for (var i = 0; i < 30 && find.byKey(const ValueKey('sketch_crop_canvas')).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('Crop beneath banner image'), findsOneWidget);
    expect(find.byKey(const ValueKey('sketch_crop_canvas')), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(c.beneathImage, isNull);

    // 2. Import again -> pick 3:1 crop preset -> tap Use -> verify banner image + width/height sliders appear.
    await tester.tap(addImgBtn);
    await tester.pump();
    for (var i = 0; i < 30 && find.byKey(const ValueKey('sketch_crop_canvas')).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    await tester.tap(find.text('3:1'));
    await tester.pump();
    await tester.tap(find.text('Use'));
    for (var i = 0; i < 30 && c.beneathImage == null; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(c.beneathImage, isNotNull);
    expect(c.beneathImage!.width, greaterThan(c.beneathImage!.height));

    final widthSlider = find.descendant(of: beneathEditor, matching: find.text('Image width'));
    final heightSlider = find.descendant(of: beneathEditor, matching: find.text('Image height'));
    await tester.scrollUntilVisible(heightSlider, 200, scrollable: tabScroll);
    await tester.pumpAndSettle();
    expect(widthSlider, findsOneWidget);
    expect(heightSlider, findsOneWidget);

    // Drag the custom SketchSlider track for 'Image width' to change imageWidthScale.
    final widthControl = find.descendant(
      of: find.ancestor(of: widthSlider, matching: find.byType(SketchSlider)),
      matching: find.byType(GestureDetector),
    ).first;
    await tester.drag(widthControl, const Offset(80, 0));
    await tester.pump();
    expect(c.config.outlineBeneath.imageWidthScale, isNot(1.0));

    // 3. Outline fill Image button also triggers the Sketch Crop dialog.
    await tester.scrollUntilVisible(find.text('Outline fill'), -250, scrollable: tabScroll);
    await tester.pumpAndSettle();
    final outlineCard = find.ancestor(
      of: find.text('Outline fill'),
      matching: find.byType(SketchCard),
    );
    final outlineImgChip = find.descendant(of: outlineCard, matching: find.text('Image')).first;
    await tester.tap(outlineImgChip);
    await tester.pumpAndSettle();
    final chooseOutline = find.text('Choose outline image');
    await tester.scrollUntilVisible(chooseOutline, 150, scrollable: tabScroll);
    await tester.pumpAndSettle();
    await tester.tap(chooseOutline);
    await tester.pump();
    for (var i = 0; i < 30 && find.byKey(const ValueKey('sketch_crop_canvas')).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('Crop outline image'), findsOneWidget);
    await tester.tap(find.text('Use'));
    for (var i = 0; i < 30 && !c.hasOutlineImage; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(c.hasOutlineImage, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Above & Beneath banners each support up to 2 images with separate controls and max-2 cap', (
    tester,
  ) async {
    final c = await pumpStudio(tester, pro: true, size: const Size(1280, 900));
    StudioScreen.debugPickImageBytes = () => syntheticPhoto(size: 140);

    await tester.tap(find.text('Frame'));
    await tester.pumpAndSettle();

    final tabScroll = find.byType(Scrollable).last;
    await tester.tap(find.text('Outline'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Both'));
    await tester.pumpAndSettle();

    Future<void> pickCropAndConfirm(Finder editor, String btnLabel, String expectedCropTitle) async {
      final btn = find.descendant(of: editor, matching: find.text(btnLabel));
      await tester.scrollUntilVisible(btn, 250, scrollable: tabScroll);
      await tester.pumpAndSettle();
      await tester.tap(btn);
      await tester.pump();
      for (var i = 0; i < 30 && find.byKey(const ValueKey('sketch_crop_canvas')).evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(find.text(expectedCropTitle), findsOneWidget);
      await tester.tap(find.text('Use'));
      await tester.pump();
    }

    final beneathEditor = find.byKey(const ValueKey('outline_beneath'));
    expect(find.descendant(of: beneathEditor, matching: find.text('Banner images (0/2)')), findsOneWidget);

    await pickCropAndConfirm(beneathEditor, 'Add image', 'Crop beneath banner image');
    for (var i = 0; i < 30 && c.beneathImage == null; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.descendant(of: beneathEditor, matching: find.text('Banner images (1/2)')), findsOneWidget);
    final img1Title = find.descendant(of: beneathEditor, matching: find.text('Image 1'));
    expect(img1Title, findsOneWidget);
    final firstReplace = find.descendant(of: beneathEditor, matching: find.text('Replace')).first;
    expect(tester.getTopLeft(img1Title).dy, lessThan(tester.getTopLeft(firstReplace).dy));

    await pickCropAndConfirm(beneathEditor, 'Add image 2', 'Crop beneath banner image 2');
    for (var i = 0; i < 30 && c.beneathImage2 == null; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.descendant(of: beneathEditor, matching: find.text('Banner images (2/2)')), findsOneWidget);
    expect(find.descendant(of: beneathEditor, matching: find.text('Image 2')), findsOneWidget);
    // Max-2 reached: Add button is gone.
    expect(find.descendant(of: beneathEditor, matching: find.text('Add image')), findsNothing);
    expect(find.descendant(of: beneathEditor, matching: find.text('Add image 2')), findsNothing);

    // Adjust Image 2 width slider independently without changing Image 1 width.
    final img2WidthLabel = find.descendant(of: beneathEditor, matching: find.text('Image width')).at(1);
    await tester.scrollUntilVisible(img2WidthLabel, 220, scrollable: tabScroll);
    await tester.pumpAndSettle();
    final img2WidthControl = find.descendant(
      of: find.ancestor(of: img2WidthLabel, matching: find.byType(SketchSlider)),
      matching: find.byType(GestureDetector),
    ).first;
    await tester.drag(img2WidthControl, const Offset(80, 0));
    await tester.pump();
    expect(c.config.outlineBeneath.image2WidthScale, isNot(1.0));
    expect(c.config.outlineBeneath.imageWidthScale, 1.0);

    // Remove Image 1 -> Image 2 stays intact and count returns to (1/2).
    final removeBtn1 = find.descendant(of: beneathEditor, matching: find.text('Remove')).first;
    await tester.scrollUntilVisible(removeBtn1, -220, scrollable: tabScroll);
    await tester.pumpAndSettle();
    await tester.tap(removeBtn1);
    await tester.pumpAndSettle();
    expect(c.beneathImage, isNull);
    expect(c.beneathImage2, isNotNull);
    expect(find.descendant(of: beneathEditor, matching: find.text('Banner images (1/2)')), findsOneWidget);

    // Verify Above QR Banner also supports adding up to 2 images independently.
    final aboveEditor = find.byKey(const ValueKey('outline_above'));
    await tester.scrollUntilVisible(aboveEditor, -300, scrollable: tabScroll);
    await tester.pumpAndSettle();
    await pickCropAndConfirm(aboveEditor, 'Add image', 'Crop above banner image');
    for (var i = 0; i < 30 && c.aboveImage == null; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    await pickCropAndConfirm(aboveEditor, 'Add image 2', 'Crop above banner image 2');
    for (var i = 0; i < 30 && c.aboveImage2 == null; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(c.aboveImage, isNotNull);
    expect(c.aboveImage2, isNotNull);
    expect(find.descendant(of: aboveEditor, matching: find.text('Banner images (2/2)')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Color tab owns Background Solid, Gradient, and Image modes (removed from Image tab)', (tester) async {
    final c = await pumpStudio(tester, pro: true, size: const Size(1280, 900));

    // Image tab no longer duplicates Background controls.
    await tester.tap(find.text('Image'));
    await tester.pumpAndSettle();
    expect(find.text('BACKGROUND'), findsNothing);

    await tester.tap(find.text('Color'));
    await tester.pumpAndSettle();

    final tabScroll = find.byType(Scrollable).last;
    final bgTitle = find.text('BACKGROUND');
    await tester.scrollUntilVisible(bgTitle, 250, scrollable: tabScroll);
    await tester.pumpAndSettle();
    expect(bgTitle, findsOneWidget);
    final bgCard = find.ancestor(of: bgTitle, matching: find.byType(SketchCard));
    final bgGrad = find.descendant(of: bgCard, matching: find.text('Gradient'));
    await tester.scrollUntilVisible(bgGrad, 120, scrollable: tabScroll);
    await tester.pumpAndSettle();
    expect(find.descendant(of: bgCard, matching: find.text('Solid')), findsOneWidget);
    expect(bgGrad, findsOneWidget);
    expect(find.descendant(of: bgCard, matching: find.text('Image')), findsOneWidget);

    await tester.tap(bgGrad);
    await tester.pumpAndSettle();
    expect(c.config.backgroundMode, BackgroundMode.gradient);
    expect(c.config.effectiveBackgroundFill.isGradient, isTrue);

    final bgImgChip = find.descendant(of: bgCard, matching: find.text('Image'));
    await tester.scrollUntilVisible(bgImgChip, 120, scrollable: tabScroll);
    await tester.pumpAndSettle();
    await tester.tap(bgImgChip);
    await tester.pumpAndSettle();
    expect(c.config.backgroundMode, BackgroundMode.image);
    expect(find.text('Choose background'), findsOneWidget);

    final bytes = await tester.runAsync(() => syntheticPhoto(size: 200));
    await tester.runAsync(() => c.setBgImageBytes(bytes!));
    await tester.pumpAndSettle();
    expect(c.hasBgImage, isTrue);
    final baseColor = find.text('Base color');
    await tester.scrollUntilVisible(baseColor, 200, scrollable: tabScroll);
    await tester.pumpAndSettle();
    expect(find.text('Opacity'), findsOneWidget);
    expect(baseColor, findsOneWidget);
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
    await tester.tap(find.text('Frame'));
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

    // Edit the filename while focused and commit Save across transition frames
    // to ensure the closing dialog never disposes its TextEditingController early.
    await tester.enterText(find.byType(TextField).last, 'Verified-Save');
    await tester.pump();
    await tester.tap(find.text('Save png'));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    for (var i = 0; i < 40 && c.busy; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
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

    await tester.tap(find.text('Color'));
    await tester.pumpAndSettle();
    final marginToggle = find.text('Code margin');
    await tester.scrollUntilVisible(
      marginToggle,
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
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
