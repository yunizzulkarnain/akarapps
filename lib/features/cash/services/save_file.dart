/// Saves bytes as a download in the browser (web only). On the phone,
/// receipts open in another app instead (see the entry screen).
library;

export 'save_file_stub.dart' if (dart.library.js_interop) 'save_file_web.dart';
