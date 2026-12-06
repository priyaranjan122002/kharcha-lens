import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/app_providers.dart';
import '../theme/kharchalens_theme.dart';

/// Wraps [child] (typically `AppShell`) with an offline Biometric / 4-digit PIN
/// lock screen whenever [appLockEnabledProvider] is `true`.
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final enabled = ref.read(appLockEnabledProvider);
    _isUnlocked = !enabled;
    if (enabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _checkAndPromptBiometrics();
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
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
        setState(() {
          _isUnlocked = true;
          _enteredPin = '';
          _errorMessage = null;
        });
      } else {
        HapticFeedback.heavyImpact();
        setState(() {
          _enteredPin = '';
          _errorMessage = 'Incorrect PIN. Please try again.';
        });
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
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: KharchaSpacing.s24,
                vertical: KharchaSpacing.s24,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: colors.brandTint,
                      borderRadius:
                          BorderRadius.circular(KharchaRadius.groupedList),
                      border: Border.all(
                        color: colors.brandPrimary.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Icon(
                      Icons.lock_outline_rounded,
                      size: 28,
                      color: colors.brandPrimary,
                    ),
                  ),
                  const SizedBox(height: KharchaSpacing.s20),
                  Text(
                    'KharchaLens Locked',
                    style: KharchaTypography.titleSection.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: KharchaSpacing.s8),
                  Text(
                    hasPin
                        ? 'Enter your 4-digit PIN to unlock'
                        : 'Authenticate with biometrics to unlock',
                    textAlign: TextAlign.center,
                    style: KharchaTypography.bodyDefault.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: KharchaSpacing.s24),
                  if (hasPin) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(4, (index) {
                        final filled = index < _enteredPin.length;
                        return Container(
                          margin: const EdgeInsets.symmetric(
                            horizontal: KharchaSpacing.s8,
                          ),
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: filled
                                ? colors.brandPrimary
                                : Colors.transparent,
                            border: Border.all(
                              color: filled
                                  ? colors.brandPrimary
                                  : colors.borderHairline,
                              width: 1.5,
                            ),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: KharchaSpacing.s16),
                    SizedBox(
                      height: 20,
                      child: _errorMessage != null
                          ? Text(
                              _errorMessage!,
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
                      onBiometricTap: _biometricAvailable
                          ? _checkAndPromptBiometrics
                          : null,
                    ),
                  ] else ...[
                    FilledButton.icon(
                      onPressed: () async {
                        if (_biometricAvailable) {
                          await _checkAndPromptBiometrics();
                        } else {
                          setState(() => _isUnlocked = true);
                        }
                      },
                      icon: const Icon(Icons.fingerprint_rounded),
                      label: Text(
                        _biometricAvailable ? 'Unlock with Biometrics' : 'Unlock',
                      ),
                    ),
                  ],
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
              width: 68,
              height: 56,
              child: onBiometricTap != null
                  ? IconButton(
                      tooltip: 'Use Biometrics',
                      onPressed: onBiometricTap,
                      icon: Icon(
                        Icons.fingerprint_rounded,
                        color: colors.brandPrimary,
                        size: 28,
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            _KeypadButton(
              label: '0',
              onTap: () => onDigitTap('0'),
            ),
            SizedBox(
              width: 68,
              height: 56,
              child: IconButton(
                tooltip: 'Backspace',
                onPressed: onBackspace,
                icon: Icon(
                  Icons.backspace_outlined,
                  color: colors.textSecondary,
                  size: 22,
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
        borderRadius: BorderRadius.circular(KharchaRadius.groupedList),
        side: BorderSide(color: colors.borderHairline, width: 1),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(KharchaRadius.groupedList),
        child: SizedBox(
          width: 68,
          height: 56,
          child: Center(
            child: Text(
              label,
              style: KharchaTypography.titleSection.copyWith(
                color: colors.textPrimary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
