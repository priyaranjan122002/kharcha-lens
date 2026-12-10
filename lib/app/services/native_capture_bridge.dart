import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'ingestion_service.dart';

/// Raw SMS or push-notification payload delivered by KharchaLens's Android
/// capture funnel.
class CapturedMessage {
  final String body;
  final String sender;
  final int timestampMs;
  final String source;
  final String? packageName;

  const CapturedMessage({
    required this.body,
    required this.sender,
    required this.timestampMs,
    this.source = 'sms',
    this.packageName,
  });

  factory CapturedMessage.fromMap(Map<Object?, Object?> raw) {
    final body = (raw['body'] ?? '').toString();
    final sender = (raw['sender'] ?? '').toString();
    final tsRaw = raw['timestampMs'];
    final timestampMs = tsRaw is int
        ? tsRaw
        : int.tryParse(tsRaw?.toString() ?? '') ??
            DateTime.now().millisecondsSinceEpoch;
    final source = (raw['source'] ?? 'sms').toString();
    final pkg = raw['packageName']?.toString();

    return CapturedMessage(
      body: body,
      sender: sender,
      timestampMs: timestampMs,
      source: source,
      packageName: (pkg != null && pkg.isNotEmpty) ? pkg : null,
    );
  }

  /// Converts this captured message into the record tuple accepted by
  /// [IngestionService.ingestBatch].
  ({String body, String sender, int timestampMs}) toBatchItem() => (
        body: body,
        sender: sender,
        timestampMs: timestampMs,
      );
}

/// Clean wrapper around Android `MethodChannel('com.kharchalens/capture')`,
/// `EventChannel('com.kharchalens/capture_events')`, and
/// `MethodChannel('com.kharchalens/biometrics')`.
///
/// Gracefully no-ops and returns `false`, `[]`, or an empty stream on Web,
/// Desktop, and unit tests where Android platform channels are unavailable.
class NativeCaptureBridge {
  static const String captureChannelName = 'com.kharchalens/capture';
  static const String captureEventsChannelName =
      'com.kharchalens/capture_events';
  static const String biometricsChannelName = 'com.kharchalens/biometrics';

  static const MethodChannel _defaultCaptureChannel =
      MethodChannel(captureChannelName);
  static const EventChannel _defaultEventsChannel =
      EventChannel(captureEventsChannelName);
  static const MethodChannel _defaultBiometricsChannel =
      MethodChannel(biometricsChannelName);

  final MethodChannel _captureChannel;
  final EventChannel _eventsChannel;
  final MethodChannel _biometricsChannel;

  NativeCaptureBridge({
    MethodChannel? captureChannel,
    EventChannel? eventsChannel,
    MethodChannel? biometricsChannel,
  })  : _captureChannel = captureChannel ?? _defaultCaptureChannel,
        _eventsChannel = eventsChannel ?? _defaultEventsChannel,
        _biometricsChannel = biometricsChannel ?? _defaultBiometricsChannel;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Returns `true` if Android Notification Listener access is enabled for
  /// KharchaLens. Returns `false` on non-Android platforms.
  Future<bool> isNotificationAccessEnabled() async {
    return _invokeBool(_captureChannel, 'isNotificationAccessEnabled');
  }

  /// Opens Android's Notification Listener settings screen.
  Future<bool> openNotificationAccessSettings() async {
    return _invokeBool(_captureChannel, 'openNotificationAccessSettings');
  }

  /// Returns `true` if `READ_SMS` / `RECEIVE_SMS` permissions are granted.
  Future<bool> hasSmsPermission() async {
    return _invokeBool(_captureChannel, 'hasSmsPermission');
  }

  /// Prompts the user for `READ_SMS` and `RECEIVE_SMS` permissions.
  Future<bool> requestSmsPermission() async {
    return _invokeBool(_captureChannel, 'requestSmsPermission');
  }

  /// Returns `true` if `READ_CONTACTS` permission is granted.
  Future<bool> hasContactsPermission() async {
    return _invokeBool(_captureChannel, 'hasContactsPermission');
  }

  /// Prompts the user for `READ_CONTACTS` permission.
  Future<bool> requestContactsPermission() async {
    return _invokeBool(_captureChannel, 'requestContactsPermission');
  }

  /// Reads SMS inbox messages on Android (optionally filtered by [sinceMs]).
  ///
  /// Returns `[]` on Web, Desktop, or if permission is denied.
  Future<List<CapturedMessage>> readSmsBacklog({int? sinceMs}) async {
    if (!_isAndroid) return const [];
    try {
      final args = sinceMs != null ? <String, Object?>{'sinceMs': sinceMs} : null;
      final raw = await _captureChannel.invokeMethod<List<Object?>>(
        'readSmsBacklog',
        args,
      );
      if (raw == null || raw.isEmpty) return const [];

      final messages = <CapturedMessage>[];
      for (final item in raw) {
        if (item is Map<Object?, Object?>) {
          final msg = CapturedMessage.fromMap(item);
          if (msg.body.trim().isNotEmpty) {
            messages.add(msg);
          }
        }
      }
      return messages;
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    } catch (_) {
      return const [];
    }
  }

  /// Reads the SMS backlog via [readSmsBacklog] and feeds it into
  /// [IngestionService.ingestBatch].
  Future<BatchIngestionReport> reparseSmsBacklog(
    IngestionService ingestionService, {
    int? sinceMs,
  }) async {
    final messages = await readSmsBacklog(sinceMs: sinceMs);
    if (messages.isEmpty) {
      return const BatchIngestionReport();
    }
    final batch = messages.map((m) => m.toBatchItem()).toList();
    return ingestionService.ingestBatch(batch);
  }

  /// Live stream of financial app notifications forwarded by Android's
  /// `KharchaNotificationListener`. Emits nothing on Web & Desktop.
  Stream<CapturedMessage> get captureEvents {
    if (!_isAndroid) {
      return const Stream<CapturedMessage>.empty();
    }
    return _eventsChannel
        .receiveBroadcastStream()
        .where((event) => event is Map<Object?, Object?>)
        .map((event) => CapturedMessage.fromMap(event as Map<Object?, Object?>))
        .where((msg) => msg.body.trim().isNotEmpty)
        .handleError((Object _) {});
  }

  /// Opens [url] in the user's default browser.
  ///
  /// Used for the privacy policy and licence pages, so the app never needs an
  /// in-app webview or the INTERNET permission. Returns `false` on Web,
  /// Desktop, or when the platform refuses the intent.
  Future<bool> openExternalUrl(String url) async {
    if (!_isAndroid) return false;
    try {
      final res = await _captureChannel.invokeMethod<bool>(
        'openExternalUrl',
        <String, Object?>{'url': url},
      );
      return res ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Returns `true` if device biometrics or keyguard lock is available.
  Future<bool> isBiometricAvailable() async {
    return _invokeBool(_biometricsChannel, 'isBiometricAvailable');
  }

  /// Prompts the user for biometric / device credential authentication.
  Future<bool> authenticate({
    String reason = 'Verify your identity to access KharchaLens',
  }) async {
    return _invokeBool(
      _biometricsChannel,
      'authenticate',
      arguments: <String, Object?>{'reason': reason},
    );
  }

  Future<bool> _invokeBool(
    MethodChannel channel,
    String method, {
    Object? arguments,
  }) async {
    if (!_isAndroid) return false;
    try {
      final res = await channel.invokeMethod<bool>(method, arguments);
      return res ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }
}
