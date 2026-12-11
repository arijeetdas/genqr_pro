import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import 'config/app_brand.dart';
import 'models/qr_design_config.dart';
import 'screens/landing_screen.dart';
import 'screens/studio_screen.dart';
import 'theme/sketch_theme.dart';

void main() {
  runApp(GenQrApp(controller: QrStudioController()));
}

class GenQrApp extends StatefulWidget {
  const GenQrApp({super.key, required this.controller, this.showLanding});

  final QrStudioController controller;

  /// Overrides whether the landing gallery is shown first (defaults to `kIsWeb`).
  final bool? showLanding;

  @override
  State<GenQrApp> createState() => _GenQrAppState();
}

class _GenQrAppState extends State<GenQrApp> {
  late bool _onLanding = widget.showLanding ?? kIsWeb;

  @override
  void dispose() {
    widget.controller.dispose();
    super.dispose();
  }

  void _enterStudio(QrDesignConfig? preset) {
    if (preset != null) {
      widget.controller.update((_) => preset);
    }
    setState(() => _onLanding = false);
  }

  @override
  Widget build(BuildContext context) {
    final hasLanding = widget.showLanding ?? kIsWeb;
    return MaterialApp(
      title: AppBrand.name,
      debugShowCheckedModeBanner: false,
      theme: SketchTheme.build(),
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 280),
        child: _onLanding
            ? LandingScreen(key: const ValueKey('landing'), onEnter: _enterStudio)
            : StudioScreen(
                key: const ValueKey('studio'),
                controller: widget.controller,
                onBackToLanding: hasLanding ? () => setState(() => _onLanding = true) : null,
              ),
      ),
    );
  }
}
