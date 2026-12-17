import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../data/repositories/transaction_repository.dart';
import '../providers/app_providers.dart';
import '../services/app_lock_service.dart';
import '../theme/category_palette.dart';
import '../theme/kharchalens_theme.dart';
import '../theme/passbook.dart';
import '../widgets/category_budget_dialog.dart';
import '../widgets/rupee_amount_text.dart';

/// Public URL of the hosted privacy policy. Play requires a reachable link on
/// the store listing, and the app surfaces the same page from Settings.
const String kPrivacyPolicyUrl =
    'https://priyaranjan122002.github.io/kharcha-lens/privacy/';

/// Settings, Rules, Appearance, Privacy & Offline Backup screen for KharchaLens.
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
          padding: const EdgeInsets.only(bottom: KharchaSpacing.s48),
          children: const [
            PassbookHeader(eyebrow: 'SETTINGS', title: 'Preferences'),
            SizedBox(height: KharchaSpacing.s8),
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: KharchaSpacing.s16,
              ),
              child: SettingsSectionsContent(),
            ),
          ],
        ),
      ),
    );
  }
}

/// Reusable column of all KharchaLens settings sections (Accounts, Budgets,
/// Smart Rules, Auto-Capture, Security, Appearance & Privacy, Data Export).
class SettingsSectionsContent extends ConsumerWidget {
  const SettingsSectionsContent({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = KharchaColors.of(context);
    final accounts = ref.watch(accountsProvider);
    final budget = ref.watch(effectiveMonthlyBudgetProvider);
    final budgets = ref.watch(budgetsProvider);
    final smartRules = ref.watch(smartRulesProvider);
    final themeMode = ref.watch(themeModeProvider);
    final isMasked = ref.watch(privacyMaskProvider);
    final appLockEnabled = ref.watch(appLockEnabledProvider);
    final appPin = ref.watch(appPinProvider);
    final period = ref.watch(selectedPeriodProvider);
    final periodMonth =
        '${period.year.toString().padLeft(4, '0')}-${period.month.toString().padLeft(2, '0')}';
    final categoryBudgets = budgets
        .where((b) => b.category != 'ALL' && b.limitPaise > 0)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LedgerSection(
          label: 'ACCOUNTS & BALANCES',
          children: [
            if (accounts.isEmpty)
              _SettingRow(
                icon: Icons.account_balance_outlined,
                title: 'No accounts discovered',
                subtitle: 'Bank & UPI SMS appear here automatically',
              )
            else
              for (var i = 0; i < accounts.length; i++) ...[
                if (i > 0) const LedgerRule(indent: KharchaSpacing.s16),
                _AccountRow(account: accounts[i], masked: isMasked),
              ],
          ],
        ),
        const SizedBox(height: KharchaSpacing.s16),

        LedgerSection(
          label: 'MONTHLY & CATEGORY BUDGETS',
          action: _SectionAction(
            label: 'ADD CAP',
            onTap: () => showCategoryBudgetDialog(
              context,
              repo: ref.read(repositoryProvider),
              period: period,
            ),
          ),
          children: [
            _SettingRow(
              icon: Icons.pie_chart_outline_rounded,
              title: 'Effective monthly cap',
              subtitle: _formatPeriodMonth(periodMonth),
              trailing: Wrap(
                spacing: KharchaSpacing.s8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (budget != null)
                    RupeeAmountText(
                      paise: budget.limitPaise,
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
                    onPressed: () => _showEditBudgetDialog(
                      context,
                      ref,
                      currentBudget: budget,
                      period: period,
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: colors.brandPrimary,
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: KharchaSpacing.s8,
                      ),
                    ),
                    child: Text(
                      'EDIT',
                      style: KharchaTypography.labelCaps.copyWith(
                        color: colors.brandPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (categoryBudgets.isNotEmpty)
              for (var i = 0; i < categoryBudgets.length; i++) ...[
                const LedgerRule(indent: KharchaSpacing.s16),
                _CategoryBudgetRow(
                  budget: categoryBudgets[i],
                  masked: isMasked,
                  onEdit: () => showCategoryBudgetDialog(
                    context,
                    repo: ref.read(repositoryProvider),
                    period: period,
                    existing: categoryBudgets[i],
                  ),
                  onDelete: () {
                    HapticFeedback.selectionClick();
                    ref
                        .read(repositoryProvider)
                        .deleteBudget(categoryBudgets[i].id);
                  },
                ),
              ],
          ],
        ),
        const SizedBox(height: KharchaSpacing.s16),

        LedgerSection(
          label: 'SMART RULES ENGINE',
          action: _SectionAction(
            label: 'ADD RULE',
            onTap: () => _showAddRuleDialog(context, ref),
          ),
          children: [
            if (smartRules.isEmpty)
              _SettingRow(
                icon: Icons.auto_fix_high_rounded,
                title: 'No smart rules configured',
                subtitle: 'Auto-categorize merchants as they arrive',
              )
            else
              for (var i = 0; i < smartRules.length; i++) ...[
                if (i > 0) const LedgerRule(indent: KharchaSpacing.s16),
                _SmartRuleRow(
                  rule: smartRules[i],
                  onDelete: () {
                    HapticFeedback.selectionClick();
                    ref
                        .read(repositoryProvider)
                        .deleteSmartRule(smartRules[i].id);
                  },
                ),
              ],
          ],
        ),
        const SizedBox(height: KharchaSpacing.s16),

        const _AutoCaptureSection(),
        const SizedBox(height: KharchaSpacing.s16),

        LedgerSection(
          label: 'SECURITY & APP LOCK',
          children: [
            _SettingRow(
              icon: Icons.lock_outline_rounded,
              title: 'App lock',
              subtitle: appLockEnabled
                  ? 'Biometrics with 4-digit PIN fallback'
                  : 'Require biometrics or a 4-digit PIN on launch',
              trailing: Switch.adaptive(
                value: appLockEnabled,
                activeTrackColor: colors.brandPrimary,
                onChanged: (value) async {
                  HapticFeedback.selectionClick();
                  if (!value) {
                    ref.read(appLockEnabledProvider.notifier).setEnabled(false);
                    return;
                  }
                  if (appPin == null || appPin.isEmpty) {
                    final configured = await _showPinSetupDialog(context, ref);
                    if (!context.mounted) return;
                    if (!configured) return;
                  }
                  ref.read(appLockEnabledProvider.notifier).setEnabled(true);
                },
              ),
            ),
            if (appLockEnabled || (appPin != null && appPin.isNotEmpty)) ...[
              const LedgerRule(indent: KharchaSpacing.s16),
              _SettingRow(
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
            ],
          ],
        ),
        const SizedBox(height: KharchaSpacing.s16),

        LedgerSection(
          label: 'APPEARANCE & PRIVACY',
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                KharchaSpacing.s16,
                KharchaSpacing.s12,
                KharchaSpacing.s16,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Theme',
                    style: KharchaTypography.titleCard.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: KharchaSpacing.s8),
                  _ThemeModeTabs(
                    mode: themeMode,
                    onChanged: (mode) {
                      HapticFeedback.selectionClick();
                      ref.read(themeModeProvider.notifier).setThemeMode(mode);
                    },
                  ),
                ],
              ),
            ),
            const LedgerRule(indent: KharchaSpacing.s16),
            _SettingRow(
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
          ],
        ),
        const SizedBox(height: KharchaSpacing.s16),

        LedgerSection(
          label: 'DATA & PORTABILITY',
          children: [
            _SettingRow(
              icon: Icons.table_chart_outlined,
              title: 'Export CSV',
              subtitle: 'Spreadsheet-ready transaction export',
              trailing: Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: colors.textTertiary,
              ),
              onTap: () {
                final csv = ref.read(repositoryProvider).exportCsv();
                _showExportModal(
                  context,
                  title: 'CSV Export',
                  content: csv,
                  successMessage: 'Copied CSV export to clipboard',
                );
              },
            ),
            const LedgerRule(indent: KharchaSpacing.s16),
            _SettingRow(
              icon: Icons.data_object_rounded,
              title: 'Export JSON',
              subtitle: 'Full JSON backup (accounts, rules, splits)',
              trailing: Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: colors.textTertiary,
              ),
              onTap: () {
                final jsonStr = ref.read(repositoryProvider).exportJson();
                _showExportModal(
                  context,
                  title: 'JSON Backup',
                  content: jsonStr,
                  successMessage: 'Copied JSON backup to clipboard',
                );
              },
            ),
            const LedgerRule(indent: KharchaSpacing.s16),
            _SettingRow(
              icon: Icons.privacy_tip_outlined,
              title: 'Privacy policy',
              subtitle: 'What is stored, what never leaves this phone',
              trailing: Icon(
                Icons.open_in_new_rounded,
                size: 18,
                color: colors.textTertiary,
              ),
              onTap: () async {
                HapticFeedback.selectionClick();
                final opened = await ref
                    .read(nativeCaptureBridgeProvider)
                    .openExternalUrl(kPrivacyPolicyUrl);
                if (!opened && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Open $kPrivacyPolicyUrl in your browser',
                      ),
                    ),
                  );
                }
              },
            ),
            const LedgerRule(indent: KharchaSpacing.s16),
            _SettingRow(
              icon: Icons.delete_forever_outlined,
              title: 'Delete account & data',
              subtitle: 'Removes your account, cloud copy and local ledger',
              trailing: Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: colors.semanticDebitAlert,
              ),
              onTap: () => _confirmDeleteAccount(context, ref),
            ),
          ],
        ),
      ],
    );
  }

  /// Play requires an in-app route to delete an account and its data.
  Future<void> _confirmDeleteAccount(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final c = KharchaColors.of(dialogContext);
        return AlertDialog(
          backgroundColor: c.surfaceElevated,
          shape: _dialogShape(c),
          title: Text(
            'Delete account?',
            style: KharchaTypography.titleSection.copyWith(
              color: c.textPrimary,
            ),
          ),
          content: Text(
            'This permanently removes your account, the cloud copy of your '
            'transactions, budgets and splits, and every local record on '
            'this phone. This cannot be undone.',
            style: KharchaTypography.bodyDefault.copyWith(
              color: c.textSecondary,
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
                'Delete permanently',
                style: KharchaTypography.labelCaps.copyWith(
                  color: c.semanticDebitAlert,
                ),
              ),
            ),
          ],
        );
      },
    );
    if (confirmed != true) return;
    try {
      await ref.read(authUserProvider.notifier).deleteAccount();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Account and local data deleted')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.toString().replaceFirst('AuthException: ', ''),
          ),
        ),
      );
    }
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
        '${period.year.toString().padLeft(4, '0')}-${period.month.toString().padLeft(2, '0')}';

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        String? errorText;
        return StatefulBuilder(
          builder: (context, setState) {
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
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Set the overall cap for ${_formatPeriodMonth(periodMonth)}.',
                    style: KharchaTypography.labelMeta.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: KharchaSpacing.s12),
                  TextField(
                    controller: controller,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    autofocus: true,
                    style: KharchaTypography.amountRow.copyWith(
                      color: colors.textPrimary,
                    ),
                    decoration: _fieldDecoration(
                      colors,
                      label: 'MONTHLY LIMIT',
                      hint: 'e.g. 35000',
                      prefixText: '₹ ',
                      errorText: errorText,
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  child: Text(
                    'Cancel',
                    style: KharchaTypography.labelMeta.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    final parsed = double.tryParse(
                      controller.text.trim().replaceAll(',', ''),
                    );
                    if (parsed == null || parsed <= 0) {
                      setState(() {
                        errorText = 'Enter a valid amount greater than 0';
                      });
                      return;
                    }
                    final limitPaise = (parsed * 100).round();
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
                    Navigator.of(dialogContext).pop();
                  },
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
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
          },
        );
      },
    );
    controller.dispose();
  }

  Future<void> _showAddRuleDialog(BuildContext context, WidgetRef ref) async {
    const conditionTypes = ['Contains', 'StartsWith', 'Exact'];
    final patternController = TextEditingController();
    final merchantController = TextEditingController();
    final categories = CategoryPalette.all.map((c) => c.name).toList();

    var selectedCondition = 'Contains';
    String? selectedCategory = categories.first;
    String? errorText;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setState) {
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
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: selectedCondition,
                      decoration: _fieldDecoration(
                        colors,
                        label: 'CONDITION',
                      ),
                      items: [
                        for (final type in conditionTypes)
                          DropdownMenuItem(value: type, child: Text(type)),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => selectedCondition = value);
                        }
                      },
                    ),
                    const SizedBox(height: KharchaSpacing.s12),
                    TextField(
                      controller: patternController,
                      decoration: _fieldDecoration(
                        colors,
                        label: 'MERCHANT PATTERN',
                        hint: 'e.g. SWIGGY',
                        errorText: errorText,
                      ),
                    ),
                    const SizedBox(height: KharchaSpacing.s12),
                    TextField(
                      controller: merchantController,
                      decoration: _fieldDecoration(
                        colors,
                        label: 'NORMALIZED MERCHANT',
                        hint: 'Optional — e.g. Swiggy',
                      ),
                    ),
                    const SizedBox(height: KharchaSpacing.s12),
                    DropdownButtonFormField<String?>(
                      initialValue: selectedCategory,
                      decoration: _fieldDecoration(
                        colors,
                        label: 'ASSIGN CATEGORY',
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('Keep existing category'),
                        ),
                        for (final cat in categories)
                          DropdownMenuItem<String?>(
                            value: cat,
                            child: Text(cat),
                          ),
                      ],
                      onChanged: (value) {
                        setState(() => selectedCategory = value);
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  child: Text(
                    'Cancel',
                    style: KharchaTypography.labelMeta.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    final pattern = patternController.text.trim();
                    final normalizedMerchant = merchantController.text.trim();
                    if (pattern.isEmpty) {
                      setState(() {
                        errorText = 'Pattern is required';
                      });
                      return;
                    }
                    if (selectedCategory == null &&
                        normalizedMerchant.isEmpty) {
                      setState(() {
                        errorText =
                            'Provide a category or normalized merchant';
                      });
                      return;
                    }

                    final nowMs = DateTime.now().millisecondsSinceEpoch;
                    ref.read(repositoryProvider).upsertSmartRule(
                          SmartRuleRecord(
                            id: const Uuid().v4(),
                            conditionType: selectedCondition,
                            pattern: pattern,
                            normalizedMerchant: normalizedMerchant.isEmpty
                                ? null
                                : normalizedMerchant,
                            category: selectedCategory,
                            priority: 100,
                            createdAtMs: nowMs,
                          ),
                        );
                    Navigator.of(dialogContext).pop();
                  },
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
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
          },
        );
      },
    );

    patternController.dispose();
    merchantController.dispose();
  }

  Future<void> _showExportModal(
    BuildContext context, {
    required String title,
    required String content,
    required String successMessage,
  }) async {
    final colors = KharchaColors.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) {
        return DraggableScrollableSheet(
          initialChildSize: 0.72,
          minChildSize: 0.45,
          maxChildSize: 0.92,
          expand: false,
          builder: (context, scrollController) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(
                KharchaSpacing.s20,
                KharchaSpacing.s8,
                KharchaSpacing.s20,
                KharchaSpacing.s20,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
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
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        icon: Icon(
                          Icons.close_rounded,
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: KharchaSpacing.s12),
                  Expanded(
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(KharchaSpacing.s12),
                      decoration: BoxDecoration(
                        color: colors.surfaceSubtle,
                        border: Border.all(color: colors.borderHairline),
                      ),
                      child: SingleChildScrollView(
                        controller: scrollController,
                        padding:
                            const EdgeInsets.only(bottom: KharchaSpacing.s24),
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
                    ),
                  ),
                  const SizedBox(height: KharchaSpacing.s16),
                  LedgerButton(
                    label: 'Copy to clipboard',
                    icon: Icons.copy_rounded,
                    onTap: () async {
                      await Clipboard.setData(ClipboardData(text: content));
                      if (sheetContext.mounted) {
                        Navigator.of(sheetContext).pop();
                      }
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(successMessage)),
                        );
                      }
                    },
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<bool> _showPinSetupDialog(BuildContext context, WidgetRef ref) async {
    final pinController = TextEditingController();
    final confirmController = TextEditingController();
    String? errorText;

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setState) {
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
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: pinController,
                    keyboardType: TextInputType.number,
                    obscureText: true,
                    maxLength: 4,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: KharchaTypography.amountRow.copyWith(
                      color: colors.textPrimary,
                    ),
                    decoration: _fieldDecoration(
                      colors,
                      label: '4-DIGIT PIN',
                    ),
                  ),
                  const SizedBox(height: KharchaSpacing.s12),
                  TextField(
                    controller: confirmController,
                    keyboardType: TextInputType.number,
                    obscureText: true,
                    maxLength: 4,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: KharchaTypography.amountRow.copyWith(
                      color: colors.textPrimary,
                    ),
                    decoration: _fieldDecoration(
                      colors,
                      label: 'CONFIRM PIN',
                      errorText: errorText,
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  child: Text(
                    'Cancel',
                    style: KharchaTypography.labelMeta.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    final pin = pinController.text.trim();
                    final confirm = confirmController.text.trim();
                    if (!AppLockService.isValidPin(pin)) {
                      setState(() {
                        errorText = 'Enter a valid 4-digit numeric PIN';
                      });
                      return;
                    }
                    if (pin != confirm) {
                      setState(() {
                        errorText = 'PINs do not match';
                      });
                      return;
                    }
                    ref.read(appPinProvider.notifier).setPin(pin);
                    Navigator.of(dialogContext).pop(true);
                  },
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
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
          },
        );
      },
    );

    pinController.dispose();
    confirmController.dispose();
    return result ?? false;
  }
}

