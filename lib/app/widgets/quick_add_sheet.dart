import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharcha_lens/app/engine/unified_models.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/services/ingestion_service.dart';
import 'package:kharcha_lens/app/theme/category_palette.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/widgets/rupee_amount_text.dart';

/// Bottom sheet (`24dp` top radius) for quick manual expense/income entry or
/// 1-tap Indian bank/UPI SMS & alert parsing.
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
  }

  @override
  void dispose() {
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
      await ref.read(ingestionServiceProvider).addManualTransaction(
            amountPaise: paise,
            merchant: merchant,
            category: _selectedCategory,
            isIncome: _isIncome,
            note: _noteController.text.trim().isEmpty
                ? null
                : _noteController.text.trim(),
          );
      if (mounted) {
        Navigator.of(context).pop();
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

      switch (outcome) {
        case IngestionInserted():
        case IngestionBackfilled():
        case IngestionMandate():
        case IngestionBalanceUpdated():
          HapticFeedback.mediumImpact();
          Navigator.of(context).pop();
        case IngestionDuplicate():
          setState(
            () => _smsError = 'This transaction is already recorded (duplicate).',
          );
        case IngestionIgnored():
          setState(
            () => _smsError =
                'Could not detect a transaction or mandate in this text.',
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
        color: colors.surfacePrimary,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(KharchaRadius.bottomSheet),
        ),
        border: Border(
          top: BorderSide(color: colors.borderHairline, width: 1),
        ),
      ),
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          KharchaSpacing.s20,
          KharchaSpacing.s12,
          KharchaSpacing.s20,
          KharchaSpacing.s24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Sheet Header: Centered Drag Handle + Top-Right Close Button
            SizedBox(
              height: 32,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colors.borderHairline,
                      borderRadius: BorderRadius.circular(KharchaRadius.pill),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Semantics(
                      button: true,
                      label: 'Close',
                      child: Material(
                        color: colors.surfaceSubtle,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => Navigator.of(context).pop(),
                          child: SizedBox(
                            width: 32,
                            height: 32,
                            child: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: colors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: KharchaSpacing.s12),

            // Segmented Tab Switcher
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
    final categories = CategoryPalette.all
        .where((c) => _isIncome || c.name != CategoryPalette.income.name)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Expense / Income Toggle
        Row(
          children: [
            _TypePill(
              label: 'Expense',
              selected: !_isIncome,
              selectedColor: colors.semanticDebitAlert,
              onTap: () => setState(() {
                _isIncome = false;
                if (_selectedCategory == CategoryPalette.income.name) {
                  _selectedCategory = CategoryPalette.foodAndDining.name;
                }
              }),
            ),
            const SizedBox(width: KharchaSpacing.s8),
            _TypePill(
              label: 'Income',
              selected: _isIncome,
              selectedColor: colors.semanticCredit,
              onTap: () => setState(() {
                _isIncome = true;
                _selectedCategory = CategoryPalette.income.name;
              }),
            ),
          ],
        ),
        const SizedBox(height: KharchaSpacing.s16),

        // Amount Field
        TextField(
          controller: _amountController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: KharchaTypography.displayHero.copyWith(
            color: colors.textPrimary,
            fontSize: 28,
          ),
          decoration: InputDecoration(
            prefixText: '₹ ',
            prefixStyle: KharchaTypography.displayHero.copyWith(
              color: colors.textSecondary,
              fontSize: 28,
            ),
            hintText: '0',
            hintStyle: KharchaTypography.displayHero.copyWith(
              color: colors.textTertiary,
              fontSize: 28,
            ),
            filled: true,
            fillColor: colors.surfaceSubtle,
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
          ),
        ),
        const SizedBox(height: KharchaSpacing.s12),

        // Merchant Field
        TextField(
          controller: _merchantController,
          textCapitalization: TextCapitalization.words,
          style: KharchaTypography.bodyDefault.copyWith(
            color: colors.textPrimary,
          ),
          decoration: _inputDecoration(
            colors,
            label: _isIncome ? 'Source (e.g. Salary, Refund)' : 'Merchant (e.g. Swiggy, Uber)',
          ),
        ),
        const SizedBox(height: KharchaSpacing.s16),

        // Category Chips
        Text(
          'CATEGORY',
          style: KharchaTypography.labelCaps.copyWith(
            color: colors.textTertiary,
          ),
        ),
        const SizedBox(height: KharchaSpacing.s8),
        Wrap(
          spacing: KharchaSpacing.s8,
          runSpacing: KharchaSpacing.s8,
          children: categories.map((cat) {
            final isSelected = cat.name == _selectedCategory;
            final catColor = cat.color(context);
            return ChoiceChip(
              selected: isSelected,
              showCheckmark: false,
              avatar: Icon(
                cat.icon,
                size: 16,
                color: isSelected ? catColor : colors.textSecondary,
              ),
              label: Text(cat.name),
              labelStyle: KharchaTypography.labelMeta.copyWith(
                color: isSelected ? colors.textPrimary : colors.textSecondary,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
              ),
              backgroundColor: colors.surfaceSubtle,
              selectedColor: catColor.withValues(alpha: 0.16),
              side: BorderSide(
                color: isSelected ? catColor : colors.borderHairline,
                width: 1,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(KharchaRadius.pill),
              ),
              onSelected: (_) {
                HapticFeedback.selectionClick();
                setState(() => _selectedCategory = cat.name);
              },
            );
          }).toList(),
        ),
        const SizedBox(height: KharchaSpacing.s16),

        // Note Field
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
            style: KharchaTypography.labelMeta.copyWith(
              color: colors.semanticDebitAlert,
            ),
          ),
        ],

        const SizedBox(height: KharchaSpacing.s20),

        // Save Button
        SizedBox(
          width: double.infinity,
          height: 50,
          child: FilledButton(
            onPressed: _isSavingManual ? null : _saveManual,
            style: FilledButton.styleFrom(
              backgroundColor: colors.brandPrimary,
              foregroundColor: colors.brandOnPrimary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(KharchaRadius.button),
              ),
              textStyle: KharchaTypography.titleCard,
            ),
            child: _isSavingManual
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: colors.brandOnPrimary,
                    ),
                  )
                : Text(_isIncome ? 'Save Income' : 'Save Expense'),
          ),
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
            TextButton.icon(
              onPressed: _pasteFromClipboard,
              icon: Icon(
                Icons.content_paste_rounded,
                size: 16,
                color: colors.brandPrimary,
              ),
              label: Text(
                'Paste Clipboard',
                style: KharchaTypography.labelMeta.copyWith(
                  color: colors.brandPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: KharchaSpacing.s8),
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

        // Live Parse Preview
        if (_isPreviewing)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: KharchaSpacing.s12),
            child: Row(
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: colors.brandPrimary,
                  ),
                ),
                const SizedBox(width: KharchaSpacing.s8),
                Text(
                  'Parsing on-device...',
                  style: KharchaTypography.labelMeta.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          )
        else if (_previewResult != null)
          _SmsPreviewCard(result: _previewResult!)
        else if (_smsController.text.trim().isNotEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(KharchaSpacing.s12),
            decoration: BoxDecoration(
              color: colors.surfaceSubtle,
              borderRadius: BorderRadius.circular(KharchaRadius.squircle),
              border: Border.all(color: colors.borderHairline),
            ),
            child: Text(
              'No transaction or mandate detected yet.',
              style: KharchaTypography.labelMeta.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ),

        if (_smsError != null) ...[
          const SizedBox(height: KharchaSpacing.s8),
          Text(
            _smsError!,
            style: KharchaTypography.labelMeta.copyWith(
              color: colors.semanticDebitAlert,
            ),
          ),
        ],

        const SizedBox(height: KharchaSpacing.s20),

        SizedBox(
          width: double.infinity,
          height: 50,
          child: FilledButton(
            onPressed: (_isSavingSms || _previewResult == null) ? null : _saveSms,
            style: FilledButton.styleFrom(
              backgroundColor: colors.brandPrimary,
              foregroundColor: colors.brandOnPrimary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(KharchaRadius.button),
              ),
              textStyle: KharchaTypography.titleCard,
            ),
            child: _isSavingSms
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: colors.brandOnPrimary,
                    ),
                  )
                : const Text('Save Parsed Entry'),
          ),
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
      filled: true,
      fillColor: colors.surfaceSubtle,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: KharchaSpacing.s16,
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
}

