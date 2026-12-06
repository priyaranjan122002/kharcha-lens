import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../parsers/hashing.dart';
import '../data/repositories/transaction_repository.dart';

/// Offline-first Biometric & 4-digit PIN app lock service for KharchaLens.
///
/// Attempts native biometric authentication via
/// `MethodChannel('com.kharchalens/biometrics')` on Android/iOS, and gracefully
/// falls back to the offline 4-digit PIN stored in `app_settings` via
/// [TransactionRepository].
class AppLockService {
  static const String channelName = 'com.kharchalens/biometrics';
  static const String enabledSettingKey = 'app_lock_enabled';
  static const String pinSettingKey = 'app_lock_pin';

  static final RegExp _pinRegex = RegExp(r'^\d{4}$');

  final TransactionRepository _repository;
  final MethodChannel _channel;

  AppLockService(
    this._repository, {
    MethodChannel? channel,
  }) : _channel = channel ?? const MethodChannel(channelName);

  /// Returns `true` if [pin] is a valid 4-digit numeric PIN.
  static bool isValidPin(String pin) => _pinRegex.hasMatch(pin);

  /// Whether app lock is currently enabled in `app_settings`.
  bool isAppLockEnabled() {
    try {
      return _repository.getSetting(enabledSettingKey) == 'true';
    } catch (_) {
      return false;
    }
  }

  /// Persists the app lock enabled flag in `app_settings`.
  void setAppLockEnabled(bool enabled) {
    _repository.setSetting(enabledSettingKey, enabled.toString());
  }

  static bool _isSaltedHash(String value) {
    final parts = value.split(':');
    return parts.length == 2 &&
        parts[0].isNotEmpty &&
        parts[1].length == 64;
  }

  /// Returns a masked indicator (`'••••'`) when a PIN is configured, or `null`
  /// if none is configured. Never exposes the plaintext PIN.
  String? getPin() {
    return hasPin() ? '••••' : null;
  }

  /// Returns `true` when a valid hashed (or legacy 4-digit) PIN is stored.
  bool hasPin() {
    try {
      final raw = _repository.getSetting(pinSettingKey);
      if (raw == null || raw.isEmpty) return false;
      return _isSaltedHash(raw) || isValidPin(raw);
    } catch (_) {
      return false;
    }
  }

  /// Validates and persists a salted SHA-256 hash of the 4-digit [pin] in
  /// `app_settings`.
  void setPin(String pin) {
    if (!isValidPin(pin)) {
      throw ArgumentError.value(pin, 'pin', 'PIN must be exactly 4 digits.');
    }
    _repository.setSetting(pinSettingKey, hashSecretWithSalt(pin));
  }

  /// Clears any stored PIN from `app_settings`.
  void clearPin() {
    _repository.setSetting(pinSettingKey, '');
  }

  /// Verifies [input] against the stored salted PIN hash (or migrates a legacy
  /// plaintext PIN on successful match).
  bool verifyPin(String input) {
    if (!isValidPin(input)) return false;
    try {
      final stored = _repository.getSetting(pinSettingKey);
      if (stored == null || stored.isEmpty) return false;
      if (_isSaltedHash(stored)) {
        return verifySaltedSecret(input, stored);
      }
      if (isValidPin(stored) && constantTimeEquals(input, stored)) {
        // Migrate legacy plaintext PIN to salted hash.
        setPin(input);
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  bool get _supportsBiometricsPlatform {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }

  /// Checks whether device biometrics are available via [channelName].
  /// Gracefully returns `false` on unsupported platforms or missing plugins.
  Future<bool> isBiometricAvailable() async {
    if (!_supportsBiometricsPlatform) return false;
    try {
      final result = await _channel.invokeMethod<bool>('isBiometricAvailable');
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Prompts native biometric authentication via [channelName].
  /// Returns `true` on success, or `false` on failure / unavailable / fallback.
  Future<bool> authenticateWithBiometrics({
    String reason = 'Unlock KharchaLens',
  }) async {
    if (!_supportsBiometricsPlatform) return false;
    try {
      final result = await _channel.invokeMethod<bool>(
        'authenticate',
        <String, dynamic>{'reason': reason},
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }
}
