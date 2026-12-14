import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import '../engine/image_sampler.dart';
import '../engine/qr_exporter.dart';
import '../engine/qr_matrix_service.dart';
import '../models/qr_design_config.dart';
import 'history_store.dart';

@immutable
class HistoryOutputItem {
  const HistoryOutputItem({
    required this.id,
    required this.fileName,
    required this.mimeType,
    required this.summary,
    required this.filePath,
    required this.thumbPath,
  });

  final String id;
  final String fileName;
  final String mimeType;
  final String summary;
  final String filePath;
  final String thumbPath;

  Map<String, dynamic> toJson() => {
    'id': id,
    'fileName': fileName,
    'mimeType': mimeType,
    'summary': summary,
    'filePath': filePath,
    'thumbPath': thumbPath,
  };

  factory HistoryOutputItem.fromJson(Map<String, dynamic> json) => HistoryOutputItem(
    id: (json['id'] as String?) ?? '',
    fileName: (json['fileName'] as String?) ?? 'genqr.png',
    mimeType: (json['mimeType'] as String?) ?? 'image/png',
    summary: (json['summary'] as String?) ?? '',
    filePath: (json['filePath'] as String?) ?? '',
    thumbPath: (json['thumbPath'] as String?) ?? '',
  );
}

@immutable
class HistoryEntry {
  const HistoryEntry({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.isBatch,
    required this.format,
    required this.contentTypeLabel,
    required this.items,
  });

  final String id;
  final String title;
  final DateTime createdAt;
  final bool isBatch;
  final ExportFormat format;
  final String contentTypeLabel;
  final List<HistoryOutputItem> items;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'createdAt': createdAt.toIso8601String(),
    'isBatch': isBatch,
    'format': format.name,
    'contentTypeLabel': contentTypeLabel,
    'items': [for (final it in items) it.toJson()],
  };

  factory HistoryEntry.fromJson(Map<String, dynamic> json) => HistoryEntry(
    id: (json['id'] as String?) ?? '',
    title: (json['title'] as String?) ?? 'GenQR',
    createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? '') ?? DateTime.now(),
    isBatch: (json['isBatch'] as bool?) ?? false,
    format: ExportFormat.values.firstWhere(
      (e) => e.name == json['format'],
      orElse: () => ExportFormat.png,
    ),
    contentTypeLabel: (json['contentTypeLabel'] as String?) ?? 'URL',
    items: [
      for (final raw in (json['items'] as List<dynamic>? ?? const []))
        if (raw is Map<String, dynamic>) HistoryOutputItem.fromJson(raw),
    ],
  );
}

/// Manages persisted single and batched QR exports with lightweight cached
/// thumbnail previews so scrolling remains smooth even with large libraries.
class HistoryService extends ChangeNotifier {
  HistoryService({String? overridePath, bool memoryOnly = false})
    : _store = PlatformHistoryStore(overridePath: overridePath, memoryOnly: memoryOnly);

  static final HistoryService instance = HistoryService();

  final PlatformHistoryStore _store;
  final List<HistoryEntry> _entries = [];
  final Map<String, Uint8List> _thumbCache = {};
  bool _loaded = false;
  Future<void>? _loading;
  int _seq = 0;

  List<HistoryEntry> get entries => List.unmodifiable(_entries);
  bool get isLoaded => _loaded;

