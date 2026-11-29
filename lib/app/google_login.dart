import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../features/cash/cloud/cloud_config.dart';

/// Google sign-in may be set up only once per app, but several modules
/// (AkarCash, AkarKeluarga) use it. Each calls [ensure] first.
class GoogleLogin {
  static Future<void>? _ready;

  static Future<void> ensure() => _ready ??= GoogleSignIn.instance.initialize(
    // Web: the page itself is the Web client. Android: ask Google for a
    // token meant for the Web client (our Workers check that).
    clientId: kIsWeb ? CloudConfig.googleWebClientId : null,
    serverClientId: kIsWeb ? null : CloudConfig.googleWebClientId,
  );
}
