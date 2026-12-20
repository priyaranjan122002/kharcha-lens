import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/foundation.dart' show kIsWeb;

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
        'An account already exists with this email. Switch to Sign In or use Continue with Google.',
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

  @override
  Future<AuthUser> signInWithGoogle({
    UserGender gender = UserGender.other,
  }) async {
    if (!_useFirebase) {
      return _local.signInWithGoogle(gender: gender);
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
      final user = _fromFirebaseUser(
        fbUser,
        _local.currentUserSync(),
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
      final user = _fromFirebaseUser(
        fbUser,
        null,
        fallbackName: displayName.trim(),
        fallbackGender: gender,
        providerType: AuthProviderType.email,
      );
      await _local.updateProfile(user);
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
      final user = _fromFirebaseUser(
        fbUser,
        _local.currentUserSync(),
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
      await fb.FirebaseAuth.instance.signOut();
    }
    await _local.signOut();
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

  AuthUser _fromFirebaseUser(
    fb.User fbUser,
    AuthUser? existingLocal, {
    String? fallbackName,
    UserGender fallbackGender = UserGender.other,
    AuthProviderType? providerType,
  }) {
    final resolvedProvider = providerType ??
        existingLocal?.providerType ??
        (fbUser.providerData.any((p) => p.providerId == 'google.com')
            ? AuthProviderType.google
            : AuthProviderType.email);
    final name = (fbUser.displayName?.trim().isNotEmpty ?? false)
        ? fbUser.displayName!.trim()
        : (fallbackName ??
            fbUser.email?.split('@').first ??
            'KharchaLens User');
    return AuthUser(
      uid: fbUser.uid,
      displayName: name,
      email: fbUser.email ?? existingLocal?.email,
      gender: existingLocal?.gender ?? fallbackGender,
      photoBase64: existingLocal?.photoBase64,
      providerType: resolvedProvider,
      createdAtMs: fbUser.metadata.creationTime?.millisecondsSinceEpoch ??
          existingLocal?.createdAtMs ??
          DateTime.now().millisecondsSinceEpoch,
    );
  }
}
