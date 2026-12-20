import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/services/auth_service.dart';
import 'package:kharcha_lens/app/services/firebase_sync_service.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/widgets/pressable_scale.dart';

/// Kharcha authentication screen requiring explicit account sign-in or creation.
///
/// Supports explicit Sign In and Create Account tabs with email + password,
/// persisted "Remember me", local/cloud password reset, and 1-tap Google sign-in.
class LoginScreen extends ConsumerStatefulWidget {
  final VoidCallback? onAuthenticated;
  final bool? isFirebaseModeOverride;

  const LoginScreen({
    super.key,
    this.onAuthenticated,
    this.isFirebaseModeOverride,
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
      repo.setSetting(_rememberMeKey, _rememberMe ? 'true' : 'false');
      repo.setSetting(_rememberedEmailKey, _rememberMe ? email.trim() : '');
    } catch (_) {}
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _runAuthAction(
    Future<void> Function() action, {
    required String fallbackError,
  }) async {
    if (_isLoading) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      await action();
      if (!mounted) return;
      widget.onAuthenticated?.call();
    } on AuthException catch (e) {
      if (mounted) setState(() => _errorMessage = e.message);
    } catch (_) {
      if (mounted) setState(() => _errorMessage = fallbackError);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleGoogleSignIn() async {
    HapticFeedback.mediumImpact();
    await _runAuthAction(
      () => ref.read(authUserProvider.notifier).signInWithGoogle(),
      fallbackError: 'Could not sign in with Google. Please try again.',
    );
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
    await _runAuthAction(
      () => _submitCredentials(email: email, password: password),
      fallbackError: 'Authentication failed. Please check your details.',
    );
  }

  Future<void> _submitCredentials({
    required String email,
    required String password,
  }) async {
    final notifier = ref.read(authUserProvider.notifier);
    if (_isCreateAccount) {
      final rawName = _nameController.text.trim();
      final displayName =
          rawName.isNotEmpty ? rawName : _deriveDisplayNameFromEmail(email);
      await notifier.signUpWithEmail(
        displayName: displayName,
        email: email,
        password: password,
        gender: UserGender.other,
      );
      return;
    }
    await notifier.signInWithEmail(email: email, password: password);
    _persistRememberMe(email);
  }

  String _deriveDisplayNameFromEmail(String email) {
    final localPart = email.trim().toLowerCase().split('@').first;
    final words = localPart
        .split(RegExp(r'[._\-+]+'))
        .where((w) => w.isNotEmpty)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
        .toList();
    return words.isEmpty ? 'KharchaLens User' : words.join(' ');
  }

  Future<void> _openForgotPasswordSheet() async {
    if (_isLoading) return;
    HapticFeedback.selectionClick();
    final isFirebase =
        widget.isFirebaseModeOverride ?? FirebaseSyncService.isFirebaseReady;
    final updated = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ResetPasswordSheet(
        initialEmail: _emailController.text.trim(),
        isFirebaseMode: isFirebase,
        onReset: (email, newPassword) => ref
            .read(authUserProvider.notifier)
            .resetLocalPassword(email: email, newPassword: newPassword),
      ),
    );
    if (updated == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isFirebase
                ? 'Password reset link sent. Check your email.'
                : 'Password reset completed. You can now sign in.',
          ),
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
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.all(KharchaSpacing.s20),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 420,
                  minHeight: constraints.maxHeight - KharchaSpacing.s48,
                ),
                child: _buildContentColumn(colors),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContentColumn(KharchaColors colors) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _BrandHeaderBlock(),
        const SizedBox(height: KharchaSpacing.s24),
        _AuthCard(
          isCreateAccount: _isCreateAccount,
          nameController: _nameController,
          emailController: _emailController,
          passwordController: _passwordController,
          obscurePassword: _obscurePassword,
          rememberMe: _rememberMe,
          isLoading: _isLoading,
          errorMessage: _errorMessage,
          onModeChanged: _handleModeChanged,
          onToggleObscure: () =>
              setState(() => _obscurePassword = !_obscurePassword),
          onToggleRemember: (v) {
            HapticFeedback.selectionClick();
            setState(() => _rememberMe = v);
          },
          onForgotPassword: _openForgotPasswordSheet,
          onSubmit: _handleEmailSubmit,
        ),
        const SizedBox(height: KharchaSpacing.s20),
        const _OrDivider(),
        const SizedBox(height: KharchaSpacing.s16),
        _GoogleContinueButton(
          isLoading: _isLoading,
          onPressed: _handleGoogleSignIn,
        ),
        const SizedBox(height: KharchaSpacing.s20),
        Center(
          child: Text(
            'REAL-TIME CLOUD SYNC · MULTI-DEVICE',
            textAlign: TextAlign.center,
            style: KharchaTypography.labelCaps.copyWith(
              color: colors.textTertiary,
              letterSpacing: 0.6,
            ),
          ),
        ),
      ],
    );
  }

  void _handleModeChanged(bool createAccount) {
    if (_isLoading || _isCreateAccount == createAccount) return;
    HapticFeedback.selectionClick();
    setState(() {
      _isCreateAccount = createAccount;
      _errorMessage = null;
    });
  }
}

