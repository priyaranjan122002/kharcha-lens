import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/recurring.dart';
import '../data/db/db_bootstrap.dart';
import '../data/repositories/transaction_repository.dart';
import '../engine/unified_engine.dart';
import '../services/app_lock_service.dart';
import '../services/auth_service.dart';
import '../services/firebase_auth_service.dart';
import '../services/firebase_sync_service.dart';
import '../services/ingestion_service.dart';
import '../services/native_capture_bridge.dart';
import '../services/p2p_contact_resolver.dart';
import '../services/sdui_service.dart';

/// Provides the opened native database instance (used in tests).
///
/// On app startup, [repositoryProvider] is overridden directly via
/// `openDefaultRepository()`. In tests, override this with
/// `KharchaLensDatabase.inMemory()`.
final databaseProvider = Provider<Object>((ref) {
  throw UnimplementedError(
    'databaseProvider or repositoryProvider must be overridden.',
  );
});

/// Provides the offline-first [TransactionRepository].
final repositoryProvider = Provider<TransactionRepository>((ref) {
  final db = ref.watch(databaseProvider);
  final repo = repositoryFromDatabase(db);
  ref.onDispose(repo.dispose);
  return repo;
});

/// Provides the [P2pContactResolver] for phone-number UPI VPA resolution.
final p2pContactResolverProvider = Provider<P2pContactResolver>((ref) {
  return P2pContactResolver();
});

/// Provides the [NativeCaptureBridge] for Android SMS/notification capture.
final nativeCaptureBridgeProvider = Provider<NativeCaptureBridge>((ref) {
  return NativeCaptureBridge();
});

/// Provides the singleton [UnifiedTransactionEngine].
final engineProvider = Provider<UnifiedTransactionEngine>((ref) {
  return UnifiedTransactionEngine(
    contactResolver: ref.watch(p2pContactResolverProvider),
  );
});

/// Provides the [IngestionService] coordinating parsing and persistence.
final ingestionServiceProvider = Provider<IngestionService>((ref) {
  return IngestionService(
    ref.watch(engineProvider),
    ref.watch(repositoryProvider),
    contactResolver: ref.watch(p2pContactResolverProvider),
  );
});

/// Controls whether sensitive Rupee balances and amounts are masked in the UI.
class PrivacyMaskNotifier extends Notifier<bool> {
  static const String _settingKey = 'privacy_mask_default';

  @override
  bool build() {
    try {
      final raw = ref.read(repositoryProvider).getSetting(_settingKey);
      return raw == 'true';
    } catch (_) {
      return false;
    }
  }

  void toggle() => setMasked(!state);

  void setMasked(bool masked) {
    state = masked;
    try {
      ref.read(repositoryProvider).setSetting(_settingKey, masked.toString());
    } catch (_) {}
  }
}

final privacyMaskProvider = NotifierProvider<PrivacyMaskNotifier, bool>(
  PrivacyMaskNotifier.new,
);

/// Controls the active `(year, month)` billing period for analytics & lists.
class SelectedPeriodNotifier extends Notifier<({int year, int month})> {
  @override
  ({int year, int month}) build() {
    final now = DateTime.now();
    return (year: now.year, month: now.month);
  }

  void setPeriod(int year, int month) {
    state = (year: year, month: month);
  }

  void previousMonth() {
    if (state.month == 1) {
      state = (year: state.year - 1, month: 12);
    } else {
      state = (year: state.year, month: state.month - 1);
    }
  }

  void nextMonth() {
    if (state.month == 12) {
      state = (year: state.year + 1, month: 1);
    } else {
      state = (year: state.year, month: state.month + 1);
    }
  }
}

final selectedPeriodProvider =
    NotifierProvider<SelectedPeriodNotifier, ({int year, int month})>(
  SelectedPeriodNotifier.new,
);

/// Controls the active Material [ThemeMode].
class ThemeModeNotifier extends Notifier<ThemeMode> {
  static const String _settingKey = 'theme_mode';

  @override
  ThemeMode build() {
    try {
      final raw = ref.read(repositoryProvider).getSetting(_settingKey);
      switch (raw) {
        case 'light':
          return ThemeMode.light;
        case 'dark':
          return ThemeMode.dark;
        case 'system':
          return ThemeMode.system;
        default:
          return ThemeMode.light;
      }
    } catch (_) {
      return ThemeMode.light;
    }
  }

