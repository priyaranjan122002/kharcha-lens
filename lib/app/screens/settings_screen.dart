import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../data/repositories/transaction_repository.dart';
import '../providers/app_providers.dart';
import '../services/app_lock_service.dart';
import '../theme/category_palette.dart';
import '../theme/kharchalens_theme.dart';
import '../widgets/category_budget_dialog.dart';
import '../widgets/grouped_list.dart';
import '../widgets/pressable_scale.dart';
import '../widgets/rupee_amount_text.dart';

/// Public URL of the hosted privacy policy.
const String kPrivacyPolicyUrl =
    'https://priyaranjan122002.github.io/kharcha-lens/privacy/';

/// Settings, Rules, Appearance, Privacy & Offline Backup screen.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = KharchaColors.of(context);
    return Scaffold(
      backgroundColor: colors.bgCanvas,
      appBar: AppBar(
        backgroundColor: colors.bgCanvas,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: BackButton(color: colors.textPrimary),
      ),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            KharchaSpacing.s16,
            KharchaSpacing.s4,
            KharchaSpacing.s16,
            KharchaSpacing.s48,
          ),
          children: [
            Text(
              'Preferences',
              style: KharchaTypography.displayHero.copyWith(
                color: colors.textPrimary,
                fontSize: 28,
              ),
            ),
            const SizedBox(height: KharchaSpacing.s16),
            const SettingsSectionsContent(),
          ],
        ),
      ),
    );
  }
}

class _SearchItem {
  final String searchText;
  final Widget child;

  const _SearchItem({required this.searchText, required this.child});
}

/// Reusable column of KharchaLens settings sections with live search filtering.
class SettingsSectionsContent extends ConsumerWidget {
  final String searchQuery;

  const SettingsSectionsContent({super.key, this.searchQuery = ''});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = searchQuery.trim().toLowerCase();
    final sections = <Widget>[
      ..._buildCoreSections(context, ref, query),
      ..._buildCaptureAndPrefSections(context, ref, query),
      ..._buildUtilitySections(context, ref, query),
    ];

