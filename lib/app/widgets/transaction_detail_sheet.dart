import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/theme/category_palette.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/theme/passbook.dart';
import 'package:kharcha_lens/app/widgets/rupee_amount_text.dart';

/// Paper ledger sheet for inspecting, editing, categorizing, and deleting a
/// [TransactionRecord].
class TransactionDetailSheet extends ConsumerStatefulWidget {
  final TransactionRecord transaction;

  const TransactionDetailSheet({super.key, required this.transaction});

  /// Opens [TransactionDetailSheet] as a modal bottom sheet.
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
  late final TextEditingController _merchantController;
  late final TextEditingController _noteController;
  late String _selectedCategory;
  late bool _excludeFromSpend;
  bool _alwaysApplyRule = false;
  bool _isSaving = false;

  static const List<String> _monthNames = [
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

  @override
  void initState() {
    super.initState();
    final tx = widget.transaction;
    _merchantController = TextEditingController(text: tx.merchant);
    _noteController = TextEditingController(text: tx.note ?? '');
    _selectedCategory = CategoryPalette.of(tx.category).name;
    _excludeFromSpend = tx.ledgerType == 'transfer';
  }

  @override
  void dispose() {
    _merchantController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  String _formatTimestamp(int timestampMs) {
    final dt = DateTime.fromMillisecondsSinceEpoch(timestampMs);
    final dd = dt.day.toString().padLeft(2, '0');
    final mmm = _monthNames[dt.month - 1];
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final minute = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    return '$dd $mmm ${dt.year}, $hour12:$minute $period';
  }

  String _parseSourceLabel(String parseSource) {
    switch (parseSource) {
      case 'bankParser':
        return 'Bank SMS';
      case 'coreEngine':
        return 'Core Engine';
      case 'genericSuggestion':
        return 'Auto-Detected';
      case 'manual':
        return 'Manual';
      default:
        return parseSource;
    }
  }

  Future<void> _saveChanges() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);

    try {
      final tx = widget.transaction;
      final repo = ref.read(repositoryProvider);
      final ingestion = ref.read(ingestionServiceProvider);

      final cleanMerchant = _merchantController.text.trim().isEmpty
          ? tx.merchant
          : _merchantController.text.trim();
      final cleanNote = _noteController.text.trim();
      final newLedgerType = _excludeFromSpend
          ? 'transfer'
          : (tx.ledgerType == 'transfer'
                ? (tx.isIncome ? 'income' : 'expense')
                : tx.ledgerType);

      final updated = tx.copyWith(
        merchant: cleanMerchant,
        category: _selectedCategory,
        ledgerType: newLedgerType,
        note: cleanNote.isEmpty ? null : cleanNote,
        needsReview: false,
      );

      repo.updateTransaction(updated);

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

      HapticFeedback.lightImpact();
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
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
      if (mounted) {
        setState(() => _isSaving = false);
      }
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
            onPressed: () {
              repo.restoreTransaction(tx.id);
            },
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final tx = widget.transaction;
    final masked = ref.watch(privacyMaskProvider);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.92;

    final accountDisplay = _buildAccountMask(tx);
    final merchantForRule = _merchantController.text.trim().isEmpty
        ? tx.merchant
        : _merchantController.text.trim();

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceElevated,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(KharchaRadius.bottomSheet),
        ),
        border: Border.all(color: colors.borderHairline, width: 1),
      ),
      padding: EdgeInsets.only(bottom: bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            KharchaSpacing.s20,
            KharchaSpacing.s8,
            KharchaSpacing.s20,
            KharchaSpacing.s24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: colors.borderHairline,
                          borderRadius: BorderRadius.circular(
                            KharchaRadius.pill,
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(
                        Icons.close_rounded,
                        color: colors.textSecondary,
                        size: 20,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: KharchaSpacing.s8),

              // Merchandise block: category eyebrow, merchant, amount.
              MonoRef(value: tx.category.toUpperCase()),
              const SizedBox(height: KharchaSpacing.s4),
              TextField(
                controller: _merchantController,
                onChanged: (_) => setState(() {}),
                style: KharchaTypography.titleSection.copyWith(
                  color: colors.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  isDense: true,
                  filled: false,
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: KharchaSpacing.s8,
                  ),
                  hintText: 'Merchant name',
                  hintStyle: KharchaTypography.titleSection.copyWith(
                    color: colors.textTertiary,
                    fontSize: 20,
                  ),
                  border: UnderlineInputBorder(
                    borderSide: BorderSide(color: colors.borderHairline),
                  ),
                  enabledBorder: UnderlineInputBorder(
                    borderSide: BorderSide(color: colors.borderHairline),
                  ),
                  focusedBorder: UnderlineInputBorder(
                    borderSide: BorderSide(color: colors.brandPrimary),
                  ),
                ),
              ),
              const SizedBox(height: KharchaSpacing.s12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: RupeeAmountText(
                      paise: tx.amountPaise,
                      isIncome: tx.isIncome,
                      masked: masked,
                      style: KharchaTypography.moneyLarge.copyWith(
                        color: tx.isIncome
                            ? colors.semanticCredit
                            : colors.textPrimary,
                      ),
                      textAlign: TextAlign.start,
                    ),
                  ),
                  MonoRef(
                    value: _parseSourceLabel(tx.parseSource).toUpperCase(),
                  ),
                ],
              ),
              const SizedBox(height: KharchaSpacing.s20),

              // Ruled two-column metadata ledger.
              _MetaLedgerLine(
                label: 'DATE',
                value: _formatTimestamp(tx.timestampMs),
              ),
              const LedgerRule(),
              _MetaLedgerLine(
                label: 'METHOD',
                value: tx.paymentMethod.trim().isEmpty
                    ? 'OTHER'
                    : tx.paymentMethod.trim().toUpperCase(),
              ),
              if (accountDisplay != null) ...[
                const LedgerRule(),
                _MetaLedgerLine(label: 'ACCOUNT', value: accountDisplay),
              ],
              if (tx.upiRef != null && tx.upiRef!.trim().isNotEmpty) ...[
                const LedgerRule(),
                _MetaLedgerLine(label: 'UPI REF', value: tx.upiRef!.trim()),
              ],
              if (tx.sender != null && tx.sender!.trim().isNotEmpty) ...[
                const LedgerRule(),
                _MetaLedgerLine(label: 'SMS SENDER', value: tx.sender!.trim()),
              ],
              const LedgerRule(),
              _MetaLedgerLine(
                label: 'ENTRY ID',
                value: tx.id.length > 14 ? tx.id.substring(0, 14) : tx.id,
              ),
              const SizedBox(height: KharchaSpacing.s20),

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
                children: CategoryPalette.all.map((meta) {
                  final isSelected = _selectedCategory == meta.name;
                  return _CategoryChoice(
                    label: meta.name,
                    icon: meta.icon,
                    iconColor: meta.color(context),
                    selected: isSelected,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _selectedCategory = meta.name);
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: KharchaSpacing.s20),

              Text(
                'NOTE',
                style: KharchaTypography.labelCaps.copyWith(
                  color: colors.textTertiary,
                ),
              ),
              const SizedBox(height: KharchaSpacing.s8),
              TextField(
                controller: _noteController,
                maxLines: 2,
                minLines: 1,
                style: KharchaTypography.bodyDefault.copyWith(
                  color: colors.textPrimary,
                ),
                decoration: _inputDecoration(colors, hintText: 'Add a note…'),
              ),
              const SizedBox(height: KharchaSpacing.s8),

              _ToggleRow(
                title: 'Exclude from spend',
                subtitle: 'Marks this as an internal transfer instead of spend',
                value: _excludeFromSpend,
                onChanged: (value) {
                  HapticFeedback.selectionClick();
                  setState(() => _excludeFromSpend = value);
                },
              ),
              const LedgerRule(),
              _ToggleRow(
                title: 'Always apply this category',
                subtitle:
                    'Creates a smart rule for future "$merchantForRule" entries',
                value: _alwaysApplyRule,
                onChanged: (value) {
                  HapticFeedback.selectionClick();
                  setState(() => _alwaysApplyRule = value);
                },
              ),
              const SizedBox(height: KharchaSpacing.s8),

              Theme(
                data: Theme.of(
                  context,
                ).copyWith(dividerColor: Colors.transparent),
                child: Material(
                  type: MaterialType.transparency,
                  child: ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: const EdgeInsets.only(
                      bottom: KharchaSpacing.s12,
                    ),
                    title: Text(
                      'RAW ALERT',
                      style: KharchaTypography.labelCaps.copyWith(
                        color: colors.textTertiary,
                      ),
                    ),
                    iconColor: colors.textSecondary,
                    collapsedIconColor: colors.textSecondary,
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(KharchaSpacing.s12),
                        decoration: BoxDecoration(
                          color: colors.surfaceSubtle,
                          border: Border.all(color: colors.borderHairline),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (tx.sender != null &&
                                tx.sender!.trim().isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(
                                  bottom: KharchaSpacing.s4,
                                ),
                                child: MonoRef(
                                  value: 'FROM ${tx.sender!.trim()}',
                                ),
                              ),
                            Text(
                              (tx.rawBody != null &&
                                      tx.rawBody!.trim().isNotEmpty)
                                  ? tx.rawBody!.trim()
                                  : 'No raw SMS or notification text recorded.',
                              style: KharchaTypography.labelMeta.copyWith(
                                fontFamily: KharchaTypography.fontMono,
                                color: colors.textSecondary,
                                height: 1.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: KharchaSpacing.s16),

              Row(
                children: [
                  TextButton(
                    onPressed: _deleteTransaction,
                    style: TextButton.styleFrom(
                      foregroundColor: colors.semanticDebitAlert,
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: KharchaSpacing.s8,
                      ),
                    ),
                    child: Text(
                      'DELETE',
                      style: KharchaTypography.labelCaps.copyWith(
                        color: colors.semanticDebitAlert,
                      ),
                    ),
                  ),
                  const SizedBox(width: KharchaSpacing.s12),
                  Expanded(
                    child: _isSaving
                        ? Container(
                            height: 48,
                            decoration: BoxDecoration(
                              color: colors.brandPrimary,
                              borderRadius: BorderRadius.circular(
                                KharchaRadius.button,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colors.brandOnPrimary,
                              ),
                            ),
                          )
                        : LedgerButton(
                            label: 'Save changes',
                            onTap: _saveChanges,
                          ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String? _buildAccountMask(TransactionRecord tx) {
    final bank = tx.bankName?.trim();
    final last4 = tx.accountLast4?.trim();
    if ((bank == null || bank.isEmpty) && (last4 == null || last4.isEmpty)) {
      return null;
    }
    if (bank != null && bank.isNotEmpty && last4 != null && last4.isNotEmpty) {
      return '$bank ••$last4';
    }
    if (bank != null && bank.isNotEmpty) return bank;
    return '••$last4';
  }

  InputDecoration _inputDecoration(
    KharchaColors colors, {
    required String hintText,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: KharchaTypography.bodyDefault.copyWith(
        color: colors.textTertiary,
      ),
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
}

class _MetaLedgerLine extends StatelessWidget {
  final String label;
  final String value;

  const _MetaLedgerLine({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: KharchaSpacing.s8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: KharchaTypography.labelCaps.copyWith(
                color: colors.textTertiary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: KharchaTypography.labelMeta.copyWith(
                fontFamily: KharchaTypography.fontMono,
                color: colors.textPrimary,
                fontSize: 11.5,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryChoice extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color iconColor;
  final bool selected;
  final VoidCallback onTap;

  const _CategoryChoice({
    required this.label,
    required this.icon,
    required this.iconColor,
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
                width: selected ? 1.2 : 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 15, color: iconColor),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    style: KharchaTypography.labelMeta.copyWith(
                      color: selected
                          ? colors.brandPrimary
                          : colors.textSecondary,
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

class _ToggleRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _ToggleRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: KharchaSpacing.s4),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: KharchaTypography.titleCard.copyWith(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w500,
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
            Switch.adaptive(
              value: value,
              activeTrackColor: colors.brandPrimary,
              onChanged: onChanged,
            ),
          ],
        ),
      ),
    );
  }
}
