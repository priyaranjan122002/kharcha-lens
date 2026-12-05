import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/services/demo_data_seeder.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';

/// First-run onboarding screen highlighting KharchaLens's 100% offline-first
/// privacy promise and letting the user explore with realistic sample data or
/// start fresh.
class OnboardingScreen extends ConsumerStatefulWidget {
  final VoidCallback? onCompleted;

  const OnboardingScreen({super.key, this.onCompleted});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  bool _isSeeding = false;

  Future<void> _exploreWithSampleData() async {
    if (_isSeeding) return;
    HapticFeedback.mediumImpact();
    setState(() => _isSeeding = true);
    try {
      await seedDemoData(
        ref.read(ingestionServiceProvider),
        ref.read(repositoryProvider),
      );
      if (!mounted) return;
      ref.read(onboardingCompletedProvider.notifier).complete();
      widget.onCompleted?.call();
    } finally {
      if (mounted) {
        setState(() => _isSeeding = false);
      }
    }
  }

  void _startFresh() {
    if (_isSeeding) return;
    HapticFeedback.selectionClick();
    ref.read(onboardingCompletedProvider.notifier).complete();
    widget.onCompleted?.call();
  }

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);

    return Scaffold(
      backgroundColor: colors.bgCanvas,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: KharchaSpacing.s24,
                    vertical: KharchaSpacing.s20,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
              const Spacer(flex: 1),

              // Brand mark + Wordmark
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: colors.brandTint,
                      borderRadius: BorderRadius.circular(KharchaRadius.button),
                      border: Border.all(
                        color: colors.brandPrimary.withValues(alpha: 0.2),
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
                  const SizedBox(width: KharchaSpacing.s12),
                  Text(
                    'KharchaLens',
                    style: KharchaTypography.titleSection.copyWith(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: KharchaSpacing.s24),

              // Hero Headline
              Text(
                'Your money.\nStrictly on-device.',
                style: KharchaTypography.displayHero.copyWith(
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: KharchaSpacing.s12),
              Text(
                'A calm, private Indian Rupee ledger built for UPI and bank alerts — with zero cloud sync.',
                style: KharchaTypography.bodyDefault.copyWith(
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: KharchaSpacing.s32),

              // Offline-First Privacy Promise Card
              Container(
                decoration: KharchaTheme.cardDecoration(
                  context,
                  radius: KharchaRadius.heroCard,
                ),
                padding: const EdgeInsets.all(KharchaSpacing.s20),
                child: Column(
                  children: [
                    _PrivacyPromiseRow(
                      icon: Icons.phonelink_lock_rounded,
                      title: '100% Offline Parsing',
                      subtitle:
                          'SMS and UPI alerts are parsed locally on your phone. Nothing leaves your device.',
                      showDivider: true,
                    ),
                    _PrivacyPromiseRow(
                      icon: Icons.shield_outlined,
                      title: 'Zero Cloud, Zero Logins',
                      subtitle:
                          'No bank passwords, no OTP scraping, and no third-party analytics.',
                      showDivider: true,
                    ),
                    _PrivacyPromiseRow(
                      icon: Icons.currency_rupee_rounded,
                      title: 'Built for Indian Rails',
                      subtitle:
                          'Instant support for HDFC, ICICI, SBI, Axis, UPI refs, e-mandates, and bill splits.',
                      showDivider: false,
                    ),
                  ],
                ),
              ),

              const Spacer(flex: 2),

              // Primary CTA: Explore with Sample Data
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  onPressed: _isSeeding ? null : _exploreWithSampleData,
                  style: FilledButton.styleFrom(
                    backgroundColor: colors.brandPrimary,
                    foregroundColor: colors.brandOnPrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(KharchaRadius.button),
                    ),
                    textStyle: KharchaTypography.titleCard,
                  ),
                  child: _isSeeding
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: colors.brandOnPrimary,
                          ),
                        )
                      : const Text('Explore with Sample Data'),
                ),
              ),
              const SizedBox(height: KharchaSpacing.s12),

              // Secondary CTA: Start Fresh
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton(
                  onPressed: _isSeeding ? null : _startFresh,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.textPrimary,
                    side: BorderSide(color: colors.borderHairline, width: 1),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(KharchaRadius.button),
                    ),
                    textStyle: KharchaTypography.titleCard,
                  ),
                  child: const Text('Start Fresh'),
                ),
              ),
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

class _PrivacyPromiseRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool showDivider;

  const _PrivacyPromiseRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.showDivider,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: KharchaSpacing.s8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: colors.brandTint,
                  borderRadius: BorderRadius.circular(KharchaRadius.squircle),
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 18, color: colors.brandPrimary),
              ),
              const SizedBox(width: KharchaSpacing.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: KharchaTypography.titleCard.copyWith(
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: KharchaTypography.labelMeta.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (showDivider) ...[
          const SizedBox(height: KharchaSpacing.s4),
          Divider(height: 1, thickness: 1, color: colors.borderHairline),
          const SizedBox(height: KharchaSpacing.s4),
        ],
      ],
    );
  }
}