  String _nextId() => '${DateTime.now().microsecondsSinceEpoch}_${_seq++}';

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    return _loading ??= _loadInternal();
  }

  Future<void> _loadInternal() async {
    try {
      final raw = await _store.readIndexJson();
      _entries.clear();
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as List<dynamic>;
        for (final row in decoded) {
          if (row is Map<String, dynamic>) {
            _entries.add(HistoryEntry.fromJson(row));
          }
        }
      }
      _entries.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    } catch (_) {
      _entries.clear();
    } finally {
      _loaded = true;
      _loading = null;
      notifyListeners();
    }
  }

  Future<void> _saveIndex() async {
    final json = jsonEncode([for (final e in _entries) e.toJson()]);
    await _store.writeIndexJson(json);
  }

  Future<Uint8List> _makeThumb({
    required QrDesignConfig config,
    required QrMatrix matrix,
    QrSourceImage? image,
    QrSourceImage? bgImage,
    QrSourceImage? outlineImage,
    QrSourceImage? aboveImage,
    QrSourceImage? aboveImage2,
    QrSourceImage? beneathImage,
    QrSourceImage? beneathImage2,
  }) =>
      QrExporter.renderPng(
        config: config,
        matrix: matrix,
        image: image,
        bgImage: bgImage,
        outlineImage: outlineImage,
        aboveImage: aboveImage,
        aboveImage2: aboveImage2,
        beneathImage: beneathImage,
        beneathImage2: beneathImage2,
        size: 180,
      );

  /// Records a single saved QR code in history.
  Future<HistoryEntry> recordSingle({
    required String title,
    required QrExportFile file,
    required QrDesignConfig config,
    required QrMatrix matrix,
    QrSourceImage? image,
    QrSourceImage? bgImage,
    QrSourceImage? outlineImage,
    QrSourceImage? aboveImage,
    QrSourceImage? aboveImage2,
    QrSourceImage? beneathImage,
    QrSourceImage? beneathImage2,
  }) async {
    await ensureLoaded();
    final id = _nextId();
    final thumbBytes = await _makeThumb(
      config: config,
      matrix: matrix,
      image: image,
      bgImage: bgImage,
      outlineImage: outlineImage,
      aboveImage: aboveImage,
      aboveImage2: aboveImage2,
      beneathImage: beneathImage,
      beneathImage2: beneathImage2,
    );
    final filePath = await _store.writeBlob('${id}_${file.fileName}', file.bytes);
    final thumbPath = await _store.writeBlob('${id}_thumb.png', thumbBytes);
    _cacheThumb(thumbPath, thumbBytes);

    final entry = HistoryEntry(
      id: id,
      title: title,
      createdAt: DateTime.now(),
      isBatch: false,
      format: config.exportFormat,
      contentTypeLabel: config.content.type.label,
      items: [
        HistoryOutputItem(
          id: '${id}_0',
          fileName: file.fileName,
          mimeType: file.mimeType,
          summary: config.content.displaySummary,
          filePath: filePath,
          thumbPath: thumbPath,
        ),
      ],
    );
    _entries.insert(0, entry);
    await _saveIndex();
    notifyListeners();
    return entry;
  }

  /// Records a whole Bulk QR generation as ONE batched entry in history.
  Future<HistoryEntry> recordBatch({
    required String batchName,
    required ExportFormat format,
    required String contentTypeLabel,
    required List<({QrExportFile file, QrDesignConfig config, QrMatrix matrix})> items,
    QrSourceImage? image,
    QrSourceImage? bgImage,
  }) async {
    await ensureLoaded();
    final batchId = _nextId();
    final outItems = <HistoryOutputItem>[];

    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      final itemId = '${batchId}_$i';
      final thumbBytes = await _makeThumb(
        config: item.config,
        matrix: item.matrix,
        image: image,
        bgImage: bgImage,
      );
      final filePath = await _store.writeBlob('${itemId}_${item.file.fileName}', item.file.bytes);
      final thumbPath = await _store.writeBlob('${itemId}_thumb.png', thumbBytes);
      _cacheThumb(thumbPath, thumbBytes);
      outItems.add(
        HistoryOutputItem(
          id: itemId,
          fileName: item.file.fileName,
          mimeType: item.file.mimeType,
          summary: item.config.content.displaySummary,
          filePath: filePath,
          thumbPath: thumbPath,
        ),
      );
    }

    final entry = HistoryEntry(
      id: batchId,
      title: batchName,
      createdAt: DateTime.now(),
      isBatch: true,
      format: format,
      contentTypeLabel: contentTypeLabel,
      items: outItems,
    );
    _entries.insert(0, entry);
    await _saveIndex();
    notifyListeners();
    return entry;
  }

  void _cacheThumb(String path, Uint8List bytes) {
    if (_thumbCache.length > 96) {
      _thumbCache.remove(_thumbCache.keys.first);
    }
    _thumbCache[path] = bytes;
  }

  /// Reads a lightweight thumbnail from cache or disk.
  Future<Uint8List?> loadThumb(HistoryOutputItem item) async {
    final hit = _thumbCache[item.thumbPath];
    if (hit != null) return hit;
    final bytes = await _store.readBlob(item.thumbPath);
    if (bytes != null) _cacheThumb(item.thumbPath, bytes);
    return bytes;
  }

  /// Re-saves or shares an entry (single file or full batch).
  Future<String> saveEntry(HistoryEntry entry, {ui.Rect? shareOrigin}) async {
    final files = <QrExportFile>[];
    for (final it in entry.items) {
      final bytes = await _store.readBlob(it.filePath);
      if (bytes != null) {
        files.add(QrExportFile(bytes: bytes, fileName: it.fileName, mimeType: it.mimeType));
      }
    }
    if (files.isEmpty) return 'Export files could not be read.';
    if (files.length == 1) {
      return QrExporter.saveOrShare(files.first, shareOrigin: shareOrigin);
    }
    return QrExporter.saveOrShareMultiple(files, shareOrigin: shareOrigin);
  }

  /// Re-saves or shares a single item inside a batch entry.
  Future<String> saveBatchItem(HistoryOutputItem item, {ui.Rect? shareOrigin}) async {
    final bytes = await _store.readBlob(item.filePath);
    if (bytes == null) return 'File could not be read.';
    return QrExporter.saveOrShare(
      QrExportFile(bytes: bytes, fileName: item.fileName, mimeType: item.mimeType),
      shareOrigin: shareOrigin,
    );
  }

  Future<void> deleteEntry(String id) => deleteEntries({id});

  Future<void> deleteEntries(Set<String> ids) async {
    if (ids.isEmpty) return;
    await ensureLoaded();
    final removed = _entries.where((e) => ids.contains(e.id)).toList();
    _entries.removeWhere((e) => ids.contains(e.id));
    await _saveIndex();
    notifyListeners();
    for (final e in removed) {
      for (final it in e.items) {
        _thumbCache.remove(it.thumbPath);
        await _store.deleteBlob(it.filePath);
        await _store.deleteBlob(it.thumbPath);
      }
    }
  }

  Future<void> deleteAll() async {
    await ensureLoaded();
    _entries.clear();
    _thumbCache.clear();
    await _store.clearAll();
    notifyListeners();
  }
}
