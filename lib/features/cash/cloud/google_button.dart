/// The Google sign-in button for the web. On Android it is not used
/// (sign-in there is a normal button that opens Google's sheet).
/// The web version is only compiled for the web (conditional import).
library;

export 'google_button_stub.dart'
    if (dart.library.js_interop) 'google_button_web.dart';
