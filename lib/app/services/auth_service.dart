import 'dart:convert';

import '../../parsers/hashing.dart';
import '../data/repositories/transaction_repository.dart';

/// User gender selection for KharchaLens profile & avatar personalization.
enum UserGender { male, female, other }

/// Authentication provider used for the active KharchaLens session.
enum AuthProviderType { google, email, guest }

/// Exception thrown when an authentication or validation operation fails.
class AuthException implements Exception {
  final String message;

  const AuthException(this.message);

  @override
  String toString() => 'AuthException: $message';
}

/// Authenticated (or guest) KharchaLens user profile.
class AuthUser {
  final String uid;
  final String displayName;
  final String? email;
  final UserGender gender;
  final String? photoBase64;
  final AuthProviderType providerType;
  final int createdAtMs;
  final bool emailVerified;
  final bool hasPasswordProvider;

  const AuthUser({
    required this.uid,
    required this.displayName,
    this.email,
    this.gender = UserGender.other,
    this.photoBase64,
    required this.providerType,
    required this.createdAtMs,
    this.emailVerified = true,
    bool? hasPasswordProvider,
  }) : hasPasswordProvider =
            hasPasswordProvider ?? (providerType == AuthProviderType.email);

  AuthUser copyWith({
    String? uid,
    String? displayName,
    String? email,
    bool clearEmail = false,
    UserGender? gender,
    String? photoBase64,
    bool clearPhotoBase64 = false,
    AuthProviderType? providerType,
    int? createdAtMs,
    bool? emailVerified,
    bool? hasPasswordProvider,
  }) {
    return AuthUser(
      uid: uid ?? this.uid,
      displayName: displayName ?? this.displayName,
      email: clearEmail ? null : (email ?? this.email),
      gender: gender ?? this.gender,
      photoBase64: clearPhotoBase64 ? null : (photoBase64 ?? this.photoBase64),
      providerType: providerType ?? this.providerType,
      createdAtMs: createdAtMs ?? this.createdAtMs,
      emailVerified: emailVerified ?? this.emailVerified,
      hasPasswordProvider: hasPasswordProvider ?? this.hasPasswordProvider,
    );
  }

  Map<String, dynamic> toJson() => {
        'uid': uid,
        'displayName': displayName,
        'email': email,
        'gender': gender.name,
        'photoBase64': photoBase64,
        'providerType': providerType.name,
        'createdAtMs': createdAtMs,
        'emailVerified': emailVerified,
        'hasPasswordProvider': hasPasswordProvider,
      };

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    final genderRaw = json['gender'] as String?;
    final providerRaw = json['providerType'] as String?;
    final providerType = AuthProviderType.values.firstWhere(
      (p) => p.name == providerRaw,
      orElse: () => AuthProviderType.guest,
    );

    return AuthUser(
      uid: json['uid'] as String? ?? '',
      displayName: json['displayName'] as String? ?? 'KharchaLens User',
      email: json['email'] as String?,
      gender: UserGender.values.firstWhere(
        (g) => g.name == genderRaw,
        orElse: () => UserGender.other,
      ),
      photoBase64: json['photoBase64'] as String?,
      providerType: providerType,
      createdAtMs: (json['createdAtMs'] as num?)?.toInt() ?? 0,
      emailVerified: json['emailVerified'] as bool? ?? true,
      hasPasswordProvider: json['hasPasswordProvider'] as bool? ??
          (providerType == AuthProviderType.email),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AuthUser &&
        other.uid == uid &&
        other.displayName == displayName &&
        other.email == email &&
        other.gender == gender &&
        other.photoBase64 == photoBase64 &&
        other.providerType == providerType &&
        other.createdAtMs == createdAtMs &&
        other.emailVerified == emailVerified &&
        other.hasPasswordProvider == hasPasswordProvider;
  }

  @override
  int get hashCode => Object.hash(
        uid,
        displayName,
        email,
        gender,
        photoBase64,
        providerType,
        createdAtMs,
        emailVerified,
        hasPasswordProvider,
      );
}

/// Abstract authentication contract for KharchaLens.
///
/// Designed so a future `FirebaseAuthService` can drop-in replace
/// [LocalAuthService] without changing providers or UI screens.
abstract class AuthService {
  Future<AuthUser?> currentUser();

  Future<AuthUser> signInWithGoogle({UserGender gender = UserGender.other});

  Future<AuthUser> signInWithEmail({
    required String email,
    required String password,
  });

