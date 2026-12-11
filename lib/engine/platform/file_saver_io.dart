import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Writes [bytes] into the app's documents folder (`GenQR/`), then opens the
/// system share sheet so the user can save to Photos/Files or send it on.
Future<String> saveBytes(
  Uint8List bytes,
  String fileName,
  String mimeType, {
  ui.Rect? shareOrigin,
}) async {
  final docs = await getApplicationDocumentsDirectory();
  final dir = Directory('${docs.path}${Platform.pathSeparator}GenQR');
  if (!dir.existsSync()) dir.createSync(recursive: true);
  final file = File('${dir.path}${Platform.pathSeparator}$fileName');
  await file.writeAsBytes(bytes, flush: true);

  if (Platform.isAndroid || Platform.isIOS) {
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: mimeType, name: fileName)],
        title: fileName,
        sharePositionOrigin: shareOrigin,
      ),
    );
    return switch (result.status) {
      ShareResultStatus.success => 'Shared $fileName',
      ShareResultStatus.dismissed => 'Saved $fileName (share dismissed)',
      ShareResultStatus.unavailable => 'Saved $fileName',
    };
  }
  return 'Saved to ${file.path}';
}
