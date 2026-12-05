import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/theme/category_palette.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/widgets/rupee_amount_text.dart';

/// Apple-grade Bottom Sheet for inspecting, editing, categorizing, and
/// deleting a [TransactionRecord].
class TransactionDetailSheet extends ConsumerStatefulWidget {
  final TransactionRecord transaction;

  const TransactionDetailSheet({
    super.key,
    required this.transaction,
  });

  /// Opens [TransactionDetailSheet] as a modal bottom sheet.
  static Future<void> show(BuildContext context, TransactionRecord tx) {
    final colors = KharchaColors.of(context);
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: colors.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(KharchaRadius.bottomSheet),
        ),
      ),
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
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag Handle + Close Button
            Stack(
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
                  child: IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(
                      Icons.close_rounded,
                      color: colors.textSecondary,
                      size: 22,
                    ),
                  ),
                ),
              ],
            ),

            // Hero Amount + ParseSource Badge
            Center(
              child: RupeeAmountText(
                paise: tx.amountPaise,
                isIncome: tx.isIncome,
                masked: masked,
                style: KharchaTypography.displayHero,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: KharchaSpacing.s8),
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: KharchaSpacing.s12,
                  vertical: KharchaSpacing.s4,
                ),
                decoration: BoxDecoration(
                  color: colors.brandTint,
                  borderRadius: BorderRadius.circular(KharchaRadius.pill),
                ),
                child: Text(
                  _parseSourceLabel(tx.parseSource),
                  style: KharchaTypography.labelCaps.copyWith(
                    color: colors.brandPrimary,
                  ),
                ),
              ),
            ),
            const SizedBox(height: KharchaSpacing.s16),

            // Metadata Card (Bank/Account, Payment Method, UPI Ref, Timestamp)
            Container(
              padding: const EdgeInsets.all(KharchaSpacing.s16),
              decoration: BoxDecoration(
                color: colors.surfaceSubtle,
                borderRadius: BorderRadius.circular(KharchaRadius.groupedList),
                border: Border.all(color: colors.borderHairline),
              ),
              child: Column(
                children: [
                  _MetaRow(
                    label: 'Timestamp',
                    value: _formatTimestamp(tx.timestampMs),
                  ),
                  const SizedBox(height: KharchaSpacing.s8),
                  _MetaRow(
                    label: 'Payment Method',
                    value: tx.paymentMethod.trim().isEmpty
                        ? 'OTHER'
                        : tx.paymentMethod.trim().toUpperCase(),
                  ),
                  if (accountDisplay != null) ...[
                    const SizedBox(height: KharchaSpacing.s8),
                    _MetaRow(
                      label: 'Account',
                      value: accountDisplay,
                    ),
                  ],
                  if (tx.upiRef != null && tx.upiRef!.trim().isNotEmpty) ...[
                    const SizedBox(height: KharchaSpacing.s8),
                    _MetaRow(
                      label: 'UPI Ref',
                      value: tx.upiRef!.trim(),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: KharchaSpacing.s20),

            // Editable Merchant Name
            Text(
              'Merchant Name',
              style: KharchaTypography.labelMeta.copyWith(
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: KharchaSpacing.s8),
            TextField(
              controller: _merchantController,
              onChanged: (_) => setState(() {}),
              style: KharchaTypography.bodyDefault.copyWith(
                color: colors.textPrimary,
              ),
              decoration: _inputDecoration(colors, hintText: 'Merchant name'),
            ),
            const SizedBox(height: KharchaSpacing.s20),

            // Category Selector Pills
            Text(
              'Category',
              style: KharchaTypography.labelMeta.copyWith(
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: KharchaSpacing.s8),
            Wrap(
              spacing: KharchaSpacing.s8,
              runSpacing: KharchaSpacing.s8,
              children: CategoryPalette.all.map((meta) {
                final isSelected = _selectedCategory == meta.name;
                final catColor = meta.color(context);

                return InkWell(
                  borderRadius: BorderRadius.circular(KharchaRadius.pill),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _selectedCategory = meta.name);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: KharchaSpacing.s8,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? catColor.withValues(alpha: 0.14)
                          : colors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(KharchaRadius.pill),
                      border: Border.all(
                        color: isSelected ? catColor : colors.borderHairline,
                        width: isSelected ? 1.5 : 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(meta.icon, size: 16, color: catColor),
                        const SizedBox(width: 6),
                        Text(
                          meta.name,
                          style: KharchaTypography.labelMeta.copyWith(
                            fontSize: 12,
                            color: isSelected
                                ? colors.textPrimary
                                : colors.textSecondary,
                            fontWeight: isSelected
                                ? FontWeight.w600
                                : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: KharchaSpacing.s20),

            // Note TextField
            Text(
              'Note',
              style: KharchaTypography.labelMeta.copyWith(
                color: colors.textSecondary,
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
              decoration: _inputDecoration(colors, hintText: 'Add a note...'),
            ),
            const SizedBox(height: KharchaSpacing.s16),

            // Toggle: Exclude from Spend (Transfer)
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(
                'Exclude from Spend (Transfer)',
                style: KharchaTypography.bodyDefault.copyWith(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w500,
                ),
              ),
              subtitle: Text(
                'Marks this as an internal transfer instead of spend',
                style: KharchaTypography.labelMeta.copyWith(
                  color: colors.textSecondary,
                ),
              ),
              value: _excludeFromSpend,
              activeTrackColor: colors.brandPrimary,
              onChanged: (value) {
                HapticFeedback.selectionClick();
                setState(() => _excludeFromSpend = value);
              },
            ),

            // Toggle: Always apply this category to '<merchant>'
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(
                "Always apply this category to '$merchantForRule'",
                style: KharchaTypography.bodyDefault.copyWith(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w500,
                ),
              ),
              subtitle: Text(
                'Creates a smart rule for future transactions',
                style: KharchaTypography.labelMeta.copyWith(
                  color: colors.textSecondary,
                ),
              ),
              value: _alwaysApplyRule,
              activeTrackColor: colors.brandPrimary,
              onChanged: (value) {
                HapticFeedback.selectionClick();
                setState(() => _alwaysApplyRule = value);
              },
            ),
            const SizedBox(height: KharchaSpacing.s8),

            // Expandable Raw Alert Text
            Theme(
              data: Theme.of(context).copyWith(
                dividerColor: Colors.transparent,
              ),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(
                  bottom: KharchaSpacing.s12,
                ),
                title: Text(
                  'Raw Alert Text',
                  style: KharchaTypography.labelMeta.copyWith(
                    color: colors.textSecondary,
                    fontWeight: FontWeight.w600,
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
                      borderRadius:
                          BorderRadius.circular(KharchaRadius.squircle),
                      border: Border.all(color: colors.borderHairline),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (tx.sender != null && tx.sender!.trim().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(
                              bottom: KharchaSpacing.s4,
                            ),
                            child: Text(
                              'Sender: ${tx.sender!.trim()}',
                              style: KharchaTypography.labelCaps.copyWith(
                                color: colors.textTertiary,
                              ),
                            ),
                          ),
                        Text(
                          (tx.rawBody != null && tx.rawBody!.trim().isNotEmpty)
                              ? tx.rawBody!.trim()
                              : 'No raw SMS or notification text recorded.',
                          style: KharchaTypography.labelMeta.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: KharchaSpacing.s16),

            // Primary Save Changes CTA (48dp height)
            SizedBox(
              height: 48,
              child: FilledButton(
                onPressed: _isSaving ? null : _saveChanges,
                style: FilledButton.styleFrom(
                  backgroundColor: colors.brandPrimary,
                  foregroundColor: colors.brandOnPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(KharchaRadius.button),
                  ),
                ),
                child: _isSaving
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: colors.brandOnPrimary,
                        ),
                      )
                    : Text(
                        'Save Changes',
                        style: KharchaTypography.titleCard.copyWith(
                          color: colors.brandOnPrimary,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: KharchaSpacing.s16),

            // Hairline Divider + Destructive Delete Transaction CTA
            Divider(height: 1, thickness: 1, color: colors.borderHairline),
            const SizedBox(height: KharchaSpacing.s8),
            TextButton(
              onPressed: _deleteTransaction,
              style: TextButton.styleFrom(
                foregroundColor: colors.semanticDebitAlert,
                minimumSize: const Size.fromHeight(44),
              ),
              child: Text(
                'Delete Transaction',
                style: KharchaTypography.titleCard.copyWith(
                  color: colors.semanticDebitAlert,
                ),
              ),
            ),
          ],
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

class _MetaRow extends StatelessWidget {
  final String label;
  final String value;

  const _MetaRow({
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: KharchaTypography.labelMeta.copyWith(
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(width: KharchaSpacing.s12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: KharchaTypography.labelMeta.copyWith(
              color: colors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
