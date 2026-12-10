import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharcha_lens/app/engine/unified_models.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/services/ingestion_service.dart';
import 'package:kharcha_lens/app/theme/category_palette.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/theme/passbook.dart';
import 'package:kharcha_lens/app/widgets/rupee_amount_text.dart';

/// Paper sheet for quick manual entry or 1-tap Indian bank/UPI SMS parsing.
///
/// 16dp top corners, mono underline tabs, hairline fields, one ink action.
/// Parsing and preview logic is untouched.
class QuickAddSheet extends ConsumerStatefulWidget {
  final int initialTab;

  const QuickAddSheet({super.key, this.initialTab = 0});

  static Future<void> show(BuildContext context, {int initialTab = 0}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => QuickAddSheet(initialTab: initialTab),
    );
  }

  @override
  ConsumerState<QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends ConsumerState<QuickAddSheet> {
  late int _activeTab;

  // Manual entry state
  final _amountController = TextEditingController();
  final _merchantController = TextEditingController();
  final _noteController = TextEditingController();
  bool _isIncome = false;
  String _selectedCategory = CategoryPalette.foodAndDining.name;
  String? _manualError;
  bool _isSavingManual = false;

  // Paste SMS state
  final _smsController = TextEditingController();
  final _senderController = TextEditingController();
  UnifiedParseResult? _previewResult;
  bool _isPreviewing = false;
  bool _isSavingSms = false;
  String? _smsError;
  int _previewSeq = 0;

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTab.clamp(0, 1);
    _amountController.addListener(_onAmountChanged);
  }

  void _onAmountChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _amountController.removeListener(_onAmountChanged);
    _amountController.dispose();
    _merchantController.dispose();
    _noteController.dispose();
    _smsController.dispose();
    _senderController.dispose();
    super.dispose();
  }

  int? _parseAmountPaise(String raw) {
    final cleaned = raw.replaceAll(',', '').trim();
    if (cleaned.isEmpty) return null;
    final value = double.tryParse(cleaned);
    if (value == null || value <= 0) return null;
    return (value * 100).round();
  }

  String _formatWholeRupees(int paise) {
    final rupees = (paise.abs() / 100).round();
    final str = rupees.toString();
    if (str.length <= 3) return str;
    final last3 = str.substring(str.length - 3);
    var rest = str.substring(0, str.length - 3);
    final parts = <String>[];
    while (rest.length > 2) {
      parts.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) parts.insert(0, rest);
    return '${parts.join(',')},$last3';
  }

  Widget _buildSafeToSpendPill(KharchaColors colors) {
    if (_isIncome) return const SizedBox.shrink();
    final budget = ref.watch(effectiveMonthlyBudgetProvider);
    if (budget == null || budget.limitPaise <= 0) {
      return const SizedBox.shrink();
    }
    final summary = ref.watch(monthlySummaryProvider);
    final enteredPaise = _parseAmountPaise(_amountController.text) ?? 0;
    final remainingPaise =
        budget.limitPaise - summary.totalSpendPaise - enteredPaise;

    final Color bgColor;
    final Color fgColor;
    final String label;

    if (remainingPaise < 0) {
      bgColor = colors.semanticDebitAlert.withValues(alpha: 0.14);
      fgColor = colors.semanticDebitAlert;
      label = 'Over budget by ₹${_formatWholeRupees(remainingPaise)}';
    } else {
      final isLow = remainingPaise <= (budget.limitPaise * 0.2).round();
      bgColor =
          isLow
              ? colors.semanticWarning.withValues(alpha: 0.14)
              : colors.brandTint;
      fgColor = isLow ? colors.semanticWarning : colors.semanticCredit;
      label = 'Safe to spend: ₹${_formatWholeRupees(remainingPaise)} left';
    }

    return AnimatedContainer(
      duration:
          MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      padding: const EdgeInsets.symmetric(
        horizontal: KharchaSpacing.s12,
        vertical: KharchaSpacing.s8,
      ),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(KharchaRadius.pill),
        border: Border.all(color: fgColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            remainingPaise < 0
                ? Icons.warning_amber_rounded
                : Icons.account_balance_wallet_outlined,
            size: 14,
            color: fgColor,
          ),
          const SizedBox(width: KharchaSpacing.s8),
          Flexible(
            child: Text(
              label,
              style: KharchaTypography.labelCaps.copyWith(
                color: fgColor,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickAmountPresets(KharchaColors colors) {
    const presets = <(String, String)>[
      ('₹100', '100'),
      ('₹250', '250'),
      ('₹500', '500'),
      ('₹1,000', '1000'),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children:
            presets.map((preset) {
              final (label, value) = preset;
              final isSelected = _amountController.text.trim() == value;
              return Padding(
                padding: const EdgeInsets.only(right: KharchaSpacing.s8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(KharchaRadius.pill),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    _amountController.text = value;
                    _amountController.selection = TextSelection.fromPosition(
                      TextPosition(offset: value.length),
                    );
                  },
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 44),
                    padding: const EdgeInsets.symmetric(
                      horizontal: KharchaSpacing.s12,
                    ),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color:
                          isSelected
                              ? colors.brandTint
                              : Colors.transparent,
                      borderRadius: BorderRadius.circular(KharchaRadius.pill),
                      border: Border.all(
                        color:
                            isSelected
                                ? colors.brandPrimary
                                : colors.borderHairline,
                      ),
                    ),
                    child: Text(
                      label,
                      style: KharchaTypography.bodyDefault.copyWith(
                        color:
                            isSelected
                                ? colors.brandPrimary
                                : colors.textPrimary,
                        fontWeight:
                            isSelected ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
      ),
    );
  }

  Future<void> _saveManual() async {
    final paise = _parseAmountPaise(_amountController.text);
    if (paise == null) {
      setState(() => _manualError = 'Enter a valid amount greater than ₹0.');
      return;
    }
    final merchant = _merchantController.text.trim();
    if (merchant.isEmpty) {
      setState(() => _manualError = 'Enter a merchant or description.');
      return;
    }

    setState(() {
      _manualError = null;
      _isSavingManual = true;
    });

    try {
      HapticFeedback.mediumImpact();
      await ref
          .read(ingestionServiceProvider)
          .addManualTransaction(
            amountPaise: paise,
            merchant: merchant,
            category: _selectedCategory,
            isIncome: _isIncome,
            note:
                _noteController.text.trim().isEmpty
                    ? null
                    : _noteController.text.trim(),
          );
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _manualError = 'Could not save entry. Please try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSavingManual = false);
      }
    }
  }

  Future<void> _updateSmsPreview() async {
    final body = _smsController.text.trim();
    final seq = ++_previewSeq;

    if (body.isEmpty) {
      setState(() {
        _previewResult = null;
        _isPreviewing = false;
        _smsError = null;
      });
      return;
    }

    setState(() {
      _isPreviewing = true;
      _smsError = null;
    });

    final sender =
        _senderController.text.trim().isEmpty
            ? 'MANUAL-PASTE'
            : _senderController.text.trim();

    final result = await ref
        .read(ingestionServiceProvider)
        .previewMessage(
          body: body,
          sender: sender,
          timestampMs: DateTime.now().millisecondsSinceEpoch,
        );

    if (!mounted || seq != _previewSeq) return;
    setState(() {
      _previewResult = result;
      _isPreviewing = false;
    });
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final text = data?.text?.trim();
    if (text == null || text.isEmpty) return;
    HapticFeedback.selectionClick();
    _smsController.text = text;
    await _updateSmsPreview();
  }

  Future<void> _saveSms() async {
    final body = _smsController.text.trim();
    if (body.isEmpty) {
      setState(() => _smsError = 'Paste an SMS or UPI alert first.');
      return;
    }

    setState(() {
      _isSavingSms = true;
      _smsError = null;
    });

    try {
      final sender =
          _senderController.text.trim().isEmpty
              ? 'MANUAL-PASTE'
              : _senderController.text.trim();
      final outcome = await ref
          .read(ingestionServiceProvider)
          .ingestMessage(
            body: body,
            sender: sender,
            timestampMs: DateTime.now().millisecondsSinceEpoch,
          );

      if (!mounted) return;

      switch (outcome) {
        case IngestionInserted():
        case IngestionBackfilled():
        case IngestionMandate():
        case IngestionBalanceUpdated():
          HapticFeedback.mediumImpact();
          Navigator.of(context).pop();
        case IngestionDuplicate():
          setState(
            () =>
                _smsError = 'This transaction is already recorded (duplicate).',
          );
        case IngestionIgnored():
          setState(
            () =>
                _smsError =
                    'Could not detect a transaction or mandate in this text.',
          );
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _smsError = 'Could not save parsed entry. Please try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSavingSms = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceElevated,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(KharchaRadius.bottomSheet),
        ),
        border: Border.all(color: colors.borderHairline, width: 1),
      ),
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          KharchaSpacing.s20,
          KharchaSpacing.s8,
          KharchaSpacing.s20,
          KharchaSpacing.s24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.borderHairline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: KharchaSpacing.s4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Quick entry',
                    style: KharchaTypography.displaySerif.copyWith(
                      color: colors.textPrimary,
                      fontSize: 26,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(
                    Icons.close_rounded,
                    size: 20,
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: KharchaSpacing.s8),

            _SheetTabSwitcher(
              activeIndex: _activeTab,
              onChanged: (idx) {
                HapticFeedback.selectionClick();
                setState(() => _activeTab = idx);
              },
            ),
            const SizedBox(height: KharchaSpacing.s20),

            if (_activeTab == 0)
              _buildManualTab(colors)
            else
              _buildPasteSmsTab(colors),
          ],
        ),
      ),
    );
  }

  Widget _buildManualTab(KharchaColors colors) {
    final categories =
        CategoryPalette.all
            .where((c) => _isIncome || c.name != CategoryPalette.income.name)
            .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Expense / income: two mono underlines, not pills.
        Row(
          children: [
            _UnderlineToggle(
              label: 'EXPENSE',
              selected: !_isIncome,
              onTap:
                  () => setState(() {
                    _isIncome = false;
                    if (_selectedCategory == CategoryPalette.income.name) {
                      _selectedCategory = CategoryPalette.foodAndDining.name;
                    }
                  }),
            ),
            const SizedBox(width: KharchaSpacing.s16),
            _UnderlineToggle(
              label: 'INCOME',
              selected: _isIncome,
              onTap:
                  () => setState(() {
                    _isIncome = true;
                    _selectedCategory = CategoryPalette.income.name;
                  }),
            ),
          ],
        ),
        const SizedBox(height: KharchaSpacing.s16),

        TextField(
          controller: _amountController,
          autofocus: widget.initialTab == 0,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: KharchaTypography.moneyHero.copyWith(
            color: colors.textPrimary,
            fontSize: 32,
          ),
          decoration: InputDecoration(
            prefixText: '₹ ',
            prefixStyle: KharchaTypography.moneyHero.copyWith(
              color: colors.textSecondary,
              fontSize: 32,
            ),
            hintText: '0',
            hintStyle: KharchaTypography.moneyHero.copyWith(
              color: colors.textTertiary,
              fontSize: 32,
            ),
            filled: false,
            contentPadding: const EdgeInsets.symmetric(
              vertical: KharchaSpacing.s12,
            ),
            border: UnderlineInputBorder(
              borderSide: BorderSide(color: colors.borderHairline),
            ),
            enabledBorder: UnderlineInputBorder(
              borderSide: BorderSide(color: colors.borderHairline),
            ),
            focusedBorder: UnderlineInputBorder(
              borderSide: BorderSide(color: colors.brandPrimary, width: 1.5),
            ),
          ),
        ),
        const SizedBox(height: KharchaSpacing.s8),
        _buildSafeToSpendPill(colors),
        const SizedBox(height: KharchaSpacing.s8),
        _buildQuickAmountPresets(colors),
        const SizedBox(height: KharchaSpacing.s16),

        TextField(
          controller: _merchantController,
          textCapitalization: TextCapitalization.words,
          style: KharchaTypography.bodyDefault.copyWith(
            color: colors.textPrimary,
          ),
          decoration: _inputDecoration(
            colors,
            label:
                _isIncome
                    ? 'Source (e.g. Salary, Refund)'
                    : 'Merchant (e.g. Swiggy, Uber)',
          ),
        ),
        const SizedBox(height: KharchaSpacing.s16),

        Text(
          'CATEGORY',
          style: KharchaTypography.labelCaps.copyWith(
            color: colors.textTertiary,
          ),
        ),
        const SizedBox(height: KharchaSpacing.s4),
        Wrap(
          spacing: KharchaSpacing.s8,
          runSpacing: KharchaSpacing.s8,
          children:
              categories.map((cat) {
                final isSelected = cat.name == _selectedCategory;
                final catColor = cat.color(context);
                return _CategoryToken(
                  label: cat.name,
                  icon: cat.icon,
                  color: catColor,
                  selected: isSelected,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _selectedCategory = cat.name);
                  },
                );
              }).toList(),
        ),
        const SizedBox(height: KharchaSpacing.s16),

        TextField(
          controller: _noteController,
          style: KharchaTypography.bodyDefault.copyWith(
            color: colors.textPrimary,
          ),
          decoration: _inputDecoration(colors, label: 'Note (optional)'),
        ),

        if (_manualError != null) ...[
          const SizedBox(height: KharchaSpacing.s8),
          Text(
            _manualError!,
            style: KharchaTypography.labelCaps.copyWith(
              color: colors.semanticDebitAlert,
              letterSpacing: 0.3,
            ),
          ),
        ],

        const SizedBox(height: KharchaSpacing.s24),
        LedgerButton(
          label:
              _isSavingManual
                  ? 'Saving…'
                  : (_isIncome ? 'Save Income' : 'Save Expense'),
          icon: _isSavingManual ? null : Icons.check_rounded,
          onTap: _isSavingManual ? null : _saveManual,
        ),
      ],
    );
  }

  Widget _buildPasteSmsTab(KharchaColors colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'SMS OR UPI ALERT',
                style: KharchaTypography.labelCaps.copyWith(
                  color: colors.textTertiary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: _pasteFromClipboard,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: 48,
                    minWidth: 48,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.content_paste_rounded,
                        size: 15,
                        color: colors.brandPrimary,
                      ),
                      const SizedBox(width: KharchaSpacing.s4),
                      Text(
                        'PASTE CLIPBOARD',
                        style: KharchaTypography.labelCaps.copyWith(
                          color: colors.brandPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: KharchaSpacing.s4),
        TextField(
          controller: _smsController,
          maxLines: 4,
          onChanged: (_) => _updateSmsPreview(),
          style: KharchaTypography.bodyDefault.copyWith(
            color: colors.textPrimary,
          ),
          decoration: _inputDecoration(
            colors,
            label:
                'e.g. Sent Rs.340.00 From HDFC Bank A/C *1234 To ZOMATO Ref 623829102812',
          ),
        ),
        const SizedBox(height: KharchaSpacing.s12),
        TextField(
          controller: _senderController,
          onChanged: (_) => _updateSmsPreview(),
          style: KharchaTypography.bodyDefault.copyWith(
            color: colors.textPrimary,
          ),
          decoration: _inputDecoration(
            colors,
            label: 'Sender ID (optional, e.g. AD-HDFCBK-S)',
          ),
        ),
        const SizedBox(height: KharchaSpacing.s16),

        if (_isPreviewing)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: KharchaSpacing.s12),
            child: Row(
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: colors.brandPrimary,
                  ),
                ),
                const SizedBox(width: KharchaSpacing.s8),
                Text(
                  'PARSING ON-DEVICE…',
                  style: KharchaTypography.labelCaps.copyWith(
                    color: colors.textTertiary,
                  ),
                ),
              ],
            ),
          )
        else if (_previewResult != null)
          _SmsReceipt(result: _previewResult!, masked: false)
        else if (_smsController.text.trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: KharchaSpacing.s8),
            child: Text(
              'NO TRANSACTION OR MANDATE DETECTED YET.',
              style: KharchaTypography.labelCaps.copyWith(
                color: colors.textTertiary,
                letterSpacing: 0.3,
              ),
            ),
          ),

        if (_smsError != null) ...[
          const SizedBox(height: KharchaSpacing.s8),
          Text(
            _smsError!,
            style: KharchaTypography.labelCaps.copyWith(
              color: colors.semanticDebitAlert,
              letterSpacing: 0.3,
            ),
          ),
        ],

        const SizedBox(height: KharchaSpacing.s24),
        LedgerButton(
          label: _isSavingSms ? 'Saving…' : 'Save Parsed Entry',
          icon: _isSavingSms ? null : Icons.check_rounded,
          onTap: (_isSavingSms || _previewResult == null) ? null : _saveSms,
        ),
      ],
    );
  }

  InputDecoration _inputDecoration(
    KharchaColors colors, {
    required String label,
  }) {
    return InputDecoration(
      hintText: label,
      hintStyle: KharchaTypography.bodyDefault.copyWith(
        color: colors.textTertiary,
      ),
      filled: false,
      contentPadding: const EdgeInsets.symmetric(vertical: KharchaSpacing.s12),
      border: UnderlineInputBorder(
        borderSide: BorderSide(color: colors.borderHairline),
      ),
      enabledBorder: UnderlineInputBorder(
        borderSide: BorderSide(color: colors.borderHairline),
      ),
      focusedBorder: UnderlineInputBorder(
        borderSide: BorderSide(color: colors.brandPrimary, width: 1.5),
      ),
    );
  }
}

