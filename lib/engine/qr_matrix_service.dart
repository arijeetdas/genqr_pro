import 'dart:typed_data';

import 'package:qr/qr.dart';

/// Error-correction levels in the order users expect (L, M, Q, H).
enum QrEcc {
  low('L', '7%', QrErrorCorrectLevel.low),
  medium('M', '15%', QrErrorCorrectLevel.medium),
  quartile('Q', '25%', QrErrorCorrectLevel.quartile),
  high('H', '30%', QrErrorCorrectLevel.high);

  const QrEcc(this.letter, this.recovery, this.level);

  final String letter;
  final String recovery;
  final QrErrorCorrectLevel level;
}

/// The functional role of every module in the symbol.
enum QrZone {
  data,
  finder,
  separator,
  timing,
  alignment,
  format,
  version;

  /// Modules that must stay crisp and high-contrast for scanners.
  bool get isProtected => this != QrZone.data;
}

/// Thrown when content cannot be encoded.
class QrEncodeException implements Exception {
  const QrEncodeException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// An immutable boolean QR matrix with a zone map for every module.
class QrMatrix {
  QrMatrix._({
    required this.data,
    required this.ecc,
    required this.version,
    required this.size,
    required this._dark,
    required this._zones,
    required this.alignmentCenters,
  });

  final String data;
  final QrEcc ecc;
  final int version;
  final int size;
  final Uint8List _dark;
  final Uint8List _zones;

  /// Centres (row, col) of every alignment pattern actually placed.
  final List<(int, int)> alignmentCenters;

  /// Top-left (row, col) of the three finder patterns: TL, TR, BL.
  List<(int, int)> get finderOrigins => [(0, 0), (0, size - 7), (size - 7, 0)];

  bool isDark(int row, int col) {
    if (row < 0 || col < 0 || row >= size || col >= size) return false;
    return _dark[row * size + col] == 1;
  }

  QrZone zone(int row, int col) => QrZone.values[_zones[row * size + col]];

  bool isFinder(int row, int col) {
    if (row < 0 || col < 0 || row >= size || col >= size) return false;
    return _zones[row * size + col] == QrZone.finder.index;
  }

  bool isProtected(int row, int col) =>
      _zones[row * size + col] != QrZone.data.index;

  int get darkCount => _dark.fold(0, (a, b) => a + b);
}

/// Wraps the pure-Dart `qr` package and annotates the raw matrix.
abstract final class QrMatrixService {
  static QrMatrix encode(String data, QrEcc ecc) {
    if (data.isEmpty) {
      throw const QrEncodeException('Nothing to encode yet.');
    }
    return _buildFromPayload(
      payload: QrPayload.fromString(data),
      label: data,
      ecc: ecc,
    );
  }

  /// Encodes exact unmodified binary bytes (plus optional ECI designator) so
  /// encrypted or non-UTF-8 payloads are preserved bit-for-bit.
  static QrMatrix encodeBytes(
    Uint8List bytes,
    QrEcc ecc, {
    int? eci,
    String? label,
  }) {
    if (bytes.isEmpty) {
      throw const QrEncodeException('Nothing to encode yet.');
    }
    final payload = QrPayload();
    if (eci != null && eci >= 0 && eci <= 999999) {
      payload.addECI(QrEciValue(eci));
    }
    payload.addTypedData(bytes);
    return _buildFromPayload(
      payload: payload,
      label: label ?? '<${bytes.length} raw bytes>',
      ecc: ecc,
    );
  }

  static QrMatrix _buildFromPayload({
    required QrPayload payload,
    required String label,
    required QrEcc ecc,
  }) {
    final QrCode code;
    try {
      code = QrCode(
        payload: payload,
        errorCorrectLevel: ecc.level,
      );
    } on InputTooLongException {
      throw QrEncodeException(
        'Too much data for a QR code at ECC ${ecc.letter}. '
        'Shorten the content or lower error correction.',
      );
    }
    final image = QrImage(code);
    final size = image.moduleCount;
    final version = (size - 17) ~/ 4;

    final dark = Uint8List(size * size);
    for (var r = 0; r < size; r++) {
      for (var c = 0; c < size; c++) {
        if (image.isDark(r, c)) dark[r * size + c] = 1;
      }
    }

    final zones = Uint8List(size * size); // 0 == QrZone.data
    void mark(int r, int c, QrZone z) {
      if (r < 0 || c < 0 || r >= size || c >= size) return;
      zones[r * size + c] = z.index;
    }

    // Version information (v7+): two 6x3 blocks.
    if (version >= 7) {
      for (var i = 0; i < 6; i++) {
        for (var j = 0; j < 3; j++) {
          mark(i, size - 11 + j, QrZone.version);
          mark(size - 11 + j, i, QrZone.version);
        }
      }
    }

    // Format information around the finders (+ the fixed dark module).
    for (var i = 0; i <= 8; i++) {
      mark(8, i, QrZone.format);
      mark(i, 8, QrZone.format);
    }
    for (var i = 0; i < 8; i++) {
      mark(8, size - 1 - i, QrZone.format);
      mark(size - 1 - i, 8, QrZone.format);
    }

    // Timing patterns.
    for (var i = 8; i < size - 8; i++) {
      mark(6, i, QrZone.timing);
      mark(i, 6, QrZone.timing);
    }

    // Alignment patterns.
    final positions = alignmentPositions(version);
    final centers = <(int, int)>[];
    for (final r in positions) {
      for (final c in positions) {
        final overlapsFinder =
            (r < 9 && c < 9) || (r < 9 && c > size - 10) || (r > size - 10 && c < 9);
        if (overlapsFinder) continue;
        centers.add((r, c));
        for (var dr = -2; dr <= 2; dr++) {
          for (var dc = -2; dc <= 2; dc++) {
            mark(r + dr, c + dc, QrZone.alignment);
          }
        }
      }
    }

    // Separators then finders (finders win).
    for (final (r0, c0) in [(0, 0), (0, size - 7), (size - 7, 0)]) {
      for (var i = -1; i <= 7; i++) {
        for (var j = -1; j <= 7; j++) {
          final inFinder = i >= 0 && i < 7 && j >= 0 && j < 7;
          mark(r0 + i, c0 + j, inFinder ? QrZone.finder : QrZone.separator);
        }
      }
    }

    return QrMatrix._(
      data: label,
      ecc: ecc,
      version: version,
      size: size,
      dark: dark,
      zones: zones,
      alignmentCenters: centers,
    );
  }

  /// Alignment-pattern row/column coordinates for a QR [version] (1..40).
  static List<int> alignmentPositions(int version) {
    if (version <= 1) return const [];
    final size = version * 4 + 17;
    final count = version ~/ 7 + 2;
    final step = version == 32
        ? 26
        : ((version * 4 + count * 2 + 1) ~/ (count * 2 - 2)) * 2;
    final result = List<int>.filled(count, 6);
    var pos = size - 7;
    for (var i = count - 1; i >= 1; i--) {
      result[i] = pos;
      pos -= step;
    }
    return result;
  }
}
