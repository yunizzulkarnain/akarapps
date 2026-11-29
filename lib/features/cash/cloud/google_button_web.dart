import 'package:flutter/widgets.dart';
import 'package:google_sign_in_web/web_only.dart' as web;

/// Google's own sign-in button (required by Google on the web).
/// A successful sign-in arrives on GoogleSignIn.instance.authenticationEvents.
Widget googleWebButton() => web.renderButton();