    if (query.isNotEmpty && sections.isEmpty) {
      return _EmptySearchResult(query: searchQuery.trim());
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < sections.length; i++) ...[
          if (i > 0) const SizedBox(height: KharchaSpacing.s20),
          sections[i],
        ],
      ],
    );
  }

  List<Widget> _buildCoreSections(
    BuildContext context,
    WidgetRef ref,
    String query,
  ) {
    final accounts = ref.watch(accountsProvider);
    final budget = ref.watch(effectiveMonthlyBudgetProvider);
    final budgets = ref.watch(budgetsProvider);
    final smartRules = ref.watch(smartRulesProvider);
    final isMasked = ref.watch(privacyMaskProvider);
    final period = ref.watch(selectedPeriodProvider);

    return [
      ?_sectionIfMatch(
        label: 'ACCOUNTS & BALANCES',
        query: query,
        items: _accountItems(accounts, isMasked),
      ),
      ?_sectionIfMatch(
        label: 'MONTHLY & CATEGORY BUDGETS',
        query: query,
        action: _SectionAction(
          label: 'ADD CAP',
          onTap: () => showCategoryBudgetDialog(
            context,
            repo: ref.read(repositoryProvider),
            period: period,
          ),
        ),
        items: _budgetItems(context, ref, budget, budgets, period, isMasked),
      ),
      ?_sectionIfMatch(
        label: 'SMART RULES ENGINE',
        query: query,
        action: _SectionAction(
          label: 'ADD RULE',
          onTap: () => _showAddRuleDialog(context, ref),
        ),
        items: _smartRuleItems(ref, smartRules),
      ),
    ];
  }

  List<Widget> _buildCaptureAndPrefSections(
    BuildContext context,
    WidgetRef ref,
    String query,
  ) {
    final themeMode = ref.watch(themeModeProvider);
    final isMasked = ref.watch(privacyMaskProvider);
    final appLockEnabled = ref.watch(appLockEnabledProvider);
    final appPin = ref.watch(appPinProvider);

    return [
      if (_matches(
        'on-device capture notification access sms permission reparse backlog',
        query,
      ))
        _AutoCaptureSection(searchQuery: query),
      ?_sectionIfMatch(
        label: 'PREFERENCES',
        query: query,
        items: _preferenceItems(
          context,
          ref,
          themeMode: themeMode,
          isMasked: isMasked,
          appLockEnabled: appLockEnabled,
          hasPin: appPin != null && appPin.isNotEmpty,
        ),
      ),
      ?_sectionIfMatch(
        label: 'ALERTS',
        query: query,
        items: [
          _SearchItem(
            searchText: 'budget limit alerts threshold spend',
            child: const _AlertsToggleRow(
              settingKey: 'alerts_budget_limit',
              icon: Icons.notifications_none_rounded,
              title: 'Budget limit alerts',
              subtitle: 'Notify when monthly spend nears 85% of cap',
            ),
          ),
          _SearchItem(
            searchText: 'needs review nudges uncategorized upi',
            child: const _AlertsToggleRow(
              settingKey: 'alerts_needs_review',
              icon: Icons.rate_review_outlined,
              title: 'Needs review nudges',
              subtitle: 'Prompt to tag uncategorized UPI transfers',
            ),
          ),
        ],
      ),
      ?_sectionIfMatch(
        label: 'FORMATS',
        query: query,
        items: _formatItems(context),
      ),
    ];
  }

  List<Widget> _buildUtilitySections(
    BuildContext context,
    WidgetRef ref,
    String query,
  ) {
    final colors = KharchaColors.of(context);
    return [
      ?_sectionIfMatch(
        label: 'DATA',
        query: query,
        items: _dataItems(context, ref, colors),
      ),
      ?_sectionIfMatch(
        label: 'ABOUT',
        query: query,
        items: _aboutItems(context, ref, colors),
      ),
      ?_sectionIfMatch(
        label: 'DANGER ZONE',
        query: query,
        items: _dangerItems(context, ref, colors),
      ),
    ];
  }

  List<_SearchItem> _accountItems(
    List<AccountRecord> accounts,
    bool isMasked,
  ) {
    if (accounts.isEmpty) {
      return [
        const _SearchItem(
          searchText: 'accounts balances bank upi sms discovered',
          child: _SettingRow(
            icon: Icons.account_balance_outlined,
            title: 'No accounts discovered',
            subtitle: 'Bank & UPI SMS appear here automatically',
          ),
        ),
      ];
    }
    return [
      for (final a in accounts)
        _SearchItem(
          searchText: 'account balance ${a.bankName} ${a.accountLast4}',
          child: _AccountRow(account: a, masked: isMasked),
        ),
    ];
  }

  List<_SearchItem> _budgetItems(
    BuildContext context,
    WidgetRef ref,
    BudgetRecord? budget,
    List<BudgetRecord> budgets,
    ({int year, int month}) period,
    bool isMasked,
  ) {
    final periodMonth =
        '${period.year.toString().padLeft(4, '0')}-'
        '${period.month.toString().padLeft(2, '0')}';
    final catBudgets = budgets
        .where((b) => b.category != 'ALL' && b.limitPaise > 0)
        .toList();
    return [
      _SearchItem(
        searchText: 'monthly cap budget limit $periodMonth',
        child: _MonthlyCapRow(
          budget: budget,
          periodMonth: periodMonth,
          isMasked: isMasked,
          onEdit: () => _showEditBudgetDialog(
            context,
            ref,
            currentBudget: budget,
            period: period,
          ),
        ),
      ),
      for (final b in catBudgets)
        _SearchItem(
          searchText: 'category budget ${b.category}',
          child: _CategoryBudgetRow(
            budget: b,
            masked: isMasked,
            onEdit: () => showCategoryBudgetDialog(
              context,
              repo: ref.read(repositoryProvider),
              period: period,
              existing: b,
            ),
            onDelete: () {
              HapticFeedback.selectionClick();
              ref.read(repositoryProvider).deleteBudget(b.id);
            },
          ),
        ),
    ];
  }

  List<_SearchItem> _smartRuleItems(
    WidgetRef ref,
    List<SmartRuleRecord> smartRules,
  ) {
    if (smartRules.isEmpty) {
      return [
        const _SearchItem(
          searchText: 'smart rules engine auto categorize merchant',
          child: _SettingRow(
            icon: Icons.auto_fix_high_rounded,
            title: 'No smart rules configured',
            subtitle: 'Auto-categorize merchants as they arrive',
          ),
        ),
      ];
    }
    return [
      for (final r in smartRules)
        _SearchItem(
          searchText:
              'smart rule ${r.pattern} ${r.category ?? ''} ${r.normalizedMerchant ?? ''}',
          child: _SmartRuleRow(
            rule: r,
            onDelete: () {
              HapticFeedback.selectionClick();
              ref.read(repositoryProvider).deleteSmartRule(r.id);
            },
          ),
        ),
    ];
  }

  List<_SearchItem> _preferenceItems(
    BuildContext context,
    WidgetRef ref, {
    required ThemeMode themeMode,
    required bool isMasked,
    required bool appLockEnabled,
    required bool hasPin,
  }) {
    final colors = KharchaColors.of(context);
    return [
      _appearanceSearchItem(ref, colors, themeMode),
      _SearchItem(
        searchText: 'app lock security biometrics pin',
        child: _SettingRow(
          icon: Icons.lock_outline_rounded,
          title: 'App lock',
          subtitle: appLockEnabled
              ? 'Biometrics with 4-digit PIN fallback'
              : 'Require biometrics or a 4-digit PIN on launch',
          trailing: Switch.adaptive(
            value: appLockEnabled,
            activeTrackColor: colors.brandPrimary,
            onChanged: (v) => _toggleAppLock(context, ref, v, hasPin),
          ),
        ),
      ),
      if (appLockEnabled || hasPin)
        _SearchItem(
          searchText: 'change 4-digit pin security',
          child: _SettingRow(
            icon: Icons.pin_outlined,
            title: 'Change 4-digit PIN',
            subtitle: 'Update your 4-digit fallback PIN',
            trailing: Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: colors.textTertiary,
            ),
            onTap: () => _showPinSetupDialog(context, ref),
          ),
        ),
      _SearchItem(
        searchText: 'privacy mask hide rupee balances amounts',
        child: _SettingRow(
          icon: Icons.visibility_off_outlined,
          title: 'Privacy mask by default',
          subtitle: 'Hide Rupee balances & amounts as ₹•••••',
          trailing: Switch.adaptive(
            value: isMasked,
            activeTrackColor: colors.brandPrimary,
            onChanged: (value) {
              HapticFeedback.selectionClick();
              ref.read(privacyMaskProvider.notifier).setMasked(value);
            },
          ),
        ),
      ),
    ];
  }

  _SearchItem _appearanceSearchItem(
    WidgetRef ref,
    KharchaColors colors,
    ThemeMode themeMode,
  ) {
    return _SearchItem(
      searchText: 'appearance theme system light dark mode',
      child: Padding(
        padding: const EdgeInsets.all(KharchaSpacing.s16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Appearance',
              style: KharchaTypography.titleCard.copyWith(
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: KharchaSpacing.s8),
            AppearancePicker(
              mode: themeMode,
              onChanged: (mode) {
                HapticFeedback.selectionClick();
                ref.read(themeModeProvider.notifier).setThemeMode(mode);
              },
            ),
          ],
        ),
      ),
    );
  }

  List<_SearchItem> _formatItems(BuildContext context) {
    final colors = KharchaColors.of(context);
    return [
      _SearchItem(
        searchText: 'currency format inr rupee indian numbering',
        child: _SettingRow(
          icon: Icons.currency_rupee_rounded,
          title: 'Currency format',
          subtitle: 'INR (₹) · Indian lakhs/crores grouping',
          trailing: Text(
            'INR',
            style: KharchaTypography.labelMeta.copyWith(
              color: colors.textTertiary,
              fontWeight: FontWeight.w600,
            ),
          ),
          onTap: () => _showToast(context, 'Using Indian Rupee (₹) grouping'),
        ),
      ),
      _SearchItem(
        searchText: 'date format billing cycle',
        child: _SettingRow(
          icon: Icons.calendar_today_outlined,
          title: 'Date format',
          subtitle: 'DD MMM YYYY · 1st of month cycle',
          trailing: Text(
            'IST',
            style: KharchaTypography.labelMeta.copyWith(
              color: colors.textTertiary,
              fontWeight: FontWeight.w600,
            ),
          ),
          onTap: () => _showToast(context, 'Calendar month cycle active'),
        ),
      ),
    ];
  }

  List<_SearchItem> _dataItems(
    BuildContext context,
    WidgetRef ref,
    KharchaColors colors,
  ) {
    return [
      _SearchItem(
        searchText: 'export csv spreadsheet data',
        child: _SettingRow(
          icon: Icons.table_chart_outlined,
          title: 'Export CSV',
          subtitle: 'Spreadsheet-ready transaction export',
          trailing: Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: colors.textTertiary,
          ),
          onTap: () => showKharchaExportModal(
            context,
            title: 'CSV Export',
            content: ref.read(repositoryProvider).exportCsv(),
            successMessage: 'Copied CSV export to clipboard',
          ),
        ),
      ),
      _SearchItem(
        searchText: 'export json backup accounts rules splits',
        child: _SettingRow(
          icon: Icons.data_object_rounded,
          title: 'Export JSON',
          subtitle: 'Full JSON backup (accounts, rules, splits)',
          trailing: Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: colors.textTertiary,
          ),
          onTap: () => showKharchaExportModal(
            context,
            title: 'JSON Backup',
            content: ref.read(repositoryProvider).exportJson(),
            successMessage: 'Copied JSON backup to clipboard',
          ),
        ),
      ),
    ];
  }

  List<_SearchItem> _aboutItems(
    BuildContext context,
    WidgetRef ref,
    KharchaColors colors,
  ) {
    return [
      _SearchItem(
        searchText: 'privacy policy about security offline',
        child: _SettingRow(
          icon: Icons.privacy_tip_outlined,
          title: 'Privacy policy',
          subtitle: 'What is stored, what never leaves this phone',
          trailing: Icon(
            Icons.open_in_new_rounded,
            size: 18,
            color: colors.textTertiary,
          ),
          onTap: () => _openPrivacyPolicy(context, ref),
        ),
      ),
      _SearchItem(
        searchText: 'about app version kharchalens',
        child: _SettingRow(
          icon: Icons.info_outline_rounded,
          title: 'App version',
          subtitle: 'KharchaLens v1.0 · Local SQLite vault',
          trailing: Text(
            'v1.0',
            style: KharchaTypography.labelMeta.copyWith(
              color: colors.textTertiary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    ];
  }

  List<_SearchItem> _dangerItems(
    BuildContext context,
    WidgetRef ref,
    KharchaColors colors,
  ) {
    return [
      _SearchItem(
        searchText: 'danger zone reset app lock pin',
        child: _SettingRow(
          icon: Icons.lock_reset_rounded,
          iconColor: colors.semanticDebitAlert,
          title: 'Reset app lock PIN',
          titleColor: colors.semanticDebitAlert,
          subtitle: 'Clear stored 4-digit PIN and disable lock',
          onTap: () => _confirmResetPin(context, ref),
        ),
      ),
      _SearchItem(
        searchText: 'danger zone clear smart rules delete',
        child: _SettingRow(
          icon: Icons.delete_sweep_outlined,
          iconColor: colors.semanticDebitAlert,
          title: 'Clear smart rules',
          titleColor: colors.semanticDebitAlert,
          subtitle: 'Remove all custom auto-categorization rules',
          onTap: () => _confirmClearRules(context, ref),
        ),
      ),
      _SearchItem(
        searchText: 'danger zone delete account data remove local ledger',
        child: _SettingRow(
          icon: Icons.delete_forever_outlined,
          iconColor: colors.semanticDebitAlert,
          title: 'Delete account & data',
          titleColor: colors.semanticDebitAlert,
          subtitle: 'Removes your account, cloud copy and local ledger',
          trailing: Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: colors.textTertiary,
          ),
          onTap: () => _confirmDeleteAccount(context, ref),
        ),
      ),
    ];
  }

  Widget? _sectionIfMatch({
    required String label,
    required String query,
    required List<_SearchItem> items,
    Widget? action,
  }) {
    final matched = query.isEmpty
        ? items
        : items
            .where(
              (item) =>
                  _matches('${label.toLowerCase()} ${item.searchText}', query),
            )
            .toList();
    if (matched.isEmpty) return null;
    return _SettingsGroupSection(
      label: label,
      action: action,
      children: [for (final item in matched) item.child],
    );
  }

  bool _matches(String haystack, String query) {
    return query.isEmpty || haystack.toLowerCase().contains(query);
  }

  Future<void> _toggleAppLock(
    BuildContext context,
    WidgetRef ref,
    bool value,
    bool hasPin,
  ) async {
    HapticFeedback.selectionClick();
    if (!value) {
      ref.read(appLockEnabledProvider.notifier).setEnabled(false);
      return;
    }
    if (!hasPin) {
      final configured = await _showPinSetupDialog(context, ref);
      if (!context.mounted || !configured) return;
    }
    ref.read(appLockEnabledProvider.notifier).setEnabled(true);
  }

  Future<void> _openPrivacyPolicy(BuildContext context, WidgetRef ref) async {
    HapticFeedback.selectionClick();
    final opened = await ref
        .read(nativeCaptureBridgeProvider)
        .openExternalUrl(kPrivacyPolicyUrl);
    if (!opened && context.mounted) {
      _showToast(context, 'Open $kPrivacyPolicyUrl in your browser');
    }
  }

  Future<void> _confirmResetPin(BuildContext context, WidgetRef ref) async {
    final confirmed = await _confirmDangerAction(
      context,
      title: 'Reset app lock PIN?',
      message: 'This clears your 4-digit PIN and turns off App lock.',
      confirmLabel: 'Reset PIN',
    );
    if (!confirmed || !context.mounted) return;
    ref.read(appPinProvider.notifier).clearPin();
    ref.read(appLockEnabledProvider.notifier).setEnabled(false);
    _showToast(context, 'App lock PIN cleared');
  }

  Future<void> _confirmClearRules(BuildContext context, WidgetRef ref) async {
    final rules = ref.read(smartRulesProvider);
    if (rules.isEmpty) {
      _showToast(context, 'No smart rules to clear');
      return;
    }
    final confirmed = await _confirmDangerAction(
      context,
      title: 'Clear all smart rules?',
      message: 'Removes ${rules.length} custom categorization rule(s).',
      confirmLabel: 'Clear rules',
    );
    if (!confirmed || !context.mounted) return;
    final repo = ref.read(repositoryProvider);
    for (final rule in rules) {
      repo.deleteSmartRule(rule.id);
    }
    _showToast(context, 'Cleared smart rules');
  }

  /// Play requires an in-app route to delete an account and its data.
  Future<void> _confirmDeleteAccount(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final confirmed = await _confirmDangerAction(
      context,
      title: 'Delete account?',
      message: 'This permanently removes your account, the cloud copy of your '
          'transactions, budgets and splits, and every local record on '
          'this phone. This cannot be undone.',
      confirmLabel: 'Delete permanently',
    );
    if (!confirmed || !context.mounted) return;
    try {
      await ref.read(authUserProvider.notifier).deleteAccount();
      if (!context.mounted) return;
      _showToast(context, 'Account and local data deleted');
    } catch (e) {
      if (!context.mounted) return;
      _showToast(context, e.toString().replaceFirst('AuthException: ', ''));
    }
  }

  void _showToast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

/// Opens a draggable bottom sheet displaying exported CSV or JSON text.
Future<void> showKharchaExportModal(
  BuildContext context, {
  required String title,
  required String content,
  required String successMessage,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => _ExportModalSheet(
      title: title,
      content: content,
      onCopy: () async {
        await Clipboard.setData(ClipboardData(text: content));
        if (sheetContext.mounted) Navigator.of(sheetContext).pop();
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(successMessage)),
          );
        }
      },
    ),
  );
}

