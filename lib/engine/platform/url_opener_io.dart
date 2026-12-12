import 'package:flutter/services.dart' show MissingPluginException;
import 'package:url_launcher/url_launcher.dart';

/// Opens [url] in the system's external browser on Android, iOS, and desktop.
Future<bool> openExternalUrl(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null || !uri.hasScheme) return false;
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } on MissingPluginException {
    return false;
  } catch (_) {
    return false;
  }
}