  Future<AuthUser> signUpWithEmail({
    required String displayName,
    required String email,
    required String password,
    required UserGender gender,
  });

  Future<AuthUser> signInOrRegisterWithEmail({
    required String email,
    required String password,
    String? displayName,
    UserGender gender = UserGender.other,
  });

  Future<AuthUser> continueAsGuest({UserGender gender = UserGender.other});

  Future<AuthUser> updateProfile(AuthUser updated);

  Future<void> resetLocalPassword({
    required String email,
    required String newPassword,
  });

  Future<AuthUser> linkEmailPassword({required String password});

  Future<void> sendEmailVerification();

  Future<AuthUser?> reloadVerificationStatus();

  Future<void> signOut();

  /// Permanently deletes the signed-in account and its data.
  ///
  /// Play requires apps with accounts to offer in-app account deletion.
  Future<void> deleteAccount();
}

/// Offline-first [AuthService] implementation backed by [TransactionRepository]
/// `app_settings` (`'auth_user_json'` and `'auth_registered_users_json'`).
class LocalAuthService implements AuthService {
  static const String currentUserSettingKey = 'auth_user_json';
  static const String registeredUsersSettingKey = 'auth_registered_users_json';

  static final RegExp _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  final TransactionRepository _repository;

  LocalAuthService(this._repository);

  /// Synchronous helper used by [AuthUserNotifier] to hydrate initial state
  /// immediately from local SQLite `app_settings`.
  AuthUser? currentUserSync() {
    try {
      final raw = _repository.getSetting(currentUserSettingKey);
      if (raw == null || raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final user = AuthUser.fromJson(decoded);
      if (user.uid.isEmpty) return null;
      return user;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<AuthUser?> currentUser() async => currentUserSync();

  @override
  Future<AuthUser> signInWithGoogle({
    UserGender gender = UserGender.other,
  }) async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final user = AuthUser(
      uid: 'google_${DateTime.now().microsecondsSinceEpoch}',
      displayName: 'KharchaLens User',
      email: 'user@kharchalens.app',
      gender: gender,
      providerType: AuthProviderType.google,
      createdAtMs: nowMs,
      emailVerified: true,
      hasPasswordProvider: false,
    );
    await _repository.switchUserWorkspace(
      user.uid,
      isNewUser: false,
      isCloudActive: false,
    );
    _persistCurrentUser(user);
    return user;
  }

  @override
  Future<AuthUser> signUpWithEmail({
    required String displayName,
    required String email,
    required String password,
    required UserGender gender,
  }) async {
    final trimmedName = displayName.trim();
    if (trimmedName.isEmpty) {
      throw const AuthException('Display name cannot be empty.');
    }

    final normalizedEmail = _validateAndNormalizeEmail(email);
    _validatePassword(password);

    final registered = _readRegisteredUsers();
    if (registered.containsKey(normalizedEmail)) {
      throw const AuthException(
        'An account with this email already exists.',
      );
    }

    return _registerAndSignIn(
      registered: registered,
      normalizedEmail: normalizedEmail,
      displayName: trimmedName,
      password: password,
      gender: gender,
    );
  }

  @override
  Future<AuthUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final normalizedEmail = _validateAndNormalizeEmail(email);
    _validatePassword(password);

    final registered = _readRegisteredUsers();
    final entry = registered[normalizedEmail];
    if (entry == null) {
      throw const AuthException('No account found for this email.');
    }

    return _authenticateEntry(normalizedEmail, registered, entry, password);
  }

  @override
  Future<AuthUser> signInOrRegisterWithEmail({
    required String email,
    required String password,
    String? displayName,
    UserGender gender = UserGender.other,
  }) async {
    final normalizedEmail = _validateAndNormalizeEmail(email);
    _validatePassword(password);

    final registered = _readRegisteredUsers();
    final entry = registered[normalizedEmail];
    if (entry != null) {
      return _authenticateEntry(normalizedEmail, registered, entry, password);
    }

    final trimmedName = displayName?.trim() ?? '';
    final effectiveName = trimmedName.isNotEmpty
        ? trimmedName
        : _deriveDisplayNameFromEmail(normalizedEmail);

    return _registerAndSignIn(
      registered: registered,
      normalizedEmail: normalizedEmail,
      displayName: effectiveName,
      password: password,
      gender: gender,
    );
  }

  Future<AuthUser> _registerAndSignIn({
    required Map<String, Map<String, dynamic>> registered,
    required String normalizedEmail,
    required String displayName,
    required String password,
    required UserGender gender,
  }) async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final user = AuthUser(
      uid: 'email_${DateTime.now().microsecondsSinceEpoch}',
      displayName: displayName,
      email: normalizedEmail,
      gender: gender,
      providerType: AuthProviderType.email,
      createdAtMs: nowMs,
      emailVerified: true,
      hasPasswordProvider: true,
    );

    registered[normalizedEmail] = {
      'passwordHash': _hashPassword(password),
      'user': user.toJson(),
    };
    await _repository.switchUserWorkspace(
      user.uid,
      isNewUser: true,
      isCloudActive: false,
    );
    _writeRegisteredUsers(registered);
    _persistCurrentUser(user);
    return user;
  }