  void setThemeMode(ThemeMode mode) {
    state = mode;
    try {
      ref.read(repositoryProvider).setSetting(_settingKey, mode.name);
    } catch (_) {}
  }

  void toggle() {
    setThemeMode(state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

/// Provides the offline [AppLockService] for biometric / PIN app lock.
final appLockServiceProvider = Provider<AppLockService>((ref) {
  return AppLockService(ref.watch(repositoryProvider));
});

/// Controls whether KharchaLens requires Biometric / PIN unlock on launch.
class AppLockEnabledNotifier extends Notifier<bool> {
  @override
  bool build() {
    try {
      return ref.read(appLockServiceProvider).isAppLockEnabled();
    } catch (_) {
      return false;
    }
  }

  void setEnabled(bool enabled) {
    state = enabled;
    try {
      ref.read(appLockServiceProvider).setAppLockEnabled(enabled);
    } catch (_) {}
  }

  void toggle() => setEnabled(!state);
}

final appLockEnabledProvider =
    NotifierProvider<AppLockEnabledNotifier, bool>(
  AppLockEnabledNotifier.new,
);

/// Controls the stored offline 4-digit app lock PIN (`null` if unset).
class AppPinNotifier extends Notifier<String?> {
  @override
  String? build() {
    try {
      return ref.read(appLockServiceProvider).getPin();
    } catch (_) {
      return null;
    }
  }

  void setPin(String pin) {
    ref.read(appLockServiceProvider).setPin(pin);
    state = '••••';
  }

  void clearPin() {
    try {
      ref.read(appLockServiceProvider).clearPin();
    } catch (_) {}
    state = null;
  }

  bool verify(String input) {
    try {
      return ref.read(appLockServiceProvider).verifyPin(input);
    } catch (_) {
      return false;
    }
  }
}

final appPinProvider = NotifierProvider<AppPinNotifier, String?>(
  AppPinNotifier.new,
);

/// Provides the [AuthService] for KharchaLens user authentication & profile state.
final authServiceProvider = Provider<AuthService>((ref) {
  return FirebaseAuthService(ref.watch(repositoryProvider));
});

/// Provides real-time Firestore sync & restore for authenticated users.
final firebaseSyncServiceProvider = Provider<FirebaseSyncService>((ref) {
  final repo = ref.watch(repositoryProvider);
  final service = FirebaseSyncService(repo);
  final authUser = ref.watch(authUserProvider);

  if (authUser != null &&
      authUser.providerType != AuthProviderType.guest &&
      authUser.emailVerified) {
    service.startRealtimeSync(
      uid: authUser.uid,
      onDataChanged: () {},
    );
    final sub = repo.onChanged.listen((_) {
      if (!service.isApplyingRemote) {
        service.syncAll(uid: authUser.uid);
      }
    });
    ref.onDispose(() {
      sub.cancel();
      service.stopRealtimeSync();
    });
  } else {
    ref.onDispose(service.stopRealtimeSync);
  }

  return service;
});

/// Controls the active [AuthUser] session (`null` when signed out).
class AuthUserNotifier extends Notifier<AuthUser?> {
  @override
  AuthUser? build() {
    try {
      final service = ref.read(authServiceProvider);
      if (service is LocalAuthService) {
        return _nonGuestOrNull(service.currentUserSync());
      }
      if (service is FirebaseAuthService) {
        return _nonGuestOrNull(service.currentUserSync());
      }
      Future.microtask(loadCurrentUser);
      return null;
    } catch (_) {
      return null;
    }
  }

  AuthUser? _nonGuestOrNull(AuthUser? user) {
    if (user == null || user.providerType == AuthProviderType.guest) {
      return null;
    }
    return user;
  }

  Future<void> loadCurrentUser() async {
    try {
      final user = await ref.read(authServiceProvider).currentUser();
      state = _nonGuestOrNull(user);
    } catch (_) {}
  }

  Future<AuthUser> signInWithGoogle({
    UserGender gender = UserGender.other,
  }) async {
    final user = await ref
        .read(authServiceProvider)
        .signInWithGoogle(gender: gender);
    state = user;
    return user;
  }

  Future<AuthUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final user = await ref
        .read(authServiceProvider)
        .signInWithEmail(email: email, password: password);
    state = user;
    return user;
  }

  Future<AuthUser> signUpWithEmail({
    required String displayName,
    required String email,
    required String password,
    required UserGender gender,
  }) async {
    final user = await ref.read(authServiceProvider).signUpWithEmail(
          displayName: displayName,
          email: email,
          password: password,
          gender: gender,
        );
    state = user;
    return user;
  }

  Future<void> signInOrRegisterWithEmail({
    required String email,
    required String password,
    String? displayName,
    UserGender gender = UserGender.other,
  }) async {
    final user = await ref.read(authServiceProvider).signInOrRegisterWithEmail(
          email: email,
          password: password,
          displayName: displayName,
          gender: gender,
        );
    state = user;
  }

  Future<AuthUser> continueAsGuest({
    UserGender gender = UserGender.other,
  }) async {
    final user = await ref
        .read(authServiceProvider)
        .continueAsGuest(gender: gender);
    state = user;
    return user;
  }

  Future<AuthUser> updateProfile(AuthUser updated) async {
    final saved = await ref.read(authServiceProvider).updateProfile(updated);
    state = saved;
    return saved;
  }

  Future<void> resetLocalPassword({
    required String email,
    required String newPassword,
  }) async {
    await ref.read(authServiceProvider).resetLocalPassword(
          email: email,
          newPassword: newPassword,
        );
  }

  Future<AuthUser> linkEmailPassword({required String password}) async {
    final updated = await ref
        .read(authServiceProvider)
        .linkEmailPassword(password: password);
    state = updated;
    return updated;
  }

  Future<void> sendEmailVerification() async {
    await ref.read(authServiceProvider).sendEmailVerification();
  }

  Future<AuthUser?> reloadVerificationStatus() async {
    final updated =
        await ref.read(authServiceProvider).reloadVerificationStatus();
    state = _nonGuestOrNull(updated);
    return state;
  }

  Future<void> signOut() async {
    await ref.read(authServiceProvider).signOut();
    state = null;
  }

  /// Permanently deletes the account, cloud copy and local data.
  Future<void> deleteAccount() async {
    await ref.read(authServiceProvider).deleteAccount();
    state = null;
  }
}

final authUserProvider = NotifierProvider<AuthUserNotifier, AuthUser?>(
  AuthUserNotifier.new,
);

/// Emits an incrementing tick whenever [TransactionRepository.onChanged] fires.
final transactionsRefreshProvider = StreamProvider<int>((ref) async* {
  final repo = ref.watch(repositoryProvider);
  yield 0;
  var tick = 1;
  await for (final _ in repo.onChanged) {
    yield tick++;
  }
});

/// Monthly spend/income/net summary for [selectedPeriodProvider].
final monthlySummaryProvider = Provider<MonthlySummary>((ref) {
  ref.watch(transactionsRefreshProvider);
  final repo = ref.watch(repositoryProvider);
  final period = ref.watch(selectedPeriodProvider);
  return repo.getMonthlySummary(period.year, period.month);
});

/// Monthly spend/income/net summary for the month preceding [selectedPeriodProvider].
final previousMonthSummaryProvider = Provider<MonthlySummary>((ref) {
  ref.watch(transactionsRefreshProvider);
  final repo = ref.watch(repositoryProvider);
  final period = ref.watch(selectedPeriodProvider);
  final prevYear = period.month == 1 ? period.year - 1 : period.year;
  final prevMonth = period.month == 1 ? 12 : period.month - 1;
  return repo.getMonthlySummary(prevYear, prevMonth);
});

/// Day-by-day spend and income series for [selectedPeriodProvider].
final dailySpendSeriesProvider = Provider<List<DailySpendPoint>>((ref) {
  ref.watch(transactionsRefreshProvider);
  final repo = ref.watch(repositoryProvider);
  final period = ref.watch(selectedPeriodProvider);
  return repo.getDailySpendSeries(period.year, period.month);
});

/// Expense breakdown grouped by category for [selectedPeriodProvider].
final categoryBreakdownProvider = Provider<List<CategoryBreakdownItem>>((ref) {
  ref.watch(transactionsRefreshProvider);
  final repo = ref.watch(repositoryProvider);
  final period = ref.watch(selectedPeriodProvider);
  return repo.getCategoryBreakdown(period.year, period.month);
});

/// Transactions in the currently selected `(year, month)` period.
final transactionsListProvider = Provider<List<TransactionRecord>>((ref) {
  ref.watch(transactionsRefreshProvider);
  final repo = ref.watch(repositoryProvider);
  final period = ref.watch(selectedPeriodProvider);
  final startMs = DateTime(period.year, period.month, 1).millisecondsSinceEpoch;
  final endMs =
      DateTime(period.year, period.month + 1, 1).millisecondsSinceEpoch - 1;
  return repo.listTransactions(startMs: startMs, endMs: endMs);
});

/// Active upcoming recurring mandates.
final upcomingMandatesProvider = Provider<List<UpcomingMandateRecord>>((ref) {
  ref.watch(transactionsRefreshProvider);
  final repo = ref.watch(repositoryProvider);
  return repo.listUpcomingMandates();
});

/// User-defined smart rules ordered by highest priority first.
final smartRulesProvider = Provider<List<SmartRuleRecord>>((ref) {
  ref.watch(transactionsRefreshProvider);
  final repo = ref.watch(repositoryProvider);
  return repo.listSmartRules();
});

/// Discovered bank accounts and wallets ordered by most recently updated.
final accountsProvider = Provider<List<AccountRecord>>((ref) {
  ref.watch(transactionsRefreshProvider);
  final repo = ref.watch(repositoryProvider);
  return repo.listAccounts();
});

/// Category/overall budgets for [selectedPeriodProvider].
final budgetsProvider = Provider<List<BudgetRecord>>((ref) {
  ref.watch(transactionsRefreshProvider);
  final repo = ref.watch(repositoryProvider);
  final period = ref.watch(selectedPeriodProvider);
  final periodMonth =
      '${period.year.toString().padLeft(4, '0')}-${period.month.toString().padLeft(2, '0')}';
  return repo.listBudgets(periodMonth: periodMonth);
});

/// Effective overall monthly budget for [selectedPeriodProvider], falling back
/// to the most recent `'ALL'` budget if none is set for the selected month.
final effectiveMonthlyBudgetProvider = Provider<BudgetRecord?>((ref) {
  ref.watch(transactionsRefreshProvider);
  final repo = ref.watch(repositoryProvider);
  final period = ref.watch(selectedPeriodProvider);
  return repo.getEffectiveMonthlyBudget(period.year, period.month);
});

/// Top merchants by total spend for [selectedPeriodProvider].
final topMerchantsProvider = Provider<List<TopMerchantItem>>((ref) {
  ref.watch(transactionsRefreshProvider);
  final repo = ref.watch(repositoryProvider);
  final period = ref.watch(selectedPeriodProvider);
  return repo.getTopMerchants(period.year, period.month);
});

/// Saved split bill groups ordered by most recently created first.
final splitGroupsProvider = Provider<List<SplitGroupRecord>>((ref) {
  ref.watch(transactionsRefreshProvider);
  final repo = ref.watch(repositoryProvider);
  return repo.listSplitGroups();
});

/// Recurring subscriptions detected across all recorded expense & credit transactions.
final recurringSubscriptionsProvider =
    Provider<List<RecurringSubscription>>((ref) {
  ref.watch(transactionsRefreshProvider);
  final repo = ref.watch(repositoryProvider);
  final expenses = [
    ...repo.listTransactions(ledgerType: 'expense'),
    ...repo.listTransactions(ledgerType: 'credit'),
  ];
  final inputs = expenses
      .map(
        (t) => RecurringInput(
          merchant: t.merchant,
          amountPaise: t.amountPaise,
          timestampMs: t.timestampMs,
        ),
      )
      .toList();
  return detectRecurring(inputs);
});

/// Streams the Server-Driven UI (SDUI) home card configuration from Firestore,
/// falling back to [SduiService.defaultHomeCard] when Firebase is uninitialized.
final sduiServiceProvider = Provider<SduiService>((ref) {
  return SduiService();
});

final sduiCardProvider = StreamProvider<SduiCardConfig>((ref) {
  return ref.watch(sduiServiceProvider).watchHomeCard();
});

/// Real-time Full SDUI sections stream for the Home screen.
final sduiSectionsProvider = StreamProvider<List<SduiSection>>((ref) {
  return ref.watch(sduiServiceProvider).watchHomeSections();
});
