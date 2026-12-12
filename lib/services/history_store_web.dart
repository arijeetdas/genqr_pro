import 'dart:typed_data';

class PlatformHistoryStore {
  PlatformHistoryStore({this.overridePath, this.memoryOnly = false});

  final String? overridePath;
  final bool memoryOnly;
  String? _index;
  final Map<String, Uint8List> _blobs = {};

  Future<String?> readIndexJson() async => _index;

  Future<void> writeIndexJson(String json) async {
    _index = json;
  }

  Future<String> writeBlob(String relativeName, Uint8List bytes) async {
    _blobs[relativeName] = bytes;
    return relativeName;
  }

  Future<Uint8List?> readBlob(String path) async => _blobs[path];

  Future<void> deleteBlob(String? path) async {
    if (path != null) _blobs.remove(path);
  }

  Future<void> clearAll() async {
    _index = null;
    _blobs.clear();
  }
}
