import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/app_providers.dart';
import '../services/auth_service.dart';
import '../services/firebase_sync_service.dart';
import '../theme/kharchalens_theme.dart';
import '../utils/currency_formatter.dart';
import '../widgets/pressable_scale.dart';
import '../widgets/profile_details_sheet.dart';
import '../widgets/rupee_amount_text.dart';
import '../widgets/wavy_meter.dart';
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
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  bool _searchActive = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _activateSearch() {
    HapticFeedback.selectionClick();
    setState(() => _searchActive = true);
  }

  void _clearSearch() {
    HapticFeedback.selectionClick();
    _searchCtrl.clear();
    setState(() {
      _searchQuery = '';
      _searchActive = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final authUser = ref.watch(authUserProvider);
    final isSearching = _searchQuery.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: colors.bgCanvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                KharchaSpacing.s16,
                KharchaSpacing.s12,
                KharchaSpacing.s16,
                KharchaSpacing.s12,
              ),
              child: Column(
                children: [
                  _ProfileHeader(
                    onOpenSettings: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const SettingsScreen(),
                      ),
                    ),
                  ),
                  const SizedBox(height: KharchaSpacing.s12),
                  _StickySearchBar(
                    controller: _searchCtrl,
                    active: _searchActive,
                    hasQuery: isSearching,
                    onActivate: _activateSearch,
                    onChanged: (v) => setState(() => _searchQuery = v),
                    onClear: _clearSearch,
                  ),
                ],
              ),
            ),
            Expanded(child: _buildScrollBody(context, authUser, isSearching)),
          ],
        ),
      ),
    );
  }

  Widget _buildScrollBody(
    BuildContext context,
    AuthUser? authUser,
    bool isSearching,
  ) {
    final colors = KharchaColors.of(context);
    final summary = ref.watch(monthlySummaryProvider);
    final masked = ref.watch(privacyMaskProvider);
    final rules = ref.watch(smartRulesProvider);
    final budget = ref.watch(effectiveMonthlyBudgetProvider);
    final period = ref.watch(selectedPeriodProvider);
    final daysLeft = _daysLeftInPeriod(period);

    return ListView(
      padding: EdgeInsets.fromLTRB(
        KharchaSpacing.s16,
        KharchaSpacing.s4,
        KharchaSpacing.s16,
        112 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        if (!isSearching)
          ..._buildSummaryCards(
            context,
            authUser: authUser,
            spentPaise: summary.totalSpendPaise,
            transactionCount: summary.transactionCount,
            rulesCount: rules.length,
            limitPaise: budget?.limitPaise,
            masked: masked,
            period: period,
            daysLeft: daysLeft,
          ),
        SettingsSectionsContent(searchQuery: _searchQuery),
        if (authUser != null && !isSearching) ...[
          const SizedBox(height: KharchaSpacing.s16),
          _SignOutButton(
            color: colors.semanticDebitAlert,
            onTap: () async {
              HapticFeedback.mediumImpact();
              await ref.read(authUserProvider.notifier).signOut();
              if (context.mounted) {
                Navigator.of(context).popUntil((route) => route.isFirst);
              }
            },
          ),
        ],
      ],
    );
  }

  List<Widget> _buildSummaryCards(
    BuildContext context, {
    required AuthUser? authUser,
    required int spentPaise,
    required int transactionCount,
    required int rulesCount,
    required int? limitPaise,
    required bool masked,
    required ({int year, int month}) period,
    required int daysLeft,
  }) {
    return [
      _ProfileIdentityCard(
        user: authUser,
        spentPaise: spentPaise,
        transactionCount: transactionCount,
        rulesCount: rulesCount,
        masked: masked,
        onBackup: () => showKharchaExportModal(
          context,
          title: 'JSON Backup',
          content: ref.read(repositoryProvider).exportJson(),
          successMessage: 'Copied JSON backup to clipboard',
        ),
        onEditProfile: authUser == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                ProfileDetailsSheet.show(context);
              },
      ),
      const SizedBox(height: KharchaSpacing.s16),
      _ProfileBudgetCard(
        title: '${_fullMonthNames[period.month - 1]} budget',
        limitPaise: limitPaise,
        spentPaise: spentPaise,
        masked: masked,
        daysLeft: daysLeft,
      ),
      if (limitPaise != null && limitPaise > 0)
        const SizedBox(height: KharchaSpacing.s20),
    ];
  }

  int _daysLeftInPeriod(({int year, int month}) period) {
    final now = DateTime.now();
    final isCurrent = period.year == now.year && period.month == now.month;
    return isCurrent
        ? DateTime(period.year, period.month + 1, 0).day - now.day
        : 0;
  }
}

class _ProfileHeader extends StatelessWidget {
  final VoidCallback onOpenSettings;

