import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app_shell.dart';
import 'app/data/db/db_bootstrap.dart';
import 'app/providers/app_providers.dart';
import 'app/screens/login_screen.dart';
import 'app/screens/onboarding_screen.dart';
import 'app/theme/kharchalens_theme.dart';
import 'app/widgets/app_lock_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
class KharchaLensApp extends ConsumerWidget {
  final WidgetBuilder? onboardingBuilder;
  final WidgetBuilder? homeBuilder;

  const KharchaLensApp({
    super.key,
    this.onboardingBuilder,
    this.homeBuilder,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final onboardingCompleted = ref.watch(onboardingCompletedProvider);
    final authUser = ref.watch(authUserProvider);

    return MaterialApp(
      title: 'KharchaLens',
      debugShowCheckedModeBanner: false,
      themeMode: themeMode,
      theme: KharchaTheme.light(),
      darkTheme: KharchaTheme.dark(),
      home: !onboardingCompleted
          ? (onboardingBuilder?.call(context) ?? const OnboardingScreen())
          : authUser == null
              ? const LoginScreen()
              : AppLockGate(
                  child: homeBuilder?.call(context) ?? const AppShell(),
                ),
    );
  }
}
