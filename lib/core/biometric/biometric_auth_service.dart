import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

/// The login replayed after a successful fingerprint or face check.
class BiometricCredentials {
  const BiometricCredentials({
    required this.userId,
    required this.identifier,
    required this.pin,
  });

  final String userId;

  /// Phone number or email.
  final String identifier;
  final String pin;
}

/// Opt-in biometric login for the Android and iOS apps.
///
/// Credentials are kept only in the Keystore/Keychain. Unlike
/// `SecureStorageHelper`, there is deliberately no plain-storage fallback.
class BiometricAuthService {
  BiometricAuthService._();

  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
  );
  static final _auth = LocalAuthentication();

  static const _userIdKey = 'biometric_user_id';
  static const _identifierKey = 'biometric_identifier';
  static const _pinKey = 'biometric_pin';

  static bool get _isMobileApp =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Whether this device has a fingerprint or face enrolled.
  static Future<bool> isAvailable() async {
    if (!_isMobileApp) return false;
    try {
      return (await _auth.getAvailableBiometrics()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  static Future<BiometricCredentials?> credentials() async {
    if (!_isMobileApp) return null;
    try {
      final userId = await _storage.read(key: _userIdKey);
      final identifier = await _storage.read(key: _identifierKey);
      final pin = await _storage.read(key: _pinKey);
      if (userId == null || identifier == null || pin == null) return null;
      return BiometricCredentials(
          userId: userId, identifier: identifier, pin: pin);
    } catch (_) {
      return null;
    }
  }

  static Future<bool> isEnabled() async => await credentials() != null;

  static Future<void> save(BiometricCredentials value) async {
    await _storage.write(key: _userIdKey, value: value.userId);
    await _storage.write(key: _identifierKey, value: value.identifier);
    await _storage.write(key: _pinKey, value: value.pin);
  }

  static Future<void> disable() async {
    if (!_isMobileApp) return;
    try {
      await _storage.delete(key: _userIdKey);
      await _storage.delete(key: _identifierKey);
      await _storage.delete(key: _pinKey);
    } catch (_) {}
  }

  /// Shows the system prompt. False if cancelled, locked out or unavailable.
  static Future<bool> authenticate(String reason) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
        ),
      );
    } catch (_) {
      return false;
    }
  }

  /// Call after a PIN login: keeps the stored PIN current, and switches
  /// biometric login off if a different account signed in.
  static Future<void> onPinLogin(BiometricCredentials login) async {
    try {
      final stored = await credentials();
      if (stored == null) return;
      if (stored.userId == login.userId) {
        await save(login);
      } else {
        await disable();
      }
    } catch (_) {
      await disable();
    }
  }
}