  const _ProfileHeader({required this.onOpenSettings});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final canPop = Navigator.of(context).canPop();
    return Row(
      children: [
        if (canPop) ...[
          Material(
            color: colors.surfacePrimary,
            shape: CircleBorder(
              side: BorderSide(color: colors.borderHairline),
            ),
            child: IconButton(
              tooltip: 'Back',
              constraints: const BoxConstraints.tightFor(width: 44, height: 44),
              onPressed: () => Navigator.of(context).maybePop(),
              icon: Icon(
                Icons.arrow_back_rounded,
                size: 20,
                color: colors.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: KharchaSpacing.s12),
        ],
        Expanded(
          child: Text(
            'Profile',
            style: KharchaTypography.displayHero.copyWith(
              color: colors.textPrimary,
              fontSize: 28,
            ),
          ),
        ),
        Material(
          color: colors.surfacePrimary,
          shape: CircleBorder(
            side: BorderSide(color: colors.borderHairline),
          ),
          child: IconButton(
            tooltip: 'Open settings',
            constraints: const BoxConstraints.tightFor(width: 48, height: 48),
            onPressed: onOpenSettings,
            icon: Icon(
              Icons.settings_rounded,
              size: 20,
              color: colors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

class _StickySearchBar extends StatelessWidget {
  final TextEditingController controller;
  final bool active;
  final bool hasQuery;
  final VoidCallback onActivate;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  const _StickySearchBar({
    required this.controller,
    required this.active,
    required this.hasQuery,
    required this.onActivate,
    required this.onChanged,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final box = Container(
      constraints: const BoxConstraints(minHeight: 48),
      decoration: BoxDecoration(
        color: colors.surfacePrimary,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: active ? colors.borderFocus : colors.borderHairline,
          width: active ? 1.5 : 1,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: KharchaSpacing.s12),
      child: Row(
        children: [
          Icon(Icons.search_rounded, size: 20, color: colors.textTertiary),
          const SizedBox(width: KharchaSpacing.s8),
          Expanded(
            child: active ? _buildField(colors) : _buildPlaceholder(colors),
          ),
          if (active || hasQuery)
            IconButton(
              tooltip: 'Clear search',
              constraints: const BoxConstraints.tightFor(width: 40, height: 40),
              onPressed: onClear,
              icon: Icon(
                Icons.close_rounded,
                size: 18,
                color: colors.textTertiary,
              ),
            ),
        ],
      ),
    );
    return active ? box : PressableScale(onTap: onActivate, child: box);
  }

  Widget _buildPlaceholder(KharchaColors colors) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(
        'Search settings',
        style: KharchaTypography.bodyDefault.copyWith(
          color: colors.textTertiary,
        ),
      ),
    );
  }

  Widget _buildField(KharchaColors colors) {
    return TextField(
      controller: controller,
      autofocus: true,
      onChanged: onChanged,
      style: KharchaTypography.bodyDefault.copyWith(color: colors.textPrimary),
      decoration: InputDecoration(
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        filled: false,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        hintText: 'Search settings',
        hintStyle: KharchaTypography.bodyDefault.copyWith(
          color: colors.textTertiary,
        ),
      ),
    );
  }
}

class _ProfileIdentityCard extends StatelessWidget {
  final AuthUser? user;
  final VoidCallback onBackup;
  final VoidCallback? onEditProfile;
  final int spentPaise;
  final int transactionCount;
  final int rulesCount;
  final bool masked;

  const _ProfileIdentityCard({
    required this.user,
    required this.onBackup,
    required this.onEditProfile,
    required this.spentPaise,
    required this.transactionCount,
    required this.rulesCount,
    required this.masked,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final displayName = user?.displayName.trim().isNotEmpty == true
        ? user!.displayName.trim()
        : 'Guest Account';
    final email = user?.email?.trim();
    final isGuest =
        user == null || user!.providerType == AuthProviderType.guest;

    return Container(
      decoration: BoxDecoration(
        color: colors.surfacePrimary,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colors.borderHairline, width: 1),
      ),
      padding: const EdgeInsets.all(KharchaSpacing.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildIdentityRow(
            context,
            colors: colors,
            displayName: displayName,
            email: email,
            isGuest: isGuest,
          ),
          const SizedBox(height: KharchaSpacing.s12),
          _IdentityStatsRow(
            spentPaise: spentPaise,
            transactionCount: transactionCount,
            rulesCount: rulesCount,
            masked: masked,
          ),
          if (onEditProfile != null) ...[
            const SizedBox(height: KharchaSpacing.s8),
            _EditProfileRow(onTap: onEditProfile!),
          ],
        ],
      ),
    );
  }

  Widget _buildIdentityRow(
    BuildContext context, {
    required KharchaColors colors,
    required String displayName,
    required String? email,
    required bool isGuest,
  }) {
    final cloudSyncActive = !isGuest && FirebaseSyncService.isFirebaseReady;
    final statusText = isGuest
        ? 'On-device local vault'
        : (cloudSyncActive
            ? 'Real-time cloud sync enabled'
            : 'Local offline ledger (Cloud sync unavailable on this platform)');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _AvatarTile(user: user, displayName: displayName, onTap: onEditProfile),
        const SizedBox(width: KharchaSpacing.s12),
        Expanded(
          child: _IdentityInfoColumn(
            colors: colors,
            displayName: displayName,
            email: email,
            statusText: statusText,
            isCloudSyncActive: cloudSyncActive,
          ),
        ),
        const SizedBox(width: KharchaSpacing.s8),
        _BackupPillButton(colors: colors, onTap: onBackup),
      ],
    );
  }
}

class _IdentityInfoColumn extends StatelessWidget {
  final KharchaColors colors;
  final String displayName;
  final String? email;
  final String statusText;
  final bool isCloudSyncActive;

  const _IdentityInfoColumn({
    required this.colors,
    required this.displayName,
    required this.email,
    required this.statusText,
    required this.isCloudSyncActive,
  });

  @override
  Widget build(BuildContext context) {
    final emailText = email;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          displayName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: KharchaTypography.titleSection.copyWith(
            color: colors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (emailText != null && emailText.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            emailText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: KharchaTypography.labelMeta.copyWith(
              color: colors.textSecondary,
            ),
          ),
        ],
        const SizedBox(height: 2),
        Text(
          statusText,
          style: KharchaTypography.labelMeta.copyWith(
            color: isCloudSyncActive
                ? colors.semanticCredit
                : colors.textTertiary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _BackupPillButton extends StatelessWidget {
  final KharchaColors colors;
  final VoidCallback onTap;

  const _BackupPillButton({required this.colors, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: KharchaSpacing.s12,
          vertical: KharchaSpacing.s8,
        ),
        decoration: BoxDecoration(
          color: colors.brandPrimary,
          borderRadius: BorderRadius.circular(KharchaRadius.pill),
        ),
        child: Text(
          'Back up',
          style: KharchaTypography.labelMeta.copyWith(
            color: colors.brandOnPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _AvatarTile extends StatelessWidget {
  final AuthUser? user;
  final String displayName;
  final VoidCallback? onTap;

  const _AvatarTile({
    required this.user,
    required this.displayName,
    required this.onTap,
  });

  Uint8List? _decodePhoto(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final trimmed = raw.trim();
    final idx = trimmed.indexOf(',');
    final payload = trimmed.startsWith('data:') && idx != -1
        ? trimmed.substring(idx + 1)
        : trimmed;
    try {
      final bytes = base64Decode(payload);
      return bytes.isEmpty ? null : bytes;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final photo = _decodePhoto(user?.photoBase64);
    final initials = displayName
        .split(' ')
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w.characters.first.toUpperCase())
        .join();
    final tile = Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: colors.brandTint,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.borderHairline),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: photo != null
          ? Image.memory(photo, width: 52, height: 52, fit: BoxFit.cover)
          : Text(
              initials.isEmpty ? 'G' : initials,
              style: KharchaTypography.titleSection.copyWith(
                color: colors.brandPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
    );
    if (onTap == null) return tile;
    return PressableScale(onTap: onTap, child: tile);
  }
}

class _IdentityStatsRow extends StatelessWidget {
  final int spentPaise;
  final int transactionCount;
  final int rulesCount;
  final bool masked;

  const _IdentityStatsRow({
    required this.spentPaise,
    required this.transactionCount,
    required this.rulesCount,
    required this.masked,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: KharchaSpacing.s12,
        vertical: KharchaSpacing.s12,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _statItem(
            colors,
            RupeeAmountText(
              paise: spentPaise,
              masked: masked,
              style: KharchaTypography.amountRow.copyWith(
                color: colors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            'Spent',
          ),
          _statItem(
            colors,
            Text(
              '$transactionCount',
              style: KharchaTypography.amountRow.copyWith(
                color: colors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            'Transactions',
          ),
          _statItem(
            colors,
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
    );
  }

  Widget _statItem(KharchaColors colors, Widget value, String label) {
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(fit: BoxFit.scaleDown, child: value),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: KharchaTypography.labelMeta.copyWith(
                color: colors.textTertiary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EditProfileRow extends StatelessWidget {
  final VoidCallback onTap;

  const _EditProfileRow({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return PressableScale(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: KharchaSpacing.s12),
        decoration: BoxDecoration(
          color: colors.surfaceSubtle,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Icon(Icons.edit_outlined, size: 18, color: colors.brandPrimary),
            const SizedBox(width: KharchaSpacing.s8),
            Expanded(
              child: Text(
                'Edit profile',
                style: KharchaTypography.titleCard.copyWith(
                  color: colors.brandPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: colors.textTertiary,
            ),
          ],
        ),
      ),
    );
  }
}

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
      decoration: BoxDecoration(
        color: colors.surfacePrimary,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colors.borderHairline, width: 1),
      ),
      padding: const EdgeInsets.all(KharchaSpacing.s16),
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
          WavyMeter(value: fraction),
          const SizedBox(height: KharchaSpacing.s8),
          Text(
            '${formatRupees(safe, masked: masked)} safe to spend · '
            '$daysLeft days left',
            style: KharchaTypography.labelMeta.copyWith(
              color: colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _SignOutButton extends StatelessWidget {
  final Color color;
  final VoidCallback onTap;

  const _SignOutButton({required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.center,
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          foregroundColor: color,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: KharchaSpacing.s12),
        ),
        child: Text(
          'Sign out',
          style: KharchaTypography.titleCard.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
