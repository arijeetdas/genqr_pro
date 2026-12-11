/// Platform file output: browser download on the web, save + share sheet on
/// Android / iOS (and plain save on desktop).
library;

export 'file_saver_io.dart' if (dart.library.js_interop) 'file_saver_web.dart';
