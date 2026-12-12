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

/// Writes multiple files into `GenQR/` and shares them together on mobile.
Future<String> saveMultipleBytes(
  List<({Uint8List bytes, String fileName, String mimeType})> items, {
  ui.Rect? shareOrigin,
}) async {
  if (items.isEmpty) return 'Nothing to save';
  final docs = await getApplicationDocumentsDirectory();
  final dir = Directory('${docs.path}${Platform.pathSeparator}GenQR');
  if (!dir.existsSync()) dir.createSync(recursive: true);

  final xFiles = <XFile>[];
  for (final item in items) {
    final file = File('${dir.path}${Platform.pathSeparator}${item.fileName}');
    await file.writeAsBytes(item.bytes, flush: true);
    xFiles.add(XFile(file.path, mimeType: item.mimeType, name: item.fileName));
  }

  if (Platform.isAndroid || Platform.isIOS) {
    final result = await SharePlus.instance.share(
      ShareParams(
        files: xFiles,
        title: '${items.length} QR codes',
        sharePositionOrigin: shareOrigin,
      ),
    );
    return switch (result.status) {
      ShareResultStatus.success => 'Shared ${items.length} QR codes',
      ShareResultStatus.dismissed => 'Saved ${items.length} QR codes (share dismissed)',
      ShareResultStatus.unavailable => 'Saved ${items.length} QR codes',
    };
  }
  return 'Saved ${items.length} QR codes to ${dir.path}';
}
