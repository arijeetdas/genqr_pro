import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show MissingPluginException;
import 'package:path_provider/path_provider.dart';

class PlatformHistoryStore {
  PlatformHistoryStore({this.overridePath, this.memoryOnly = false});

  final String? overridePath;
  final bool memoryOnly;

  Directory? _root;
  bool _useMemory = false;
  String? _memIndex;
  final Map<String, Uint8List> _memBlobs = {};

  Future<Directory?> _ensureRoot() async {
    if (memoryOnly || _useMemory) return null;
    final existing = _root;
    if (existing != null) return existing;
    try {
      final basePath = overridePath ?? (await getApplicationDocumentsDirectory()).path;
      final dir = Directory('$basePath${Platform.pathSeparator}GenQRHistory');
      if (!dir.existsSync()) dir.createSync(recursive: true);
      return _root = dir;
    } on MissingPluginException {
      _useMemory = true;
      return null;
    }
  }

  Future<String?> readIndexJson() async {
    final root = await _ensureRoot();
    if (root == null) return _memIndex;
    final f = File('${root.path}${Platform.pathSeparator}index.json');
    if (!f.existsSync()) return null;
    return f.readAsString();
  }

  Future<void> writeIndexJson(String json) async {
    final root = await _ensureRoot();
    if (root == null) {
      _memIndex = json;
      return;
    }
    final f = File('${root.path}${Platform.pathSeparator}index.json');
    await f.writeAsString(json, flush: true);
  }

  Future<String> writeBlob(String relativeName, Uint8List bytes) async {
    final root = await _ensureRoot();
    if (root == null) {
      _memBlobs[relativeName] = bytes;
      return 'mem://$relativeName';
    }
    final blobs = Directory('${root.path}${Platform.pathSeparator}blobs');
    if (!blobs.existsSync()) blobs.createSync(recursive: true);
    final file = File('${blobs.path}${Platform.pathSeparator}$relativeName');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  Future<Uint8List?> readBlob(String path) async {
    if (path.startsWith('mem://')) {
      return _memBlobs[path.substring(6)];
    }
    final f = File(path);
    if (!f.existsSync()) return null;
    return f.readAsBytes();
  }

  Future<void> deleteBlob(String? path) async {
    if (path == null || path.isEmpty) return;
    if (path.startsWith('mem://')) {
      _memBlobs.remove(path.substring(6));
      return;
    }
    final f = File(path);
    if (f.existsSync()) await f.delete();
  }

  Future<void> clearAll() async {
    final root = await _ensureRoot();
    if (root == null) {
      _memIndex = null;
      _memBlobs.clear();
      return;
    }
    final blobs = Directory('${root.path}${Platform.pathSeparator}blobs');
    if (blobs.existsSync()) await blobs.delete(recursive: true);
    final idx = File('${root.path}${Platform.pathSeparator}index.json');
    if (idx.existsSync()) await idx.delete();
  }
}
