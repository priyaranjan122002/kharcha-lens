import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharcha_lens/app/engine/unified_models.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/services/ingestion_service.dart';
import 'package:kharcha_lens/app/theme/category_palette.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/utils/currency_formatter.dart';
import 'package:kharcha_lens/app/widgets/pressable_scale.dart';
import 'package:kharcha_lens/app/widgets/rupee_amount_text.dart';

/// Evaluates an amount string or simple arithmetic expression (`+`, `-`, `*`, `/`)
/// into exact integer paise, returning `null` if invalid or `<= 0`.
int? evaluateAmountExpressionPaise(String raw) {
  final cleaned = raw.replaceAll(',', '').replaceAll('₹', '').trim();
  if (cleaned.isEmpty) return null;
  final parser = _ExprParser(cleaned.replaceAll(' ', ''));
  final value = parser.parse();
  if (value == null || value.isNaN || value.isInfinite || value <= 0 || value > 1e11) {
    return null;
  }
  return (value * 100).round();
}

/// Returns `true` when [raw] contains an arithmetic operator between operands.
bool hasMathExpressionOperator(String raw) {
  final s = raw.replaceAll(',', '').replaceAll(' ', '');
  for (var i = 1; i < s.length; i++) {
    final ch = s[i];
    if (ch == '+' || ch == '-' || ch == '*' || ch == '/') return true;
  }
  return false;
}

class _ExprParser {
  final String _s;
  int _pos = 0;

  _ExprParser(this._s);

  double? parse() {
    final result = _parseAddSub();
    if (result == null || _pos != _s.length) return null;
    if (result.isNaN || result.isInfinite || result > 1e11) return null;
    return result;
  }

  double? _parseAddSub() {
    final first = _parseMulDiv();
    if (first == null) return null;
    var left = first;
    while (_pos < _s.length) {
      final op = _s[_pos];
      if (op != '+' && op != '-') break;
      _pos++;
      final right = _parseMulDiv();
      if (right == null) return null;
      left = op == '+' ? left + right : left - right;
    }
    return left;
  }

  double? _parseMulDiv() {
    final first = _parseNumber();
    if (first == null) return null;
    var left = first;
    while (_pos < _s.length) {
      final op = _s[_pos];
      if (op != '*' && op != '/') break;
      _pos++;
      final right = _parseNumber();
      if (right == null) return null;
      if (op == '/') {
        if (right == 0) return null;
        left = left / right;
      } else {
        left = left * right;
      }
    }
    return left;
  }

  double? _parseNumber() {
    final start = _pos;
    var hasDot = false;
    while (_pos < _s.length) {
      final code = _s.codeUnitAt(_pos);
      if (code >= 0x30 && code <= 0x39) {
        _pos++;
      } else if (code == 0x2E && !hasDot) {
        hasDot = true;
        _pos++;
      } else {
        break;
      }
    }
    if (_pos == start) return null;
    return double.tryParse(_s.substring(start, _pos));
  }
}

