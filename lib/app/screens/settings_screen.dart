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
import '../widgets/rupee_amount_text.dart';

/// Seeds sample offline Indian UPI & bank demo data into [repo].
Future<void> seedDemoData(TransactionRepository repo) async {
  final now = DateTime.now();
  final baseMs = now.millisecondsSinceEpoch;
  const uuid = Uuid();

  final samples = <TransactionRecord>[
    TransactionRecord(
      id: 'demo_tx_${uuid.v4()}',
      amountPaise: 8500000,
      isIncome: true,
      ledgerType: 'income',
      merchant: 'Acme Tech Payroll',
      rawMerchant: 'NEFT/ACME TECH/SAL',
      category: CategoryPalette.income.name,
      accountLast4: '4821',
      bankName: 'HDFC Bank',
      balancePaise: 14258050,
      paymentMethod: 'NEFT',
      timestampMs: now.subtract(const Duration(days: 6)).millisecondsSinceEpoch,
      parseSource: 'demo',
      createdAtMs: baseMs,
    ),
    TransactionRecord(
      id: 'demo_tx_${uuid.v4()}',
      amountPaise: 48900,
      isIncome: false,
      ledgerType: 'expense',
      merchant: 'Swiggy',
      rawMerchant: 'SWIGGY*ORDER',
      category: CategoryPalette.foodAndDining.name,
      upiRef: '434510293847',
      accountLast4: '4821',
      bankName: 'HDFC Bank',
      balancePaise: 14209150,
      paymentMethod: 'UPI',
      timestampMs: now.subtract(const Duration(days: 4)).millisecondsSinceEpoch,
      parseSource: 'demo',
      createdAtMs: baseMs,
    ),
    TransactionRecord(
      id: 'demo_tx_${uuid.v4()}',
      amountPaise: 124500,
      isIncome: false,
      ledgerType: 'expense',
      merchant: 'Blinkit',
      rawMerchant: 'BLINKIT GROCERIES',
      category: CategoryPalette.groceriesAndEssentials.name,
      upiRef: '434519827364',
      accountLast4: '4821',
      bankName: 'HDFC Bank',
      balancePaise: 14084650,
      paymentMethod: 'UPI',
      timestampMs: now.subtract(const Duration(days: 3)).millisecondsSinceEpoch,
      parseSource: 'demo',
      createdAtMs: baseMs,
    ),
    TransactionRecord(
      id: 'demo_tx_${uuid.v4()}',
      amountPaise: 64900,
      isIncome: false,
      ledgerType: 'expense',
      merchant: 'Netflix India',
      rawMerchant: 'NETFLIX.COM',
      category: CategoryPalette.subscriptions.name,
      accountLast4: '9012',
      bankName: 'ICICI Bank',
      balancePaise: 3842000,
      paymentMethod: 'Card',
      timestampMs: now.subtract(const Duration(days: 2)).millisecondsSinceEpoch,
      parseSource: 'demo',
      createdAtMs: baseMs,
    ),
    TransactionRecord(
      id: 'demo_tx_${uuid.v4()}',
      amountPaise: 32000,
      isIncome: false,
      ledgerType: 'expense',
      merchant: 'Uber India',
      rawMerchant: 'UBER*TRIP',
      category: CategoryPalette.transportAndFuel.name,
      upiRef: '434598123456',
      accountLast4: '4821',
      bankName: 'HDFC Bank',
      balancePaise: 14052650,
      paymentMethod: 'UPI',
      timestampMs: now.subtract(const Duration(days: 1)).millisecondsSinceEpoch,
      parseSource: 'demo',
      needsReview: true,
      createdAtMs: baseMs,
    ),
  ];

  for (final txn in samples) {
    repo.insertTransaction(txn);
  }

  repo.upsertSmartRule(
    SmartRuleRecord(
      id: 'demo_rule_swiggy',
      conditionType: 'Contains',
      pattern: 'SWIGGY',
      normalizedMerchant: 'Swiggy',
      category: CategoryPalette.foodAndDining.name,
      priority: 100,
      createdAtMs: baseMs,
    ),
  );

  final periodMonth =
      '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}';
  repo.upsertBudget(
    BudgetRecord(
      id: 'budget_all_$periodMonth',
      category: 'ALL',
      limitPaise: 3500000, // ₹35,000
      periodMonth: periodMonth,
    ),
  );
}

