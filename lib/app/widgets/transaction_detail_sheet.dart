import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharcha_lens/app/app_shell.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/theme/category_palette.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/widgets/grouped_list.dart';
import 'package:kharcha_lens/app/widgets/pressable_scale.dart';
import 'package:kharcha_lens/core/money.dart';

enum _LedgerClass { expense, income, transfer, exclude }

/// Kharcha bottom sheet for inspecting, editing, reclassifying, splitting,
/// and deleting a [TransactionRecord].
class TransactionDetailSheet extends ConsumerStatefulWidget {
  final TransactionRecord transaction;

  const TransactionDetailSheet({super.key, required this.transaction});

  static Future<void> show(BuildContext context, TransactionRecord tx) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
      builder: (_) => TransactionDetailSheet(transaction: tx),
    );
  }

  @override
  ConsumerState<TransactionDetailSheet> createState() =>
      _TransactionDetailSheetState();
}

class _TransactionDetailSheetState
    extends ConsumerState<TransactionDetailSheet> {
  late final TextEditingController _amountController;
  late final TextEditingController _merchantController;
  late final TextEditingController _noteController;
  late String _selectedCategory;
  late _LedgerClass _ledgerClass;
  bool _alwaysApplyRule = false;
  bool _confirmingDelete = false;
  bool _isSaving = false;
  String? _amountError;

  @override
  void initState() {
    super.initState();
    final tx = widget.transaction;
    _amountController = TextEditingController(
      text: _formatEditableRupees(tx.amountPaise),
    );
    _merchantController = TextEditingController(text: tx.merchant);
    _noteController = TextEditingController(text: tx.note ?? '');
    _selectedCategory = CategoryPalette.of(tx.category).name;
    _ledgerClass = _resolveInitialClass(tx);
  }

  @override
  void dispose() {
    _amountController.dispose();
    _merchantController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  static _LedgerClass _resolveInitialClass(TransactionRecord tx) {
    if (tx.ledgerType == 'excluded') return _LedgerClass.exclude;
    if (tx.ledgerType == 'transfer') return _LedgerClass.transfer;
    if (tx.isIncome || tx.ledgerType == 'income') return _LedgerClass.income;
    return _LedgerClass.expense;
  }

  static String _formatEditableRupees(int paise) {
    final whole = paise ~/ 100;
    final rem = paise % 100;
    if (rem == 0) return '$whole';
    return '$whole.${rem.toString().padLeft(2, '0')}';
  }

  List<String> _recentQuickNotes(TransactionRepository repo) {
    const baseTags = ['#work', '#split', '#reimburse', '#cash'];
    final seen = <String>{...baseTags};
    final result = <String>[...baseTags];
    for (final item in repo.listTransactions()) {
      final n = item.note?.trim();
      if (n != null && n.isNotEmpty && !n.contains('#') && seen.add(n)) {
        result.add(n);
        if (result.length >= 7) break;
      }
    }
    return result;
  }

  void _applyQuickNoteChip(String token) {
    HapticFeedback.selectionClick();
    final current = _noteController.text.trim();
    if (token.startsWith('#')) {
      final next = current.contains(token)
          ? current
          : (current.isEmpty ? token : '$current $token');
      _noteController.text = next;
    } else {
      _noteController.text = token;
    }
    _noteController.selection = TextSelection.fromPosition(
      TextPosition(offset: _noteController.text.length),
    );
    setState(() {});
  }

  Future<void> _saveChanges() async {
    if (_isSaving) return;
    final cleanedAmount =
        _amountController.text.replaceAll(',', '').replaceAll('₹', '').trim();
    final parsedPaise = parseAmountPaise(cleanedAmount);
    if (parsedPaise == null || parsedPaise <= 0) {
      setState(() => _amountError = 'Enter a valid amount > ₹0');
      return;
    }
    setState(() {
      _isSaving = true;
      _amountError = null;
    });
    try {
      await _persistUpdates(parsedPaise);
      HapticFeedback.lightImpact();
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Could not save changes. Please try again.'),
            ),
          );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _persistUpdates(int amountPaise) async {
    final tx = widget.transaction;
    final repo = ref.read(repositoryProvider);
    final ingestion = ref.read(ingestionServiceProvider);
    final cleanMerchant = _merchantController.text.trim().isEmpty
        ? tx.merchant
        : _merchantController.text.trim();
    final cleanNote = _noteController.text.trim();
    final (newLedgerType, newIsIncome) = switch (_ledgerClass) {
      _LedgerClass.expense => ('expense', false),
      _LedgerClass.income => ('income', true),
      _LedgerClass.transfer => ('transfer', false),
      _LedgerClass.exclude => ('excluded', false),
    };

    repo.updateTransaction(
      tx.copyWith(
        amountPaise: amountPaise,
        merchant: cleanMerchant,
        category: _selectedCategory,
        ledgerType: newLedgerType,
        isIncome: newIsIncome,
        note: cleanNote.isEmpty ? null : cleanNote,
        needsReview: false,
      ),
    );
    if (_alwaysApplyRule) {
      final rawPattern =
          (tx.rawMerchant != null && tx.rawMerchant!.trim().isNotEmpty)
              ? tx.rawMerchant!.trim()
              : cleanMerchant;
      await ingestion.learnCategoryAndRule(
        txId: tx.id,
        rawMerchant: rawPattern,
        newCategory: _selectedCategory,
        normalizedMerchant: cleanMerchant,
        createSmartRule: true,
      );
    }
  }

  void _deleteTransaction() {
    HapticFeedback.mediumImpact();
    final tx = widget.transaction;
    final repo = ref.read(repositoryProvider);
    final messenger = ScaffoldMessenger.maybeOf(context);
    repo.softDeleteTransaction(tx.id);
    Navigator.of(context).pop();
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Deleted ${tx.merchant}'),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => repo.restoreTransaction(tx.id),
          ),
        ),
      );
  }

  void _openSplitTab() {
    HapticFeedback.selectionClick();
    ref.read(appTabIndexProvider.notifier).setTab(AppShell.tabSplit);
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.92;
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceElevated,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border.all(color: colors.borderHairline, width: 1),
      ),
      padding: EdgeInsets.only(bottom: bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: _buildScrollBody(colors)),
            _StickyBottomBar(
              confirmingDelete: _confirmingDelete,
              needsReview: widget.transaction.needsReview,
              isSaving: _isSaving,
              onRequestDelete: () => setState(() => _confirmingDelete = true),
              onCancelDelete: () => setState(() => _confirmingDelete = false),
              onConfirmDelete: _deleteTransaction,
              onSave: _saveChanges,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScrollBody(KharchaColors colors) {
    final tx = widget.transaction;
    final repo = ref.watch(repositoryProvider);
    final quickNotes = _recentQuickNotes(repo);
    final merchantRule = _merchantController.text.trim().isEmpty
        ? tx.merchant
        : _merchantController.text.trim();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        KharchaSpacing.s20,
        KharchaSpacing.s8,
        KharchaSpacing.s20,
        KharchaSpacing.s16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _DetailHeaderBar(
            title: tx.needsReview ? 'Review Transaction' : 'Edit Transaction',
            amountController: _amountController,
            amountError: _amountError,
            onClose: () => Navigator.of(context).pop(),
          ),
          const SizedBox(height: KharchaSpacing.s16),
          _buildEditControls(colors, quickNotes),
          const SizedBox(height: KharchaSpacing.s16),
          _buildMetaAndRuleSection(tx, merchantRule),
        ],
      ),
    );
  }

  Widget _buildEditControls(KharchaColors colors, List<String> quickNotes) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _merchantController,
          onChanged: (_) => setState(() {}),
          style: KharchaTypography.titleCard.copyWith(
            color: colors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
          decoration: _roundedFieldDecoration(colors, hintText: 'Merchant name'),
        ),
        const SizedBox(height: KharchaSpacing.s12),
        _ReclassifyStrip(
          selected: _ledgerClass,
          onSelect: (cls) {
            HapticFeedback.selectionClick();
            setState(() => _ledgerClass = cls);
          },
        ),
        const SizedBox(height: KharchaSpacing.s16),
        Text(
          'CATEGORY',
          style: KharchaTypography.labelCaps.copyWith(color: colors.textTertiary),
        ),
        const SizedBox(height: KharchaSpacing.s8),
        _DetailCategoryStrip(
          selectedCategory: _selectedCategory,
          onSelect: (name) {
            HapticFeedback.selectionClick();
            setState(() => _selectedCategory = name);
          },
        ),
        const SizedBox(height: KharchaSpacing.s16),
        Text(
          'NOTE & QUICK TAGS',
          style: KharchaTypography.labelCaps.copyWith(color: colors.textTertiary),
        ),
        const SizedBox(height: KharchaSpacing.s8),
        _QuickNotesStrip(tags: quickNotes, onTap: _applyQuickNoteChip),
        const SizedBox(height: KharchaSpacing.s8),
        TextField(
          controller: _noteController,
          maxLines: 2,
          minLines: 1,
          style: KharchaTypography.bodyDefault.copyWith(color: colors.textPrimary),
          decoration: _roundedFieldDecoration(colors, hintText: 'Add a note…'),
        ),
      ],
    );
  }

  Widget _buildMetaAndRuleSection(TransactionRecord tx, String merchantRule) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _MetadataSummaryCard(transaction: tx),
        const SizedBox(height: KharchaSpacing.s12),
        _SmartRuleTile(
          merchant: merchantRule,
          value: _alwaysApplyRule,
          onChanged: (v) {
            HapticFeedback.selectionClick();
            setState(() => _alwaysApplyRule = v);
          },
        ),
        const SizedBox(height: KharchaSpacing.s8),
        _RawAlertExpander(sender: tx.sender, rawBody: tx.rawBody),
        const SizedBox(height: KharchaSpacing.s12),
        _OutlinedSplitButton(onTap: _openSplitTab),
      ],
    );
  }
}

