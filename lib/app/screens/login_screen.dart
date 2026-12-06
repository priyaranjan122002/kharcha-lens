import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/services/auth_service.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/widgets/user_avatar_badge.dart';

/// Production-grade, local-first authentication screen for Kharcha App.
///
/// Supports email + password sign-in or account creation with a live
/// gender-aware [UserAvatarBadge] preview, persisted "Remember me", local
/// password reset, 1-tap Google sign-in, and zero-lock-in guest access.
class LoginScreen extends ConsumerStatefulWidget {
  final VoidCallback? onAuthenticated;

  const LoginScreen({
    super.key,
    this.onAuthenticated,
  });

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  static const String _rememberMeKey = 'auth_remember_me';
  static const String _rememberedEmailKey = 'auth_remembered_email';

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isCreateAccount = false;
  bool _obscurePassword = true;
  bool _rememberMe = false;
  bool _isLoading = false;
  UserGender _selectedGender = UserGender.other;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _hydrateRememberedEmail();
  }

  void _hydrateRememberedEmail() {
    try {
      final repo = ref.read(repositoryProvider);
      final remember = repo.getSetting(_rememberMeKey) == 'true';
      final savedEmail = repo.getSetting(_rememberedEmailKey) ?? '';
      if (remember && savedEmail.trim().isNotEmpty) {
        _rememberMe = true;
        _emailController.text = savedEmail.trim();
      }
    } catch (_) {
      // Safe fallback when repositoryProvider is not yet initialized.
    }
  }

  void _persistRememberMe(String email) {
    try {
      final repo = ref.read(repositoryProvider);
      if (_rememberMe) {
        repo.setSetting(_rememberMeKey, 'true');
        repo.setSetting(_rememberedEmailKey, email.trim());
      } else {
        repo.setSetting(_rememberMeKey, 'false');
        repo.setSetting(_rememberedEmailKey, '');
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _setMode(bool createAccount) {
    if (_isLoading || _isCreateAccount == createAccount) return;
    HapticFeedback.selectionClick();
    setState(() {
      _isCreateAccount = createAccount;
      _errorMessage = null;
    });
  }

  Future<void> _handleGoogleSignIn() async {
    if (_isLoading) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await ref.read(authUserProvider.notifier).signInWithGoogle(
            gender: _selectedGender,
          );
      if (!mounted) return;
      widget.onAuthenticated?.call();
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _errorMessage = 'Could not sign in with Google. Please try again.',
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _handleEmailSubmit() async {
    if (_isLoading) return;
    FocusScope.of(context).unfocus();

    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final name = _nameController.text.trim();

    if (_isCreateAccount && name.isEmpty) {
      setState(() => _errorMessage = 'Please enter your full name.');
      return;
    }
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _errorMessage = 'Please enter a valid email address.');
      return;
    }
    if (password.length < 6) {
      setState(
        () => _errorMessage = 'Password must be at least 6 characters.',
      );
      return;
    }

    HapticFeedback.mediumImpact();
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final notifier = ref.read(authUserProvider.notifier);
      if (_isCreateAccount) {
        await notifier.signUpWithEmail(
          displayName: name,
          email: email,
          password: password,
          gender: _selectedGender,
        );
      } else {
        await notifier.signInWithEmail(
          email: email,
          password: password,
        );
        _persistRememberMe(email);
      }
      if (!mounted) return;
      widget.onAuthenticated?.call();
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _errorMessage = 'Authentication failed. Please check your details.',
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _handleContinueAsGuest() async {
    if (_isLoading) return;
    HapticFeedback.selectionClick();
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await ref.read(authUserProvider.notifier).continueAsGuest(
            gender: _selectedGender,
          );
      if (!mounted) return;
      widget.onAuthenticated?.call();
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _errorMessage = 'Could not start guest session. Please try again.',
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _openForgotPasswordSheet() async {
    if (_isLoading) return;
    HapticFeedback.selectionClick();
    final updated = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => _ResetPasswordSheet(
        initialEmail: _emailController.text.trim(),
        onReset: (email, newPassword) => ref
            .read(authUserProvider.notifier)
            .resetLocalPassword(email: email, newPassword: newPassword),
      ),
    );
    if (updated == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Local password updated. You can now sign in.'),
        ),
      );
    }
  }

  InputDecoration _inputDecoration(
    KharchaColors colors, {
    required String label,
    required String hint,
    required IconData prefixIcon,
    Widget? suffixIcon,
  }) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(28),
      borderSide: BorderSide(color: colors.borderHairline, width: 1),
    );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: KharchaTypography.labelMeta.copyWith(
        color: colors.textSecondary,
      ),
      hintStyle: KharchaTypography.bodyDefault.copyWith(
        color: colors.textTertiary,
      ),
      filled: true,
      fillColor: colors.surfaceSubtle,
      prefixIcon: Icon(prefixIcon, size: 18, color: colors.textSecondary),
      suffixIcon: suffixIcon,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: KharchaSpacing.s20,
        vertical: KharchaSpacing.s16,
      ),
      border: border,
      enabledBorder: border,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(28),
        borderSide: BorderSide(color: colors.borderFocus, width: 1.5),
      ),
    );
  }

  AuthUser get _previewUser => AuthUser(
        uid: 'preview',
        displayName: _nameController.text.trim().isEmpty
            ? 'Kharcha User'
            : _nameController.text.trim(),
        gender: _selectedGender,
        providerType: AuthProviderType.email,
        createdAtMs: 0,
      );

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final isDark = context.isDarkOled;
    final backdropColor = isDark ? colors.bgCanvas : colors.brandPrimary;
    final onBackdropPrimary =
        isDark ? colors.textPrimary : colors.brandOnPrimary;
    final onBackdropSecondary = isDark
        ? colors.textSecondary
        : colors.brandOnPrimary.withValues(alpha: 0.84);
    final onBackdropAccent =
        isDark ? colors.brandPrimary : colors.brandOnPrimary;

    return Scaffold(
      backgroundColor: backdropColor,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: KharchaSpacing.s20,
              vertical: KharchaSpacing.s12,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 420,
                  minHeight: constraints.maxHeight - KharchaSpacing.s12 * 2,
                ),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Spacer(),
                      const SizedBox(height: KharchaSpacing.s8),

                      // 1. Centered Floating Rounded Card
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: KharchaSpacing.s24,
                          vertical: KharchaSpacing.s20,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? colors.surfaceElevated
                              : colors.surfacePrimary,
                          borderRadius: BorderRadius.circular(28),
                          border: Border.all(
                            color: isDark
                                ? colors.borderHairline
                                : colors.brandOnPrimary.withValues(alpha: 0.14),
                            width: 1,
                          ),
                          boxShadow: isDark
                              ? null
                              : [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.18),
                                    blurRadius: 28,
                                    offset: const Offset(0, 12),
                                  ),
                                ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Top Brand Header (centered emerald mark + title + subtitle)
                            Center(
                              child: Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: colors.brandTint,
                                  borderRadius: BorderRadius.circular(
                                    KharchaRadius.groupedList,
                                  ),
                                  border: Border.all(
                                    color: colors.brandPrimary
                                        .withValues(alpha: 0.24),
                                    width: 1,
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: Icon(
                                  Icons.account_balance_wallet_rounded,
                                  color: colors.brandPrimary,
                                  size: 24,
                                ),
                              ),
                            ),
                            const SizedBox(height: KharchaSpacing.s8),
                            Text(
                              'Kharcha App',
                              textAlign: TextAlign.center,
                              style: KharchaTypography.displayHero.copyWith(
                                fontSize: 24,
                                height: 30 / 24,
                                fontWeight: FontWeight.w700,
                                color: colors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: KharchaSpacing.s4),
                            Text(
                              _isCreateAccount
                                  ? 'Create your account'
                                  : 'Welcome back, sign in to continue',
                              textAlign: TextAlign.center,
                              style: KharchaTypography.bodyDefault.copyWith(
                                color: colors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: KharchaSpacing.s16),

                            // Sign Up Mode extras
                            if (_isCreateAccount) ...[
                              Container(
                                padding:
                                    const EdgeInsets.all(KharchaSpacing.s12),
                                decoration: BoxDecoration(
                                  color: colors.surfaceSubtle,
                                  borderRadius: BorderRadius.circular(
                                    KharchaRadius.groupedList,
                                  ),
                                  border: Border.all(
                                    color: colors.borderHairline,
                                    width: 1,
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    Row(
                                      children: [
                                        UserAvatarBadge(
                                          user: _previewUser,
                                          size: 46,
                                        ),
                                        const SizedBox(
                                          width: KharchaSpacing.s12,
                                        ),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Profile Avatar',
                                                style: KharchaTypography
                                                    .titleCard
                                                    .copyWith(
                                                  color: colors.textPrimary,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                'Select an avatar style below',
                                                style: KharchaTypography
                                                    .labelMeta
                                                    .copyWith(
                                                  color: colors.textSecondary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: KharchaSpacing.s12),
                                    _GenderPillSelector(
                                      selected: _selectedGender,
                                      enabled: !_isLoading,
                                      onChanged: (gender) {
                                        HapticFeedback.selectionClick();
                                        setState(
                                          () => _selectedGender = gender,
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: KharchaSpacing.s12),
                              TextField(
                                controller: _nameController,
                                enabled: !_isLoading,
                                textCapitalization: TextCapitalization.words,
                                textInputAction: TextInputAction.next,
                                onChanged: (_) => setState(() {}),
                                style: KharchaTypography.bodyDefault.copyWith(
                                  color: colors.textPrimary,
                                ),
                                decoration: _inputDecoration(
                                  colors,
                                  label: 'Full Name',
                                  hint: 'Aarav Sharma',
                                  prefixIcon: Icons.person_outline_rounded,
                                ),
                              ),
                              const SizedBox(height: KharchaSpacing.s12),
                            ],

                            // Pill Inputs
                            TextField(
                              controller: _emailController,
                              enabled: !_isLoading,
                              keyboardType: TextInputType.emailAddress,
                              autocorrect: false,
                              textInputAction: TextInputAction.next,
                              style: KharchaTypography.bodyDefault.copyWith(
                                color: colors.textPrimary,
                              ),
                              decoration: _inputDecoration(
                                colors,
                                label: 'Email',
                                hint: 'example@gmail.com',
                                prefixIcon: Icons.mail_outline_rounded,
                              ),
                            ),
                            const SizedBox(height: KharchaSpacing.s12),
                            TextField(
                              controller: _passwordController,
                              enabled: !_isLoading,
                              obscureText: _obscurePassword,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => _handleEmailSubmit(),
                              style: KharchaTypography.bodyDefault.copyWith(
                                color: colors.textPrimary,
                              ),
                              decoration: _inputDecoration(
                                colors,
                                label: 'Password',
                                hint: 'Enter your password',
                                prefixIcon: Icons.lock_outline_rounded,
                                suffixIcon: IconButton(
                                  onPressed: () => setState(
                                    () =>
                                        _obscurePassword = !_obscurePassword,
                                  ),
                                  tooltip: _obscurePassword
                                      ? 'Show password'
                                      : 'Hide password',
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                    size: 18,
                                    color: colors.textSecondary,
                                  ),
                                ),
                              ),
                            ),

                            // Remember & Forgot Row
                            if (!_isCreateAccount) ...[
                              const SizedBox(height: KharchaSpacing.s12),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Flexible(
                                    child: InkWell(
                                      onTap: _isLoading
                                          ? null
                                          : () {
                                              HapticFeedback.selectionClick();
                                              setState(
                                                () =>
                                                    _rememberMe = !_rememberMe,
                                              );
                                            },
                                      borderRadius: BorderRadius.circular(
                                        KharchaRadius.squircle,
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: KharchaSpacing.s4,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            SizedBox(
                                              width: 22,
                                              height: 22,
                                              child: Checkbox(
                                                value: _rememberMe,
                                                onChanged: _isLoading
                                                    ? null
                                                    : (value) {
                                                        HapticFeedback
                                                            .selectionClick();
                                                        setState(
                                                          () => _rememberMe =
                                                              value ?? false,
                                                        );
                                                      },
                                                activeColor:
                                                    colors.brandPrimary,
                                                checkColor:
                                                    colors.brandOnPrimary,
                                                side: BorderSide(
                                                  color: colors.borderHairline,
                                                  width: 1.5,
                                                ),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(5),
                                                ),
                                                materialTapTargetSize:
                                                    MaterialTapTargetSize
                                                        .shrinkWrap,
                                                visualDensity:
                                                    VisualDensity.compact,
                                              ),
                                            ),
                                            const SizedBox(
                                              width: KharchaSpacing.s8,
                                            ),
                                            Flexible(
                                              child: Text(
                                                'Remember me',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: KharchaTypography
                                                    .labelMeta
                                                    .copyWith(
                                                  color: colors.textSecondary,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: KharchaSpacing.s8),
                                  TextButton(
                                    onPressed: _isLoading
                                        ? null
                                        : _openForgotPasswordSheet,
                                    style: TextButton.styleFrom(
                                      foregroundColor: colors.brandPrimary,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: KharchaSpacing.s8,
                                        vertical: KharchaSpacing.s4,
                                      ),
                                      minimumSize: Size.zero,
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    child: Text(
                                      'Forgot password?',
                                      style: KharchaTypography.labelMeta
                                          .copyWith(
                                        color: colors.brandPrimary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],

                            // Inline Error Banner
                            if (_errorMessage != null) ...[
                              const SizedBox(height: KharchaSpacing.s12),
                              _InlineErrorBanner(message: _errorMessage!),
                            ],

                            const SizedBox(height: KharchaSpacing.s16),

                            // Primary Pill CTA
                            Center(
                              child: SizedBox(
                                height: 48,
                                child: FilledButton(
                                  onPressed:
                                      _isLoading ? null : _handleEmailSubmit,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: colors.brandPrimary,
                                    foregroundColor: colors.brandOnPrimary,
                                    minimumSize: const Size(220, 48),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: KharchaSpacing.s32,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(
                                        KharchaRadius.pill,
                                      ),
                                    ),
                                    textStyle: KharchaTypography.titleCard,
                                  ),
                                  child: _isLoading
                                      ? SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.2,
                                            color: colors.brandOnPrimary,
                                          ),
                                        )
                                      : Text(
                                          _isCreateAccount
                                              ? 'Create Account'
                                              : 'Sign In',
                                        ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: KharchaSpacing.s12),

                      // 2. Below the Card (on the deep backdrop)
                      Row(
                        children: [
                          Expanded(
                            child: Divider(
                              color:
                                  onBackdropSecondary.withValues(alpha: 0.32),
                              thickness: 1,
                              height: 1,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: KharchaSpacing.s12,
                            ),
                            child: Text(
                              'or',
                              style: KharchaTypography.labelMeta.copyWith(
                                color: onBackdropSecondary,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Divider(
                              color:
                                  onBackdropSecondary.withValues(alpha: 0.32),
                              thickness: 1,
                              height: 1,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: KharchaSpacing.s8),

                      _GoogleContinueButton(
                        isLoading: _isLoading,
                        onPressed: _handleGoogleSignIn,
                        labelColor: onBackdropPrimary,
                      ),
                      const SizedBox(height: KharchaSpacing.s8),

                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: KharchaSpacing.s4,
                        runSpacing: KharchaSpacing.s4,
                        children: [
                          Text(
                            _isCreateAccount
                                ? 'Already have an account?'
                                : "Don't have an account?",
                            style: KharchaTypography.bodyDefault.copyWith(
                              color: onBackdropSecondary,
                            ),
                          ),
                          TextButton(
                            onPressed: _isLoading
                                ? null
                                : () => _setMode(!_isCreateAccount),
                            style: TextButton.styleFrom(
                              foregroundColor: onBackdropAccent,
                              padding: const EdgeInsets.symmetric(
                                horizontal: KharchaSpacing.s8,
                                vertical: KharchaSpacing.s4,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: Text(
                              _isCreateAccount ? 'Sign In' : 'Create Account',
                              style: KharchaTypography.titleCard.copyWith(
                                color: onBackdropAccent,
                                fontWeight: FontWeight.w700,
                                decoration: isDark
                                    ? null
                                    : TextDecoration.underline,
                                decorationColor: onBackdropAccent,
                              ),
                            ),
                          ),
                        ],
                      ),

                      const Spacer(),
                      const SizedBox(height: KharchaSpacing.s16),

                      // Guest CTA + offline trust caption
                      Center(
                        child: TextButton(
                          onPressed:
                              _isLoading ? null : _handleContinueAsGuest,
                          style: TextButton.styleFrom(
                            foregroundColor: onBackdropPrimary,
                            padding: const EdgeInsets.symmetric(
                              horizontal: KharchaSpacing.s16,
                              vertical: KharchaSpacing.s8,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                KharchaRadius.pill,
                              ),
                            ),
                          ),
                          child: Text(
                            'Continue without an account',
                            style: KharchaTypography.labelMeta.copyWith(
                              color: onBackdropPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: KharchaSpacing.s4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.lock_outline_rounded,
                            size: 12,
                            color: onBackdropSecondary,
                          ),
                          const SizedBox(width: KharchaSpacing.s4),
                          Flexible(
                            child: Text(
                              '100% offline • Zero cloud telemetry',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: KharchaTypography.labelMeta.copyWith(
                                color: onBackdropSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: KharchaSpacing.s8),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ResetPasswordSheet extends StatefulWidget {
  final String initialEmail;
  final Future<void> Function(String email, String newPassword) onReset;

  const _ResetPasswordSheet({
    required this.initialEmail,
    required this.onReset,
  });

  @override
  State<_ResetPasswordSheet> createState() => _ResetPasswordSheetState();
}

class _ResetPasswordSheetState extends State<_ResetPasswordSheet> {
  late final TextEditingController _emailController;
  final _newPasswordController = TextEditingController();
  bool _obscure = true;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _emailController.dispose();
    _newPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    FocusScope.of(context).unfocus();
    final email = _emailController.text.trim();
    final password = _newPasswordController.text;

    if (email.isEmpty || !email.contains('@')) {
      setState(() => _error = 'Please enter a valid account email.');
      return;
    }
    if (password.length < 6) {
      setState(() => _error = 'New password must be at least 6 characters.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      await widget.onReset(email, password);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Could not update local password.');
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(KharchaRadius.button),
      borderSide: BorderSide(color: colors.borderHairline, width: 1),
    );

    return Container(
      padding: EdgeInsets.fromLTRB(
        KharchaSpacing.s24,
        KharchaSpacing.s16,
        KharchaSpacing.s24,
        KharchaSpacing.s24 + bottomInset,
      ),
      decoration: BoxDecoration(
        color: colors.surfacePrimary,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(KharchaRadius.bottomSheet),
        ),
        border: Border(
          top: BorderSide(color: colors.borderHairline, width: 1),
        ),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.borderHairline,
                  borderRadius: BorderRadius.circular(KharchaRadius.pill),
                ),
              ),
            ),
            const SizedBox(height: KharchaSpacing.s16),
            Text(
              'Reset Local Password',
              style: KharchaTypography.titleSection.copyWith(
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: KharchaSpacing.s8),
            Text(
              'Kharcha App stores your account offline on this device. Enter your registered email and a new password to reset it locally.',
              style: KharchaTypography.bodyDefault.copyWith(
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: KharchaSpacing.s16),
            if (_error != null) ...[
              _InlineErrorBanner(message: _error!),
              const SizedBox(height: KharchaSpacing.s12),
            ],
            TextField(
              controller: _emailController,
              enabled: !_submitting,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              textInputAction: TextInputAction.next,
              style: KharchaTypography.bodyDefault.copyWith(
                color: colors.textPrimary,
              ),
              decoration: InputDecoration(
                labelText: 'Account Email',
                hintText: 'example@gmail.com',
                labelStyle: KharchaTypography.labelMeta.copyWith(
                  color: colors.textSecondary,
                ),
                hintStyle: KharchaTypography.bodyDefault.copyWith(
                  color: colors.textTertiary,
                ),
                filled: true,
                fillColor: colors.surfaceSubtle,
                prefixIcon: Icon(
                  Icons.mail_outline_rounded,
                  size: 18,
                  color: colors.textSecondary,
                ),
                border: border,
                enabledBorder: border,
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(KharchaRadius.button),
                  borderSide: BorderSide(color: colors.borderFocus, width: 1.5),
                ),
              ),
            ),
            const SizedBox(height: KharchaSpacing.s12),
            TextField(
              controller: _newPasswordController,
              enabled: !_submitting,
              obscureText: _obscure,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              style: KharchaTypography.bodyDefault.copyWith(
                color: colors.textPrimary,
              ),
              decoration: InputDecoration(
                labelText: 'New Password',
                hintText: 'At least 6 characters',
                labelStyle: KharchaTypography.labelMeta.copyWith(
                  color: colors.textSecondary,
                ),
                hintStyle: KharchaTypography.bodyDefault.copyWith(
                  color: colors.textTertiary,
                ),
                filled: true,
                fillColor: colors.surfaceSubtle,
                prefixIcon: Icon(
                  Icons.lock_outline_rounded,
                  size: 18,
                  color: colors.textSecondary,
                ),
                suffixIcon: IconButton(
                  onPressed: () => setState(() => _obscure = !_obscure),
                  icon: Icon(
                    _obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 18,
                    color: colors.textSecondary,
                  ),
                ),
                border: border,
                enabledBorder: border,
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(KharchaRadius.button),
                  borderSide: BorderSide(color: colors.borderFocus, width: 1.5),
                ),
              ),
            ),
            const SizedBox(height: KharchaSpacing.s20),
            SizedBox(
              height: 52,
              child: FilledButton(
                onPressed: _submitting ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: colors.brandPrimary,
                  foregroundColor: colors.brandOnPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(KharchaRadius.pill),
                  ),
                  textStyle: KharchaTypography.titleCard,
                ),
                child: _submitting
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: colors.brandOnPrimary,
                        ),
                      )
                    : const Text('Update Password'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GoogleContinueButton extends StatelessWidget {
  final bool isLoading;
  final VoidCallback onPressed;
  final Color labelColor;

  const _GoogleContinueButton({
    required this.isLoading,
    required this.onPressed,
    required this.labelColor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final isDark = context.isDarkOled;

    return Center(
      child: Semantics(
        label: 'Continue with Google',
        button: true,
        child: Tooltip(
          message: 'Continue with Google',
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: isLoading ? null : onPressed,
              borderRadius: BorderRadius.circular(KharchaRadius.groupedList),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: KharchaSpacing.s16,
                  vertical: KharchaSpacing.s4,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: isDark
                            ? colors.surfaceElevated
                            : colors.surfacePrimary,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isDark
                              ? colors.borderHairline
                              : colors.brandOnPrimary.withValues(alpha: 0.25),
                          width: 1,
                        ),
                        boxShadow: isDark
                            ? null
                            : [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.14),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'G',
                        style: KharchaTypography.titleSection.copyWith(
                          color: colors.brandPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: KharchaSpacing.s4),
                    Text(
                      'Continue with Google',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KharchaTypography.labelMeta.copyWith(
                        color: labelColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InlineErrorBanner extends StatelessWidget {
  final String message;

  const _InlineErrorBanner({required this.message});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: KharchaSpacing.s12,
        vertical: KharchaSpacing.s12,
      ),
      decoration: BoxDecoration(
        color: colors.semanticDebitAlert.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(KharchaRadius.squircle),
        border: Border.all(
          color: colors.semanticDebitAlert.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.error_outline_rounded,
            size: 18,
            color: colors.semanticDebitAlert,
          ),
          const SizedBox(width: KharchaSpacing.s8),
          Expanded(
            child: Text(
              message,
              style: KharchaTypography.labelMeta.copyWith(
                color: colors.semanticDebitAlert,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GenderPillSelector extends StatelessWidget {
  final UserGender selected;
  final bool enabled;
  final ValueChanged<UserGender> onChanged;

  const _GenderPillSelector({
    required this.selected,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Row(
      children: [
        Expanded(
          child: _GenderPill(
            label: 'Male',
            icon: Icons.face_rounded,
            accentColor: const Color(0xFF3B76D6),
            selected: selected == UserGender.male,
            enabled: enabled,
            onTap: () => onChanged(UserGender.male),
          ),
        ),
        const SizedBox(width: KharchaSpacing.s8),
        Expanded(
          child: _GenderPill(
            label: 'Female',
            icon: Icons.face_3_rounded,
            accentColor: const Color(0xFFC75B8A),
            selected: selected == UserGender.female,
            enabled: enabled,
            onTap: () => onChanged(UserGender.female),
          ),
        ),
        const SizedBox(width: KharchaSpacing.s8),
        Expanded(
          child: _GenderPill(
            label: 'Other',
            icon: Icons.person_rounded,
            accentColor: colors.brandPrimary,
            selected: selected == UserGender.other,
            enabled: enabled,
            onTap: () => onChanged(UserGender.other),
          ),
        ),
      ],
    );
  }
}

class _GenderPill extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color accentColor;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  const _GenderPill({
    required this.label,
    required this.icon,
    required this.accentColor,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(KharchaRadius.pill),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(
            horizontal: KharchaSpacing.s8,
            vertical: KharchaSpacing.s8,
          ),
          decoration: BoxDecoration(
            color: selected
                ? accentColor.withValues(alpha: 0.12)
                : colors.surfaceSubtle,
            borderRadius: BorderRadius.circular(KharchaRadius.pill),
            border: Border.all(
              color: selected ? accentColor : colors.borderHairline,
              width: 1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? accentColor : colors.textSecondary,
              ),
              const SizedBox(width: KharchaSpacing.s4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KharchaTypography.labelMeta.copyWith(
                    color: selected ? accentColor : colors.textSecondary,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
