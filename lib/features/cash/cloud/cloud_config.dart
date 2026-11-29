/// Where AkarCash syncs to. These are not secrets (they are visible in any
/// app that uses them); the real protection is Google sign-in + the
/// ALLOWED_EMAILS list on the Worker, and the notes password.
class CloudConfig {
  /// The Cloudflare Worker (cloud/akarcash/worker.js).
  /// Empty = cloud sync not set up yet.
  static const workerUrl = 'https://akarcash-api.xntr.workers.dev';

  /// Google Cloud "Web application" OAuth client ID. Android sign-in uses it
  /// as serverClientId so Google's token is meant for our Worker.
  static const googleWebClientId =
      '366380146576-m648ukb9aq1evvhldcug0dllbnb9uuo0.apps.googleusercontent.com';

  static bool get ready => workerUrl.isNotEmpty && googleWebClientId.isNotEmpty;
}