/// Kharcha bottom sheet for quick manual entry or 1-tap Indian bank/UPI SMS parsing.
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

  final _amountController = TextEditingController();
  final _merchantController = TextEditingController();
  final _noteController = TextEditingController();
  bool _isIncome = false;
  String _selectedCategory = CategoryPalette.foodAndDining.name;
  String? _manualError;
  bool _isSavingManual = false;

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

  Widget _buildSafeToSpendPill(KharchaColors colors) {
    if (_isIncome) return const SizedBox.shrink();
    final budget = ref.watch(effectiveMonthlyBudgetProvider);
    if (budget == null || budget.limitPaise <= 0) {
      return const SizedBox.shrink();
    }
    final summary = ref.watch(monthlySummaryProvider);
    final enteredPaise = evaluateAmountExpressionPaise(_amountController.text) ?? 0;
    final remainingPaise =
        budget.limitPaise - summary.totalSpendPaise - enteredPaise;

    final isOver = remainingPaise < 0;
    final isLow = !isOver && remainingPaise <= (budget.limitPaise * 0.2).round();
    final fgColor = isOver
        ? colors.semanticDebitAlert
        : (isLow ? colors.semanticWarning : colors.semanticCredit);
    final bgColor = (isOver || isLow)
        ? fgColor.withValues(alpha: 0.14)
        : colors.brandTint;
    final amountText = formatRupees(remainingPaise.abs());
    final label = isOver
        ? 'Over budget by $amountText'
        : 'Safe to spend: $amountText left';

    return _SafeToSpendPillView(
      isOver: isOver,
      fgColor: fgColor,
      bgColor: bgColor,
      label: label,
    );
  }

  Future<void> _saveManual() async {
    final paise = evaluateAmountExpressionPaise(_amountController.text);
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
      final note = _noteController.text.trim();
      await ref.read(ingestionServiceProvider).addManualTransaction(
            amountPaise: paise,
            merchant: merchant,
            category: _selectedCategory,
            isIncome: _isIncome,
            note: note.isEmpty ? null : note,
          );
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() => _manualError = 'Could not save entry. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _isSavingManual = false);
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
    final sender = _senderController.text.trim().isEmpty
        ? 'MANUAL-PASTE'
        : _senderController.text.trim();
    final result = await ref.read(ingestionServiceProvider).previewMessage(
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
      final sender = _senderController.text.trim().isEmpty
          ? 'MANUAL-PASTE'
          : _senderController.text.trim();
      final outcome = await ref.read(ingestionServiceProvider).ingestMessage(
            body: body,
            sender: sender,
            timestampMs: DateTime.now().millisecondsSinceEpoch,
          );
      if (!mounted) return;
      _handleSmsOutcome(outcome);
    } catch (_) {
      if (mounted) {
        setState(() => _smsError = 'Could not save parsed entry. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _isSavingSms = false);
    }
  }

  void _handleSmsOutcome(IngestionOutcome outcome) {
    switch (outcome) {
      case IngestionInserted():
      case IngestionBackfilled():
      case IngestionMandate():
      case IngestionBalanceUpdated():
        HapticFeedback.mediumImpact();
        Navigator.of(context).pop();
      case IngestionDuplicate():
        setState(() => _smsError = 'This transaction is already recorded (duplicate).');
      case IngestionIgnored():
        setState(() => _smsError = 'Could not detect a transaction or mandate in this text.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceElevated,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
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
            _SheetTopBar(
              title: 'Quick entry',
              onClose: () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: KharchaSpacing.s12),
            _PillSegmentedSwitch(
              leftLabel: 'ADD EXPENSE',
              rightLabel: 'PASTE SMS',
              activeIndex: _activeTab,
              onChanged: (idx) {
                HapticFeedback.selectionClick();
                setState(() => _activeTab = idx);
              },
            ),
            const SizedBox(height: KharchaSpacing.s16),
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
    final categories = CategoryPalette.all
        .where((c) => _isIncome || c.name != CategoryPalette.income.name)
        .toList();
    final evaluatedPaise = evaluateAmountExpressionPaise(_amountController.text);
    final showEval =
        hasMathExpressionOperator(_amountController.text) && evaluatedPaise != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _PillSegmentedSwitch(
          leftLabel: 'Expense',
          rightLabel: 'Income',
          activeIndex: _isIncome ? 1 : 0,
          compact: true,
          onChanged: (idx) => _toggleIncome(idx == 1),
        ),
        const SizedBox(height: KharchaSpacing.s12),
        _AmountExpressionField(
          controller: _amountController,
          autofocus: widget.initialTab == 0,
          evaluatedPreview: showEval ? '= ${formatRupees(evaluatedPaise)}' : null,
        ),
        const SizedBox(height: KharchaSpacing.s8),
        _buildSafeToSpendPill(colors),
        const SizedBox(height: KharchaSpacing.s8),
        _QuickPresetsRow(
          currentText: _amountController.text.trim(),
          onSelect: _applyAmountPreset,
        ),
        const SizedBox(height: KharchaSpacing.s12),
        _buildMerchantAndCategory(colors, categories),
      ],
    );
  }

  Widget _buildMerchantAndCategory(
    KharchaColors colors,
    List<CategoryMeta> categories,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _merchantController,
          textCapitalization: TextCapitalization.words,
          style: KharchaTypography.bodyDefault.copyWith(color: colors.textPrimary),
          decoration: _roundedInputDecoration(
            colors,
            hintText: _isIncome
                ? 'Source (e.g. Salary, Refund)'
                : 'Merchant (e.g. Swiggy, Uber)',
          ),
        ),
        const SizedBox(height: KharchaSpacing.s16),
        Text(
          'CATEGORY',
          style: KharchaTypography.labelCaps.copyWith(color: colors.textTertiary),
        ),
        const SizedBox(height: KharchaSpacing.s8),
        _CategoryPillStrip(
          categories: categories,
          selectedCategory: _selectedCategory,
          onSelect: (name) {
            HapticFeedback.selectionClick();
            setState(() => _selectedCategory = name);
          },
        ),
        const SizedBox(height: KharchaSpacing.s12),
        TextField(
          controller: _noteController,
          style: KharchaTypography.bodyDefault.copyWith(color: colors.textPrimary),
          decoration: _roundedInputDecoration(colors, hintText: 'Note (optional)'),
        ),
        if (_manualError != null) _ErrorBannerText(message: _manualError!),
        const SizedBox(height: KharchaSpacing.s20),
        _PrimaryPillCta(
          label: _isSavingManual
              ? 'Saving…'
              : (_isIncome ? 'Save Income' : 'Save Expense'),
          isLoading: _isSavingManual,
          onTap: _isSavingManual ? null : _saveManual,
        ),
      ],
    );
  }

  void _toggleIncome(bool isIncome) {
    HapticFeedback.selectionClick();
    setState(() {
      _isIncome = isIncome;
      if (isIncome) {
        _selectedCategory = CategoryPalette.income.name;
      } else if (_selectedCategory == CategoryPalette.income.name) {
        _selectedCategory = CategoryPalette.foodAndDining.name;
      }
    });
  }

  void _applyAmountPreset(String value) {
    HapticFeedback.selectionClick();
    _amountController.text = value;
    _amountController.selection = TextSelection.fromPosition(
      TextPosition(offset: value.length),
    );
  }

  Widget _buildPasteSmsTab(KharchaColors colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _SmsPasteHeader(onPaste: _pasteFromClipboard),
        const SizedBox(height: KharchaSpacing.s4),
        TextField(
          controller: _smsController,
          maxLines: 4,
          onChanged: (_) => _updateSmsPreview(),
          style: KharchaTypography.bodyDefault.copyWith(color: colors.textPrimary),
          decoration: _roundedInputDecoration(
            colors,
            hintText:
                'e.g. Sent Rs.340.00 From HDFC Bank A/C *1234 To ZOMATO Ref 623829102812',
          ),
        ),
        const SizedBox(height: KharchaSpacing.s12),
        TextField(
          controller: _senderController,
          onChanged: (_) => _updateSmsPreview(),
          style: KharchaTypography.bodyDefault.copyWith(color: colors.textPrimary),
          decoration: _roundedInputDecoration(
            colors,
            hintText: 'Sender ID (optional, e.g. AD-HDFCBK-S)',
          ),
        ),
        const SizedBox(height: KharchaSpacing.s16),
        _SmsPreviewSection(
          isPreviewing: _isPreviewing,
          previewResult: _previewResult,
          hasInput: _smsController.text.trim().isNotEmpty,
        ),
        if (_smsError != null) _ErrorBannerText(message: _smsError!),
        const SizedBox(height: KharchaSpacing.s20),
        _PrimaryPillCta(
          label: _isSavingSms ? 'Saving…' : 'Save Parsed Entry',
          isLoading: _isSavingSms,
          onTap: (_isSavingSms || _previewResult == null) ? null : _saveSms,
        ),
      ],
    );
  }
}

