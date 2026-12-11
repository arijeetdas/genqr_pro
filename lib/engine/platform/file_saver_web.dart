import 'dart:js_interop';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:web/web.dart' as web;

/// Triggers a browser download of [bytes] via a temporary Blob URL.
Future<String> saveBytes(
  Uint8List bytes,
  String fileName,
  String mimeType, {
  ui.Rect? shareOrigin,
}) async {
  final blob = web.Blob(
    <JSAny>[bytes.toJS].toJS,
    web.BlobPropertyBag(type: mimeType),
  );
  final url = web.URL.createObjectURL(blob);
  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = fileName
    ..style.display = 'none';
  web.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
  // Give the browser a moment to start the download before revoking.
  Future<void>.delayed(const Duration(seconds: 2), () => web.URL.revokeObjectURL(url));
  return 'Downloaded $fileName';
}