class _ExportModalSheet extends StatelessWidget {
  final String title;
  final String content;
  final VoidCallback onCopy;

  const _ExportModalSheet({
    required this.title,
    required this.content,
    required this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, scrollController) => Padding(
        padding: const EdgeInsets.fromLTRB(
          KharchaSpacing.s20,
          KharchaSpacing.s8,
          KharchaSpacing.s20,
          KharchaSpacing.s20,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _ExportModalHeader(
              title: title,
              onClose: () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: KharchaSpacing.s12),
            Expanded(
              child: _ExportContentBox(
                content: content,
                scrollController: scrollController,
              ),
            ),
            const SizedBox(height: KharchaSpacing.s16),
            _CopyClipboardButton(colors: colors, onCopy: onCopy),
          ],
        ),
      ),
    );
  }
}

class _CopyClipboardButton extends StatelessWidget {
  final KharchaColors colors;
  final VoidCallback onCopy;

  const _CopyClipboardButton({required this.colors, required this.onCopy});

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onCopy,
      child: Container(
        constraints: const BoxConstraints(minHeight: 50),
        decoration: BoxDecoration(
          color: colors.brandPrimary,
          borderRadius: BorderRadius.circular(KharchaRadius.pill),
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.copy_rounded, size: 18, color: colors.brandOnPrimary),
            const SizedBox(width: KharchaSpacing.s8),
            Text(
              'Copy to clipboard',
              style: KharchaTypography.titleCard.copyWith(
                color: colors.brandOnPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExportModalHeader extends StatelessWidget {
  final String title;
  final VoidCallback onClose;

  const _ExportModalHeader({required this.title, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: KharchaTypography.displaySerif.copyWith(
              color: colors.textPrimary,
              fontSize: 28,
            ),
          ),
        ),
        IconButton(
          tooltip: 'Close',
          onPressed: onClose,
          icon: Icon(Icons.close_rounded, color: colors.textSecondary),
        ),
      ],
    );
  }
}

class _ExportContentBox extends StatelessWidget {
  final String content;
  final ScrollController scrollController;

