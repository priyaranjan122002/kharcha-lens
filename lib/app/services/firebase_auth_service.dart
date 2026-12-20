import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/foundation.dart' show kIsWeb;

import '../data/repositories/transaction_repository.dart';
import 'auth_service.dart';
import 'firebase_sync_service.dart';

/// [AuthService] backed by [fb.FirebaseAuth] when Firebase is initialized,
/// with automatic fallback to [LocalAuthService] in offline/unit-test environments.
class FirebaseAuthService implements AuthService {
  final TransactionRepository _repository;
  final LocalAuthService _local;

  FirebaseAuthService(TransactionRepository repository)
      : _repository = repository,
        _local = LocalAuthService(repository);

  bool get _useFirebase => FirebaseSyncService.isFirebaseReady;

  @override
  Future<AuthUser?> currentUser() async {
    if (_useFirebase) {
      final fbUser = fb.FirebaseAuth.instance.currentUser;
      if (fbUser != null) {
        return _fromFirebaseUser(fbUser, _local.currentUserSync());
      }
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
      throw AuthException(e.message ?? 'Google sign-in failed (${e.code}).');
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
          .createUserWithEmailAndPassword(email: email.trim(), password: password);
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
      throw AuthException(e.message ?? 'Sign up failed (${e.code}).');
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
      throw AuthException(e.message ?? 'Sign in failed (${e.code}).');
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
    try {
      return await signInWithEmail(email: email, password: password);
    } on AuthException {
      final fallbackName = (displayName != null && displayName.trim().isNotEmpty)
          ? displayName.trim()
          : email.split('@').first;
      return signUpWithEmail(
        displayName: fallbackName,
        email: email,
        password: password,
        gender: gender,
      );
    }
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
        await fb.FirebaseAuth.instance.sendPasswordResetEmail(email: email.trim());
      } on fb.FirebaseAuthException catch (e) {
        throw AuthException(e.message ?? 'Password reset failed (${e.code}).');
      }
    }
    await _local.resetLocalPassword(email: email, newPassword: newPassword);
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
        final sync = FirebaseSyncService(_repository);
        await sync.stopRealtimeSync();
        try {
          await sync.deleteRemoteData(fbUser.uid);
        } catch (_) {
          // A failed remote wipe must not block removing the local account;
          // the user can retry after signing back in.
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
    }
    _repository.deleteAllUserData();
  }

  AuthUser _fromFirebaseUser(
    fb.User fbUser,
    AuthUser? existingLocal, {
    String? fallbackName,
    UserGender fallbackGender = UserGender.other,
    AuthProviderType providerType = AuthProviderType.google,
  }) {
    final name = (fbUser.displayName?.trim().isNotEmpty ?? false)
        ? fbUser.displayName!.trim()
        : (fallbackName ?? fbUser.email?.split('@').first ?? 'KharchaLens User');
    return AuthUser(
      uid: fbUser.uid,
      displayName: name,
      email: fbUser.email ?? existingLocal?.email,
      gender: existingLocal?.gender ?? fallbackGender,
      photoBase64: existingLocal?.photoBase64,
      providerType: providerType,
      createdAtMs: fbUser.metadata.creationTime?.millisecondsSinceEpoch ??
          existingLocal?.createdAtMs ??
          DateTime.now().millisecondsSinceEpoch,
    );
  }
}
