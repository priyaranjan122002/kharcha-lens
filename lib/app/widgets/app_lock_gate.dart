import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/app_providers.dart';
import '../theme/kharchalens_theme.dart';
import '../theme/passbook.dart';

/// Wraps [child] (typically `AppShell`) with an offline Biometric / 4-digit PIN
/// lock page whenever [appLockEnabledProvider] is `true`.
class AppLockGate extends ConsumerStatefulWidget {
  final Widget child;

  const AppLockGate({
    super.key,
    required this.child,
  });

  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate>
    with WidgetsBindingObserver {
  bool _isUnlocked = true;
  bool _biometricAvailable = false;
  bool _biometricAttempted = false;
  String _enteredPin = '';
  String? _errorMessage;
  Timer? _lockoutTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final enabled = ref.read(appLockEnabledProvider);
    _isUnlocked = !enabled;
    if (enabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _syncLockoutState();
        _checkAndPromptBiometrics();
      });
    }
  }

  @override
  void dispose() {
    _lockoutTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _syncLockoutState() {
    if (!mounted) return;
    final remaining = ref.read(appLockServiceProvider).remainingLockoutSeconds;
    if (remaining > 0) {
      _startLockoutTimer(remaining);
    }
  }

  void _startLockoutTimer(int initialSeconds) {
    _lockoutTimer?.cancel();
    setState(() {
      _errorMessage =
          'Too many failed attempts. Try again in ${initialSeconds}s.';
    });
    _lockoutTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final remaining =
          ref.read(appLockServiceProvider).remainingLockoutSeconds;
      if (remaining <= 0) {
        timer.cancel();
        setState(() => _errorMessage = null);
      } else {
        setState(() {
          _errorMessage =
              'Too many failed attempts. Try again in ${remaining}s.';
        });
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final enabled = ref.read(appLockEnabledProvider);
    if (!enabled) return;

    if (state == AppLifecycleState.paused) {
      if (mounted) {
        setState(() {
          _isUnlocked = false;
          _enteredPin = '';
          _errorMessage = null;
          _biometricAttempted = false;
        });
      }
    } else if (state == AppLifecycleState.resumed && !_isUnlocked) {
      _syncLockoutState();
      if (!_biometricAttempted) {
        _checkAndPromptBiometrics();
      }
    }
  }

  Future<void> _checkAndPromptBiometrics() async {
    if (!mounted || _isUnlocked) return;
    _biometricAttempted = true;
    final service = ref.read(appLockServiceProvider);
    final available = await service.isBiometricAvailable();
    if (!mounted) return;
    setState(() {
      _biometricAvailable = available;
    });
    if (!available) return;

    final ok = await service.authenticateWithBiometrics();
    if (!mounted) return;
    if (ok) {
      setState(() {
        _isUnlocked = true;
        _enteredPin = '';
        _errorMessage = null;
      });
    }
  }

  void _onDigitTap(String digit) {
    final service = ref.read(appLockServiceProvider);
    final lockedOutSeconds = service.remainingLockoutSeconds;
    if (lockedOutSeconds > 0) {
      _startLockoutTimer(lockedOutSeconds);
      return;
    }
    if (_enteredPin.length >= 4) return;
    HapticFeedback.selectionClick();
    final next = '$_enteredPin$digit';
    setState(() {
      _enteredPin = next;
      _errorMessage = null;
    });

    if (next.length == 4) {
      final isValid = ref.read(appPinProvider.notifier).verify(next);
      if (isValid) {
        _lockoutTimer?.cancel();
        setState(() {
          _isUnlocked = true;
          _enteredPin = '';
          _errorMessage = null;
        });
      } else {
        HapticFeedback.heavyImpact();
        final lockout = service.remainingLockoutSeconds;
        setState(() {
          _enteredPin = '';
          _errorMessage = lockout > 0
              ? 'Too many failed attempts. Try again in ${lockout}s.'
              : 'Incorrect PIN. Please try again.';
        });
        if (lockout > 0) {
          _startLockoutTimer(lockout);
        }
      }
    }
  }

  void _onBackspace() {
    if (_enteredPin.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      _enteredPin = _enteredPin.substring(0, _enteredPin.length - 1);
      _errorMessage = null;
    });
  }

  Widget _buildHeader(KharchaColors colors, bool hasPin) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'KHARCHALENS',
          textAlign: TextAlign.center,
          style: KharchaTypography.labelCaps.copyWith(
            color: colors.textTertiary,
          ),
        ),
        const SizedBox(height: KharchaSpacing.s8),
        Text(
          'Locked',
          textAlign: TextAlign.center,
          style: KharchaTypography.displaySerif.copyWith(
            color: colors.textPrimary,
            fontSize: 44,
          ),
        ),
        const SizedBox(height: KharchaSpacing.s8),
        Text(
          hasPin
              ? 'Enter your 4-digit PIN to open the ledger.'
              : 'Authenticate to open the ledger.',
          textAlign: TextAlign.center,
          style: KharchaTypography.bodyDefault.copyWith(
            color: colors.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _buildPinDots(KharchaColors colors) {
    return Semantics(
      label: 'PIN entry, ${_enteredPin.length} of 4 digits entered',
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(4, (index) {
          final filled = index < _enteredPin.length;
          return Container(
            margin: const EdgeInsets.symmetric(horizontal: KharchaSpacing.s8),
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: filled ? colors.brandPrimary : Colors.transparent,
              border: Border.all(
                color: filled ? colors.brandPrimary : colors.borderHairline,
                width: 1,
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildPinSection(KharchaColors colors) {
    return Column(
      children: [
        _buildPinDots(colors),
        const SizedBox(height: KharchaSpacing.s16),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 20),
          child: _errorMessage != null
              ? Text(
                  _errorMessage!,
                  textAlign: TextAlign.center,
                  style: KharchaTypography.labelMeta.copyWith(
                    color: colors.semanticDebitAlert,
                  ),
                )
              : null,
        ),
        const SizedBox(height: KharchaSpacing.s16),
        _PinKeypad(
          onDigitTap: _onDigitTap,
          onBackspace: _onBackspace,
          onBiometricTap:
              _biometricAvailable ? _checkAndPromptBiometrics : null,
        ),
      ],
    );
  }

  Widget _buildNoAuthFallback(KharchaColors colors) {
    if (_biometricAvailable) {
      return LedgerButton(
        label: 'Unlock with biometrics',
        icon: Icons.fingerprint_rounded,
        onTap: _checkAndPromptBiometrics,
      );
    }
    return Text(
      'Set up a 4-digit PIN in Settings or enable device biometrics',
      textAlign: TextAlign.center,
      style: KharchaTypography.bodyDefault.copyWith(
        color: colors.semanticDebitAlert,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final enabled = ref.watch(appLockEnabledProvider);
    final configuredPin = ref.watch(appPinProvider);

    if (!enabled || _isUnlocked) {
      return widget.child;
    }

    final colors = KharchaColors.of(context);
    final hasPin = configuredPin != null && configuredPin.length == 4;

    return Scaffold(
      backgroundColor: colors.bgCanvas,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: KharchaSpacing.s24,
              vertical: KharchaSpacing.s24,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeader(colors, hasPin),
                  const SizedBox(height: KharchaSpacing.s32),
                  if (hasPin)
                    _buildPinSection(colors)
                  else
                    _buildNoAuthFallback(colors),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PinKeypad extends StatelessWidget {
  final ValueChanged<String> onDigitTap;
  final VoidCallback onBackspace;
  final VoidCallback? onBiometricTap;

  const _PinKeypad({
    required this.onDigitTap,
    required this.onBackspace,
    this.onBiometricTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    const rows = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final row in rows) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final digit in row)
                _KeypadButton(
                  label: digit,
                  onTap: () => onDigitTap(digit),
                ),
            ],
          ),
          const SizedBox(height: KharchaSpacing.s12),
        ],
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            SizedBox(
              width: 64,
              height: 56,
              child: onBiometricTap != null
                  ? IconButton(
                      tooltip: 'Use biometrics',
                      onPressed: onBiometricTap,
                      icon: Icon(
                        Icons.fingerprint_rounded,
                        color: colors.brandPrimary,
                        size: 24,
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            _KeypadButton(
              label: '0',
              onTap: () => onDigitTap('0'),
            ),
            SizedBox(
              width: 64,
              height: 56,
              child: IconButton(
                tooltip: 'Backspace',
                onPressed: onBackspace,
                icon: Icon(
                  Icons.backspace_outlined,
                  color: colors.textSecondary,
                  size: 20,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _KeypadButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _KeypadButton({
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Material(
      color: colors.surfacePrimary,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KharchaRadius.button),
        side: BorderSide(color: colors.borderHairline, width: 1),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(KharchaRadius.button),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 64, minHeight: 56),
          child: Center(
            child: Text(
              label,
              style: KharchaTypography.amountRow.copyWith(
                color: colors.textPrimary,
                fontSize: 20,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