InputDecoration _roundedInputDecoration(
  KharchaColors colors, {
  required String hintText,
}) {
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: BorderSide(color: colors.borderHairline, width: 1),
  );
  return InputDecoration(
    hintText: hintText,
    hintStyle: KharchaTypography.bodyDefault.copyWith(color: colors.textTertiary),
    filled: true,
    fillColor: colors.surfacePrimary,
    contentPadding: const EdgeInsets.symmetric(
      horizontal: KharchaSpacing.s16,
      vertical: KharchaSpacing.s12,
    ),
    border: border,
    enabledBorder: border,
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: colors.brandPrimary, width: 1.5),
    ),
  );
}

class _SheetTopBar extends StatelessWidget {
  final String title;
  final VoidCallback onClose;

  const _SheetTopBar({required this.title, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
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
        const SizedBox(height: KharchaSpacing.s8),
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: KharchaTypography.displaySerif.copyWith(
                  color: colors.textPrimary,
                  fontSize: 24,
                ),
              ),
            ),
            Tooltip(
              message: 'Close',
              child: PressableScale(
                onTap: onClose,
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: colors.surfaceSubtle,
                    shape: BoxShape.circle,
                    border: Border.all(color: colors.borderHairline, width: 1),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.close_rounded,
                    size: 20,
                    color: colors.textSecondary,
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

class _PillSegmentedSwitch extends StatelessWidget {
  final String leftLabel;
  final String rightLabel;
  final int activeIndex;
  final ValueChanged<int> onChanged;
  final bool compact;

  const _PillSegmentedSwitch({
    required this.leftLabel,
    required this.rightLabel,
    required this.activeIndex,
    required this.onChanged,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(KharchaRadius.pill),
        border: Border.all(color: colors.borderHairline, width: 1),
      ),
      child: Row(
        children: [
          _SegmentPill(
            label: leftLabel,
            selected: activeIndex == 0,
            compact: compact,
            onTap: () => onChanged(0),
          ),
          _SegmentPill(
            label: rightLabel,
            selected: activeIndex == 1,
            compact: compact,
            onTap: () => onChanged(1),
          ),
        ],
      ),
    );
  }
}

class _SegmentPill extends StatelessWidget {
  final String label;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  const _SegmentPill({
    required this.label,
    required this.selected,
    required this.compact,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        child: PressableScale(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            constraints: BoxConstraints(minHeight: compact ? 40 : 44),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? colors.brandPrimary : Colors.transparent,
              borderRadius: BorderRadius.circular(KharchaRadius.pill),
            ),
            child: Text(
              label,
              style: KharchaTypography.labelMeta.copyWith(
                color: selected ? colors.brandOnPrimary : colors.textSecondary,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AmountExpressionField extends StatelessWidget {
  final TextEditingController controller;
  final bool autofocus;
  final String? evaluatedPreview;

  const _AmountExpressionField({
    required this.controller,
    required this.autofocus,
    this.evaluatedPreview,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: colors.borderHairline, width: 1),
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: TextField(
        controller: controller,
        autofocus: autofocus,
        keyboardType: TextInputType.visiblePassword,
        style: KharchaTypography.moneyLarge.copyWith(
          color: colors.textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
        decoration: InputDecoration(
          prefixText: '₹ ',
          prefixStyle: KharchaTypography.moneyLarge.copyWith(
            color: colors.textSecondary,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
          hintText: '0 or 120+35',
          hintStyle: KharchaTypography.moneyLarge.copyWith(
            color: colors.textTertiary,
            fontSize: 20,
            fontWeight: FontWeight.w600,
          ),
          suffixIcon: evaluatedPreview == null
              ? null
              : _EvaluatedAmountSuffix(text: evaluatedPreview!),
          filled: true,
          fillColor: colors.surfacePrimary,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: KharchaSpacing.s16,
            vertical: KharchaSpacing.s12,
          ),
          border: border,
          enabledBorder: border,
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: colors.brandPrimary, width: 1.5),
          ),
        ),
      ),
    );
  }
}

class _EvaluatedAmountSuffix extends StatelessWidget {
  final String text;

  const _EvaluatedAmountSuffix({required this.text});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(right: KharchaSpacing.s12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: KharchaSpacing.s8,
              vertical: KharchaSpacing.s4,
            ),
            decoration: BoxDecoration(
              color: colors.brandTint,
              borderRadius: BorderRadius.circular(KharchaRadius.pill),
            ),
            child: Text(
              text,
              style: KharchaTypography.amountRow.copyWith(
                color: colors.brandPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SafeToSpendPillView extends StatelessWidget {
  final bool isOver;
  final Color fgColor;
  final Color bgColor;
  final String label;

  const _SafeToSpendPillView({
    required this.isOver,
    required this.fgColor,
    required this.bgColor,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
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
            isOver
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
}

class _QuickPresetsRow extends StatelessWidget {
  final String currentText;
  final ValueChanged<String> onSelect;

  const _QuickPresetsRow({required this.currentText, required this.onSelect});

  static const _presets = <(String, String)>[
    ('₹100', '100'),
    ('₹250', '250'),
    ('₹500', '500'),
    ('₹1,000', '1000'),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: _presets.map((preset) {
          final (label, value) = preset;
          final isSelected = currentText == value;
          return Padding(
            padding: const EdgeInsets.only(right: KharchaSpacing.s8),
            child: PressableScale(
              onTap: () => onSelect(value),
              child: Container(
                constraints: const BoxConstraints(minHeight: 40),
                padding: const EdgeInsets.symmetric(
                  horizontal: KharchaSpacing.s12,
                ),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isSelected ? colors.brandPrimary : colors.surfacePrimary,
                  borderRadius: BorderRadius.circular(KharchaRadius.pill),
                  border: Border.all(
                    color: isSelected ? colors.brandPrimary : colors.borderHairline,
                  ),
                ),
                child: Text(
                  label,
                  style: KharchaTypography.bodyDefault.copyWith(
                    color: isSelected ? colors.brandOnPrimary : colors.textPrimary,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _CategoryPillStrip extends StatelessWidget {
  final List<CategoryMeta> categories;
  final String selectedCategory;
  final ValueChanged<String> onSelect;

  const _CategoryPillStrip({
    required this.categories,
    required this.selectedCategory,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: categories
            .map(
              (cat) => _CategoryPill(
                category: cat,
                selected: cat.name == selectedCategory,
                onTap: () => onSelect(cat.name),
              ),
            )
            .toList(),
      ),
    );
  }
}

class _CategoryPill extends StatelessWidget {
  final CategoryMeta category;
  final bool selected;
  final VoidCallback onTap;

  const _CategoryPill({
    required this.category,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(right: KharchaSpacing.s8),
      child: Semantics(
        selected: selected,
        button: true,
        child: PressableScale(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(
              horizontal: KharchaSpacing.s12,
              vertical: KharchaSpacing.s8,
            ),
            decoration: BoxDecoration(
              color: selected ? colors.brandPrimary : colors.surfacePrimary,
              borderRadius: BorderRadius.circular(KharchaRadius.pill),
              border: Border.all(
                color: selected ? colors.brandPrimary : colors.borderHairline,
                width: 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  category.icon,
                  size: 15,
                  color: selected
                      ? colors.brandOnPrimary
                      : category.color(context),
                ),
                const SizedBox(width: 6),
                Text(
                  category.name,
                  style: KharchaTypography.labelMeta.copyWith(
                    color: selected
                        ? colors.brandOnPrimary
                        : colors.textSecondary,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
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

class _PrimaryPillCta extends StatelessWidget {
  final String label;
  final bool isLoading;
  final VoidCallback? onTap;

  const _PrimaryPillCta({
    required this.label,
    required this.isLoading,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final enabled = onTap != null && !isLoading;
    return SizedBox(
      width: double.infinity,
      child: Semantics(
        button: true,
        enabled: enabled,
        child: PressableScale(
          onTap: enabled ? onTap : null,
          child: Container(
            height: 48,
            decoration: BoxDecoration(
              color: enabled
                  ? colors.brandPrimary
                  : colors.brandPrimary.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(KharchaRadius.pill),
            ),
            alignment: Alignment.center,
            child: isLoading
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: colors.brandOnPrimary,
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_rounded,
                        size: 18,
                        color: colors.brandOnPrimary,
                      ),
                      const SizedBox(width: KharchaSpacing.s8),
                      Text(
                        label,
                        style: KharchaTypography.titleCard.copyWith(
                          color: colors.brandOnPrimary,
                          fontWeight: FontWeight.w600,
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

class _ErrorBannerText extends StatelessWidget {
  final String message;

  const _ErrorBannerText({required this.message});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: KharchaSpacing.s8),
      child: Text(
        message,
        style: KharchaTypography.labelMeta.copyWith(
          color: colors.semanticDebitAlert,
        ),
      ),
    );
  }
}

class _SmsPasteHeader extends StatelessWidget {
  final VoidCallback onPaste;

  const _SmsPasteHeader({required this.onPaste});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Row(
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
        PressableScale(
          onTap: onPaste,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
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
      ],
    );
  }
}

class _SmsPreviewSection extends StatelessWidget {
  final bool isPreviewing;
  final UnifiedParseResult? previewResult;
  final bool hasInput;

  const _SmsPreviewSection({
    required this.isPreviewing,
    required this.previewResult,
    required this.hasInput,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    if (isPreviewing) {
      return Padding(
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
      );
    }
    if (previewResult != null) {
      return _SmsPreviewCard(result: previewResult!);
    }
    if (hasInput) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: KharchaSpacing.s8),
        child: Text(
          'NO TRANSACTION OR MANDATE DETECTED YET.',
          style: KharchaTypography.labelCaps.copyWith(
            color: colors.textTertiary,
            letterSpacing: 0.3,
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}

class _SmsPreviewCard extends StatelessWidget {
  final UnifiedParseResult result;

  const _SmsPreviewCard({required this.result});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(KharchaSpacing.s16),
      decoration: BoxDecoration(
        color: colors.surfacePrimary,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.borderHairline, width: 1),
      ),
      child: switch (result) {
        CandidateResult(:final candidate) => _buildCandidate(context, colors, candidate),
        MandateResult(:final mandate) => _buildMandate(colors, mandate),
        BalanceSnapshotResult(:final snapshot) => _buildBalance(colors, snapshot),
      },
    );
  }

  Widget _buildCandidate(
    BuildContext context,
    KharchaColors colors,
    UnifiedCandidate c,
  ) {
    final catMeta = CategoryPalette.of(c.category);
    final bankParts = [
      if (c.bankName != null && c.bankName!.isNotEmpty) c.bankName!,
      if (c.accountLast4 != null && c.accountLast4!.isNotEmpty) '••${c.accountLast4}',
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
        Padding(
          padding: const EdgeInsets.symmetric(vertical: KharchaSpacing.s8),
          child: Divider(height: 1, color: colors.borderHairline),
        ),
        _PreviewLine(
          label: 'CATEGORY',
          value: c.category,
          icon: catMeta.icon,
          color: catMeta.color(context),
        ),
        if (bankParts.isNotEmpty)
          _PreviewLine(
            label: 'BANK',
            value: bankParts,
            icon: Icons.account_balance_rounded,
            color: colors.textTertiary,
          ),
      ],
    );
  }

  Widget _buildMandate(KharchaColors colors, UpcomingMandate m) {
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
        Padding(
          padding: const EdgeInsets.symmetric(vertical: KharchaSpacing.s8),
          child: Divider(height: 1, color: colors.borderHairline),
        ),
        if (m.bankName.isNotEmpty)
          _PreviewLine(
            label: 'BANK',
            value: m.bankName,
            icon: Icons.account_balance_rounded,
            color: colors.textTertiary,
          ),
        if (m.nextDeductionDate != null)
          _PreviewLine(
            label: 'DUE',
            value: '${m.nextDeductionDate}',
            icon: Icons.event_outlined,
            color: colors.textTertiary,
          ),
      ],
    );
  }

  Widget _buildBalance(KharchaColors colors, BalanceSnapshot s) {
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
              style: KharchaTypography.moneyLarge.copyWith(fontSize: 18),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: KharchaSpacing.s8),
          child: Divider(height: 1, color: colors.borderHairline),
        ),
        _PreviewLine(
          label: 'ACCOUNT',
          value: '${s.bankName}${s.accountLast4 != null ? ' ••${s.accountLast4}' : ''}',
          icon: Icons.account_balance_rounded,
          color: colors.textTertiary,
        ),
      ],
    );
  }
}

class _PreviewLine extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _PreviewLine({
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