// ---------------------------------------------------------------------------
// Paper primitives local to Settings
// ---------------------------------------------------------------------------

InputDecoration _fieldDecoration(
  KharchaColors colors, {
  required String label,
  String? hint,
  String? prefixText,
  String? errorText,
}) {
  return InputDecoration(
    labelText: label,
    labelStyle: KharchaTypography.labelCaps.copyWith(
      color: colors.textTertiary,
    ),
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
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(KharchaRadius.button),
      borderSide: BorderSide(color: colors.borderHairline),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(KharchaRadius.button),
      borderSide: BorderSide(color: colors.borderHairline),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(KharchaRadius.button),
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
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: KharchaSpacing.s8),
      ),
      child: Text(
        label,
        style: KharchaTypography.labelCaps.copyWith(color: colors.brandPrimary),
      ),
    );
  }
}

class _SettingRow extends StatelessWidget {
  final IconData? icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  const _SettingRow({
    this.icon,
    required this.title,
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
          vertical: KharchaSpacing.s8,
        ),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 18,
                color: colors.textTertiary,
              ),
              const SizedBox(width: KharchaSpacing.s12),
            ],
            Expanded(
              flex: 2,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: KharchaTypography.titleCard.copyWith(
                      color: colors.textPrimary,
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
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: KharchaSpacing.s12),
              Flexible(fit: FlexFit.loose, child: trailing!),
            ],
          ],
        ),
      ),
    );

    if (onTap == null) return row;
    return Material(
      color: Colors.transparent,
      child: InkWell(onTap: onTap, child: row),
    );
  }
}

