import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../data/repositories/transaction_repository.dart';
import '../providers/app_providers.dart';
import '../theme/category_palette.dart';
import '../theme/kharchalens_theme.dart';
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
    final smartRules = ref.watch(smartRulesProvider);
    final themeMode = ref.watch(themeModeProvider);
    final isMasked = ref.watch(privacyMaskProvider);
    final period = ref.watch(selectedPeriodProvider);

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
            ],
          ),

          const SizedBox(height: KharchaSpacing.s24),

          // 5. Data & Backup (100% Offline)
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
