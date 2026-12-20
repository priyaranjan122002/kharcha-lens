import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/app_providers.dart';
import '../services/auth_service.dart';
import '../theme/kharchalens_theme.dart';
import '../widgets/pressable_scale.dart';

/// Gate screen shown when an authenticated email user has not yet verified
/// their email address, preventing unverified access to synced vaults.
class EmailVerificationScreen extends ConsumerStatefulWidget {
  const EmailVerificationScreen({super.key});

  @override
  ConsumerState<EmailVerificationScreen> createState() =>
      _EmailVerificationScreenState();
}

class _EmailVerificationScreenState
    extends ConsumerState<EmailVerificationScreen> {
  bool _isChecking = false;
  bool _isResending = false;
  String? _statusMessage;
  bool _isError = false;

  bool get _isBusy => _isChecking || _isResending;

  Future<void> _handleCheckVerified() async {
    if (_isBusy) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _isChecking = true;
      _statusMessage = null;
      _isError = false;
    });
    try {
      final refreshed =
          await ref.read(authUserProvider.notifier).reloadVerificationStatus();
      if (!mounted) return;
      if (refreshed == null || !refreshed.emailVerified) {
        setState(() {
          _isError = true;
          _statusMessage =
              'Not verified yet. Please tap the verification link in your inbox, then try again.';
        });
      }
    } on AuthException catch (e) {
      if (mounted) {
        setState(() {
          _isError = true;
          _statusMessage = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isError = true;
          _statusMessage = 'Could not check verification status. Please retry.';
        });
      }
    } finally {
      if (mounted) setState(() => _isChecking = false);
    }
  }

  Future<void> _handleResendLink(String? email) async {
    if (_isBusy) return;
    HapticFeedback.selectionClick();
    setState(() {
      _isResending = true;
      _statusMessage = null;
      _isError = false;
    });
    try {
      await ref.read(authUserProvider.notifier).sendEmailVerification();
      if (!mounted) return;
      final target = (email != null && email.isNotEmpty) ? email : 'your email';
      setState(() {
        _isError = false;
        _statusMessage = 'Verification link sent to $target.';
      });
    } on AuthException catch (e) {
      if (mounted) {
        setState(() {
          _isError = true;
          _statusMessage = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isError = true;
          _statusMessage = 'Could not resend verification email right now.';
        });
      }
    } finally {
      if (mounted) setState(() => _isResending = false);
    }
  }

  Future<void> _handleSignOut() async {
    if (_isBusy) return;
    HapticFeedback.selectionClick();
    await ref.read(authUserProvider.notifier).signOut();
  }

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final email = ref.watch(authUserProvider)?.email;
    return Scaffold(
      backgroundColor: colors.bgCanvas,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(KharchaSpacing.s20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: _VerificationCard(
                email: email,
                isChecking: _isChecking,
                isResending: _isResending,
                statusMessage: _statusMessage,
                isError: _isError,
                onCheckVerified: _handleCheckVerified,
                onResendLink: () => _handleResendLink(email),
                onSignOut: _handleSignOut,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _VerificationCard extends StatelessWidget {
  final String? email;
  final bool isChecking;
  final bool isResending;
  final String? statusMessage;
  final bool isError;
  final VoidCallback onCheckVerified;
  final VoidCallback onResendLink;
  final VoidCallback onSignOut;

  const _VerificationCard({
    required this.email,
    required this.isChecking,
    required this.isResending,
    required this.statusMessage,
    required this.isError,
    required this.onCheckVerified,
    required this.onResendLink,
    required this.onSignOut,
  });

  bool get _isBusy => isChecking || isResending;

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Container(
      padding: const EdgeInsets.all(KharchaSpacing.s24),
      decoration: BoxDecoration(
        color: colors.surfacePrimary,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colors.borderHairline, width: 1),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _HeaderBadge(email: email),
          const SizedBox(height: KharchaSpacing.s16),
          Text(
            'We sent a verification link so nobody can sign into someone else’s unverified email. Open the link in your inbox, then continue.',
            style: KharchaTypography.bodyDefault.copyWith(
              color: colors.textSecondary,
            ),
          ),
          if (statusMessage != null) ...[
            const SizedBox(height: KharchaSpacing.s16),
            _StatusBanner(message: statusMessage!, isError: isError),
          ],
          const SizedBox(height: KharchaSpacing.s20),
          _PrimaryContinuePill(
            isChecking: isChecking,
            onPressed: _isBusy ? null : onCheckVerified,
          ),
          const SizedBox(height: KharchaSpacing.s12),
          _SecondaryResendPill(
            isResending: isResending,
            onPressed: _isBusy ? null : onResendLink,
          ),
          const SizedBox(height: KharchaSpacing.s12),
          TextButton(
            onPressed: _isBusy ? null : onSignOut,
            style: TextButton.styleFrom(
              foregroundColor: colors.textSecondary,
              minimumSize: const Size(48, 48),
            ),
            child: Text(
              'Sign out',
              style: KharchaTypography.labelMeta.copyWith(
                color: colors.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderBadge extends StatelessWidget {
  final String? email;

  const _HeaderBadge({required this.email});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: colors.brandTint,
            borderRadius: BorderRadius.circular(KharchaRadius.squircle),
            border: Border.all(
              color: colors.brandPrimary.withValues(alpha: 0.25),
            ),
          ),
          alignment: Alignment.center,
          child: Icon(
            Icons.mark_email_unread_outlined,
            size: 22,
            color: colors.brandPrimary,
          ),
        ),
        const SizedBox(height: KharchaSpacing.s16),
        Text(
          'Verify your email',
          style: KharchaTypography.displaySerif.copyWith(
            color: colors.textPrimary,
            fontSize: 28,
          ),
        ),
        if (email != null && email!.isNotEmpty) ...[
          const SizedBox(height: KharchaSpacing.s8),
          Text(
            email!,
            style: KharchaTypography.titleCard.copyWith(
              color: colors.brandPrimary,
              fontFamily: KharchaTypography.fontMono,
            ),
          ),
        ],
      ],
    );
  }
}

class _StatusBanner extends StatelessWidget {
  final String message;
  final bool isError;

  const _StatusBanner({required this.message, required this.isError});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final accent = isError ? colors.semanticDebitAlert : colors.brandPrimary;
    return Container(
      padding: const EdgeInsets.all(KharchaSpacing.s12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.4), width: 1),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isError ? Icons.info_outline_rounded : Icons.check_circle_outline,
            size: 18,
            color: accent,
          ),
          const SizedBox(width: KharchaSpacing.s8),
          Expanded(
            child: Text(
              message,
              style: KharchaTypography.labelMeta.copyWith(color: accent),
            ),
          ),
        ],
      ),
    );
  }
}

class _PrimaryContinuePill extends StatelessWidget {
  final bool isChecking;
  final VoidCallback? onPressed;

  const _PrimaryContinuePill({
    required this.isChecking,
    required this.onPressed,
  });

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
          shape: const StadiumBorder(),
        ),
        child: Text(
          isChecking ? 'Checking…' : "I've verified — Continue",
          style: KharchaTypography.titleCard.copyWith(
            color: colors.brandOnPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _SecondaryResendPill extends StatelessWidget {
  final bool isResending;
  final VoidCallback? onPressed;

  const _SecondaryResendPill({
    required this.isResending,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return PressableScale(
      onTap: onPressed,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          foregroundColor: colors.textPrimary,
          side: BorderSide(color: colors.borderHairline, width: 1),
          shape: const StadiumBorder(),
        ),
        child: Text(
          isResending ? 'Sending…' : 'Resend verification link',
          style: KharchaTypography.titleCard.copyWith(
            color: colors.textPrimary,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