class _ThemeModeTabs extends StatelessWidget {
  final ThemeMode mode;
  final ValueChanged<ThemeMode> onChanged;

  const _ThemeModeTabs({required this.mode, required this.onChanged});

  static const _options = <({String label, ThemeMode mode})>[
    (label: 'SYSTEM', mode: ThemeMode.system),
    (label: 'LIGHT', mode: ThemeMode.light),
    (label: 'DARK', mode: ThemeMode.dark),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Row(
      children: [
        for (var i = 0; i < _options.length; i++)
          Expanded(
            child: Semantics(
              selected: mode == _options[i].mode,
              button: true,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => onChanged(_options[i].mode),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: mode == _options[i].mode
                              ? colors.accentMargin
                              : colors.borderHairline,
                          width: mode == _options[i].mode ? 2 : 1,
                        ),
                      ),
                    ),
                    child: Text(
                      _options[i].label,
                      style: KharchaTypography.labelCaps.copyWith(
                        color: mode == _options[i].mode
                            ? colors.textPrimary
                            : colors.textTertiary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _AccountRow extends StatelessWidget {
  final AccountRecord account;
  final bool masked;

  const _AccountRow({
    required this.account,
    required this.masked,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: KharchaSpacing.s16,
          vertical: KharchaSpacing.s8,
        ),
        child: Row(
          children: [
            Icon(
              account.accountType == 'credit'
                  ? Icons.credit_card_rounded
                  : Icons.account_balance_rounded,
              size: 18,
              color: colors.textTertiary,
            ),
            const SizedBox(width: KharchaSpacing.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    account.bankName,
                    style: KharchaTypography.titleCard.copyWith(
                      color: colors.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  MonoRef(
                    value:
                        '••${account.accountLast4} · ${account.accountType.toUpperCase()}',
                  ),
                ],
              ),
            ),
            const SizedBox(width: KharchaSpacing.s12),
            if (account.balancePaise != null)
              RupeeAmountText(
                paise: account.balancePaise!,
                masked: masked,
                style: KharchaTypography.amountRow.copyWith(
                  color: colors.textPrimary,
                ),
              )
            else
              Text(
                '—',
                style: KharchaTypography.amountRow.copyWith(
                  color: colors.textTertiary,
                ),
              ),
          ],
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
    final catColor = meta.color(context);

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          KharchaSpacing.s16,
          KharchaSpacing.s4,
          KharchaSpacing.s8,
          KharchaSpacing.s4,
        ),
        child: Row(
          children: [
            Icon(meta.icon, size: 18, color: catColor),
            const SizedBox(width: KharchaSpacing.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    budget.category,
                    style: KharchaTypography.titleCard.copyWith(
                      color: colors.textPrimary,
                    ),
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
              ),
            ),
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
}

class _SmartRuleRow extends StatelessWidget {
  final SmartRuleRecord rule;
  final VoidCallback onDelete;

  const _SmartRuleRow({
    required this.rule,
    required this.onDelete,
  });

  String _formatConditionType(String raw) {
    switch (raw.toLowerCase()) {
      case 'exact':
        return 'EXACT';
      case 'starts_with':
      case 'startswith':
        return 'STARTS WITH';
      default:
        return 'CONTAINS';
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final targets = <String>[
      if (rule.normalizedMerchant != null &&
          rule.normalizedMerchant!.trim().isNotEmpty)
        rule.normalizedMerchant!.trim(),
      if (rule.category != null && rule.category!.trim().isNotEmpty)
        rule.category!.trim(),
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
            Flexible(
              child: Column(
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
              ),
            ),
            Expanded(
              child: targets.isEmpty
                  ? const SizedBox.shrink()
                  : Padding(
                      padding:
                          const EdgeInsets.only(left: KharchaSpacing.s12),
                      child: Text(
                        '→ ${targets.join(' · ')}',
                        textAlign: TextAlign.end,
                        style: KharchaTypography.labelMeta.copyWith(
                          color: colors.textSecondary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
            ),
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
}

class _AutoCaptureSection extends ConsumerStatefulWidget {
  const _AutoCaptureSection();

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
    if (state == AppLifecycleState.resumed) {
      _refreshStatus();
    }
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
    final ingestion = ref.read(ingestionServiceProvider);

    setState(() => _reparsing = true);
    try {
      var hasSms = await bridge.hasSmsPermission();
      if (!hasSms) {
        hasSms = await bridge.requestSmsPermission();
      }
      if (!hasSms) {
        if (mounted) {
          setState(() {
            _smsPermissionGranted = false;
            _reparsing = false;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('SMS permission is required to reparse inbox'),
            ),
          );
        }
        return;
      }

      final report = await bridge.reparseSmsBacklog(ingestion);
      if (!mounted) return;
      setState(() {
        _smsPermissionGranted = true;
        _reparsing = false;
      });
      final summary = report.totalProcessed == 0
          ? 'No SMS messages found to reparse'
          : 'Reparsed ${report.totalProcessed} SMS: '
              '${report.inserted} added, ${report.backfilled} enriched, '
              '${report.duplicates} duplicates';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(summary)),
      );
    } catch (_) {
      if (mounted) {
        setState(() => _reparsing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to reparse SMS backlog')),
        );
      }
    }
  }

  /// Play requires a prominent disclosure before the OS-level grant: say what
  /// is read, why, that it stays on device, and how to revoke it. Without this
  /// screen a notification-listener request is a policy risk.
  Future<void> _handleNotificationAccessTap() async {
    HapticFeedback.selectionClick();
    final bridge = ref.read(nativeCaptureBridgeProvider);

    if (_notificationAccessEnabled) {
      await bridge.openNotificationAccessSettings();
      await _refreshStatus();
      return;
    }

    final proceed = await showDialog<bool>(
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
                text: 'KharchaLens reads the text of payment notifications '
                    'from GPay, PhonePe, Paytm, CRED, Amazon Pay and BHIM so '
                    'your spends are recorded automatically.',
              ),
              _DisclosureBullet(
                colors: colors,
                text: 'Android grants notification access app-wide. '
                    'KharchaLens discards anything that is not a payment '
                    'message immediately and never stores it.',
              ),
              _DisclosureBullet(
                colors: colors,
                text: 'Everything is parsed and stored on this phone. '
                    'There is no account, no server and no upload.',
              ),
              _DisclosureBullet(
                colors: colors,
                text: 'You can revoke access any time here or in Android '
                    'Settings → Notification access.',
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text('Not now'),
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

    if (proceed != true) return;
    await bridge.openNotificationAccessSettings();
    await _refreshStatus();
  }

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final bridge = ref.read(nativeCaptureBridgeProvider);

    return LedgerSection(
      label: 'AUTO-CAPTURE & REPARSE',
      children: [
        _StatusRow(
          icon: Icons.notifications_active_outlined,
          title: 'Notification access',
          subtitle: 'Capture GPay, PhonePe, Paytm, CRED, Amazon & BHIM',
          enabled: _notificationAccessEnabled,
          enabledLabel: 'ENABLED',
          disabledLabel: _loadingStatus ? 'CHECKING…' : 'NOT ENABLED',
          onTap: _handleNotificationAccessTap,
        ),
        const LedgerRule(indent: KharchaSpacing.s16),
        _StatusRow(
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
        const LedgerRule(indent: KharchaSpacing.s16),
        _SettingRow(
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
      ],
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

/// Formats a `YYYY-MM` period string into a readable label like `Dec 2026`.
String _formatPeriodMonth(String periodMonth) {
  final parts = periodMonth.split('-');
  if (parts.length != 2) return periodMonth;
  final year = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  if (year == null || month == null || month < 1 || month > 12) {
    return periodMonth;
  }
  const months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${months[month - 1]} $year';
}
