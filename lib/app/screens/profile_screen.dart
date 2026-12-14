import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/app_providers.dart';
import '../services/auth_service.dart';
import '../theme/kharchalens_theme.dart';
import '../theme/passbook.dart';
import '../utils/currency_formatter.dart';
import '../widgets/profile_details_sheet.dart';
import '../widgets/rupee_amount_text.dart';
import 'settings_screen.dart';

const List<String> _fullMonthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// Unified Profile & Settings tab for KharchaLens.
///
/// Shows the identity stamp — avatar, name, mono account refs — above the
/// paper settings sections, and a plain-text sign-out at the foot of the page.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = KharchaColors.of(context);
    final authUser = ref.watch(authUserProvider);
    final summary = ref.watch(monthlySummaryProvider);
    final masked = ref.watch(privacyMaskProvider);
    final rules = ref.watch(smartRulesProvider);
    final budget = ref.watch(effectiveMonthlyBudgetProvider);
    final period = ref.watch(selectedPeriodProvider);
    final nowP = DateTime.now();
    final isCurrentP = period.year == nowP.year && period.month == nowP.month;
    final daysLeftP =
        isCurrentP
            ? DateTime(period.year, period.month + 1, 0).day - nowP.day
            : 0;

    return Scaffold(
      backgroundColor: colors.bgCanvas,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            0,
            0,
            0,
            112 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            PassbookHeader(
              eyebrow: 'PROFILE',
              title: 'Profile',
              titleSize: 28,
              trailing: Material(
                color: colors.surfacePrimary,
                shape: CircleBorder(
                  side: BorderSide(color: colors.borderHairline),
                ),
                child: IconButton(
                  tooltip: 'Open settings',
                  constraints: const BoxConstraints.tightFor(
                    width: 48,
                    height: 48,
                  ),
                  onPressed:
                      () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const SettingsScreen(),
                        ),
                      ),
                  icon: Icon(
                    Icons.settings_rounded,
                    size: 20,
                    color: colors.textPrimary,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: KharchaSpacing.s16,
              ),
              child: _ProfileIdentity(
                user: authUser,
                spentPaise: summary.totalSpendPaise,
                transactionCount: summary.transactionCount,
                rulesCount: rules.length,
                masked: masked,
                onEditProfile: authUser == null
                    ? null
                    : () {
                        HapticFeedback.selectionClick();
                        ProfileDetailsSheet.show(context);
                      },
              ),
            ),
            const SizedBox(height: KharchaSpacing.s16),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: KharchaSpacing.s16,
              ),
              child: _ProfileBudgetCard(
                title: '${_fullMonthNames[period.month - 1]} budget',
                limitPaise: budget?.limitPaise,
                spentPaise: summary.totalSpendPaise,
                masked: masked,
                daysLeft: daysLeftP,
              ),
            ),
            const SizedBox(height: KharchaSpacing.s16),
            const Padding(
              padding: EdgeInsets.symmetric(
                horizontal: KharchaSpacing.s16,
              ),
              child: SettingsSectionsContent(),
            ),
            if (authUser != null) ...[
              const SizedBox(height: KharchaSpacing.s16),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: KharchaSpacing.s16,
                ),
                child: Align(
                  alignment: Alignment.center,
                  child: TextButton(
                    onPressed: () async {
                      HapticFeedback.mediumImpact();
                      await ref.read(authUserProvider.notifier).signOut();
                    },
                    style: TextButton.styleFrom(
                      foregroundColor: colors.semanticDebitAlert,
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: KharchaSpacing.s8,
                      ),
                    ),
                    child: Text(
                      'Sign out',
                      style: KharchaTypography.titleCard.copyWith(
                        color: colors.semanticDebitAlert,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ProfileIdentity extends StatelessWidget {
  final AuthUser? user;
  final VoidCallback? onEditProfile;
  final int spentPaise;
  final int transactionCount;
  final int rulesCount;
  final bool masked;

  const _ProfileIdentity({
    required this.user,
    required this.onEditProfile,
    required this.spentPaise,
    required this.transactionCount,
    required this.rulesCount,
    required this.masked,
  });

  String _providerLabel(AuthProviderType? type) {
    return switch (type) {
      AuthProviderType.google => 'Google Account',
      AuthProviderType.email => 'Email Account',
      AuthProviderType.guest || null => 'Guest Account',
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final displayName = user?.displayName.trim().isNotEmpty == true
        ? user!.displayName.trim()
        : 'Guest Account';
    final initials = displayName
        .split(' ')
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w.characters.first.toUpperCase())
        .join();
    final email = user?.email?.trim();

    Widget stat(Widget value, String label) => ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 80),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              value,
              const SizedBox(height: 2),
              Text(
                label,
                textAlign: TextAlign.center,
                style: KharchaTypography.labelMeta.copyWith(
                  color: colors.textTertiary,
                ),
              ),
            ],
          ),
        );

    return Container(
      decoration: KharchaTheme.cardDecoration(context),
      padding: const EdgeInsets.all(KharchaSpacing.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              button: true,
              enabled: onEditProfile != null,
              label: 'Edit profile',
              child: GestureDetector(
                onTap: onEditProfile,
                child: Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: colors.brandPrimary,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    initials.isEmpty ? 'G' : initials,
                    style: KharchaTypography.titleSection.copyWith(
                      color: colors.brandOnPrimary,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: KharchaSpacing.s16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KharchaTypography.titleSection.copyWith(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: KharchaSpacing.s4),
                  if (email != null && email.isNotEmpty)
                    Text(
                      email,
                      style: KharchaTypography.bodyDefault.copyWith(
                        color: colors.textSecondary,
                        fontSize: 13,
                      ),
                    )
                  else
                    MonoRef(
                      value: _providerLabel(user?.providerType).toUpperCase(),
                    ),
                  const SizedBox(height: KharchaSpacing.s4),
                  Text(
                    'Real-time cloud sync enabled',
                    style: KharchaTypography.bodyDefault.copyWith(
                      color: colors.semanticCredit,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (onEditProfile != null) ...[
          const SizedBox(height: KharchaSpacing.s8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onEditProfile,
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: Text(
                'Edit profile',
                style: KharchaTypography.titleCard.copyWith(
                  color: colors.brandPrimary,
                ),
              ),
              style: TextButton.styleFrom(
                foregroundColor: colors.brandPrimary,
                minimumSize: const Size(48, 48),
                padding: const EdgeInsets.symmetric(
                  horizontal: KharchaSpacing.s8,
                ),
              ),
            ),
          ),
        ],
          const SizedBox(height: KharchaSpacing.s12),
          LedgerRule(color: colors.borderHairline),
          const SizedBox(height: KharchaSpacing.s12),
          Wrap(
            alignment: WrapAlignment.spaceEvenly,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: KharchaSpacing.s16,
            runSpacing: KharchaSpacing.s12,
            children: [
              stat(
                RupeeAmountText(
                  paise: spentPaise,
                  masked: masked,
                  textAlign: TextAlign.center,
                  style: KharchaTypography.amountRow.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                'Spent',
              ),
              stat(
                Text(
                  '$transactionCount',
                  style: KharchaTypography.amountRow.copyWith(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                'Transactions',
              ),
              stat(
                Text(
                  '$rulesCount',
                  style: KharchaTypography.amountRow.copyWith(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                'Smart rules',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Monthly budget summary card (mockup): month cap, progress, safe figure.
class _ProfileBudgetCard extends StatelessWidget {
  final String title;
  final int? limitPaise;
  final int spentPaise;
  final bool masked;
  final int daysLeft;

  const _ProfileBudgetCard({
    required this.title,
    required this.limitPaise,
    required this.spentPaise,
    required this.masked,
    required this.daysLeft,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final limit = limitPaise ?? 0;
    if (limit <= 0) return const SizedBox.shrink();
    final safe = (limit - spentPaise).clamp(0, limit);
    final fraction = (spentPaise / limit).clamp(0.0, 1.0);
    return Container(
      decoration: KharchaTheme.cardDecoration(context),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: KharchaTypography.titleCard.copyWith(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              RupeeAmountText(
                paise: limit,
                masked: masked,
                style: KharchaTypography.amountRow.copyWith(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: KharchaSpacing.s12),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 10,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(color: colors.surfaceSubtle),
                  AnimatedFractionallySizedBox(
                    duration:
                        MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 300),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.centerLeft,
                    widthFactor: fraction,
                    child: ColoredBox(color: colors.brandPrimary),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: KharchaSpacing.s8),
          Text(
            '${formatRupees(safe, masked: masked)} safe to spend · '
            '$daysLeft days left',
            style: KharchaTypography.bodyDefault.copyWith(
              color: colors.textSecondary,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}