class _SheetTabSwitcher extends StatelessWidget {
  final int activeIndex;
  final ValueChanged<int> onChanged;

  const _SheetTabSwitcher({
    required this.activeIndex,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Container(
      padding: const EdgeInsets.all(KharchaSpacing.s4),
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(KharchaRadius.button),
        border: Border.all(color: colors.borderHairline),
      ),
      child: Row(
        children: [
          _TabSegment(
            label: 'Manual Entry',
            selected: activeIndex == 0,
            onTap: () => onChanged(0),
          ),
          _TabSegment(
            label: 'Paste SMS / Alert',
            selected: activeIndex == 1,
            onTap: () => onChanged(1),
          ),
        ],
      ),
    );
  }
}

class _TabSegment extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _TabSegment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: KharchaSpacing.s8),
          decoration: BoxDecoration(
            color: selected ? colors.surfacePrimary : Colors.transparent,
            borderRadius: BorderRadius.circular(KharchaRadius.squircle),
            border: selected
                ? Border.all(color: colors.borderHairline)
                : Border.all(color: Colors.transparent),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: KharchaTypography.labelMeta.copyWith(
              color: selected ? colors.textPrimary : colors.textSecondary,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

class _TypePill extends StatelessWidget {
  final String label;
  final bool selected;
  final Color selectedColor;
  final VoidCallback onTap;

  const _TypePill({
    required this.label,
    required this.selected,
    required this.selectedColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(KharchaRadius.pill),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: KharchaSpacing.s16,
          vertical: KharchaSpacing.s8,
        ),
        decoration: BoxDecoration(
          color: selected
              ? selectedColor.withValues(alpha: 0.14)
              : colors.surfaceSubtle,
          borderRadius: BorderRadius.circular(KharchaRadius.pill),
          border: Border.all(
            color: selected ? selectedColor : colors.borderHairline,
          ),
        ),
        child: Text(
          label,
          style: KharchaTypography.labelMeta.copyWith(
            color: selected ? selectedColor : colors.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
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
        color: colors.brandTint.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(KharchaRadius.groupedList),
        border: Border.all(color: colors.brandPrimary.withValues(alpha: 0.3)),
      ),
      child: switch (result) {
        CandidateResult(:final candidate) => _buildCandidatePreview(
            context,
            colors,
            candidate,
          ),
        MandateResult(:final mandate) => _buildMandatePreview(
            colors,
            mandate,
          ),
        BalanceSnapshotResult(:final snapshot) => _buildBalancePreview(
            colors,
            snapshot,
          ),
      },
    );
  }

  Widget _buildCandidatePreview(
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
            Text(
              c.isIncome ? 'DETECTED INCOME' : 'DETECTED TRANSACTION',
              style: KharchaTypography.labelCaps.copyWith(
                color: colors.brandPrimary,
              ),
            ),
            const Spacer(),
            RupeeAmountText(
              paise: c.amountPaise,
              isIncome: c.isIncome,
              style: KharchaTypography.titleSection,
            ),
          ],
        ),
        const SizedBox(height: KharchaSpacing.s8),
        Text(
          c.merchant,
          style: KharchaTypography.titleCard.copyWith(
            color: colors.textPrimary,
          ),
        ),
        const SizedBox(height: KharchaSpacing.s4),
        Wrap(
          spacing: KharchaSpacing.s8,
          runSpacing: KharchaSpacing.s4,
          children: [
            _PreviewMetaChip(
              icon: catMeta.icon,
              label: c.category,
              color: catMeta.color(context),
            ),
            if (bankParts.isNotEmpty)
              _PreviewMetaChip(
                icon: Icons.account_balance_rounded,
                label: bankParts,
                color: colors.textSecondary,
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildMandatePreview(KharchaColors colors, UpcomingMandate m) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'UPCOMING E-MANDATE',
              style: KharchaTypography.labelCaps.copyWith(
                color: colors.semanticWarning,
              ),
            ),
            const Spacer(),
            RupeeAmountText(
              paise: m.amountPaise,
              style: KharchaTypography.titleSection,
            ),
          ],
        ),
        const SizedBox(height: KharchaSpacing.s8),
        Text(
          m.merchant,
          style: KharchaTypography.titleCard.copyWith(
            color: colors.textPrimary,
          ),
        ),
        const SizedBox(height: KharchaSpacing.s4),
        Text(
          [
            if (m.bankName.isNotEmpty) m.bankName,
            if (m.nextDeductionDate != null) 'Due ${m.nextDeductionDate}',
          ].join(' • '),
          style: KharchaTypography.labelMeta.copyWith(
            color: colors.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _buildBalancePreview(KharchaColors colors, BalanceSnapshot s) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'BALANCE SNAPSHOT',
                style: KharchaTypography.labelCaps.copyWith(
                  color: colors.brandPrimary,
                ),
              ),
              const SizedBox(height: KharchaSpacing.s4),
              Text(
                '${s.bankName}${s.accountLast4 != null ? ' ••${s.accountLast4}' : ''}',
                style: KharchaTypography.titleCard.copyWith(
                  color: colors.textPrimary,
                ),
              ),
            ],
          ),
        ),
        RupeeAmountText(
          paise: s.balancePaise,
          style: KharchaTypography.titleSection,
        ),
      ],
    );
  }
}

class _PreviewMetaChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _PreviewMetaChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: KharchaSpacing.s8,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: colors.surfacePrimary,
        borderRadius: BorderRadius.circular(KharchaRadius.pill),
        border: Border.all(color: colors.borderHairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: KharchaTypography.labelMeta.copyWith(
              color: colors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