/// Settings, Rules, Appearance, Privacy & Offline Backup screen for KharchaLens.
class SettingsScreen extends ConsumerWidget {
  final Future<void> Function()? onLoadDemoData;

  const SettingsScreen({
    super.key,
    this.onLoadDemoData,
  });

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

    return Scaffold(
      backgroundColor: colors.bgCanvas,
      appBar: AppBar(
        title: const Text('Settings & Rules'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          KharchaSpacing.s16,
          KharchaSpacing.s8,
          KharchaSpacing.s16,
          KharchaSpacing.s48,
        ),
        children: [
          // 1. Accounts & Balances
          _SectionHeader(
            title: 'Accounts & Balances',
            subtitle: 'Discovered from local SMS & notifications',
          ),
          const SizedBox(height: KharchaSpacing.s8),
          _GroupedCard(
            children: accounts.isEmpty
                ? [
                    Padding(
                      padding: const EdgeInsets.all(KharchaSpacing.s16),
                      child: Row(
                        children: [
                          Icon(
                            Icons.account_balance_outlined,
                            size: 20,
                            color: colors.textTertiary,
                          ),
                          const SizedBox(width: KharchaSpacing.s12),
                          Expanded(
                            child: Text(
                              'No bank accounts discovered yet. Paste an SMS or load sample data.',
                              style: KharchaTypography.bodyDefault.copyWith(
                                color: colors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ]
                : [
                    for (var i = 0; i < accounts.length; i++) ...[
                      if (i > 0)
                        Divider(
                          height: 1,
                          thickness: 1,
                          color: colors.borderHairline,
                        ),
                      _AccountRow(
                        account: accounts[i],
                        masked: isMasked,
                      ),
                    ],
                  ],
          ),

          const SizedBox(height: KharchaSpacing.s24),

          // 2. Monthly Budget
          _SectionHeader(
            title: 'Monthly Budget',
            subtitle:
                'Overall spending cap for ${_formatPeriodMonth('${period.year.toString().padLeft(4, '0')}-${period.month.toString().padLeft(2, '0')}')}',
          ),
          const SizedBox(height: KharchaSpacing.s8),
          _GroupedCard(
            children: [
              Padding(
                padding: const EdgeInsets.all(KharchaSpacing.s16),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: colors.brandTint,
                        borderRadius:
                            BorderRadius.circular(KharchaRadius.squircle),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.pie_chart_outline_rounded,
                        size: 20,
                        color: colors.brandPrimary,
                      ),
                    ),
                    const SizedBox(width: KharchaSpacing.s12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Effective Monthly Cap',
                            style: KharchaTypography.titleCard.copyWith(
                              color: colors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          if (budget != null)
                            Wrap(
                              spacing: KharchaSpacing.s8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                RupeeAmountText(
                                  paise: budget.limitPaise,
                                  masked: isMasked,
                                  textAlign: TextAlign.start,
                                  style: KharchaTypography.bodyDefault.copyWith(
                                    color: colors.textSecondary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  _formatPeriodMonth(budget.periodMonth),
                                  style: KharchaTypography.labelMeta.copyWith(
                                    color: colors.textTertiary,
                                  ),
                                ),
                              ],
                            )
                          else
                            Text(
                              'Not set yet',
                              style: KharchaTypography.bodyDefault.copyWith(
                                color: colors.textTertiary,
                              ),
                            ),
                        ],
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
                      ),
                      child: const Text('Edit Budget'),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: KharchaSpacing.s24),

          // 2b. Category Budgets
          _SectionHeader(
            title: 'Category Budgets',
            subtitle:
                'Per-category monthly caps for ${_formatPeriodMonth(periodMonth)}',
            trailing: TextButton.icon(
              onPressed: () => showCategoryBudgetDialog(
                context,
                repo: ref.read(repositoryProvider),
                period: period,
              ),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add Cap'),
              style: TextButton.styleFrom(
                foregroundColor: colors.brandPrimary,
                padding: const EdgeInsets.symmetric(
                  horizontal: KharchaSpacing.s8,
                ),
              ),
            ),
          ),
          const SizedBox(height: KharchaSpacing.s8),
          _GroupedCard(
            children: categoryBudgets.isEmpty
                ? [
                    Padding(
                      padding: const EdgeInsets.all(KharchaSpacing.s16),
                      child: Row(
                        children: [
                          Icon(
                            Icons.category_outlined,
                            size: 20,
                            color: colors.textTertiary,
                          ),
                          const SizedBox(width: KharchaSpacing.s12),
                          Expanded(
                            child: Text(
                              'No category caps set for this month. Tap "Add Cap" to set one.',
                              style: KharchaTypography.bodyDefault.copyWith(
                                color: colors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ]
                : [
                    for (var i = 0; i < categoryBudgets.length; i++) ...[
                      if (i > 0)
                        Divider(
                          height: 1,
                          thickness: 1,
                          color: colors.borderHairline,
                        ),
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

          const SizedBox(height: KharchaSpacing.s24),

          // 3. Smart Rules Engine
          _SectionHeader(
            title: 'Smart Rules Engine',
            subtitle: 'Auto-normalize merchants & assign categories',
            trailing: TextButton.icon(
              onPressed: () => _showAddRuleDialog(context, ref),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add Rule'),
              style: TextButton.styleFrom(
                foregroundColor: colors.brandPrimary,
                padding: const EdgeInsets.symmetric(
                  horizontal: KharchaSpacing.s8,
                ),
              ),
            ),
          ),
          const SizedBox(height: KharchaSpacing.s8),
          _GroupedCard(
            children: smartRules.isEmpty
                ? [
                    Padding(
                      padding: const EdgeInsets.all(KharchaSpacing.s16),
                      child: Row(
                        children: [
                          Icon(
                            Icons.auto_fix_high_rounded,
                            size: 20,
                            color: colors.textTertiary,
                          ),
                          const SizedBox(width: KharchaSpacing.s12),
                          Expanded(
                            child: Text(
                              'No smart rules configured. Tap "Add Rule" to auto-categorize merchants.',
                              style: KharchaTypography.bodyDefault.copyWith(
                                color: colors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ]
                : [
                    for (var i = 0; i < smartRules.length; i++) ...[
                      if (i > 0)
                        Divider(
                          height: 1,
                          thickness: 1,
                          color: colors.borderHairline,
                        ),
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

          const SizedBox(height: KharchaSpacing.s24),

          // 4. Appearance & Privacy
          const _SectionHeader(
            title: 'Appearance & Privacy',
            subtitle: 'Display mode & on-screen Rupee masking',
          ),
          const SizedBox(height: KharchaSpacing.s8),
          _GroupedCard(
            children: [
              Padding(
                padding: const EdgeInsets.all(KharchaSpacing.s16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Theme Mode',
                      style: KharchaTypography.titleCard.copyWith(
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: KharchaSpacing.s12),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<ThemeMode>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment<ThemeMode>(
                            value: ThemeMode.system,
                            label: Text('System'),
                          ),
                          ButtonSegment<ThemeMode>(
                            value: ThemeMode.light,
                            label: Text('Light'),
                          ),
                          ButtonSegment<ThemeMode>(
                            value: ThemeMode.dark,
                            label: Text('Dark OLED'),
                          ),
                        ],
                        selected: {themeMode},
                        onSelectionChanged: (selection) {
                          if (selection.isEmpty) return;
                          HapticFeedback.selectionClick();
                          ref
                              .read(themeModeProvider.notifier)
                              .setThemeMode(selection.first);
                        },
                      ),
                    ),
                  ],
                ),
              ),
              Divider(
                height: 1,
                thickness: 1,
                color: colors.borderHairline,
              ),
              SwitchListTile.adaptive(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: KharchaSpacing.s16,
                  vertical: KharchaSpacing.s4,
                ),
                title: Text(
                  'Privacy Mask by Default',
                  style: KharchaTypography.titleCard.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
                subtitle: Text(
                  'Hide Rupee balances & amounts as ₹•••••',
                  style: KharchaTypography.labelMeta.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
                value: isMasked,
                activeTrackColor: colors.brandPrimary,
                onChanged: (value) {
                  HapticFeedback.selectionClick();
                  ref.read(privacyMaskProvider.notifier).setMasked(value);
                },
              ),
              Divider(
                height: 1,
                thickness: 1,
                color: colors.borderHairline,
              ),
              SwitchListTile.adaptive(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: KharchaSpacing.s16,
                  vertical: KharchaSpacing.s4,
                ),
                title: Text(
                  'App Lock (Biometric / PIN)',
                  style: KharchaTypography.titleCard.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
                subtitle: Text(
                  appLockEnabled
                      ? 'Biometrics with 4-digit offline PIN fallback'
                      : 'Require biometrics or 4-digit PIN on launch',
                  style: KharchaTypography.labelMeta.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
                value: appLockEnabled,
                activeTrackColor: colors.brandPrimary,
                onChanged: (value) async {
                  HapticFeedback.selectionClick();
                  if (!value) {
                    ref.read(appLockEnabledProvider.notifier).setEnabled(false);
                    return;
                  }
                  if (appPin == null || !AppLockService.isValidPin(appPin)) {
                    final configured = await _showPinSetupDialog(context, ref);
                    if (!configured) return;
                  }
                  ref.read(appLockEnabledProvider.notifier).setEnabled(true);
                },
              ),
              if (appLockEnabled || (appPin != null && appPin.isNotEmpty)) ...[
                Divider(
                  height: 1,
                  thickness: 1,
                  color: colors.borderHairline,
                ),
                _ActionRow(
                  icon: Icons.pin_outlined,
                  title: 'Change 4-digit PIN',
                  subtitle: 'Update your offline fallback PIN',
                  onTap: () => _showPinSetupDialog(context, ref),
                ),
              ],
            ],
          ),

          const SizedBox(height: KharchaSpacing.s24),

          // 5. Auto-Capture & Reparse
          const _AutoCaptureSection(),

          const SizedBox(height: KharchaSpacing.s24),

          // 6. Data & Backup (100% Offline)
          const _SectionHeader(
            title: 'Data & Backup (100% Offline)',
            subtitle: 'Your ledger never leaves this device',
          ),
          const SizedBox(height: KharchaSpacing.s8),
          _GroupedCard(
            children: [
              _ActionRow(
                icon: Icons.table_chart_outlined,
                title: 'Export CSV',
                subtitle: 'Spreadsheet-ready transaction export',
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
              Divider(height: 1, thickness: 1, color: colors.borderHairline),
              _ActionRow(
                icon: Icons.data_object_rounded,
                title: 'Export JSON',
                subtitle: 'Full offline backup (accounts, rules, splits)',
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
              Divider(height: 1, thickness: 1, color: colors.borderHairline),
              _ActionRow(
                icon: Icons.auto_awesome_outlined,
                title: 'Load Sample Demo Data',
                subtitle: 'Populate sample UPI & card transactions',
                onTap: () async {
                  HapticFeedback.selectionClick();
                  if (onLoadDemoData != null) {
                    await onLoadDemoData!();
                  } else {
                    await seedDemoData(ref.read(repositoryProvider));
                  }
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Sample demo data loaded into KharchaLens'),
                      ),
                    );
                  }
                },
              ),
              Divider(height: 1, thickness: 1, color: colors.borderHairline),
              _ActionRow(
                icon: Icons.restart_alt_rounded,
                title: 'Reset Onboarding',
                subtitle: 'Show the welcome setup flow again',
                isDestructive: true,
                onTap: () {
                  HapticFeedback.selectionClick();
                  ref
                      .read(onboardingCompletedProvider.notifier)
                      .setCompleted(false);
                },
              ),
            ],
          ),
        ],
      ),
    );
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
            return AlertDialog(
              title: const Text('Edit Monthly Budget'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Set overall spending limit for ${_formatPeriodMonth(periodMonth)}.',
                    style: KharchaTypography.labelMeta.copyWith(
                      color: KharchaColors.of(context).textSecondary,
                    ),
                  ),
                  const SizedBox(height: KharchaSpacing.s12),
                  TextField(
                    controller: controller,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: 'Monthly Limit',
                      prefixText: '₹ ',
                      hintText: 'e.g. 35000',
                      errorText: errorText,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(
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
                  child: const Text('Save'),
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
            return AlertDialog(
              title: const Text('Add Smart Rule'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: selectedCondition,
                      decoration: const InputDecoration(
                        labelText: 'Condition',
                        border: OutlineInputBorder(),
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
                      decoration: InputDecoration(
                        labelText: 'Merchant Pattern',
                        hintText: 'e.g. SWIGGY',
                        errorText: errorText,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: KharchaSpacing.s12),
                    TextField(
                      controller: merchantController,
                      decoration: const InputDecoration(
                        labelText: 'Normalized Merchant (optional)',
                        hintText: 'e.g. Swiggy',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: KharchaSpacing.s12),
                    DropdownButtonFormField<String?>(
                      initialValue: selectedCategory,
                      decoration: const InputDecoration(
                        labelText: 'Assign Category',
                        border: OutlineInputBorder(),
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
                  child: const Text('Cancel'),
                ),
                FilledButton(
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
                  child: const Text('Add Rule'),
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
                KharchaSpacing.s12,
                KharchaSpacing.s20,
                KharchaSpacing.s20,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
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
                  const SizedBox(height: KharchaSpacing.s16),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: KharchaTypography.titleSection.copyWith(
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        icon: const Icon(Icons.close_rounded),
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
                        borderRadius:
                            BorderRadius.circular(KharchaRadius.squircle),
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
                              fontFamily: 'monospace',
                              height: 1.45,
                              color: colors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: KharchaSpacing.s16),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton.icon(
                      onPressed: () async {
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
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      label: const Text('Copy to Clipboard'),
                      style: FilledButton.styleFrom(
                        backgroundColor: colors.brandPrimary,
                        foregroundColor: colors.brandOnPrimary,
                        shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(KharchaRadius.button),
                        ),
                      ),
                    ),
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
            return AlertDialog(
              title: const Text('Set 4-Digit App PIN'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: pinController,
                    keyboardType: TextInputType.number,
                    obscureText: true,
                    maxLength: 4,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: '4-digit PIN',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: KharchaSpacing.s12),
                  TextField(
                    controller: confirmController,
                    keyboardType: TextInputType.number,
                    obscureText: true,
                    maxLength: 4,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: 'Confirm 4-digit PIN',
                      errorText: errorText,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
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
                  child: const Text('Save PIN'),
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

class _SectionHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget? trailing;

  const _SectionHeader({
    required this.title,
    required this.subtitle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: KharchaTypography.titleSection.copyWith(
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
        if (trailing != null) trailing!,
      ],
    );
  }
}

class _GroupedCard extends StatelessWidget {
  final List<Widget> children;

  const _GroupedCard({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: KharchaTheme.cardDecoration(
        context,
        radius: KharchaRadius.groupedList,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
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
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: KharchaSpacing.s16,
        vertical: KharchaSpacing.s12,
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: colors.surfaceSubtle,
              borderRadius: BorderRadius.circular(KharchaRadius.squircle),
            ),
            alignment: Alignment.center,
            child: Icon(
              account.accountType == 'credit'
                  ? Icons.credit_card_rounded
                  : Icons.account_balance_rounded,
              size: 20,
              color: colors.textSecondary,
            ),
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
                ),
                const SizedBox(height: 2),
                Text(
                  '••${account.accountLast4} • ${account.accountType}',
                  style: KharchaTypography.labelMeta.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (account.balancePaise != null)
            RupeeAmountText(
              paise: account.balancePaise!,
              masked: masked,
              style: KharchaTypography.amountRow,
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

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        KharchaSpacing.s16,
        KharchaSpacing.s12,
        KharchaSpacing.s8,
        KharchaSpacing.s12,
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: catColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(KharchaRadius.squircle),
            ),
            alignment: Alignment.center,
            child: Icon(
              meta.icon,
              size: 20,
              color: catColor,
            ),
          ),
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
                    color: colors.textSecondary,
                    fontWeight: FontWeight.w600,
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
              size: 20,
              color: colors.textSecondary,
            ),
          ),
          IconButton(
            onPressed: onDelete,
            tooltip: 'Delete budget',
            icon: Icon(
              Icons.delete_outline_rounded,
              size: 20,
              color: colors.semanticDebitAlert,
            ),
          ),
        ],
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
        return 'Exact';
      case 'starts_with':
      case 'startswith':
        return 'StartsWith';
      default:
        return 'Contains';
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

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        KharchaSpacing.s16,
        KharchaSpacing.s12,
        KharchaSpacing.s8,
        KharchaSpacing.s12,
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: KharchaSpacing.s8,
              vertical: KharchaSpacing.s4,
            ),
            decoration: BoxDecoration(
              color: colors.brandTint,
              borderRadius: BorderRadius.circular(KharchaRadius.squircle),
            ),
            child: Text(
              _formatConditionType(rule.conditionType),
              style: KharchaTypography.labelCaps.copyWith(
                color: colors.brandPrimary,
              ),
            ),
          ),
          const SizedBox(width: KharchaSpacing.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rule.pattern,
                  style: KharchaTypography.titleCard.copyWith(
                    color: colors.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (targets.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    '→ ${targets.join(' • ')}',
                    style: KharchaTypography.labelMeta.copyWith(
                      color: colors.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            onPressed: onDelete,
            tooltip: 'Delete rule',
            icon: Icon(
              Icons.delete_outline_rounded,
              size: 20,
              color: colors.semanticDebitAlert,
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool isDestructive;

  const _ActionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.isDestructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final accent = isDestructive ? colors.semanticDebitAlert : colors.textPrimary;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: KharchaSpacing.s16,
            vertical: KharchaSpacing.s12,
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 20,
                color: isDestructive
                    ? colors.semanticDebitAlert
                    : colors.textSecondary,
              ),
              const SizedBox(width: KharchaSpacing.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: KharchaTypography.titleCard.copyWith(
                        color: accent,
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
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: colors.textTertiary,
              ),
            ],
          ),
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

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final bridge = ref.read(nativeCaptureBridgeProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionHeader(
          title: 'Auto-Capture & Reparse',
          subtitle: 'On-device SMS & UPI notification listener',
        ),
        const SizedBox(height: KharchaSpacing.s8),
        _GroupedCard(
          children: [
            _StatusRow(
              icon: Icons.notifications_active_outlined,
              title: 'Notification Access',
              subtitle: 'Capture GPay, PhonePe, Paytm, CRED, Amazon & BHIM',
              enabled: _notificationAccessEnabled,
              enabledLabel: 'Enabled',
              disabledLabel: _loadingStatus ? 'Checking…' : 'Not Enabled',
              onTap: () async {
                HapticFeedback.selectionClick();
                await bridge.openNotificationAccessSettings();
                await _refreshStatus();
              },
            ),
            Divider(height: 1, thickness: 1, color: colors.borderHairline),
            _StatusRow(
              icon: Icons.sms_outlined,
              title: 'SMS Permission',
              subtitle: 'Read bank & UPI SMS locally on this device',
              enabled: _smsPermissionGranted,
              enabledLabel: 'Granted',
              disabledLabel: _loadingStatus ? 'Checking…' : 'Not Granted',
              onTap: () async {
                HapticFeedback.selectionClick();
                await bridge.requestSmsPermission();
                await _refreshStatus();
              },
            ),
            Divider(height: 1, thickness: 1, color: colors.borderHairline),
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: _reparsing ? null : _handleReparseBacklog,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: KharchaSpacing.s16,
                    vertical: KharchaSpacing.s12,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.sync_rounded,
                        size: 20,
                        color: colors.brandPrimary,
                      ),
                      const SizedBox(width: KharchaSpacing.s12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Reparse SMS Backlog',
                              style: KharchaTypography.titleCard.copyWith(
                                color: colors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Scan device SMS inbox and deduplicate entries',
                              style: KharchaTypography.labelMeta.copyWith(
                                color: colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_reparsing)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 20,
                          color: colors.textTertiary,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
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
    final badgeColor =
        enabled ? colors.semanticCredit : colors.textTertiary;
    final badgeBg =
        enabled ? colors.semanticCredit.withValues(alpha: 0.12) : colors.surfaceSubtle;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: KharchaSpacing.s16,
            vertical: KharchaSpacing.s12,
          ),
          child: Row(
            children: [
              Icon(icon, size: 20, color: colors.textSecondary),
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
              const SizedBox(width: KharchaSpacing.s8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: KharchaSpacing.s8,
                  vertical: KharchaSpacing.s4,
                ),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(KharchaRadius.pill),
                ),
                child: Text(
                  enabled ? enabledLabel : disabledLabel,
                  style: KharchaTypography.labelMeta.copyWith(
                    color: badgeColor,
                    fontWeight: FontWeight.w600,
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
