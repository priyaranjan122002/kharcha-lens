import 'dart:async' show Zone;

import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart' show WidgetsBinding;

import '../data/repositories/transaction_repository.dart';
import 'auth_service.dart';
import 'firebase_sync_service.dart';

/// Authentication flow used to contextualize Firebase error messages.
enum FirebaseAuthFlow { signIn, signUp, passwordReset, google }

/// [AuthService] backed by [fb.FirebaseAuth] when Firebase is initialized,
/// with automatic fallback to [LocalAuthService] in offline/unit-test environments.
class FirebaseAuthService implements AuthService {
  final TransactionRepository _repository;
  final LocalAuthService _local;

  FirebaseAuthService(TransactionRepository repository)
      : _repository = repository,
        _local = LocalAuthService(repository);

  bool get _useFirebase => FirebaseSyncService.isFirebaseReady;

  /// Maps a Firebase Auth error [code] to a clear, user-facing message.
  static String mapAuthErrorMessage(
    String code, {
    FirebaseAuthFlow flow = FirebaseAuthFlow.signIn,
    String? fallbackMessage,
  }) {
    final normalized = code.trim();
    final flowMessage = switch (flow) {
      FirebaseAuthFlow.signIn => _mapSignInError(normalized),
      FirebaseAuthFlow.signUp => _mapSignUpError(normalized),
      FirebaseAuthFlow.passwordReset => _mapResetError(normalized),
      FirebaseAuthFlow.google => _mapGoogleError(normalized),
    };
    if (flowMessage != null) return flowMessage;

    final shared = _mapSharedError(normalized);
    if (shared != null) return shared;

    if (fallbackMessage != null && fallbackMessage.trim().isNotEmpty) {
      return fallbackMessage.trim();
    }
    return 'Authentication failed ($normalized). Please try again.';
  }

  /// Converts a [fb.FirebaseAuthException] into a domain [AuthException].
  static AuthException mapFirebaseAuthException(
    fb.FirebaseAuthException e, {
    FirebaseAuthFlow flow = FirebaseAuthFlow.signIn,
  }) {
    return AuthException(
      mapAuthErrorMessage(e.code, flow: flow, fallbackMessage: e.message),
    );
  }

  static String? _mapSignInError(String code) {
    return switch (code) {
      'user-not-found' =>
        'No account found for this email. Switch to Create Account to sign up.',
      'wrong-password' ||
      'invalid-credential' ||
      'INVALID_LOGIN_CREDENTIALS' =>
        'Incorrect email or password. If you signed up with Google, tap Continue with Google or reset your password.',
      'account-exists-with-different-credential' =>
        'An account already exists with this email using a different sign-in method.',
      _ => null,
    };
  }

  static String? _mapSignUpError(String code) {
    return switch (code) {
      'email-already-in-use' =>
        'An account already exists with this email. Switch to Sign In, or tap Forgot password? to verify and reset it.',
      'weak-password' => 'Password must be at least 6 characters.',
      'invalid-email' => 'Please enter a valid email address.',
      _ => null,
    };
  }

  static String? _mapResetError(String code) {
    return switch (code) {
      'user-not-found' =>
        'No account found for this email. Switch to Create Account to sign up.',
      'invalid-email' => 'Please enter a valid email address.',
      _ => null,
    };
  }

  static String? _mapGoogleError(String code) {
    return switch (code) {
      'account-exists-with-different-credential' =>
        'An account already exists with this email. Try signing in with email and password.',
      'popup-closed-by-user' || 'canceled' => 'Google sign-in was cancelled.',
      _ => null,
    };
  }

  static String? _mapSharedError(String code) {
    return switch (code) {
      'invalid-email' => 'Please enter a valid email address.',
      'weak-password' => 'Password must be at least 6 characters.',
      'provider-already-linked' =>
        'Email & password login is already enabled for this account.',
      'requires-recent-login' =>
        'For security, please sign out and sign in again before linking a password.',
      'credential-already-in-use' =>
        'An account already exists with this email credential.',
      'too-many-requests' =>
        'Too many attempts. Please wait a moment and try again.',
      'network-request-failed' =>
        'Network error. Please check your connection and try again.',
      'user-disabled' => 'This account has been disabled. Please contact support.',
      'operation-not-allowed' =>
        'This sign-in method is currently unavailable.',
      _ => null,
    };
  }

