import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/services/auth_service.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/theme/passbook.dart';

/// Local-first authentication on a full paper page.
///
/// Supports unified email + password sign-in (auto-creating a local account on
/// first sign-in), persisted "Remember me", local password reset, 1-tap Google
/// sign-in, and zero-lock-in guest access. No backdrop art, no glass card.
class LoginScreen extends ConsumerStatefulWidget {
  final VoidCallback? onAuthenticated;

  const LoginScreen({super.key, this.onAuthenticated});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  static const String _rememberMeKey = 'auth_remember_me';
  static const String _rememberedEmailKey = 'auth_remembered_email';

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _rememberMe = false;
  bool _isLoading = false;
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
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleGoogleSignIn() async {
    if (_isLoading) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await ref.read(authUserProvider.notifier).signInWithGoogle();
      if (!mounted) return;
      widget.onAuthenticated?.call();
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(
        () =>
            _errorMessage = 'Could not sign in with Google. Please try again.',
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

    if (email.isEmpty || !email.contains('@')) {
      setState(() => _errorMessage = 'Please enter a valid email address.');
      return;
    }
    if (password.length < 6) {
      setState(() => _errorMessage = 'Password must be at least 6 characters.');
      return;
    }

    HapticFeedback.mediumImpact();
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await ref
          .read(authUserProvider.notifier)
          .signInOrRegisterWithEmail(email: email, password: password);
      _persistRememberMe(email);
      if (!mounted) return;
      widget.onAuthenticated?.call();
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(
        () =>
            _errorMessage = 'Authentication failed. Please check your details.',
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
      await ref.read(authUserProvider.notifier).continueAsGuest();
      if (!mounted) return;
      widget.onAuthenticated?.call();
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(
        () =>
            _errorMessage = 'Could not start guest session. Please try again.',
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
      builder:
          (sheetContext) => _ResetPasswordSheet(
            initialEmail: _emailController.text.trim(),
            onReset:
                (email, newPassword) => ref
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

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);

    return Scaffold(
      backgroundColor: colors.bgCanvas,
      body: SafeArea(
        child: LayoutBuilder(
          builder:
              (context, constraints) => SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  KharchaSpacing.s24,
                  KharchaSpacing.s16,
                  KharchaSpacing.s24,
                  KharchaSpacing.s24,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: 420,
                      minHeight:
                          constraints.maxHeight -
                          (KharchaSpacing.s32 + KharchaSpacing.s8),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        // Wordmark as a stamp, not a branded card.
                        Row(
                          children: [
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(
                                  KharchaRadius.squircle,
                                ),
                                border: Border.all(
                                  color: colors.borderHairline,
                                  width: 1,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Icon(
                                Icons.menu_book_outlined,
                                size: 17,
                                color: colors.brandPrimary,
                              ),
                            ),
                            const SizedBox(width: KharchaSpacing.s12),
                            Text(
                              'KharchaLens',
                              style: KharchaTypography.titleCard.copyWith(
                                color: colors.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: KharchaSpacing.s48),

                        Text(
                          'Your money,\nin plain sight.',
                          style: KharchaTypography.displaySerif.copyWith(
                            color: colors.textPrimary,
                            fontSize: 42,
                          ),
                        ),
                        const SizedBox(height: KharchaSpacing.s12),
                        Text(
                          'Every UPI alert parsed on this device.',
                          style: KharchaTypography.bodyDefault.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: KharchaSpacing.s32),

                        TextField(
                          controller: _emailController,
                          enabled: !_isLoading,
                          keyboardType: TextInputType.emailAddress,
                          autocorrect: false,
                          textInputAction: TextInputAction.next,
                          style: KharchaTypography.bodyDefault.copyWith(
                            color: colors.textPrimary,
                          ),
                          decoration: _hairlineField(
                            colors,
                            label: 'Email',
                            hint: 'example@gmail.com',
                            prefixIcon: Icons.mail_outline_rounded,
                          ),
                        ),
                        const SizedBox(height: KharchaSpacing.s8),
                        TextField(
                          controller: _passwordController,
                          enabled: !_isLoading,
                          obscureText: _obscurePassword,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _handleEmailSubmit(),
                          style: KharchaTypography.bodyDefault.copyWith(
                            color: colors.textPrimary,
                          ),
                          decoration: _hairlineField(
                            colors,
                            label: 'Password',
                            hint: 'Enter your password',
                            prefixIcon: Icons.lock_outline_rounded,
                            suffixIcon: IconButton(
                              onPressed:
                                  () => setState(
                                    () => _obscurePassword = !_obscurePassword,
                                  ),
                              tooltip:
                                  _obscurePassword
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

                        const SizedBox(height: KharchaSpacing.s8),
                        Row(
                          children: [
                            Expanded(
                              child: InkWell(
                                onTap:
                                    _isLoading
                                        ? null
                                        : () {
                                          HapticFeedback.selectionClick();
                                          setState(
                                            () => _rememberMe = !_rememberMe,
                                          );
                                        },
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minHeight: 48,
                                  ),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: Checkbox(
                                          value: _rememberMe,
                                          onChanged:
                                              _isLoading
                                                  ? null
                                                  : (value) {
                                                    HapticFeedback.selectionClick();
                                                    setState(
                                                      () =>
                                                          _rememberMe =
                                                              value ?? false,
                                                    );
                                                  },
                                          activeColor: colors.brandPrimary,
                                          checkColor: colors.brandOnPrimary,
                                          side: BorderSide(
                                            color: colors.borderHairline,
                                            width: 1.2,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              2,
                                            ),
                                          ),
                                          materialTapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                          visualDensity: VisualDensity.compact,
                                        ),
                                      ),
                                      const SizedBox(width: KharchaSpacing.s8),
                                      Flexible(
                                        child: Text(
                                          'Remember me',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: KharchaTypography.labelMeta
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
                            TextButton(
                              onPressed:
                                  _isLoading ? null : _openForgotPasswordSheet,
                              style: TextButton.styleFrom(
                                foregroundColor: colors.textSecondary,
                                minimumSize: const Size(48, 48),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: KharchaSpacing.s8,
                                ),
                              ),
                              child: Text(
                                'Forgot password?',
                                style: KharchaTypography.labelMeta.copyWith(
                                  color: colors.textSecondary,
                                  decoration: TextDecoration.underline,
                                  decorationColor: colors.borderHairline,
                                ),
                              ),
                            ),
                          ],
                        ),

                        if (_errorMessage != null) ...[
                          const SizedBox(height: KharchaSpacing.s12),
                          _InlineErrorBanner(message: _errorMessage!),
                        ],

                        const SizedBox(height: KharchaSpacing.s16),
                        LedgerButton(
                          label: _isLoading ? 'Signing in…' : 'Sign In',
                          onTap: _isLoading ? null : _handleEmailSubmit,
                        ),

                        const SizedBox(height: KharchaSpacing.s24),
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                height: 0.75,
                                color: colors.borderHairline,
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: KharchaSpacing.s12,
                              ),
                              child: Text(
                                'or',
                                style: KharchaTypography.labelCaps.copyWith(
                                  color: colors.textTertiary,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Container(
                                height: 0.75,
                                color: colors.borderHairline,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: KharchaSpacing.s16),
                        _GoogleContinueButton(
                          isLoading: _isLoading,
                          onPressed: _handleGoogleSignIn,
                        ),
                        const SizedBox(height: KharchaSpacing.s16),
                        Center(
                          child: TextButton(
                            onPressed:
                                _isLoading ? null : _handleContinueAsGuest,
                            style: TextButton.styleFrom(
                              foregroundColor: colors.textSecondary,
                              minimumSize: const Size(48, 48),
                            ),
                            child: Text(
                              'Continue without an account',
                              style: KharchaTypography.labelMeta.copyWith(
                                color: colors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: KharchaSpacing.s24),
                        Center(
                          child: Text(
                            '100% ON-DEVICE · NO CLOUD',
                            textAlign: TextAlign.center,
                            style: KharchaTypography.labelCaps.copyWith(
                              color: colors.textTertiary,
                              letterSpacing: 0.6,
                            ),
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

InputDecoration _hairlineField(
  KharchaColors colors, {
  required String label,
  required String hint,
  required IconData prefixIcon,
  Widget? suffixIcon,
}) {
  final border = UnderlineInputBorder(
    borderSide: BorderSide(color: colors.borderHairline, width: 1),
  );
  return InputDecoration(
    labelText: label,
    hintText: hint,
    labelStyle: KharchaTypography.labelCaps.copyWith(
      color: colors.textTertiary,
      letterSpacing: 0.5,
    ),
    floatingLabelStyle: KharchaTypography.labelCaps.copyWith(
      color: colors.textSecondary,
      letterSpacing: 0.5,
    ),
    hintStyle: KharchaTypography.bodyDefault.copyWith(
      color: colors.textTertiary,
    ),
    filled: false,
    prefixIcon: Icon(prefixIcon, size: 18, color: colors.textSecondary),
    prefixIconConstraints: const BoxConstraints(minWidth: 32, minHeight: 48),
    suffixIcon: suffixIcon,
    contentPadding: const EdgeInsets.symmetric(vertical: KharchaSpacing.s12),
    border: border,
    enabledBorder: border,
    focusedBorder: UnderlineInputBorder(
      borderSide: BorderSide(color: colors.brandPrimary, width: 1.5),
    ),
  );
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

    return Container(
      padding: EdgeInsets.fromLTRB(
        KharchaSpacing.s24,
        KharchaSpacing.s8,
        KharchaSpacing.s24,
        KharchaSpacing.s24 + bottomInset,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceElevated,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(KharchaRadius.bottomSheet),
        ),
        border: Border.all(color: colors.borderHairline, width: 1),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 32,
                height: 2,
                color: colors.borderHairline,
              ),
            ),
            const SizedBox(height: KharchaSpacing.s16),
            Text(
              'Reset Local Password',
              style: KharchaTypography.displaySerif.copyWith(
                color: colors.textPrimary,
                fontSize: 26,
              ),
            ),
            const SizedBox(height: KharchaSpacing.s8),
            Text(
              'Your account lives offline on this device. Enter your registered '
              'email and a new password to reset it locally.',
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
              decoration: _hairlineField(
                colors,
                label: 'Account Email',
                hint: 'example@gmail.com',
                prefixIcon: Icons.mail_outline_rounded,
              ),
            ),
            const SizedBox(height: KharchaSpacing.s8),
            TextField(
              controller: _newPasswordController,
              enabled: !_submitting,
              obscureText: _obscure,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              style: KharchaTypography.bodyDefault.copyWith(
                color: colors.textPrimary,
              ),
              decoration: _hairlineField(
                colors,
                label: 'New Password',
                hint: 'At least 6 characters',
                prefixIcon: Icons.lock_outline_rounded,
                suffixIcon: IconButton(
                  tooltip: _obscure ? 'Show password' : 'Hide password',
                  onPressed: () => setState(() => _obscure = !_obscure),
                  icon: Icon(
                    _obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 18,
                    color: colors.textSecondary,
                  ),
                ),
              ),
            ),
            const SizedBox(height: KharchaSpacing.s24),
            LedgerButton(
              label: _submitting ? 'Updating…' : 'Update Password',
              onTap: _submitting ? null : _submit,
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

  const _GoogleContinueButton({
    required this.isLoading,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);

    return Semantics(
      label: 'Continue with Google',
      button: true,
      child: Tooltip(
        message: 'Continue with Google',
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: isLoading ? null : onPressed,
            borderRadius: BorderRadius.circular(KharchaRadius.button),
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(
                horizontal: KharchaSpacing.s16,
                vertical: KharchaSpacing.s8,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(KharchaRadius.button),
                border: Border.all(color: colors.borderHairline, width: 1),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: colors.borderHairline),
                    ),
                    child: Text(
                      'G',
                      style: KharchaTypography.titleCard.copyWith(
                        color: colors.brandPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: KharchaSpacing.s12),
                  Flexible(
                    child: Text(
                      'Continue with Google',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KharchaTypography.titleCard.copyWith(
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                ],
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
        borderRadius: BorderRadius.circular(KharchaRadius.squircle),
        border: Border.all(
          color: colors.semanticDebitAlert.withValues(alpha: 0.45),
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