  Future<AuthUser> _authenticateEntry(
    String normalizedEmail,
    Map<String, Map<String, dynamic>> registered,
    Map<String, dynamic> entry,
    String password,
  ) async {
    final storedHash = entry['passwordHash'] as String?;
    final legacyPassword = entry['password'] as String?;
    bool passwordValid = false;
    if (storedHash != null && storedHash.isNotEmpty) {
      passwordValid = _verifyStoredHash(password, storedHash);
    } else if (legacyPassword != null) {
      passwordValid = legacyPassword.contains(':')
          ? _verifyStoredHash(password, legacyPassword)
          : constantTimeEquals(legacyPassword, password);
      if (passwordValid) {
        // Migrate legacy plaintext entry to salted PBKDF2 hash.
        entry['passwordHash'] = _hashPassword(password);
        entry.remove('password');
        registered[normalizedEmail] = entry;
        _writeRegisteredUsers(registered);
      }
    }

    if (!passwordValid) {
      throw const AuthException('Incorrect password. Please try again.');
    }

    final userMap = entry['user'];
    if (userMap is! Map<String, dynamic>) {
      throw const AuthException('Stored account data is corrupted.');
    }

    final user = AuthUser.fromJson(userMap);
    await _repository.switchUserWorkspace(
      user.uid,
      isNewUser: false,
      isCloudActive: false,
    );
    _persistCurrentUser(user);
    return user;
  }

  String _deriveDisplayNameFromEmail(String normalizedEmail) {
    final localPart = normalizedEmail.split('@').first;
    final words = localPart
        .split(RegExp(r'[._\-+]+'))
        .where((w) => w.isNotEmpty)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
        .toList();
    return words.isEmpty ? 'KharchaLens User' : words.join(' ');
  }