class _SheetTabSwitcher extends StatelessWidget {
  final int activeIndex;
  final ValueChanged<int> onChanged;

  const _SheetTabSwitcher({required this.activeIndex, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: colors.borderHairline, width: 0.75),
        ),
      ),
      child: Row(
        children: [
          _SheetTab(
            label: 'ADD EXPENSE',
            selected: activeIndex == 0,
            onTap: () => onChanged(0),
          ),
          _SheetTab(
            label: 'PASTE SMS',
            selected: activeIndex == 1,
            onTap: () => onChanged(1),
          ),
        ],
      ),
    );
  }
}

class _SheetTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SheetTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: selected ? colors.accentMargin : Colors.transparent,
                    width: 2,
                  ),
                ),
              ),
              child: Text(
                label,
                style: KharchaTypography.labelCaps.copyWith(
                  color: selected ? colors.textPrimary : colors.textTertiary,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _UnderlineToggle extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _UnderlineToggle({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            padding: const EdgeInsets.symmetric(horizontal: KharchaSpacing.s4),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: selected ? colors.accentMargin : Colors.transparent,
                  width: 2,
                ),
              ),
            ),
            child: Text(
              label,
              style: KharchaTypography.labelCaps.copyWith(
                color: selected ? colors.textPrimary : colors.textTertiary,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CategoryToken extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const _CategoryToken({
    required this.label,
    required this.icon,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(KharchaRadius.squircle),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(
              horizontal: KharchaSpacing.s12,
              vertical: KharchaSpacing.s8,
            ),
            decoration: BoxDecoration(
              color: selected ? colors.brandTint : Colors.transparent,
              borderRadius: BorderRadius.circular(KharchaRadius.squircle),
              border: Border.all(
                color: selected ? colors.brandPrimary : colors.borderHairline,
                width: 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 14, color: color),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    style: KharchaTypography.labelMeta.copyWith(
                      color: selected ? colors.textPrimary : colors.textSecondary,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A mono "receipt": paper block, one dashed rule, figures aligned.
class _SmsReceipt extends StatelessWidget {
  final UnifiedParseResult result;
  final bool masked;

  const _SmsReceipt({required this.result, required this.masked});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        KharchaSpacing.s16,
        KharchaSpacing.s12,
        KharchaSpacing.s16,
        KharchaSpacing.s12,
      ),
      decoration: BoxDecoration(
        color: colors.surfacePrimary,
        borderRadius: BorderRadius.circular(KharchaRadius.squircle),
        border: Border.all(color: colors.borderHairline, width: 1),
      ),
      child: switch (result) {
        CandidateResult(:final candidate) => _candidate(
          context,
          colors,
          candidate,
        ),
        MandateResult(:final mandate) => _mandate(colors, mandate),
        BalanceSnapshotResult(:final snapshot) => _balance(colors, snapshot),
      },
    );
  }

  Widget _candidate(
    BuildContext context,
    KharchaColors colors,
    UnifiedCandidate c,
  ) {
    final catMeta = CategoryPalette.of(c.category);
    final bankParts = [
      if (c.bankName != null && c.bankName!.isNotEmpty) c.bankName!,
      if (c.accountLast4 != null && c.accountLast4!.isNotEmpty)
        '••${c.accountLast4}',
    ].join(' ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                c.isIncome ? 'DETECTED INCOME' : 'DETECTED TRANSACTION',
                style: KharchaTypography.labelCaps.copyWith(
                  color: colors.textTertiary,
                ),
              ),
            ),
            RupeeAmountText(
              paise: c.amountPaise,
              isIncome: c.isIncome,
              masked: masked,
              style: KharchaTypography.moneyLarge.copyWith(fontSize: 18),
            ),
          ],
        ),
        const SizedBox(height: KharchaSpacing.s8),
        Text(
          c.merchant,
          style: KharchaTypography.titleCard.copyWith(
            color: colors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: KharchaSpacing.s8),
        const _DashedRule(),
        const SizedBox(height: KharchaSpacing.s8),
        _ReceiptLine(
          label: 'CATEGORY',
          value: c.category,
          icon: catMeta.icon,
          color: catMeta.color(context),
        ),
        if (bankParts.isNotEmpty)
          _ReceiptLine(
            label: 'BANK',
            value: bankParts,
            icon: Icons.account_balance_rounded,
            color: colors.textTertiary,
          ),
      ],
    );
  }

  Widget _mandate(KharchaColors colors, UpcomingMandate m) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'UPCOMING E-MANDATE',
                style: KharchaTypography.labelCaps.copyWith(
                  color: colors.semanticWarning,
                ),
              ),
            ),
            RupeeAmountText(
              paise: m.amountPaise,
              masked: masked,
              style: KharchaTypography.moneyLarge.copyWith(fontSize: 18),
            ),
          ],
        ),
        const SizedBox(height: KharchaSpacing.s8),
        Text(
          m.merchant,
          style: KharchaTypography.titleCard.copyWith(
            color: colors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: KharchaSpacing.s8),
        const _DashedRule(),
        const SizedBox(height: KharchaSpacing.s8),
        if (m.bankName.isNotEmpty)
          _ReceiptLine(
            label: 'BANK',
            value: m.bankName,
            icon: Icons.account_balance_rounded,
            color: colors.textTertiary,
          ),
        if (m.nextDeductionDate != null)
          _ReceiptLine(
            label: 'DUE',
            value: '${m.nextDeductionDate}',
            icon: Icons.event_outlined,
            color: colors.textTertiary,
          ),
      ],
    );
  }

  Widget _balance(KharchaColors colors, BalanceSnapshot s) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'BALANCE SNAPSHOT',
                style: KharchaTypography.labelCaps.copyWith(
                  color: colors.textTertiary,
                ),
              ),
            ),
            RupeeAmountText(
              paise: s.balancePaise,
              masked: masked,
              style: KharchaTypography.moneyLarge.copyWith(fontSize: 18),
            ),
          ],
        ),
        const SizedBox(height: KharchaSpacing.s8),
        const _DashedRule(),
        const SizedBox(height: KharchaSpacing.s8),
        _ReceiptLine(
          label: 'ACCOUNT',
          value:
              '${s.bankName}${s.accountLast4 != null ? ' ••${s.accountLast4}' : ''}',
          icon: Icons.account_balance_rounded,
          color: colors.textTertiary,
        ),
      ],
    );
  }
}

class _ReceiptLine extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _ReceiptLine({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 6),
          SizedBox(
            width: 76,
            child: Text(
              label,
              style: KharchaTypography.labelCaps.copyWith(
                color: colors.textTertiary,
                fontSize: 9,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: KharchaTypography.labelCaps.copyWith(
                color: colors.textPrimary,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DashedRule extends StatelessWidget {
  const _DashedRule();

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return SizedBox(
      height: 1,
      width: double.infinity,
      child: CustomPaint(
        painter: _DashedRulePainter(color: colors.borderHairline),
      ),
    );
  }
}

class _DashedRulePainter extends CustomPainter {
  final Color color;

  const _DashedRulePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint =
        Paint()
          ..color = color
          ..strokeWidth = 1;
    const dash = 3.0;
    const gap = 3.0;
    var x = 0.0;
    final y = size.height / 2;
    while (x < size.width) {
      canvas.drawLine(Offset(x, y), Offset(x + dash, y), paint);
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRulePainter oldDelegate) =>
      oldDelegate.color != color;
}