  /// Synchronously hydrates the active non-guest user when available.
  AuthUser? currentUserSync() {
    if (_useFirebase) {
      final fbUser = fb.FirebaseAuth.instance.currentUser;
      if (fbUser != null) {
        return _fromFirebaseUser(fbUser, _local.currentUserSync());
      }
      return null;
    }
    final localUser = _local.currentUserSync();
    if (localUser?.providerType == AuthProviderType.guest) return null;
    return localUser;
  }

  @override
  Future<AuthUser?> currentUser() async {
    if (_useFirebase) {
      final fbUser = fb.FirebaseAuth.instance.currentUser;
      if (fbUser == null) return null;
      return _fromFirebaseUser(fbUser, _local.currentUserSync());
    }
    return _local.currentUser();
  }

  static bool get _isFlutterTestBinding {
    if (Zone.current[const Symbol('test.declarer')] != null) {
      return true;
    }
    try {
      return WidgetsBinding.instance.runtimeType.toString().contains('Test');
    } catch (_) {
      return false;
    }
  }

  @override
  Future<AuthUser> signInWithGoogle({
    UserGender gender = UserGender.other,
  }) async {
    if (!_useFirebase) {
      if (_isFlutterTestBinding) {
        return _local.signInWithGoogle(gender: gender);
      }
      throw const AuthException(
        'Google Sign-In & Cloud Sync are only available on Android and Chrome (Web). On Windows desktop, use Email & Password.',
      );
    }
    try {
      final provider = fb.GoogleAuthProvider();
      final cred = kIsWeb
          ? await fb.FirebaseAuth.instance.signInWithPopup(provider)
          : await fb.FirebaseAuth.instance.signInWithProvider(provider);
      final fbUser = cred.user;
      if (fbUser == null) {
        throw const AuthException('Google sign-in returned no user.');
      }
      await _repository.switchUserWorkspace(
        fbUser.uid,
        isNewUser: false,
        isCloudActive: true,
      );
      final remoteProfile = await _tryFetchRemoteProfile(fbUser.uid);
      final user = _fromFirebaseUser(
        fbUser,
        _sameUidLocal(fbUser.uid),
        remoteProfile: remoteProfile,
        fallbackGender: gender,
        providerType: AuthProviderType.google,
      );
      await _local.updateProfile(user);
      return user;
    } on fb.FirebaseAuthException catch (e) {
      throw mapFirebaseAuthException(e, flow: FirebaseAuthFlow.google);
    }
  }

  @override
  Future<AuthUser> signUpWithEmail({
    required String displayName,
    required String email,
    required String password,
    required UserGender gender,
  }) async {
    if (!_useFirebase) {
      return _local.signUpWithEmail(
        displayName: displayName,
        email: email,
        password: password,
        gender: gender,
      );
    }
    try {
      final cred = await fb.FirebaseAuth.instance
          .createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final fbUser = cred.user;
      if (fbUser == null) {
        throw const AuthException('Account creation returned no user.');
      }
      if (displayName.trim().isNotEmpty) {
        await fbUser.updateDisplayName(displayName.trim());
      }
      await _repository.switchUserWorkspace(
        fbUser.uid,
        isNewUser: true,
        isCloudActive: true,
      );
      await fbUser.sendEmailVerification();
      final user = _fromFirebaseUser(
        fbUser,
        null,
        fallbackName: displayName.trim(),
        fallbackGender: gender,
        providerType: AuthProviderType.email,
        hasPasswordOverride: true,
      );
      await _local.updateProfile(user);
      await _trySyncUserProfile(user);
      return user;
    } on fb.FirebaseAuthException catch (e) {
      throw mapFirebaseAuthException(e, flow: FirebaseAuthFlow.signUp);
    }
  }