class _BrandHeaderBlock extends StatelessWidget {
  const _BrandHeaderBlock();

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: colors.brandTint,
                borderRadius: BorderRadius.circular(KharchaRadius.squircle),
                border: Border.all(
                  color: colors.brandPrimary.withValues(alpha: 0.3),
                ),
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.account_balance_wallet_rounded,
                size: 18,
                color: colors.brandPrimary,
              ),
            ),
            const SizedBox(width: KharchaSpacing.s12),
            Text(
              'KharchaLens',
              style: KharchaTypography.displayHero.copyWith(
                color: colors.textPrimary,
                fontSize: 30,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: KharchaSpacing.s12),
        const _OfflineTrustPill(),
      ],
    );
  }
}

class _OfflineTrustPill extends StatelessWidget {
  const _OfflineTrustPill();

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: KharchaSpacing.s12,
        vertical: KharchaSpacing.s8,
      ),
      decoration: BoxDecoration(
        color: colors.brandTint,
        borderRadius: BorderRadius.circular(KharchaRadius.pill),
        border: Border.all(
          color: colors.brandPrimary.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.verified_user_outlined,
            size: 14,
            color: colors.brandPrimary,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              FirebaseSyncService.isFirebaseReady
                  ? 'Cloud backend connected · Firebase Auth & Sync'
                  : '100% offline-first · on-device UPI ledger',
              style: KharchaTypography.labelMeta.copyWith(
                color: colors.brandPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AuthModeSwitch extends StatelessWidget {
  final bool isCreateAccount;
  final bool isLoading;
  final ValueChanged<bool> onChanged;

  const _AuthModeSwitch({
    required this.isCreateAccount,
    required this.isLoading,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(KharchaRadius.pill),
        border: Border.all(color: colors.borderHairline, width: 1),
      ),
      child: Row(
        children: [
          _AuthModeSegment(
            label: 'Sign In',
            selected: !isCreateAccount,
            onTap: isLoading ? null : () => onChanged(false),
          ),
          _AuthModeSegment(
            label: 'Create Account',
            selected: isCreateAccount,
            onTap: isLoading ? null : () => onChanged(true),
          ),
        ],
      ),
    );
  }
}

class _AuthModeSegment extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  const _AuthModeSegment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        child: PressableScale(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            constraints: const BoxConstraints(minHeight: 44),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? colors.brandPrimary : Colors.transparent,
              borderRadius: BorderRadius.circular(KharchaRadius.pill),
            ),
            child: Text(
              label,
              style: KharchaTypography.labelMeta.copyWith(
                color: selected ? colors.brandOnPrimary : colors.textSecondary,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AuthCard extends StatelessWidget {
  final bool isCreateAccount;
  final TextEditingController nameController;
  final TextEditingController emailController;
  final TextEditingController passwordController;
  final bool obscurePassword;
  final bool rememberMe;
  final bool isLoading;
  final String? errorMessage;
  final ValueChanged<bool> onModeChanged;
  final VoidCallback onToggleObscure;
  final ValueChanged<bool> onToggleRemember;
  final VoidCallback onForgotPassword;
  final VoidCallback onSubmit;

  const _AuthCard({
    required this.isCreateAccount,
    required this.nameController,
    required this.emailController,
    required this.passwordController,
    required this.obscurePassword,
    required this.rememberMe,
    required this.isLoading,
    required this.errorMessage,
    required this.onModeChanged,
    required this.onToggleObscure,
    required this.onToggleRemember,
    required this.onForgotPassword,
    required this.onSubmit,
  });

  String get _submitLabel {
    if (isLoading) {
      return isCreateAccount ? 'Creating account…' : 'Signing in…';
    }
    return isCreateAccount ? 'Create Account' : 'Sign In';
  }

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Container(
      padding: const EdgeInsets.all(KharchaSpacing.s20),
      decoration: BoxDecoration(
        color: colors.surfacePrimary,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colors.borderHairline, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _AuthModeSwitch(
            isCreateAccount: isCreateAccount,
            isLoading: isLoading,
            onChanged: onModeChanged,
          ),
          const SizedBox(height: KharchaSpacing.s16),
          if (isCreateAccount) ...[
            _buildNameField(colors),
            const SizedBox(height: KharchaSpacing.s12),
          ],
          _buildEmailField(colors),
          const SizedBox(height: KharchaSpacing.s12),
          _buildPasswordField(colors),
          if (!isCreateAccount) ...[
            const SizedBox(height: KharchaSpacing.s8),
            _RememberForgotRow(
              rememberMe: rememberMe,
              isLoading: isLoading,
              onToggleRemember: onToggleRemember,
              onForgotPassword: onForgotPassword,
            ),
          ],
          if (errorMessage != null) ...[
            const SizedBox(height: KharchaSpacing.s12),
            _InlineErrorBanner(message: errorMessage!),
          ],
          const SizedBox(height: KharchaSpacing.s16),
          _PillFilledButton(
            label: _submitLabel,
            onPressed: isLoading ? null : onSubmit,
          ),
        ],
      ),
    );
  }

  Widget _buildNameField(KharchaColors colors) {
    return TextField(
      controller: nameController,
      enabled: !isLoading,
      textCapitalization: TextCapitalization.words,
      textInputAction: TextInputAction.next,
      style: KharchaTypography.bodyDefault.copyWith(color: colors.textPrimary),
      decoration: _roundedField(
        colors,
        label: 'Full Name',
        hint: 'Optional · e.g. Ananya Sharma',
        prefixIcon: Icons.person_outline_rounded,
      ),
    );
  }

  Widget _buildEmailField(KharchaColors colors) {
    return TextField(
      controller: emailController,
      enabled: !isLoading,
      keyboardType: TextInputType.emailAddress,
      autocorrect: false,
      textInputAction: TextInputAction.next,
      style: KharchaTypography.bodyDefault.copyWith(color: colors.textPrimary),
      decoration: _roundedField(
        colors,
        label: 'Email',
        hint: 'example@gmail.com',
        prefixIcon: Icons.mail_outline_rounded,
      ),
    );
  }

  Widget _buildPasswordField(KharchaColors colors) {
    return TextField(
      controller: passwordController,
      enabled: !isLoading,
      obscureText: obscurePassword,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => onSubmit(),
      style: KharchaTypography.bodyDefault.copyWith(color: colors.textPrimary),
      decoration: _roundedField(
        colors,
        label: 'Password',
        hint: isCreateAccount ? 'At least 6 characters' : 'Enter your password',
        prefixIcon: Icons.lock_outline_rounded,
        suffixIcon: IconButton(
          onPressed: onToggleObscure,
          tooltip: obscurePassword ? 'Show password' : 'Hide password',
          icon: Icon(
            obscurePassword
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
            size: 18,
            color: colors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _RememberForgotRow extends StatelessWidget {
  final bool rememberMe;
  final bool isLoading;
  final ValueChanged<bool> onToggleRemember;
  final VoidCallback onForgotPassword;

  const _RememberForgotRow({
    required this.rememberMe,
    required this.isLoading,
    required this.onToggleRemember,
    required this.onForgotPassword,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Row(
      children: [
        Expanded(
          child: _RememberCheckboxTile(
            rememberMe: rememberMe,
            isLoading: isLoading,
            onToggle: onToggleRemember,
          ),
        ),
        TextButton(
          onPressed: isLoading ? null : onForgotPassword,
          style: TextButton.styleFrom(
            foregroundColor: colors.brandPrimary,
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: KharchaSpacing.s8),
          ),
          child: Text(
            'Forgot password?',
            style: KharchaTypography.labelMeta.copyWith(
              color: colors.brandPrimary,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}

class _RememberCheckboxTile extends StatelessWidget {
  final bool rememberMe;
  final bool isLoading;
  final ValueChanged<bool> onToggle;

  const _RememberCheckboxTile({
    required this.rememberMe,
    required this.isLoading,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: isLoading ? null : () => onToggle(!rememberMe),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            SizedBox(
              width: 20,
              height: 20,
              child: Checkbox(
                value: rememberMe,
                onChanged: isLoading ? null : (v) => onToggle(v ?? false),
                activeColor: colors.brandPrimary,
                checkColor: colors.brandOnPrimary,
                side: BorderSide(color: colors.borderHairline, width: 1.2),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(5),
                ),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
            ),
            const SizedBox(width: KharchaSpacing.s8),
            Flexible(
              child: Text(
                'Remember me',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: KharchaTypography.labelMeta.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PillFilledButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;

  const _PillFilledButton({required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return PressableScale(
      onTap: onPressed,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          backgroundColor: colors.brandPrimary,
          foregroundColor: colors.brandOnPrimary,
          disabledBackgroundColor: colors.brandPrimary.withValues(alpha: 0.45),
          disabledForegroundColor: colors.brandOnPrimary,
          shape: const StadiumBorder(),
        ),
        child: Text(
          label,
          style: KharchaTypography.titleCard.copyWith(
            color: colors.brandOnPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _OrDivider extends StatelessWidget {
  const _OrDivider();

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Row(
      children: [
        Expanded(child: Divider(height: 1, color: colors.borderHairline)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: KharchaSpacing.s12),
          child: Text(
            'or',
            style: KharchaTypography.labelCaps.copyWith(
              color: colors.textTertiary,
            ),
          ),
        ),
        Expanded(child: Divider(height: 1, color: colors.borderHairline)),
      ],
    );
  }
}

InputDecoration _roundedField(
  KharchaColors colors, {
  required String label,
  required String hint,
  required IconData prefixIcon,
  Widget? suffixIcon,
}) {
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: BorderSide(color: colors.borderHairline, width: 1),
  );
  return InputDecoration(
    labelText: label,
    hintText: hint,
    labelStyle: KharchaTypography.labelMeta.copyWith(color: colors.textSecondary),
    hintStyle: KharchaTypography.bodyDefault.copyWith(color: colors.textTertiary),
    filled: true,
    fillColor: colors.surfaceSubtle.withValues(alpha: 0.5),
    prefixIcon: Icon(prefixIcon, size: 18, color: colors.textSecondary),
    suffixIcon: suffixIcon,
    contentPadding: const EdgeInsets.symmetric(
      horizontal: KharchaSpacing.s16,
      vertical: KharchaSpacing.s12,
    ),
    border: border,
    enabledBorder: border,
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: colors.brandPrimary, width: 1.5),
    ),
  );
}

class _ResetPasswordSheet extends StatefulWidget {
  final String initialEmail;
  final bool isFirebaseMode;
  final Future<void> Function(String email, String newPassword) onReset;

  const _ResetPasswordSheet({
    required this.initialEmail,
    required this.isFirebaseMode,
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
    if (!widget.isFirebaseMode && password.length < 6) {
      setState(() => _error = 'New password must be at least 6 characters.');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.onReset(email, widget.isFirebaseMode ? '' : password);
      if (mounted) Navigator.of(context).pop(true);
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not reset password.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final subtitle = widget.isFirebaseMode
        ? "We'll send a password reset link to your email (also lets Google-signed-in accounts set an email password)."
        : 'Enter your registered email and a new password to reset it locally.';
    final buttonLabel = widget.isFirebaseMode
        ? (_submitting ? 'Sending…' : 'Send Reset Link')
        : (_submitting ? 'Updating…' : 'Update Password');
    return Container(
      padding: EdgeInsets.fromLTRB(
        KharchaSpacing.s20,
        KharchaSpacing.s8,
        KharchaSpacing.s20,
        KharchaSpacing.s24 + bottomInset,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceElevated,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border.all(color: colors.borderHairline, width: 1),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ResetSheetHeader(
              title: widget.isFirebaseMode
                  ? 'Reset Password'
                  : 'Reset Local Password',
              onClose: () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: KharchaSpacing.s8),
            Text(
              subtitle,
              style: KharchaTypography.bodyDefault.copyWith(
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: KharchaSpacing.s16),
            if (_error != null) ...[
              _InlineErrorBanner(message: _error!),
              const SizedBox(height: KharchaSpacing.s12),
            ],
            _buildResetFields(colors),
            const SizedBox(height: KharchaSpacing.s20),
            _PillFilledButton(
              label: buttonLabel,
              onPressed: _submitting ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResetFields(KharchaColors colors) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _emailController,
          enabled: !_submitting,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          textInputAction: widget.isFirebaseMode
              ? TextInputAction.done
              : TextInputAction.next,
          onSubmitted: widget.isFirebaseMode ? (_) => _submit() : null,
          style: KharchaTypography.bodyDefault.copyWith(color: colors.textPrimary),
          decoration: _roundedField(
            colors,
            label: 'Account Email',
            hint: 'example@gmail.com',
            prefixIcon: Icons.mail_outline_rounded,
          ),
        ),
        if (!widget.isFirebaseMode) ...[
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
            decoration: _roundedField(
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
        ],
      ],
    );
  }
}

class _ResetSheetHeader extends StatelessWidget {
  final String title;
  final VoidCallback onClose;

  const _ResetSheetHeader({required this.title, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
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
        const SizedBox(height: KharchaSpacing.s8),
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: KharchaTypography.titleSection.copyWith(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            PressableScale(
              onTap: onClose,
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: colors.surfaceSubtle,
                  shape: BoxShape.circle,
                  border: Border.all(color: colors.borderHairline),
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.close_rounded,
                  size: 20,
                  color: colors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ],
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
        child: PressableScale(
          onTap: isLoading ? null : onPressed,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(
              horizontal: KharchaSpacing.s16,
              vertical: KharchaSpacing.s8,
            ),
            decoration: BoxDecoration(
              color: colors.surfacePrimary,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colors.borderHairline, width: 1),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const _GoogleBadge(),
                const SizedBox(width: KharchaSpacing.s12),
                Flexible(
                  child: Text(
                    'Continue with Google',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KharchaTypography.titleCard.copyWith(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GoogleBadge extends StatelessWidget {
  const _GoogleBadge();

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Container(
      width: 24,
      height: 24,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colors.brandTint,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        'G',
        style: KharchaTypography.titleCard.copyWith(
          color: colors.brandPrimary,
          fontWeight: FontWeight.w700,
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
        color: colors.semanticDebitAlert.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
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
