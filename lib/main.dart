import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'firebase_options.dart';

import 'app/app_shell.dart';
import 'app/data/db/db_bootstrap.dart';
import 'app/providers/app_providers.dart';
import 'app/screens/email_verification_screen.dart';
import 'app/screens/login_screen.dart';
import 'app/services/auth_service.dart';
import 'app/theme/kharchalens_theme.dart';
import 'app/widgets/app_lock_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (_) {
    // Offline-first fallback: app continues with local SQLite even if Firebase
    // initialization fails in restricted/offline environments.
  }
  final repo = await openDefaultRepository();

  runApp(
    ProviderScope(
      overrides: [
        repositoryProvider.overrideWithValue(repo),
      ],
      child: const KharchaLensApp(),
    ),
  );
}

/// Root KharchaLens application widget.
class KharchaLensApp extends ConsumerStatefulWidget {
  final WidgetBuilder? homeBuilder;

  const KharchaLensApp({
    super.key,
    this.homeBuilder,
  });

  @override
  ConsumerState<KharchaLensApp> createState() => _KharchaLensAppState();
}

class _KharchaLensAppState extends ConsumerState<KharchaLensApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final authUser = ref.watch(authUserProvider);
    ref.watch(firebaseSyncServiceProvider);
    ref.listen<AuthUser?>(authUserProvider, (prev, next) {
      if (next == null) {
        _navigatorKey.currentState?.popUntil((route) => route.isFirst);
      }
    });

    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'KharchaLens',
      debugShowCheckedModeBanner: false,
      themeMode: themeMode,
      theme: KharchaTheme.light(),
      darkTheme: KharchaTheme.dark(),
      home: authUser == null
          ? const LoginScreen()
          : !authUser.emailVerified
              ? const EmailVerificationScreen()
              : AppLockGate(
                  child: widget.homeBuilder?.call(context) ?? const AppShell(),
                ),
    );
  }
}
