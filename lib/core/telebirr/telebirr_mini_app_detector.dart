import 'telebirr_mini_app_detector_stub.dart'
    if (dart.library.html) 'telebirr_mini_app_detector_web.dart';
import 'telebirr_payment_result.dart';

export 'telebirr_payment_result.dart';

/// Telebirr Mini App detection and bridge access for Flutter Web.
///
/// This class is **Web-only**. On Android/iOS it always returns safe no-op values.
///
/// Usage (never import the _web or _stub files directly):
/// ```dart
/// import 'package:helloequb/core/telebirr/telebirr_mini_app_detector.dart';
///
/// final detector = createTelebirrMiniAppDetector();
/// if (detector.isTelebirrMiniApp()) {
///   final token = await detector.getMiniAppToken();
/// }
/// ```
abstract class TelebirrMiniAppDetector {
  /// Returns true only when running inside the Telebirr Mini App WebView on web.
  bool isTelebirrMiniApp();

  /// Returns a snapshot of detected bridge objects for diagnostics.
  Map<String, dynamic> getBridgeSnapshot();

  /// Requests a mini-app auth token from the Telebirr bridge.
  ///
  /// Returns null if not inside Telebirr or if the bridge call fails.
  Future<String?> getMiniAppToken({String? appId});

  /// Starts a Telebirr in-app payment using the native bridge (web only).
  ///
  /// [rawRequest] is typically the `raw_request` string returned by your backend
  /// (the long base64/URL-encoded string containing appid, sign, etc.).
  ///
  /// [onResult] is invoked at most once, when the native Telebirr pay sheet
  /// reports back (the user tapped OK / closed the result screen). Check
  /// [TelebirrPaymentResult.shouldNavigate] to decide what to do next.
  ///
  /// Returns as soon as the native pay sheet has been requested, with
  /// `{ 'success': bool, ... }` describing whether the bridge accepted the
  /// call — NOT whether the payment itself succeeded.
  Future<Map<String, dynamic>> startTelebirrPayment(
    dynamic rawRequest, {
    void Function(TelebirrPaymentResult result)? onResult,
  });

  /// Optional: returns the detected consumerapp object reference (for advanced use).
  dynamic get consumerappBridge;

  /// Optional: returns the detected xm bridge reference.
  dynamic get xmBridge;
}

TelebirrMiniAppDetector createTelebirrMiniAppDetector() =>
    createTelebirrMiniAppDetectorImpl();