  @override
  Future<AuthUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    if (!_useFirebase) {
      return _local.signInWithEmail(email: email, password: password);
    }
    try {
      final cred = await fb.FirebaseAuth.instance
          .signInWithEmailAndPassword(email: email.trim(), password: password);
      final fbUser = cred.user;
      if (fbUser == null) {
        throw const AuthException('Sign in returned no user.');
      }
      await _repository.switchUserWorkspace(
        fbUser.uid,
        isNewUser: false,
        isCloudActive: true,
      );
      final remoteProfile = await _tryFetchRemoteProfile(fbUser.uid);
      final user = _fromFirebaseUser(
        fbUser,
        _sameUidLocal(fbUser.uid),
        remoteProfile: remoteProfile,
        providerType: AuthProviderType.email,
      );
      await _local.updateProfile(user);
      return user;
    } on fb.FirebaseAuthException catch (e) {
      throw mapFirebaseAuthException(e, flow: FirebaseAuthFlow.signIn);
    }
  }

  @override
  Future<AuthUser> signInOrRegisterWithEmail({
    required String email,
    required String password,
    String? displayName,
    UserGender gender = UserGender.other,
  }) async {
    if (!_useFirebase) {
      return _local.signInOrRegisterWithEmail(
        email: email,
        password: password,
        displayName: displayName,
        gender: gender,
      );
    }
    return signInWithEmail(email: email, password: password);
  }

  @override
  Future<AuthUser> continueAsGuest({UserGender gender = UserGender.other}) {
    return _local.continueAsGuest(gender: gender);
  }

  @override
  Future<AuthUser> updateProfile(AuthUser updated) async {
    if (_useFirebase) {
      final fbUser = fb.FirebaseAuth.instance.currentUser;
      if (fbUser != null && updated.displayName.trim().isNotEmpty) {
        await fbUser.updateDisplayName(updated.displayName.trim());
      }
    }
    final saved = await _local.updateProfile(updated);
    if (_useFirebase) {
      await _trySyncUserProfile(saved);
    }
    return saved;
  }

  @override
  Future<AuthUser> linkEmailPassword({required String password}) async {
    if (password.length < 6) {
      throw const AuthException('Password must be at least 6 characters long.');
    }
    if (!_useFirebase) {
      return _local.linkEmailPassword(password: password);
    }
    final fbUser = fb.FirebaseAuth.instance.currentUser;
    final email = fbUser?.email;
    if (fbUser == null || email == null || email.trim().isEmpty) {
      throw const AuthException(
        'No active account with an email address was found.',
      );
    }
    if (fbUser.providerData.any((p) => p.providerId == 'password')) {
      throw AuthException(mapAuthErrorMessage('provider-already-linked'));
    }
    try {
      final credential = fb.EmailAuthProvider.credential(
        email: email.trim(),
        password: password,
      );
      await fbUser.linkWithCredential(credential);
    } on fb.FirebaseAuthException catch (e) {
      throw mapFirebaseAuthException(e, flow: FirebaseAuthFlow.signIn);
    }
    final current = _sameUidLocal(fbUser.uid) ?? _fromFirebaseUser(fbUser, null);
    return _local.updateProfile(current.copyWith(hasPasswordProvider: true));
  }

  @override
  Future<void> sendEmailVerification() async {
    if (!_useFirebase) {
      return _local.sendEmailVerification();
    }
    final fbUser = fb.FirebaseAuth.instance.currentUser;
    if (fbUser == null) {
      throw const AuthException('No active signed-in account.');
    }
    try {
      await fbUser.sendEmailVerification();
    } on fb.FirebaseAuthException catch (e) {
      throw mapFirebaseAuthException(e, flow: FirebaseAuthFlow.signIn);
    }
  }

  @override
  Future<AuthUser?> reloadVerificationStatus() async {
    if (!_useFirebase) {
      return _local.reloadVerificationStatus();
    }
    final fbUser = fb.FirebaseAuth.instance.currentUser;
    if (fbUser == null) return null;
    try {
      await fbUser.reload();
    } on fb.FirebaseAuthException catch (e) {
      throw mapFirebaseAuthException(e, flow: FirebaseAuthFlow.signIn);
    }
    final refreshed = fb.FirebaseAuth.instance.currentUser;
    if (refreshed == null) return null;
    final updated = _fromFirebaseUser(
      refreshed,
      _sameUidLocal(refreshed.uid),
    );
    return _local.updateProfile(updated);
  }

  @override
  Future<void> resetLocalPassword({
    required String email,
    required String newPassword,
  }) async {
    if (_useFirebase) {
      try {
        await fb.FirebaseAuth.instance.sendPasswordResetEmail(
          email: email.trim(),
        );
      } on fb.FirebaseAuthException catch (e) {
        throw mapFirebaseAuthException(
          e,
          flow: FirebaseAuthFlow.passwordReset,
        );
      }
      await _tryResetLocalIfPresent(email: email, newPassword: newPassword);
      return;
    }
    await _local.resetLocalPassword(email: email, newPassword: newPassword);
  }

  Future<void> _tryResetLocalIfPresent({
    required String email,
    required String newPassword,
  }) async {
    try {
      await _local.resetLocalPassword(email: email, newPassword: newPassword);
    } on AuthException {
      // Ignore missing local credential entry when Firebase reset email succeeded.
    }
  }

  @override
  Future<void> signOut() async {
    if (_useFirebase) {
      await FirebaseSyncService(_repository).stopRealtimeSync();
      await fb.FirebaseAuth.instance.signOut();
    }
    await _local.signOut(isCloudActive: _useFirebase);
  }

  @override
  Future<void> deleteAccount() async {
    if (_useFirebase) {
      final fbUser = fb.FirebaseAuth.instance.currentUser;
      if (fbUser != null) {
        await _deleteFirebaseUserAndData(fbUser);
      }
    }
    _repository.deleteAllUserData();
  }

  Future<void> _deleteFirebaseUserAndData(fb.User fbUser) async {
    final sync = FirebaseSyncService(_repository);
    await sync.stopRealtimeSync();
    try {
      await sync.deleteRemoteData(fbUser.uid);
    } catch (_) {
      // A failed remote wipe must not block removing the local account.
    }
    try {
      await fbUser.delete();
    } on fb.FirebaseAuthException catch (e) {
      if (e.code == 'requires-recent-login') {
        throw const AuthException(
          'Please sign in again, then delete your account.',
        );
      }
      throw AuthException(
        e.message ?? 'Account deletion failed (${e.code}).',
      );
    }
  }

  AuthUser? _sameUidLocal(String uid) {
    final local = _local.currentUserSync();
    return local?.uid == uid ? local : null;
  }

  Future<Map<String, dynamic>?> _tryFetchRemoteProfile(String uid) async {
    try {
      return await FirebaseSyncService(_repository).fetchUserProfile(uid);
    } catch (_) {
      return null;
    }
  }

  Future<void> _trySyncUserProfile(AuthUser user) async {
    try {
      await FirebaseSyncService(_repository).syncUserProfile(
        uid: user.uid,
        profileData: FirebaseSyncService.userProfileToMap(
          displayName: user.displayName,
          email: user.email,
          gender: user.gender.name,
          photoBase64: user.photoBase64,
        ),
      );
    } catch (_) {
      // Offline-first: local profile persistence stays authoritative until online.
    }
  }

  AuthUser _fromFirebaseUser(
    fb.User fbUser,
    AuthUser? existingLocal, {
    Map<String, dynamic>? remoteProfile,
    String? fallbackName,
    UserGender fallbackGender = UserGender.other,
    AuthProviderType? providerType,
    bool? hasPasswordOverride,
  }) {
    final resolvedProvider = providerType ??
        existingLocal?.providerType ??
        (fbUser.providerData.any((p) => p.providerId == 'google.com')
            ? AuthProviderType.google
            : AuthProviderType.email);
    final remoteName = (remoteProfile?['displayName'] as String?)?.trim();
    final name = (fbUser.displayName?.trim().isNotEmpty ?? false)
        ? fbUser.displayName!.trim()
        : (remoteName != null && remoteName.isNotEmpty
            ? remoteName
            : (fallbackName ??
                fbUser.email?.split('@').first ??
                'KharchaLens User'));
    final remoteGender = _parseGender(remoteProfile?['gender'] as String?);
    final remotePhoto = remoteProfile?['photoBase64'] as String?;
    final hasPassword = hasPasswordOverride ??
        fbUser.providerData.any((p) => p.providerId == 'password');
    return AuthUser(
      uid: fbUser.uid,
      displayName: name,
      email: fbUser.email ?? existingLocal?.email,
      gender: remoteGender ?? existingLocal?.gender ?? fallbackGender,
      photoBase64: (remotePhoto != null && remotePhoto.isNotEmpty)
          ? remotePhoto
          : existingLocal?.photoBase64,
      providerType: resolvedProvider,
      createdAtMs: fbUser.metadata.creationTime?.millisecondsSinceEpoch ??
          existingLocal?.createdAtMs ??
          DateTime.now().millisecondsSinceEpoch,
      emailVerified: resolvedProvider == AuthProviderType.google
          ? true
          : fbUser.emailVerified,
      hasPasswordProvider: hasPassword,
    );
  }

  UserGender? _parseGender(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    for (final value in UserGender.values) {
      if (value.name == raw) return value;
    }
    return null;
  }
}
