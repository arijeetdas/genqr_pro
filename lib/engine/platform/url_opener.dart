/// Opens an external URL in the browser when supported.
library;

export 'url_opener_io.dart' if (dart.library.js_interop) 'url_opener_web.dart';
