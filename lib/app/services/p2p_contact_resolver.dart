import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Callback signature for resolving a normalized 10-digit Indian phone number
/// to a contact display name.
typedef ContactLookupFn = Future<String?> Function(String phoneNumber);

/// Detects phone-number UPI VPAs (e.g. `9876543210@paytm`, `919876543210@ybl`,
/// `UPI-9876543210@okaxis`) and bare phone numbers, and resolves them to
/// human-readable contact names via an offline contact map or the Android
/// `com.kharchalens/capture` (`resolveContact`) method channel.
class P2pContactResolver {
  static const String channelName = 'com.kharchalens/capture';
  static const MethodChannel _defaultChannel = MethodChannel(channelName);

  // Matches UPI-9876543210@okaxis, 919876543210@ybl, +919876543210@paytm, etc.
  static final RegExp _phoneVpaRe = RegExp(
    r'^(?:UPI[-/\s]*)?(?:\+?91[-/\s]?|0)?([6-9]\d{9})@[a-z0-9._-]+$',
    caseSensitive: false,
  );

  // Matches bare 10-digit Indian mobile numbers with optional +91 / 91 / 0 prefix.
  static final RegExp _barePhoneRe = RegExp(
    r'^(?:\+?91[-\s]?|0)?([6-9]\d{9})$',
  );

  final Map<String, String> _offlineMap = <String, String>{};
  final Map<String, String?> _cache = <String, String?>{};
  final ContactLookupFn? _nativeLookup;
  final MethodChannel _channel;
  final bool useMethodChannel;

  P2pContactResolver({
    Map<String, String> offlineContacts = const {},
    ContactLookupFn? nativeLookup,
    MethodChannel? channel,
    this.useMethodChannel = true,
  })  : _nativeLookup = nativeLookup,
        _channel = channel ?? _defaultChannel {
    seedContacts(offlineContacts);
  }

  /// Extracts a normalized 10-digit Indian mobile number from [input] if it
  /// represents a phone-number VPA or a bare phone number; returns `null`
  /// otherwise.
  static String? extractPhoneFromVpa(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return null;

    final vpaMatch = _phoneVpaRe.firstMatch(trimmed);
    if (vpaMatch != null) {
      return vpaMatch.group(1);
    }

    final bareMatch = _barePhoneRe.firstMatch(trimmed);
    if (bareMatch != null) {
      return bareMatch.group(1);
    }

    return null;
  }

  /// Returns `true` if [input] is a phone-number VPA or bare phone number.
  static bool isPhoneVpa(String input) => extractPhoneFromVpa(input) != null;

  /// Normalizes an arbitrary phone string (e.g. `"+91 98765-43210"`,
  /// `"09876543210"`, `"919876543210"`) to a 10-digit Indian mobile number, or
  /// returns `null` if invalid.
  static String? normalizeIndianPhone(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    String candidate;
    if (digits.length == 10) {
      candidate = digits;
    } else if (digits.length == 12 && digits.startsWith('91')) {
      candidate = digits.substring(2);
    } else if (digits.length == 11 && digits.startsWith('0')) {
      candidate = digits.substring(1);
    } else {
      return null;
    }
    if (!RegExp(r'^[6-9]\d{9}$').hasMatch(candidate)) {
      return null;
    }
    return candidate;
  }

  /// Adds or updates offline contact mappings (keys are normalized to 10 digits).
  void seedContacts(Map<String, String> contacts) {
    for (final entry in contacts.entries) {
      final phone = normalizeIndianPhone(entry.key) ??
          extractPhoneFromVpa(entry.key);
      final name = entry.value.trim();
      if (phone != null && name.isNotEmpty) {
        _offlineMap[phone] = name;
        _cache[phone] = name;
      }
    }
  }

  /// Clears the in-memory native lookup cache (preserves seeded offline contacts).
  void clearCache() {
    _cache.clear();
  }

  /// Synchronously resolves [merchantOrVpa] using the offline contact map and
  /// previously cached lookups. Returns `null` if not resolved synchronously.
  String? resolveSync(String merchantOrVpa) {
    final phone = extractPhoneFromVpa(merchantOrVpa);
    if (phone == null) return null;

    final offline = _offlineMap[phone];
    if (offline != null && offline.isNotEmpty) {
      return offline;
    }
    final cached = _cache[phone];
    if (cached != null && cached.isNotEmpty) {
      return cached;
    }
    return null;
  }

  /// Resolves [merchantOrVpa] to a contact name using:
  /// 1. Offline contact map
  /// 2. In-memory cache
  /// 3. Custom [nativeLookup] callback (if provided)
  /// 4. Android `MethodChannel('com.kharchalens/capture')` `resolveContact`
  ///
  /// Gracefully returns `null` on Web, Desktop, or when no contact is found.
  Future<String?> resolve(String merchantOrVpa) async {
    final phone = extractPhoneFromVpa(merchantOrVpa);
    if (phone == null) return null;

    final offline = _offlineMap[phone];
    if (offline != null && offline.isNotEmpty) {
      return offline;
    }

    if (_cache.containsKey(phone)) {
      return _cache[phone];
    }

    String? resolved;
    if (_nativeLookup != null) {
      resolved = await _nativeLookup(phone);
    } else if (useMethodChannel &&
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android) {
      try {
        resolved = await _channel.invokeMethod<String>(
          'resolveContact',
          <String, Object?>{'phone': phone},
        );
      } on MissingPluginException {
        resolved = null;
      } on PlatformException {
        resolved = null;
      } catch (_) {
        resolved = null;
      }
    }

    final clean = resolved?.trim();
    final finalName = (clean != null && clean.isNotEmpty) ? clean : null;
    _cache[phone] = finalName;
    return finalName;
  }
}
