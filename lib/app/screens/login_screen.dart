import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/services/auth_service.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/widgets/user_avatar_badge.dart';

/// Production-grade, local-first authentication screen for KharchaLens.
///
/// Supports 1-tap Google sign-in, email + password sign-in or account creation
/// with a live gender-aware [UserAvatarBadge] preview, and zero-lock-in guest
/// access.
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
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isCreateAccount = false;
  bool _obscurePassword = true;
  bool _isLoading = false;
  UserGender _selectedGender = UserGender.other;
  String? _errorMessage;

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

  InputDecoration _inputDecoration(
    KharchaColors colors, {
    required String label,
    required String hint,
    required IconData prefixIcon,
    Widget? suffixIcon,
  }) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(KharchaRadius.button),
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
        horizontal: KharchaSpacing.s16,
        vertical: KharchaSpacing.s16,
      ),
      border: border,
      enabledBorder: border,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(KharchaRadius.button),
        borderSide: BorderSide(color: colors.borderFocus, width: 1.5),
      ),
    );
  }

  AuthUser get _previewUser => AuthUser(
        uid: 'preview',
        displayName: _nameController.text.trim().isEmpty
            ? 'KharchaLens User'
            : _nameController.text.trim(),
        gender: _selectedGender,
        providerType: AuthProviderType.email,
        createdAtMs: 0,
      );

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);

    return Scaffold(
      backgroundColor: colors.bgCanvas,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: KharchaSpacing.s24,
              vertical: KharchaSpacing.s20,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 440,
                  minHeight: constraints.maxHeight - KharchaSpacing.s20 * 2,
                ),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: KharchaSpacing.s12),

                      // 1. Top brand mark & calm headline
                      Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: colors.brandTint,
                              borderRadius: BorderRadius.circular(
                                KharchaRadius.squircle,
                              ),
                              border: Border.all(
                                color: colors.brandPrimary
                                    .withValues(alpha: 0.18),
                                width: 1,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              Icons.account_balance_wallet_rounded,
                              color: colors.brandPrimary,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: KharchaSpacing.s12),
                          Text(
                            'KharchaLens',
                            style: KharchaTypography.titleSection.copyWith(
                              color: colors.textPrimary,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.4,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: KharchaSpacing.s24),

                      Text(
                        _isCreateAccount
                            ? 'Create your account'
                            : 'Your money, strictly on-device.',
                        style: KharchaTypography.displayHero.copyWith(
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: KharchaSpacing.s8),
                      Text(
                        _isCreateAccount
                            ? 'Personalize your local profile in seconds.'
                            : 'Sign in to access your KharchaLens ledger.',
                        style: KharchaTypography.bodyDefault.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: KharchaSpacing.s24),

                      // 2. Primary 1-tap Google CTA
                      _GoogleContinueButton(
                        isLoading: _isLoading,
                        onPressed: _handleGoogleSignIn,
                      ),
                      const SizedBox(height: KharchaSpacing.s20),

                      // 3. Clean "or" hairline divider
                      Row(
                        children: [
                          Expanded(
                            child: Divider(
                              color: colors.borderHairline,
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
                                color: colors.textTertiary,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Divider(
                              color: colors.borderHairline,
                              thickness: 1,
                              height: 1,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: KharchaSpacing.s20),

                      // 4. Segmented Sign In / Create Account control
                      Container(
                        padding: const EdgeInsets.all(KharchaSpacing.s4),
                        decoration: BoxDecoration(
                          color: colors.surfaceSubtle,
                          borderRadius:
                              BorderRadius.circular(KharchaRadius.button),
                          border: Border.all(
                            color: colors.borderHairline,
                            width: 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _ModeTab(
                                label: 'Sign In',
                                selected: !_isCreateAccount,
                                onTap: () => _setMode(false),
                              ),
                            ),
                            Expanded(
                              child: _ModeTab(
                                label: 'Create Account',
                                selected: _isCreateAccount,
                                onTap: () => _setMode(true),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: KharchaSpacing.s16),

                      // 5. Single clean form container
                      Container(
                        padding: const EdgeInsets.all(KharchaSpacing.s20),
                        decoration: BoxDecoration(
                          color: colors.surfacePrimary,
                          borderRadius:
                              BorderRadius.circular(KharchaRadius.groupedList),
                          border: Border.all(
                            color: colors.borderHairline,
                            width: 1,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_errorMessage != null) ...[
                              _InlineErrorBanner(message: _errorMessage!),
                              const SizedBox(height: KharchaSpacing.s16),
                            ],
                            if (_isCreateAccount) ...[
                              Row(
                                children: [
                                  UserAvatarBadge(
                                    user: _previewUser,
                                    size: 48,
                                  ),
                                  const SizedBox(width: KharchaSpacing.s12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Profile Avatar',
                                          style: KharchaTypography.titleCard
                                              .copyWith(
                                            color: colors.textPrimary,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'Select an avatar style below',
                                          style: KharchaTypography.labelMeta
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
                                  setState(() => _selectedGender = gender);
                                },
                              ),
                              const SizedBox(height: KharchaSpacing.s16),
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
                                hint: 'you@example.com',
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
                                hint: 'At least 6 characters',
                                prefixIcon: Icons.lock_outline_rounded,
                                suffixIcon: IconButton(
                                  onPressed: () => setState(
                                    () => _obscurePassword = !_obscurePassword,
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
                            const SizedBox(height: KharchaSpacing.s20),
                            SizedBox(
                              height: 52,
                              child: FilledButton(
                                onPressed:
                                    _isLoading ? null : _handleEmailSubmit,
                                style: FilledButton.styleFrom(
                                  backgroundColor: colors.brandPrimary,
                                  foregroundColor: colors.brandOnPrimary,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      KharchaRadius.button,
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
                          ],
                        ),
                      ),

                      const Spacer(),
                      const SizedBox(height: KharchaSpacing.s20),

                      // 6. Footer: Guest CTA + local-first trust caption
                      Center(
                        child: TextButton(
                          onPressed:
                              _isLoading ? null : _handleContinueAsGuest,
                          style: TextButton.styleFrom(
                            foregroundColor: colors.textSecondary,
                            padding: const EdgeInsets.symmetric(
                              horizontal: KharchaSpacing.s16,
                              vertical: KharchaSpacing.s8,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(KharchaRadius.button),
                            ),
                          ),
                          child: Text(
                            'Continue without an account',
                            style: KharchaTypography.labelMeta.copyWith(
                              color: colors.textSecondary,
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
                            color: colors.textTertiary,
                          ),
                          const SizedBox(width: KharchaSpacing.s4),
                          Flexible(
                            child: Text(
                              '100% offline • Zero cloud telemetry',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: KharchaTypography.labelMeta.copyWith(
                                color: colors.textTertiary,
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
    return SizedBox(
      height: 52,
      child: OutlinedButton(
        onPressed: isLoading ? null : onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: colors.surfacePrimary,
          foregroundColor: colors.textPrimary,
          side: BorderSide(color: colors.borderHairline, width: 1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(KharchaRadius.button),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: colors.surfaceSubtle,
                shape: BoxShape.circle,
                border: Border.all(color: colors.borderHairline, width: 1),
              ),
              alignment: Alignment.center,
              child: Text(
                'G',
                style: KharchaTypography.labelMeta.copyWith(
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
    );
  }
}

class _ModeTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModeTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: KharchaSpacing.s8),
        decoration: BoxDecoration(
          color: selected ? colors.surfacePrimary : Colors.transparent,
          borderRadius: BorderRadius.circular(KharchaRadius.squircle),
          border: selected
              ? Border.all(color: colors.borderHairline, width: 1)
              : null,
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: KharchaTypography.labelMeta.copyWith(
            color: selected ? colors.textPrimary : colors.textSecondary,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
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