  @override
  Future<AuthUser> continueAsGuest({
    UserGender gender = UserGender.other,
  }) async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final user = AuthUser(
      uid: 'guest_${DateTime.now().microsecondsSinceEpoch}',
      displayName: 'Guest User',
      email: null,
      gender: gender,
      providerType: AuthProviderType.guest,
      createdAtMs: nowMs,
    );
    _persistCurrentUser(user);
    return user;
  }

  @override
  Future<AuthUser> updateProfile(AuthUser updated) async {
    final previous = currentUserSync();
    var effectiveUpdated = updated;

    if ((updated.providerType == AuthProviderType.email ||
            updated.hasPasswordProvider) &&
        updated.email != null) {
      final normalizedEmail = _validateAndNormalizeEmail(updated.email!);
      effectiveUpdated = updated.copyWith(email: normalizedEmail);

      final registered = _readRegisteredUsers();

      // Locate existing entry by previous email or matching uid.
      String? oldKey;
      Map<String, dynamic>? existing;
      final prevEmail = previous?.email?.trim().toLowerCase();
      if (prevEmail != null && registered.containsKey(prevEmail)) {
        oldKey = prevEmail;
        existing = registered[prevEmail];
      } else {
        for (final entry in registered.entries) {
          final userMap = entry.value['user'];
          if (userMap is Map && userMap['uid'] == updated.uid) {
            oldKey = entry.key;
            existing = entry.value;
            break;
          }
        }
      }

      if (oldKey != null && oldKey != normalizedEmail) {
        if (registered.containsKey(normalizedEmail)) {
          throw const AuthException(
            'An account with this email already exists.',
          );
        }
        registered.remove(oldKey);
      }

      if (existing != null) {
        final updatedEntry = Map<String, dynamic>.from(existing)
          ..['user'] = effectiveUpdated.toJson();
        registered[normalizedEmail] = updatedEntry;
        _writeRegisteredUsers(registered);
      }
    }

    _persistCurrentUser(effectiveUpdated);
    return effectiveUpdated;
  }

  @override
  Future<void> resetLocalPassword({
    required String email,
    required String newPassword,
  }) async {
    final normalizedEmail = _validateAndNormalizeEmail(email);
    _validatePassword(newPassword);

    final registered = _readRegisteredUsers();
    final entry = registered[normalizedEmail];
    if (entry == null) {
      throw const AuthException('No account found for this email.');
    }

    final updatedEntry = Map<String, dynamic>.from(entry)
      ..['passwordHash'] = _hashPassword(newPassword)
      ..remove('password');
    registered[normalizedEmail] = updatedEntry;
    _writeRegisteredUsers(registered);
  }

  @override
  Future<AuthUser> linkEmailPassword({required String password}) async {
    _validatePassword(password);
    final current = currentUserSync();
    if (current == null) {
      throw const AuthException('No active signed-in account.');
    }
    if (current.providerType == AuthProviderType.guest) {
      throw const AuthException(
        'Guest accounts cannot link an email password.',
      );
    }
    final email = current.email;
    if (email == null || email.trim().isEmpty) {
      throw const AuthException('Account does not have an email address.');
    }
    final normalizedEmail = _validateAndNormalizeEmail(email);
    final updated = current.copyWith(hasPasswordProvider: true);

    final registered = _readRegisteredUsers();
    final existing = registered[normalizedEmail];
    final updatedEntry = existing != null
        ? Map<String, dynamic>.from(existing)
        : <String, dynamic>{};
    updatedEntry['passwordHash'] = _hashPassword(password);
    updatedEntry.remove('password');
    updatedEntry['user'] = updated.toJson();
    registered[normalizedEmail] = updatedEntry;
    _writeRegisteredUsers(registered);
    _persistCurrentUser(updated);
    return updated;
  }

  @override
  Future<void> sendEmailVerification() async {}

  @override
  Future<AuthUser?> reloadVerificationStatus() async => currentUserSync();

  @override
  Future<void> signOut({bool isCloudActive = false}) async {
    _repository.setSetting(currentUserSettingKey, '');
    await _repository.switchUserWorkspace(null, isCloudActive: isCloudActive);
  }

  @override
  Future<void> deleteAccount() async {
    final current = currentUserSync();
    if (current != null) {
      final registered = _readRegisteredUsers();
      registered.removeWhere((_, entry) {
        final userMap = entry['user'];
        return userMap is Map && userMap['uid'] == current.uid;
      });
      _writeRegisteredUsers(registered);
      _repository.deleteSetting(
        TransactionRepository.workspaceSnapshotKey(current.uid),
      );
    }
    _repository.setSetting(currentUserSettingKey, '');
  }

  String _hashPassword(String password) {
    final salt = generateSaltHex();
    return '$salt:${hashSecretWithSalt(password, salt)}';
  }

  bool _verifyStoredHash(String password, String stored) {
    final parts = stored.split(':');
    if (parts.length != 2 || parts[0].isEmpty || parts[1].isEmpty) {
      return false;
    }
    return verifySecretWithSalt(password, parts[0], parts[1]);
  }

  String _validateAndNormalizeEmail(String email) {
    final normalized = email.trim().toLowerCase();
    if (!_emailRegex.hasMatch(normalized)) {
      throw const AuthException('Please enter a valid email address.');
    }
    return normalized;
  }

  void _validatePassword(String password) {
    if (password.length < 6) {
      throw const AuthException('Password must be at least 6 characters long.');
    }
  }

  void _persistCurrentUser(AuthUser user) {
    _repository.setSetting(currentUserSettingKey, jsonEncode(user.toJson()));
  }

  Map<String, Map<String, dynamic>> _readRegisteredUsers() {
    try {
      final raw = _repository.getSetting(registeredUsersSettingKey);
      if (raw == null || raw.trim().isEmpty) return {};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      return decoded.map(
        (key, value) => MapEntry(
          key.toString(),
          Map<String, dynamic>.from(value as Map),
        ),
      );
    } catch (_) {
      return {};
    }
  }

  void _writeRegisteredUsers(Map<String, Map<String, dynamic>> users) {
    _repository.setSetting(registeredUsersSettingKey, jsonEncode(users));
  }
}