InputDecoration _roundedFieldDecoration(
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
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(
      horizontal: KharchaSpacing.s16,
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

class _DetailHeaderBar extends StatelessWidget {
  final String title;
  final TextEditingController amountController;
  final String? amountError;
  final VoidCallback onClose;

  const _DetailHeaderBar({
    required this.title,
    required this.amountController,
    required this.amountError,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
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
        _DetailTitleRow(title: title, onClose: onClose),
        const SizedBox(height: KharchaSpacing.s12),
        _DetailAmountField(
          controller: amountController,
          amountError: amountError,
        ),
      ],
    );
  }
}

class _DetailTitleRow extends StatelessWidget {
  final String title;
  final VoidCallback onClose;

  const _DetailTitleRow({required this.title, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: KharchaTypography.titleSection.copyWith(
              color: colors.textPrimary,
              fontWeight: FontWeight.w700,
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
                border: Border.all(color: colors.borderHairline),
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.close_rounded,
                color: colors.textSecondary,
                size: 20,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DetailAmountField extends StatelessWidget {
  final TextEditingController controller;
  final String? amountError;

  const _DetailAmountField({
    required this.controller,
    required this.amountError,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(
        color: amountError != null
            ? colors.semanticDebitAlert
            : colors.borderHairline,
      ),
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 130, minHeight: 48),
      child: TextField(
        key: const Key('detail_amount_field'),
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        style: KharchaTypography.moneyLarge.copyWith(
          color: colors.textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
        decoration: InputDecoration(
          labelText: 'Amount (₹)',
          prefixText: '₹ ',
          errorText: amountError,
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

class _ReclassifyStrip extends StatelessWidget {
  final _LedgerClass selected;
  final ValueChanged<_LedgerClass> onSelect;

  const _ReclassifyStrip({required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    const items = [
      (_LedgerClass.expense, 'Expense'),
      (_LedgerClass.income, 'Income'),
      (_LedgerClass.transfer, 'Transfer'),
      (_LedgerClass.exclude, 'Exclude'),
    ];
    final colors = KharchaColors.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: items.map((entry) {
          final (cls, label) = entry;
          final active = cls == selected;
          return Padding(
            padding: const EdgeInsets.only(right: KharchaSpacing.s8),
            child: PressableScale(
              onTap: () => onSelect(cls),
              child: Container(
                constraints: const BoxConstraints(minHeight: 40),
                padding: const EdgeInsets.symmetric(horizontal: KharchaSpacing.s12),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: active ? colors.brandPrimary : colors.surfacePrimary,
                  borderRadius: BorderRadius.circular(KharchaRadius.pill),
                  border: Border.all(
                    color: active ? colors.brandPrimary : colors.borderHairline,
                  ),
                ),
                child: Text(
                  label,
                  style: KharchaTypography.labelMeta.copyWith(
                    color: active ? colors.brandOnPrimary : colors.textSecondary,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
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

class _DetailCategoryStrip extends StatelessWidget {
  final String selectedCategory;
  final ValueChanged<String> onSelect;

  const _DetailCategoryStrip({
    required this.selectedCategory,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: CategoryPalette.all.map((meta) {
          final active = selectedCategory == meta.name;
          return Padding(
            padding: const EdgeInsets.only(right: KharchaSpacing.s8),
            child: PressableScale(
              onTap: () => onSelect(meta.name),
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                padding: const EdgeInsets.symmetric(
                  horizontal: KharchaSpacing.s12,
                  vertical: KharchaSpacing.s8,
                ),
                decoration: BoxDecoration(
                  color: active ? colors.brandPrimary : colors.surfacePrimary,
                  borderRadius: BorderRadius.circular(KharchaRadius.pill),
                  border: Border.all(
                    color: active ? colors.brandPrimary : colors.borderHairline,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      meta.icon,
                      size: 15,
                      color: active
                          ? colors.brandOnPrimary
                          : meta.color(context),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      meta.name,
                      style: KharchaTypography.labelMeta.copyWith(
                        color: active
                            ? colors.brandOnPrimary
                            : colors.textSecondary,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _QuickNotesStrip extends StatelessWidget {
  final List<String> tags;
  final ValueChanged<String> onTap;

  const _QuickNotesStrip({required this.tags, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: tags.map((tag) {
          return Padding(
            padding: const EdgeInsets.only(right: KharchaSpacing.s8),
            child: PressableScale(
              onTap: () => onTap(tag),
              child: Container(
                constraints: const BoxConstraints(minHeight: 36),
                padding: const EdgeInsets.symmetric(horizontal: KharchaSpacing.s12),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(KharchaRadius.pill),
                  border: Border.all(color: colors.borderHairline),
                ),
                child: Text(
                  tag,
                  style: KharchaTypography.labelMeta.copyWith(
                    color: colors.textSecondary,
                    fontWeight: FontWeight.w500,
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

class _MetadataSummaryCard extends StatelessWidget {
  final TransactionRecord transaction;

  const _MetadataSummaryCard({required this.transaction});

  static const List<String> _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  String _formatTime(int ms) {
    final dt = DateTime.fromMillisecondsSinceEpoch(ms);
    final dd = dt.day.toString().padLeft(2, '0');
    final mmm = _months[dt.month - 1];
    final h12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final min = dt.minute.toString().padLeft(2, '0');
    final amPm = dt.hour >= 12 ? 'PM' : 'AM';
    return '$dd $mmm ${dt.year}, $h12:$min $amPm';
  }

  String _sourceLabel(String src) {
    return switch (src) {
      'bankParser' => 'Bank SMS',
      'coreEngine' => 'Core Engine',
      'genericSuggestion' => 'Auto-Detected',
      'manual' => 'Manual',
      _ => src,
    };
  }

  String? _accountMask() {
    final bank = transaction.bankName?.trim();
    final last4 = transaction.accountLast4?.trim();
    if ((bank == null || bank.isEmpty) && (last4 == null || last4.isEmpty)) {
      return null;
    }
    if (bank != null && bank.isNotEmpty && last4 != null && last4.isNotEmpty) {
      return '$bank ••$last4';
    }
    return (bank != null && bank.isNotEmpty) ? bank : '••$last4';
  }

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final account = _accountMask();
    final method = transaction.paymentMethod.trim().isEmpty
        ? 'OTHER'
        : transaction.paymentMethod.trim().toUpperCase();
    final shortId = transaction.id.length > 14
        ? transaction.id.substring(0, 14)
        : transaction.id;

    return GroupedList(
      itemColor: colors.surfaceSubtle,
      outerRadius: 16,
      children: [
        _MetaRow(label: 'Date', value: _formatTime(transaction.timestampMs)),
        _MetaRow(label: 'Source', value: _sourceLabel(transaction.parseSource)),
        _MetaRow(label: 'Method', value: method),
        if (account != null) _MetaRow(label: 'Account', value: account),
        if (transaction.upiRef?.trim().isNotEmpty ?? false)
          _MetaRow(label: 'UPI Ref', value: transaction.upiRef!.trim()),
        if (transaction.sender?.trim().isNotEmpty ?? false)
          _MetaRow(label: 'Sender', value: transaction.sender!.trim()),
        _MetaRow(label: 'Entry ID', value: shortId),
      ],
    );
  }
}

class _MetaRow extends StatelessWidget {
  final String label;
  final String value;

  const _MetaRow({required this.label, required this.value});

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
          Text(
            label,
            style: KharchaTypography.labelMeta.copyWith(
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(width: KharchaSpacing.s12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              overflow: TextOverflow.ellipsis,
              style: KharchaTypography.labelMeta.copyWith(
                fontFamily: KharchaTypography.fontMono,
                color: colors.textPrimary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SmartRuleTile extends StatelessWidget {
  final String merchant;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SmartRuleTile({
    required this.merchant,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: KharchaSpacing.s16,
        vertical: KharchaSpacing.s8,
      ),
      decoration: BoxDecoration(
        color: colors.surfacePrimary,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.borderHairline),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Always apply this category',
                  style: KharchaTypography.titleCard.copyWith(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  'Smart rule for future "$merchant" entries',
                  style: KharchaTypography.labelMeta.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Switch.adaptive(
            value: value,
            activeTrackColor: colors.brandPrimary,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _RawAlertExpander extends StatelessWidget {
  final String? sender;
  final String? rawBody;

  const _RawAlertExpander({required this.sender, required this.rawBody});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: KharchaSpacing.s8),
        title: Text(
          'RAW ALERT',
          style: KharchaTypography.labelCaps.copyWith(color: colors.textTertiary),
        ),
        iconColor: colors.textSecondary,
        collapsedIconColor: colors.textSecondary,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(KharchaSpacing.s12),
            decoration: BoxDecoration(
              color: colors.surfaceSubtle,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colors.borderHairline),
            ),
            child: Text(
              (rawBody != null && rawBody!.trim().isNotEmpty)
                  ? '${sender?.trim().isNotEmpty == true ? 'From ${sender!.trim()}\n' : ''}${rawBody!.trim()}'
                  : 'No raw SMS or notification text recorded.',
              style: KharchaTypography.labelMeta.copyWith(
                fontFamily: KharchaTypography.fontMono,
                color: colors.textSecondary,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OutlinedSplitButton extends StatelessWidget {
  final VoidCallback onTap;

  const _OutlinedSplitButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return PressableScale(
      onTap: onTap,
      child: Container(
        height: 48,
        decoration: BoxDecoration(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(KharchaRadius.pill),
          border: Border.all(color: colors.borderHairline, width: 1),
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.call_split_rounded, size: 18, color: colors.brandPrimary),
            const SizedBox(width: KharchaSpacing.s8),
            Text(
              'Split this expense',
              style: KharchaTypography.titleCard.copyWith(
                color: colors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StickyBottomBar extends StatelessWidget {
  final bool confirmingDelete;
  final bool needsReview;
  final bool isSaving;
  final VoidCallback onRequestDelete;
  final VoidCallback onCancelDelete;
  final VoidCallback onConfirmDelete;
  final VoidCallback onSave;

  const _StickyBottomBar({
    required this.confirmingDelete,
    required this.needsReview,
    required this.isSaving,
    required this.onRequestDelete,
    required this.onCancelDelete,
    required this.onConfirmDelete,
    required this.onSave,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(
        KharchaSpacing.s20,
        KharchaSpacing.s12,
        KharchaSpacing.s20,
        KharchaSpacing.s20,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceElevated,
        border: Border(top: BorderSide(color: colors.borderHairline, width: 1)),
      ),
      child: confirmingDelete
          ? _ConfirmDeleteBar(onCancel: onCancelDelete, onConfirm: onConfirmDelete)
          : _DefaultActionBar(
              needsReview: needsReview,
              isSaving: isSaving,
              onRequestDelete: onRequestDelete,
              onSave: onSave,
            ),
    );
  }
}

class _ConfirmDeleteBar extends StatelessWidget {
  final VoidCallback onCancel;
  final VoidCallback onConfirm;

  const _ConfirmDeleteBar({required this.onCancel, required this.onConfirm});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Row(
      children: [
        Expanded(
          child: PressableScale(
            onTap: onCancel,
            child: Container(
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.surfaceSubtle,
                borderRadius: BorderRadius.circular(KharchaRadius.pill),
              ),
              child: Text(
                'Cancel',
                style: KharchaTypography.titleCard.copyWith(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: KharchaSpacing.s12),
        Expanded(
          child: PressableScale(
            onTap: onConfirm,
            child: Container(
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.semanticDebitAlert,
                borderRadius: BorderRadius.circular(KharchaRadius.pill),
              ),
              child: Text(
                'Confirm Delete',
                style: KharchaTypography.titleCard.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DefaultActionBar extends StatelessWidget {
  final bool needsReview;
  final bool isSaving;
  final VoidCallback onRequestDelete;
  final VoidCallback onSave;

  const _DefaultActionBar({
    required this.needsReview,
    required this.isSaving,
    required this.onRequestDelete,
    required this.onSave,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Row(
      children: [
        _DeleteIconButton(onTap: isSaving ? null : onRequestDelete),
        if (needsReview) ...[
          const SizedBox(width: KharchaSpacing.s8),
          _ApprovePillButton(onTap: isSaving ? null : onSave),
        ],
        const SizedBox(width: KharchaSpacing.s8),
        Expanded(
          child: PressableScale(
            onTap: isSaving ? null : onSave,
            child: Container(
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.brandPrimary,
                borderRadius: BorderRadius.circular(KharchaRadius.pill),
              ),
              child: isSaving
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.brandOnPrimary,
                      ),
                    )
                  : Text(
                      'Save Changes',
                      style: KharchaTypography.titleCard.copyWith(
                        color: colors.brandOnPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DeleteIconButton extends StatelessWidget {
  final VoidCallback? onTap;

  const _DeleteIconButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Tooltip(
      message: 'Delete transaction',
      child: PressableScale(
        onTap: onTap,
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: colors.semanticDebitAlert.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Icon(
            Icons.delete_outline_rounded,
            color: colors.semanticDebitAlert,
            size: 20,
          ),
        ),
      ),
    );
  }
}

class _ApprovePillButton extends StatelessWidget {
  final VoidCallback? onTap;

  const _ApprovePillButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return PressableScale(
      onTap: onTap,
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: KharchaSpacing.s16),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colors.brandTint,
          borderRadius: BorderRadius.circular(KharchaRadius.pill),
          border: Border.all(color: colors.brandPrimary),
        ),
        child: Text(
          'Approve',
          style: KharchaTypography.titleCard.copyWith(
            color: colors.brandPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
