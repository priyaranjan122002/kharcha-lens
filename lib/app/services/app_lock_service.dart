import 'dart:math' as math;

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
  static const String failedAttemptsSettingKey = 'app_lock_failed_attempts';
  static const String lockoutUntilMsSettingKey = 'app_lock_lockout_until_ms';
  static const int maxFailedAttemptsBeforeLockout = 5;
  static const int maxLockoutSeconds = 900;

  static final RegExp _pinRegex = RegExp(r'^\d{4}$');

  final TransactionRepository _repository;
  final MethodChannel _channel;
  final int Function() _nowMs;

  AppLockService(
    this._repository, {
    MethodChannel? channel,
    int Function()? nowMs,
  })  : _channel = channel ?? const MethodChannel(channelName),
        _nowMs = nowMs ?? _defaultNowMs;

  static int _defaultNowMs() => DateTime.now().millisecondsSinceEpoch;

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
    if (parts.length != 2 || parts[0].isEmpty) return false;
    return parts[1].length == 64 || parts[1].startsWith('pbkdf2\$');
  }

  /// Number of consecutive failed PIN attempts since the last success or clear.
  int get failedAttempts {
    try {
      final raw = _repository.getSetting(failedAttemptsSettingKey);
      return int.tryParse(raw ?? '') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// Remaining PIN lockout cooldown in seconds (`0` when not locked out).
  int get remainingLockoutSeconds {
    try {
      final raw = _repository.getSetting(lockoutUntilMsSettingKey);
      final untilMs = int.tryParse(raw ?? '');
      if (untilMs == null) return 0;
      final remainingMs = untilMs - _nowMs();
      if (remainingMs <= 0) return 0;
      return (remainingMs / 1000).ceil();
    } catch (_) {
      return 0;
    }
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

  /// Validates and persists a salted PBKDF2-HMAC-SHA256 hash of the 4-digit
  /// [pin] in `app_settings`.
  void setPin(String pin) {
    if (!isValidPin(pin)) {
      throw ArgumentError.value(pin, 'pin', 'PIN must be exactly 4 digits.');
    }
    final salt = generateSaltHex();
    final hash = hashSecretWithSalt(pin, salt);
    _repository.setSetting(pinSettingKey, '$salt:$hash');
  }

  /// Clears any stored PIN and resets failed-attempt lockout state.
  void clearPin() {
    _repository.setSetting(pinSettingKey, '');
    _resetFailedAttempts();
  }

  void _resetFailedAttempts() {
    _repository.setSetting(failedAttemptsSettingKey, '0');
    _repository.setSetting(lockoutUntilMsSettingKey, '');
  }

  void _recordFailedAttempt() {
    final nextAttempts = failedAttempts + 1;
    _repository.setSetting(failedAttemptsSettingKey, nextAttempts.toString());
    if (nextAttempts >= maxFailedAttemptsBeforeLockout) {
      final shift = math.min(nextAttempts - maxFailedAttemptsBeforeLockout, 5);
      final lockoutSeconds = math.min(30 * (1 << shift), maxLockoutSeconds);
      final untilMs = _nowMs() + (lockoutSeconds * 1000);
      _repository.setSetting(lockoutUntilMsSettingKey, untilMs.toString());
    }
  }

  /// Verifies [input] against the stored salted PIN hash (or migrates a legacy
  /// plaintext PIN on successful match), enforcing exponential lockout after 5
  /// failed attempts.
  bool verifyPin(String input) {
    if (remainingLockoutSeconds > 0 || !isValidPin(input)) return false;
    try {
      final stored = _repository.getSetting(pinSettingKey);
      if (stored == null || stored.isEmpty) return false;
      if (_isSaltedHash(stored)) {
        final parts = stored.split(':');
        final matched = verifySecretWithSalt(input, parts[0], parts[1]);
        if (matched) {
          _resetFailedAttempts();
        } else {
          _recordFailedAttempt();
        }
        return matched;
      }
      if (isValidPin(stored) && constantTimeEquals(input, stored)) {
        setPin(input);
        _resetFailedAttempts();
        return true;
      }
      _recordFailedAttempt();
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