  const _ExportContentBox({
    required this.content,
    required this.scrollController,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(KharchaSpacing.s12),
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.borderHairline),
      ),
      child: SingleChildScrollView(
        controller: scrollController,
        padding: const EdgeInsets.only(bottom: KharchaSpacing.s24),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SelectableText(
            content.isEmpty ? '(No data to export)' : content,
            style: KharchaTypography.labelMeta.copyWith(
              fontFamily: KharchaTypography.fontMono,
              height: 1.45,
              color: colors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

/// 3-card AppearancePicker (`SYSTEM`, `LIGHT`, `DARK`) replacing underline tabs.
class AppearancePicker extends StatelessWidget {
  final ThemeMode mode;
  final ValueChanged<ThemeMode> onChanged;

  const AppearancePicker({
    super.key,
    required this.mode,
    required this.onChanged,
  });

  static const _options = <({String label, IconData icon, ThemeMode mode})>[
    (
      label: 'SYSTEM',
      icon: Icons.brightness_auto_outlined,
      mode: ThemeMode.system,
    ),
    (label: 'LIGHT', icon: Icons.light_mode_outlined, mode: ThemeMode.light),
    (label: 'DARK', icon: Icons.dark_mode_outlined, mode: ThemeMode.dark),
  ];

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < _options.length; i++) ...[
          if (i > 0) const SizedBox(width: KharchaSpacing.s8),
          Expanded(
            child: _AppearanceOptionCard(
              label: _options[i].label,
              icon: _options[i].icon,
              selected: mode == _options[i].mode,
              onTap: () => onChanged(_options[i].mode),
            ),
          ),
        ],
      ],
    );
  }
}

class _AppearanceOptionCard extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _AppearanceOptionCard({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Semantics(
      selected: selected,
      button: true,
      child: PressableScale(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(
            horizontal: KharchaSpacing.s8,
            vertical: KharchaSpacing.s8,
          ),
          decoration: BoxDecoration(
            color: selected ? colors.brandTint : colors.surfaceSubtle,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? colors.brandPrimary : colors.borderHairline,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? colors.brandPrimary : colors.textSecondary,
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: KharchaTypography.labelCaps.copyWith(
                  color: selected ? colors.brandPrimary : colors.textSecondary,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsGroupSection extends StatelessWidget {
  final String label;
  final Widget? action;
  final List<Widget> children;

  const _SettingsGroupSection({
    required this.label,
    this.action,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: KharchaSpacing.s4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: KharchaTypography.bodyDefault.copyWith(
                    color: colors.textTertiary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              ?action,
            ],
          ),
        ),
        const SizedBox(height: KharchaSpacing.s8),
        GroupedList(children: children),
      ],
    );
  }
}

class _EmptySearchResult extends StatelessWidget {
  final String query;

  const _EmptySearchResult({required this.query});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return GroupedList(
      children: [
        Padding(
          padding: const EdgeInsets.all(KharchaSpacing.s16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'No settings matching "$query"',
                style: KharchaTypography.titleCard.copyWith(
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Try "theme", "CSV", "PIN", "rules", or "SMS"',
                style: KharchaTypography.labelMeta.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionAction extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _SectionAction({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 40),
        padding: const EdgeInsets.symmetric(horizontal: KharchaSpacing.s8),
      ),
      child: Text(
        label,
        style: KharchaTypography.labelCaps.copyWith(
          color: colors.brandPrimary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _SettingRow extends StatelessWidget {
  final IconData? icon;
  final Color? iconColor;
  final String title;
  final Color? titleColor;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  const _SettingRow({
    this.icon,
    this.iconColor,
    required this.title,
    this.titleColor,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: KharchaSpacing.s16,
          vertical: KharchaSpacing.s12,
        ),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18, color: iconColor ?? colors.textTertiary),
              const SizedBox(width: KharchaSpacing.s12),
            ],
            Expanded(child: _buildLabels(colors)),
            if (trailing != null) ...[
              const SizedBox(width: KharchaSpacing.s12),
              Flexible(fit: FlexFit.loose, child: trailing!),
            ],
          ],
        ),
      ),
    );
    if (onTap == null) return row;
    return PressableScale(onTap: onTap, child: row);
  }

  Widget _buildLabels(KharchaColors colors) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: KharchaTypography.titleCard.copyWith(
            color: titleColor ?? colors.textPrimary,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(
            subtitle!,
            style: KharchaTypography.labelMeta.copyWith(
              color: colors.textSecondary,
            ),
          ),
        ],
      ],
    );
  }
}

class _MonthlyCapRow extends StatelessWidget {
  final BudgetRecord? budget;
  final String periodMonth;
  final bool isMasked;
  final VoidCallback onEdit;

  const _MonthlyCapRow({
    required this.budget,
    required this.periodMonth,
    required this.isMasked,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return _SettingRow(
      icon: Icons.pie_chart_outline_rounded,
      title: 'Effective monthly cap',
      subtitle: _formatPeriodMonth(periodMonth),
      trailing: Wrap(
        spacing: KharchaSpacing.s8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (budget != null)
            RupeeAmountText(
              paise: budget!.limitPaise,
              masked: isMasked,
              textAlign: TextAlign.start,
              style: KharchaTypography.amountRow.copyWith(
                color: colors.textPrimary,
              ),
            )
          else
            Text(
              'NOT SET',
              style: KharchaTypography.labelCaps.copyWith(
                color: colors.textTertiary,
              ),
            ),
          TextButton(
            onPressed: onEdit,
            style: TextButton.styleFrom(
              foregroundColor: colors.brandPrimary,
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: KharchaSpacing.s8),
            ),
            child: Text(
              'EDIT',
              style: KharchaTypography.labelCaps.copyWith(
                color: colors.brandPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AlertsToggleRow extends ConsumerStatefulWidget {
  final String settingKey;
  final IconData icon;
  final String title;
  final String subtitle;

  const _AlertsToggleRow({
    required this.settingKey,
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  ConsumerState<_AlertsToggleRow> createState() => _AlertsToggleRowState();
}

class _AlertsToggleRowState extends ConsumerState<_AlertsToggleRow> {
  late bool _enabled;

  @override
  void initState() {
    super.initState();
    final raw = ref.read(repositoryProvider).getSetting(widget.settingKey);
    _enabled = raw == null || raw == 'true';
  }

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return _SettingRow(
      icon: widget.icon,
      title: widget.title,
      subtitle: widget.subtitle,
      trailing: Switch.adaptive(
        value: _enabled,
        activeTrackColor: colors.brandPrimary,
        onChanged: (value) {
          HapticFeedback.selectionClick();
          setState(() => _enabled = value);
          ref
              .read(repositoryProvider)
              .setSetting(widget.settingKey, value.toString());
        },
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  final AccountRecord account;
  final bool masked;

  const _AccountRow({required this.account, required this.masked});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return _SettingRow(
      icon: account.accountType == 'credit'
          ? Icons.credit_card_rounded
          : Icons.account_balance_rounded,
      title: account.bankName,
      subtitle:
          '••${account.accountLast4} · ${account.accountType.toUpperCase()}',
      trailing: account.balancePaise != null
          ? RupeeAmountText(
              paise: account.balancePaise!,
              masked: masked,
              style: KharchaTypography.amountRow.copyWith(
                color: colors.textPrimary,
              ),
            )
          : Text(
              '—',
              style: KharchaTypography.amountRow.copyWith(
                color: colors.textTertiary,
              ),
            ),
    );
  }
}

class _CategoryBudgetRow extends StatelessWidget {
  final BudgetRecord budget;
  final bool masked;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _CategoryBudgetRow({
    required this.budget,
    required this.masked,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final meta = CategoryPalette.of(budget.category);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          KharchaSpacing.s16,
          KharchaSpacing.s8,
          KharchaSpacing.s8,
          KharchaSpacing.s8,
        ),
        child: Row(
          children: [
            Icon(meta.icon, size: 18, color: meta.color(context)),
            const SizedBox(width: KharchaSpacing.s12),
            Expanded(child: _buildSummaryColumn(colors)),
            IconButton(
              onPressed: onEdit,
              tooltip: 'Edit budget',
              icon: Icon(
                Icons.edit_outlined,
                size: 18,
                color: colors.textSecondary,
              ),
            ),
            IconButton(
              onPressed: onDelete,
              tooltip: 'Delete budget',
              icon: Icon(
                Icons.delete_outline_rounded,
                size: 18,
                color: colors.semanticDebitAlert,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryColumn(KharchaColors colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          budget.category,
          style: KharchaTypography.titleCard.copyWith(color: colors.textPrimary),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        RupeeAmountText(
          paise: budget.limitPaise,
          masked: masked,
          textAlign: TextAlign.start,
          style: KharchaTypography.labelMeta.copyWith(
            fontFamily: KharchaTypography.fontMono,
            color: colors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _SmartRuleRow extends StatelessWidget {
  final SmartRuleRecord rule;
  final VoidCallback onDelete;

  const _SmartRuleRow({required this.rule, required this.onDelete});

  String _formatConditionType(String raw) {
    return switch (raw.toLowerCase()) {
      'exact' => 'EXACT',
      'starts_with' || 'startswith' => 'STARTS WITH',
      _ => 'CONTAINS',
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final targets = <String>[
      if (rule.normalizedMerchant?.trim().isNotEmpty == true)
        rule.normalizedMerchant!.trim(),
      if (rule.category?.trim().isNotEmpty == true) rule.category!.trim(),
    ];
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          KharchaSpacing.s16,
          KharchaSpacing.s8,
          KharchaSpacing.s8,
          KharchaSpacing.s8,
        ),
        child: Row(
          children: [
            Flexible(child: _buildRuleTitle(colors)),
            Expanded(child: _buildTargetLabel(colors, targets)),
            IconButton(
              onPressed: onDelete,
              tooltip: 'Delete rule',
              icon: Icon(
                Icons.delete_outline_rounded,
                size: 18,
                color: colors.semanticDebitAlert,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRuleTitle(KharchaColors colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          _formatConditionType(rule.conditionType),
          style: KharchaTypography.labelCaps.copyWith(
            color: colors.brandPrimary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          rule.pattern,
          style: KharchaTypography.titleCard.copyWith(
            color: colors.textPrimary,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }

  Widget _buildTargetLabel(KharchaColors colors, List<String> targets) {
    if (targets.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(left: KharchaSpacing.s12),
      child: Text(
        '→ ${targets.join(' · ')}',
        textAlign: TextAlign.end,
        style: KharchaTypography.labelMeta.copyWith(
          color: colors.textSecondary,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

class _AutoCaptureSection extends ConsumerStatefulWidget {
  final String searchQuery;

  const _AutoCaptureSection({this.searchQuery = ''});

  @override
  ConsumerState<_AutoCaptureSection> createState() =>
      _AutoCaptureSectionState();
}

class _AutoCaptureSectionState extends ConsumerState<_AutoCaptureSection>
    with WidgetsBindingObserver {
  bool _notificationAccessEnabled = false;
  bool _smsPermissionGranted = false;
  bool _loadingStatus = true;
  bool _reparsing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshStatus();
  }

  Future<void> _refreshStatus() async {
    final bridge = ref.read(nativeCaptureBridgeProvider);
    final notif = await bridge.isNotificationAccessEnabled();
    final sms = await bridge.hasSmsPermission();
    if (!mounted) return;
    setState(() {
      _notificationAccessEnabled = notif;
      _smsPermissionGranted = sms;
      _loadingStatus = false;
    });
  }

  Future<void> _handleReparseBacklog() async {
    if (_reparsing) return;
    HapticFeedback.selectionClick();
    final bridge = ref.read(nativeCaptureBridgeProvider);
    setState(() => _reparsing = true);
    try {
      var hasSms = await bridge.hasSmsPermission();
      if (!hasSms) hasSms = await bridge.requestSmsPermission();
      if (!hasSms) {
        _finishReparse(
          granted: false,
          message: 'SMS permission is required to reparse inbox',
        );
        return;
      }
      final report = await bridge.reparseSmsBacklog(
        ref.read(ingestionServiceProvider),
      );
      final summary = report.totalProcessed == 0
          ? 'No SMS messages found to reparse'
          : 'Reparsed ${report.totalProcessed} SMS: '
              '${report.inserted} added, ${report.backfilled} enriched, '
              '${report.duplicates} duplicates';
      _finishReparse(granted: true, message: summary);
    } catch (_) {
      _finishReparse(message: 'Failed to reparse SMS backlog');
    }
  }

  void _finishReparse({bool? granted, required String message}) {
    if (!mounted) return;
    setState(() {
      if (granted != null) _smsPermissionGranted = granted;
      _reparsing = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _handleNotificationAccessTap() async {
    HapticFeedback.selectionClick();
    final bridge = ref.read(nativeCaptureBridgeProvider);
    if (_notificationAccessEnabled) {
      await bridge.openNotificationAccessSettings();
      await _refreshStatus();
      return;
    }
    final proceed = await _showNotificationDisclosureDialog(context);
    if (proceed != true) return;
    await bridge.openNotificationAccessSettings();
    await _refreshStatus();
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.searchQuery.trim().toLowerCase();
    final rows = _captureRows(context);
    final visible = (q.isEmpty
            ? rows
            : rows.where(
                (r) => 'on-device capture ${r.searchText}'.contains(q),
              ))
        .map((r) => r.child)
        .toList();
    if (visible.isEmpty) return const SizedBox.shrink();
    return _SettingsGroupSection(
      label: 'ON-DEVICE CAPTURE',
      children: visible,
    );
  }

  List<_SearchItem> _captureRows(BuildContext context) {
    final colors = KharchaColors.of(context);
    final bridge = ref.read(nativeCaptureBridgeProvider);
    return [
      _SearchItem(
        searchText: 'notification access gpay phonepe paytm cred',
        child: _StatusRow(
          icon: Icons.notifications_active_outlined,
          title: 'Notification access',
          subtitle: 'Capture GPay, PhonePe, Paytm, CRED, Amazon & BHIM',
          enabled: _notificationAccessEnabled,
          enabledLabel: 'ENABLED',
          disabledLabel: _loadingStatus ? 'CHECKING…' : 'NOT ENABLED',
          onTap: _handleNotificationAccessTap,
        ),
      ),
      _SearchItem(
        searchText: 'sms permission local bank',
        child: _StatusRow(
          icon: Icons.sms_outlined,
          title: 'SMS permission',
          subtitle: 'Read bank & UPI SMS locally on this device',
          enabled: _smsPermissionGranted,
          enabledLabel: 'GRANTED',
          disabledLabel: _loadingStatus ? 'CHECKING…' : 'NOT GRANTED',
          onTap: () async {
            HapticFeedback.selectionClick();
            await bridge.requestSmsPermission();
            await _refreshStatus();
          },
        ),
      ),
      _SearchItem(
        searchText: 'reparse sms backlog scan inbox',
        child: _SettingRow(
          icon: Icons.sync_rounded,
          title: 'Reparse SMS backlog',
          subtitle: 'Scan device SMS inbox and deduplicate entries',
          trailing: _reparsing
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: colors.brandPrimary,
                  ),
                )
              : Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: colors.textTertiary,
                ),
          onTap: _reparsing ? null : _handleReparseBacklog,
        ),
      ),
    ];
  }
}

class _StatusRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool enabled;
  final String enabledLabel;
  final String disabledLabel;
  final VoidCallback onTap;

  const _StatusRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.enabled,
    required this.enabledLabel,
    required this.disabledLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return _SettingRow(
      icon: icon,
      title: title,
      subtitle: subtitle,
      trailing: Text(
        enabled ? enabledLabel : disabledLabel,
        style: KharchaTypography.labelCaps.copyWith(
          color: enabled ? colors.semanticCredit : colors.textTertiary,
        ),
      ),
      onTap: onTap,
    );
  }
}

class _DisclosureBullet extends StatelessWidget {
  final KharchaColors colors;
  final String text;

  const _DisclosureBullet({required this.colors, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: KharchaSpacing.s12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                color: colors.brandPrimary,
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: KharchaSpacing.s12),
          Expanded(
            child: Text(
              text,
              style: KharchaTypography.bodyDefault.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<bool?> _showNotificationDisclosureDialog(BuildContext context) {
  return showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final colors = KharchaColors.of(dialogContext);
      return AlertDialog(
        backgroundColor: colors.surfaceElevated,
        shape: _dialogShape(colors),
        title: Text(
          'Let KharchaLens read payment notifications?',
          style: KharchaTypography.titleSection.copyWith(
            color: colors.textPrimary,
          ),
        ),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _DisclosureBullet(
              colors: colors,
              text: 'KharchaLens reads payment notifications from GPay, '
                  'PhonePe, Paytm, CRED, Amazon Pay and BHIM automatically.',
            ),
            _DisclosureBullet(
              colors: colors,
              text: 'Non-payment messages are discarded immediately and never stored.',
            ),
            _DisclosureBullet(
              colors: colors,
              text: 'Everything is parsed and stored locally on this phone.',
            ),
            _DisclosureBullet(
              colors: colors,
              text: 'Revoke access anytime in Android Notification access.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Not now'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              'Continue',
              style: KharchaTypography.labelCaps.copyWith(
                color: colors.brandPrimary,
              ),
            ),
          ),
        ],
      );
    },
  );
}

Future<bool> _confirmDangerAction(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final colors = KharchaColors.of(dialogContext);
      return AlertDialog(
        backgroundColor: colors.surfaceElevated,
        shape: _dialogShape(colors),
        title: Text(
          title,
          style: KharchaTypography.titleSection.copyWith(
            color: colors.textPrimary,
          ),
        ),
        content: Text(
          message,
          style: KharchaTypography.bodyDefault.copyWith(
            color: colors.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              confirmLabel,
              style: KharchaTypography.titleCard.copyWith(
                color: colors.semanticDebitAlert,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      );
    },
  );
  return result ?? false;
}

Future<void> _showEditBudgetDialog(
  BuildContext context,
  WidgetRef ref, {
  required BudgetRecord? currentBudget,
  required ({int year, int month}) period,
}) async {
  final initialRupees = currentBudget != null
      ? (currentBudget.limitPaise / 100).round().toString()
      : '';
  final controller = TextEditingController(text: initialRupees);
  final periodMonth =
      '${period.year.toString().padLeft(4, '0')}-'
      '${period.month.toString().padLeft(2, '0')}';
  await showDialog<void>(
    context: context,
    builder: (_) => _EditBudgetDialog(
      controller: controller,
      periodMonth: periodMonth,
      currentBudget: currentBudget,
      onSave: (limitPaise) {
        final id = (currentBudget != null &&
                currentBudget.periodMonth == periodMonth)
            ? currentBudget.id
            : 'budget_all_$periodMonth';
        ref.read(repositoryProvider).upsertBudget(
              BudgetRecord(
                id: id,
                category: 'ALL',
                limitPaise: limitPaise,
                periodMonth: periodMonth,
              ),
            );
      },
    ),
  );
  controller.dispose();
}

class _EditBudgetDialog extends StatefulWidget {
  final TextEditingController controller;
  final String periodMonth;
  final BudgetRecord? currentBudget;
  final ValueChanged<int> onSave;

  const _EditBudgetDialog({
    required this.controller,
    required this.periodMonth,
    required this.currentBudget,
    required this.onSave,
  });

  @override
  State<_EditBudgetDialog> createState() => _EditBudgetDialogState();
}

class _EditBudgetDialogState extends State<_EditBudgetDialog> {
  String? _errorText;

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return AlertDialog(
      backgroundColor: colors.surfaceElevated,
      shape: _dialogShape(colors),
      title: Text(
        'Edit monthly budget',
        style: KharchaTypography.titleSection.copyWith(
          color: colors.textPrimary,
        ),
      ),
      content: _buildContent(colors),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            'Cancel',
            style: KharchaTypography.labelMeta.copyWith(
              color: colors.textSecondary,
            ),
          ),
        ),
        TextButton(
          onPressed: _submit,
          child: Text(
            'Save',
            style: KharchaTypography.titleCard.copyWith(
              color: colors.brandPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildContent(KharchaColors colors) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Set the overall cap for ${_formatPeriodMonth(widget.periodMonth)}.',
          style: KharchaTypography.labelMeta.copyWith(
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: KharchaSpacing.s12),
        TextField(
          controller: widget.controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          autofocus: true,
          style: KharchaTypography.amountRow.copyWith(color: colors.textPrimary),
          decoration: _fieldDecoration(
            colors,
            label: 'MONTHLY LIMIT',
            hint: 'e.g. 35000',
            prefixText: '₹ ',
            errorText: _errorText,
          ),
        ),
      ],
    );
  }

  void _submit() {
    final parsed = double.tryParse(
      widget.controller.text.trim().replaceAll(',', ''),
    );
    if (parsed == null || parsed <= 0) {
      setState(() => _errorText = 'Enter a valid amount greater than 0');
      return;
    }
    widget.onSave((parsed * 100).round());
    Navigator.of(context).pop();
  }
}

Future<void> _showAddRuleDialog(BuildContext context, WidgetRef ref) async {
  await showDialog<void>(
    context: context,
    builder: (_) => _AddRuleDialog(
      onSave: (rule) => ref.read(repositoryProvider).upsertSmartRule(rule),
    ),
  );
}

class _AddRuleDialog extends StatefulWidget {
  final ValueChanged<SmartRuleRecord> onSave;

  const _AddRuleDialog({required this.onSave});

  @override
  State<_AddRuleDialog> createState() => _AddRuleDialogState();
}

class _AddRuleDialogState extends State<_AddRuleDialog> {
  static const _conditionTypes = ['Contains', 'StartsWith', 'Exact'];
  final _patternCtrl = TextEditingController();
  final _merchantCtrl = TextEditingController();
  late final List<String> _categories =
      CategoryPalette.all.map((c) => c.name).toList();
  String _selectedCondition = 'Contains';
  late String? _selectedCategory = _categories.first;
  String? _errorText;

  @override
  void dispose() {
    _patternCtrl.dispose();
    _merchantCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return AlertDialog(
      backgroundColor: colors.surfaceElevated,
      shape: _dialogShape(colors),
      title: Text(
        'Add smart rule',
        style: KharchaTypography.titleSection.copyWith(
          color: colors.textPrimary,
        ),
      ),
      content: SingleChildScrollView(child: _buildForm(colors)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            'Cancel',
            style: KharchaTypography.labelMeta.copyWith(
              color: colors.textSecondary,
            ),
          ),
        ),
        TextButton(
          onPressed: _submit,
          child: Text(
            'Add rule',
            style: KharchaTypography.titleCard.copyWith(
              color: colors.brandPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildForm(KharchaColors colors) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<String>(
          initialValue: _selectedCondition,
          decoration: _fieldDecoration(colors, label: 'CONDITION'),
          items: [
            for (final type in _conditionTypes)
              DropdownMenuItem(value: type, child: Text(type)),
          ],
          onChanged: (v) {
            if (v != null) setState(() => _selectedCondition = v);
          },
        ),
        const SizedBox(height: KharchaSpacing.s12),
        TextField(
          controller: _patternCtrl,
          decoration: _fieldDecoration(
            colors,
            label: 'MERCHANT PATTERN',
            hint: 'e.g. SWIGGY',
            errorText: _errorText,
          ),
        ),
        const SizedBox(height: KharchaSpacing.s12),
        TextField(
          controller: _merchantCtrl,
          decoration: _fieldDecoration(
            colors,
            label: 'NORMALIZED MERCHANT',
            hint: 'Optional — e.g. Swiggy',
          ),
        ),
        const SizedBox(height: KharchaSpacing.s12),
        DropdownButtonFormField<String?>(
          initialValue: _selectedCategory,
          decoration: _fieldDecoration(colors, label: 'ASSIGN CATEGORY'),
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('Keep existing category'),
            ),
            for (final cat in _categories)
              DropdownMenuItem<String?>(value: cat, child: Text(cat)),
          ],
          onChanged: (v) => setState(() => _selectedCategory = v),
        ),
      ],
    );
  }

  void _submit() {
    final pattern = _patternCtrl.text.trim();
    final merchant = _merchantCtrl.text.trim();
    if (pattern.isEmpty) {
      setState(() => _errorText = 'Pattern is required');
      return;
    }
    if (_selectedCategory == null && merchant.isEmpty) {
      setState(() => _errorText = 'Provide a category or normalized merchant');
      return;
    }
    widget.onSave(
      SmartRuleRecord(
        id: const Uuid().v4(),
        conditionType: _selectedCondition,
        pattern: pattern,
        normalizedMerchant: merchant.isEmpty ? null : merchant,
        category: _selectedCategory,
        priority: 100,
        createdAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    Navigator.of(context).pop();
  }
}

Future<bool> _showPinSetupDialog(BuildContext context, WidgetRef ref) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => _PinSetupDialog(
      onSave: (pin) => ref.read(appPinProvider.notifier).setPin(pin),
    ),
  );
  return result ?? false;
}

class _PinSetupDialog extends StatefulWidget {
  final ValueChanged<String> onSave;

  const _PinSetupDialog({required this.onSave});

  @override
  State<_PinSetupDialog> createState() => _PinSetupDialogState();
}

class _PinSetupDialogState extends State<_PinSetupDialog> {
  final _pinCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _pinCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return AlertDialog(
      backgroundColor: colors.surfaceElevated,
      shape: _dialogShape(colors),
      title: Text(
        'Set 4-digit PIN',
        style: KharchaTypography.titleSection.copyWith(
          color: colors.textPrimary,
        ),
      ),
      content: _buildFields(colors),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(
            'Cancel',
            style: KharchaTypography.labelMeta.copyWith(
              color: colors.textSecondary,
            ),
          ),
        ),
        TextButton(
          onPressed: _submit,
          child: Text(
            'Save PIN',
            style: KharchaTypography.titleCard.copyWith(
              color: colors.brandPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFields(KharchaColors colors) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _pinCtrl,
          keyboardType: TextInputType.number,
          obscureText: true,
          maxLength: 4,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: KharchaTypography.amountRow.copyWith(color: colors.textPrimary),
          decoration: _fieldDecoration(colors, label: '4-DIGIT PIN'),
        ),
        const SizedBox(height: KharchaSpacing.s12),
        TextField(
          controller: _confirmCtrl,
          keyboardType: TextInputType.number,
          obscureText: true,
          maxLength: 4,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: KharchaTypography.amountRow.copyWith(color: colors.textPrimary),
          decoration: _fieldDecoration(
            colors,
            label: 'CONFIRM PIN',
            errorText: _errorText,
          ),
        ),
      ],
    );
  }

  void _submit() {
    final pin = _pinCtrl.text.trim();
    final confirm = _confirmCtrl.text.trim();
    if (!AppLockService.isValidPin(pin)) {
      setState(() => _errorText = 'Enter a valid 4-digit numeric PIN');
      return;
    }
    if (pin != confirm) {
      setState(() => _errorText = 'PINs do not match');
      return;
    }
    widget.onSave(pin);
    Navigator.of(context).pop(true);
  }
}

InputDecoration _fieldDecoration(
  KharchaColors colors, {
  required String label,
  String? hint,
  String? prefixText,
  String? errorText,
}) {
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: BorderSide(color: colors.borderHairline),
  );
  return InputDecoration(
    labelText: label,
    labelStyle: KharchaTypography.labelCaps.copyWith(color: colors.textTertiary),
    floatingLabelStyle: KharchaTypography.labelCaps.copyWith(
      color: colors.textTertiary,
    ),
    hintText: hint,
    prefixText: prefixText,
    errorText: errorText,
    filled: true,
    fillColor: colors.surfacePrimary,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(
      horizontal: KharchaSpacing.s12,
      vertical: KharchaSpacing.s12,
    ),
    border: border,
    enabledBorder: border,
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: colors.borderFocus, width: 1.5),
    ),
  );
}

ShapeBorder _dialogShape(KharchaColors colors) {
  return RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(KharchaRadius.heroCard),
    side: BorderSide(color: colors.borderHairline),
  );
}

String _formatPeriodMonth(String periodMonth) {
  final parts = periodMonth.split('-');
  if (parts.length != 2) return periodMonth;
  final year = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  if (year == null || month == null || month < 1 || month > 12) {
    return periodMonth;
  }
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${months[month - 1]} $year';
}
