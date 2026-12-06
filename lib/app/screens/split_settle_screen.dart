import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/money.dart';
import '../../core/split.dart';
import '../data/repositories/transaction_repository.dart';
import '../providers/app_providers.dart';
import '../theme/kharchalens_theme.dart';
import '../widgets/rupee_amount_text.dart';

enum _SplitMode {
  quickSplit,
  groupSettle,
}

class _PaidItem {
  final String id;
  final String payer;
  final int amountPaise;

  const _PaidItem({
    required this.id,
    required this.payer,
    required this.amountPaise,
  });
}

/// Split & Settle screen for KharchaLens v1.
///
/// Supports:
/// - **Quick Split**: even bill splitting using [splitBillPaisa] with zero
///   rounding loss, saved via [TransactionRepository.insertSplitGroup].
/// - **Group Settle**: multi-payer expense tracking and minimum-transfer
///   settlement via [simplifyDebts], saved via [TransactionRepository.insertSplitGroup].
/// - **Saved Splits History**: lists [splitGroupsProvider] with swipe/button delete.
class SplitSettleScreen extends ConsumerStatefulWidget {
  const SplitSettleScreen({super.key});

  @override
  ConsumerState<SplitSettleScreen> createState() => _SplitSettleScreenState();
}

class _SplitSettleScreenState extends ConsumerState<SplitSettleScreen> {
  static const Uuid _uuid = Uuid();

  _SplitMode _mode = _SplitMode.quickSplit;

  // Quick Split state
  final TextEditingController _quickTitleCtrl = TextEditingController();
  final TextEditingController _quickAmountCtrl = TextEditingController();
  final TextEditingController _participantCtrl = TextEditingController();
  final List<String> _participants = ['You'];

  // Group Settle state
  final TextEditingController _groupTitleCtrl = TextEditingController();
  final TextEditingController _payerCtrl = TextEditingController();
  final TextEditingController _paidAmountCtrl = TextEditingController();
  final List<_PaidItem> _paidItems = [];

  @override
  void dispose() {
    _quickTitleCtrl.dispose();
    _quickAmountCtrl.dispose();
    _participantCtrl.dispose();
    _groupTitleCtrl.dispose();
    _payerCtrl.dispose();
    _paidAmountCtrl.dispose();
    super.dispose();
  }

  int? _parseRupeeInput(String raw) {
    final cleaned = raw.replaceAll(',', '').replaceAll('₹', '').trim();
    return parseAmountPaise(cleaned);
  }

  void _addParticipant() {
    final name = _participantCtrl.text.trim();
    if (name.isEmpty) return;
    final exists =
        _participants.any((p) => p.toLowerCase() == name.toLowerCase());
    if (exists) {
      _showSnackBar('"$name" is already in the split.');
      return;
    }
    HapticFeedback.lightImpact();
    setState(() {
      _participants.add(name);
      _participantCtrl.clear();
    });
  }

  void _removeParticipant(String name) {
    setState(() {
      _participants.remove(name);
    });
  }

  void _saveQuickSplit() {
    final title = _quickTitleCtrl.text.trim();
    final totalPaise = _parseRupeeInput(_quickAmountCtrl.text);

    if (title.isEmpty) {
      _showSnackBar('Please enter a bill title.');
      return;
    }
    if (totalPaise == null || totalPaise <= 0) {
      _showSnackBar('Please enter a valid amount greater than ₹0.');
      return;
    }
    if (_participants.length < 2) {
      _showSnackBar('Add at least 2 participants to split the bill.');
      return;
    }

    final shares = splitBillPaisa(totalPaise, _participants.length);
    final members = [
      for (var i = 0; i < _participants.length; i++)
        {'name': _participants[i], 'sharePaise': shares[i]},
    ];

    final record = SplitGroupRecord(
      id: _uuid.v4(),
      title: title,
      totalPaise: totalPaise,
      membersJson: jsonEncode(members),
      settlementsJson: '[]',
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
    );

    HapticFeedback.mediumImpact();
    ref.read(repositoryProvider).insertSplitGroup(record);

    setState(() {
      _quickTitleCtrl.clear();
      _quickAmountCtrl.clear();
      _participantCtrl.clear();
      _participants
        ..clear()
        ..add('You');
    });
    _showSnackBar('Saved split "$title".');
  }

  void _addPaidItem() {
    final payer = _payerCtrl.text.trim();
    final amountPaise = _parseRupeeInput(_paidAmountCtrl.text);

    if (payer.isEmpty) {
      _showSnackBar('Enter who paid.');
      return;
    }
    if (amountPaise == null || amountPaise < 0) {
      _showSnackBar('Enter a valid amount (₹0 or more).');
      return;
    }

    HapticFeedback.lightImpact();
    setState(() {
      _paidItems.add(
        _PaidItem(
          id: _uuid.v4(),
          payer: payer,
          amountPaise: amountPaise,
        ),
      );
      _payerCtrl.clear();
      _paidAmountCtrl.clear();
    });
  }

  void _removePaidItem(String id) {
    setState(() {
      _paidItems.removeWhere((item) => item.id == id);
    });
  }

  ({
    int totalPaise,
    List<String> participants,
    List<(String, int)> balances,
    List<DebtSettlement> settlements,
  }) _computeGroupSettlement() {
    if (_paidItems.isEmpty) {
      return (
        totalPaise: 0,
        participants: const [],
        balances: const [],
        settlements: const [],
      );
    }

    final paidByPerson = <String, int>{};
    final displayNames = <String, String>{};
    var totalPaise = 0;

    for (final item in _paidItems) {
      final key = item.payer.toLowerCase();
      displayNames.putIfAbsent(key, () => item.payer);
      paidByPerson[key] = (paidByPerson[key] ?? 0) + item.amountPaise;
      totalPaise += item.amountPaise;
    }

    final keys = displayNames.keys.toList();
    final shares = splitBillPaisa(totalPaise, keys.length);
    final balances = <(String, int)>[];
    final participants = <String>[];

    for (var i = 0; i < keys.length; i++) {
      final key = keys[i];
      final name = displayNames[key]!;
      final net = (paidByPerson[key] ?? 0) - shares[i];
      participants.add(name);
      balances.add((name, net));
    }

    final settlements = simplifyDebts(balances);
    return (
      totalPaise: totalPaise,
      participants: participants,
      balances: balances,
      settlements: settlements,
    );
  }

  void _saveGroupSettlement() {
    final title = _groupTitleCtrl.text.trim();
    if (title.isEmpty) {
      _showSnackBar('Please enter a group title.');
      return;
    }

    final summary = _computeGroupSettlement();
    if (summary.participants.length < 2 || summary.totalPaise <= 0) {
      _showSnackBar('Add paid items for at least 2 people with total > ₹0.');
      return;
    }

    final members = [
      for (final (name, net) in summary.balances)
        {'name': name, 'netBalancePaise': net},
    ];
    final settlements = [
      for (final s in summary.settlements)
        {
          'debtor': s.debtor,
          'creditor': s.creditor,
          'amountPaise': s.amountPaise,
        },
    ];

    final record = SplitGroupRecord(
      id: _uuid.v4(),
      title: title,
      totalPaise: summary.totalPaise,
      membersJson: jsonEncode(members),
      settlementsJson: jsonEncode(settlements),
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
    );

    HapticFeedback.mediumImpact();
    ref.read(repositoryProvider).insertSplitGroup(record);

    setState(() {
      _groupTitleCtrl.clear();
      _payerCtrl.clear();
      _paidAmountCtrl.clear();
      _paidItems.clear();
    });
    _showSnackBar('Saved settlement "$title".');
  }

  void _showSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final masked = ref.watch(privacyMaskProvider);
    final splitGroups = ref.watch(splitGroupsProvider);

    return Scaffold(
      backgroundColor: colors.bgCanvas,
      appBar: AppBar(
        title: const Text('Split & Settle'),
        actions: [
          IconButton(
            tooltip: masked ? 'Show amounts' : 'Hide amounts',
            icon: Icon(
              masked ? Icons.visibility_off_outlined : Icons.visibility_outlined,
              size: 20,
            ),
            onPressed: () => ref.read(privacyMaskProvider.notifier).toggle(),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            KharchaSpacing.s16,
            KharchaSpacing.s8,
            KharchaSpacing.s16,
            KharchaSpacing.s32,
          ),
          children: [
            _ModeSwitcher(
              mode: _mode,
              onChanged: (next) {
                HapticFeedback.selectionClick();
                setState(() => _mode = next);
              },
            ),
            const SizedBox(height: KharchaSpacing.s16),
            if (_mode == _SplitMode.quickSplit)
              _buildQuickSplitCard(context, masked)
            else
              _buildGroupSettleCard(context, masked),
            const SizedBox(height: KharchaSpacing.s24),
            _SavedSplitsHistorySection(
              groups: splitGroups,
              masked: masked,
              onDelete: (id) {
                HapticFeedback.mediumImpact();
                ref.read(repositoryProvider).deleteSplitGroup(id);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickSplitCard(BuildContext context, bool masked) {
    final colors = KharchaColors.of(context);
    final totalPaise = _parseRupeeInput(_quickAmountCtrl.text);
    final hasValidSplit =
        totalPaise != null && totalPaise > 0 && _participants.isNotEmpty;
    final shares = hasValidSplit
        ? splitBillPaisa(totalPaise, _participants.length)
        : const <int>[];

    return Container(
      decoration: KharchaTheme.cardDecoration(
        context,
        radius: KharchaRadius.heroCard,
      ),
      padding: const EdgeInsets.all(KharchaSpacing.s20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Quick Split',
            style: KharchaTypography.titleSection.copyWith(
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: KharchaSpacing.s16),
          TextField(
            controller: _quickTitleCtrl,
            textCapitalization: TextCapitalization.words,
            decoration: _inputDecoration(
              context,
              label: 'Bill Title',
              hint: 'Dinner at Social',
            ),
          ),
          const SizedBox(height: KharchaSpacing.s12),
          TextField(
            controller: _quickAmountCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            decoration: _inputDecoration(
              context,
              label: 'Total Amount (₹)',
              hint: '1200',
              prefixText: '₹ ',
            ),
          ),
          const SizedBox(height: KharchaSpacing.s16),
          Text(
            'Participants',
            style: KharchaTypography.labelMeta.copyWith(
              color: colors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: KharchaSpacing.s8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _participantCtrl,
                  textCapitalization: TextCapitalization.words,
                  onSubmitted: (_) => _addParticipant(),
                  decoration: _inputDecoration(
                    context,
                    label: 'Add friend',
                    hint: 'Aman',
                  ),
                ),
              ),
              const SizedBox(width: KharchaSpacing.s8),
              FilledButton(
                onPressed: _addParticipant,
                style: FilledButton.styleFrom(
                  backgroundColor: colors.brandPrimary,
                  foregroundColor: colors.brandOnPrimary,
                  minimumSize: const Size(48, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(KharchaRadius.button),
                  ),
                ),
                child: const Icon(Icons.add_rounded),
              ),
            ],
          ),
          if (_participants.isNotEmpty) ...[
            const SizedBox(height: KharchaSpacing.s12),
            Wrap(
              spacing: KharchaSpacing.s8,
              runSpacing: KharchaSpacing.s8,
              children: [
                for (final name in _participants)
                  InputChip(
                    label: Text(name),
                    backgroundColor: colors.surfaceSubtle,
                    side: BorderSide(color: colors.borderHairline),
                    labelStyle: KharchaTypography.bodyDefault.copyWith(
                      color: colors.textPrimary,
                    ),
                    deleteIconColor: colors.textSecondary,
                    onDeleted: () => _removeParticipant(name),
                  ),
              ],
            ),
          ],
          if (hasValidSplit) ...[
            const SizedBox(height: KharchaSpacing.s16),
            Divider(height: 1, color: colors.borderHairline),
            const SizedBox(height: KharchaSpacing.s12),
            Text(
              'Per-person Share',
              style: KharchaTypography.labelMeta.copyWith(
                color: colors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: KharchaSpacing.s8),
            for (var i = 0; i < _participants.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _participants[i],
                        style: KharchaTypography.bodyDefault.copyWith(
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                    RupeeAmountText(
                      paise: shares[i],
                      masked: masked,
                      showZeroPaise: shares.any((s) => s % 100 != 0),
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: KharchaSpacing.s20),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _saveQuickSplit,
              style: FilledButton.styleFrom(
                backgroundColor: colors.brandPrimary,
                foregroundColor: colors.brandOnPrimary,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(KharchaRadius.button),
                ),
              ),
              child: const Text('Save Split'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGroupSettleCard(BuildContext context, bool masked) {
    final colors = KharchaColors.of(context);
    final summary = _computeGroupSettlement();

    return Container(
      decoration: KharchaTheme.cardDecoration(
        context,
        radius: KharchaRadius.heroCard,
      ),
      padding: const EdgeInsets.all(KharchaSpacing.s20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Group Settle',
            style: KharchaTypography.titleSection.copyWith(
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: KharchaSpacing.s16),
          TextField(
            controller: _groupTitleCtrl,
            textCapitalization: TextCapitalization.words,
            decoration: _inputDecoration(
              context,
              label: 'Group Title',
              hint: 'Goa Trip',
            ),
          ),
          const SizedBox(height: KharchaSpacing.s12),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _payerCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: _inputDecoration(
                    context,
                    label: 'Who paid',
                    hint: 'Rahul',
                  ),
                ),
              ),
              const SizedBox(width: KharchaSpacing.s8),
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _paidAmountCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  onSubmitted: (_) => _addPaidItem(),
                  decoration: _inputDecoration(
                    context,
                    hint: '₹ Amount',
                  ),
                ),
              ),
              const SizedBox(width: KharchaSpacing.s8),
              FilledButton(
                onPressed: _addPaidItem,
                style: FilledButton.styleFrom(
                  backgroundColor: colors.brandPrimary,
                  foregroundColor: colors.brandOnPrimary,
                  minimumSize: const Size(48, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(KharchaRadius.button),
                  ),
                ),
                child: const Icon(Icons.add_rounded),
              ),
            ],
          ),
          const SizedBox(height: KharchaSpacing.s8),
          Text(
            'Tip: Add ₹0 for a friend who joined but did not pay.',
            style: KharchaTypography.labelMeta.copyWith(
              color: colors.textTertiary,
            ),
          ),
          if (_paidItems.isNotEmpty) ...[
            const SizedBox(height: KharchaSpacing.s16),
            Text(
              'Paid Items',
              style: KharchaTypography.labelMeta.copyWith(
                color: colors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: KharchaSpacing.s8),
            for (final item in _paidItems)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.payer,
                        style: KharchaTypography.bodyDefault.copyWith(
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                    RupeeAmountText(
                      paise: item.amountPaise,
                      masked: masked,
                    ),
                    IconButton(
                      tooltip: 'Remove item',
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.close_rounded,
                        size: 16,
                        color: colors.textTertiary,
                      ),
                      onPressed: () => _removePaidItem(item.id),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: KharchaSpacing.s12),
            Divider(height: 1, color: colors.borderHairline),
            const SizedBox(height: KharchaSpacing.s12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Total Spend (${summary.participants.length} '
                    '${summary.participants.length == 1 ? 'person' : 'people'})',
                    style: KharchaTypography.labelMeta.copyWith(
                      color: colors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                RupeeAmountText(
                  paise: summary.totalPaise,
                  masked: masked,
                ),
              ],
            ),
            const SizedBox(height: KharchaSpacing.s12),
            Text(
              'Simplified Settlements',
              style: KharchaTypography.labelMeta.copyWith(
                color: colors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: KharchaSpacing.s8),
            if (summary.settlements.isEmpty)
              Text(
                summary.participants.length < 2
                    ? 'Add at least 2 people to compute settlements.'
                    : 'Everyone is settled up!',
                style: KharchaTypography.bodyDefault.copyWith(
                  color: colors.textSecondary,
                ),
              )
            else
              for (final s in summary.settlements)
                Container(
                  margin: const EdgeInsets.only(bottom: KharchaSpacing.s8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: KharchaSpacing.s12,
                    vertical: KharchaSpacing.s12,
                  ),
                  decoration: BoxDecoration(
                    color: colors.brandTint,
                    borderRadius: BorderRadius.circular(KharchaRadius.squircle),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${s.debtor} → ${s.creditor}',
                          style: KharchaTypography.bodyDefault.copyWith(
                            color: colors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      RupeeAmountText(
                        paise: s.amountPaise,
                        masked: masked,
                        color: colors.brandPrimary,
                      ),
                    ],
                  ),
                ),
          ],
          const SizedBox(height: KharchaSpacing.s20),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _saveGroupSettlement,
              style: FilledButton.styleFrom(
                backgroundColor: colors.brandPrimary,
                foregroundColor: colors.brandOnPrimary,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(KharchaRadius.button),
                ),
              ),
              child: const Text('Save Settlement'),
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _inputDecoration(
    BuildContext context, {
    String? label,
    required String hint,
    String? prefixText,
  }) {
    final colors = KharchaColors.of(context);
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixText: prefixText,
      filled: true,
      fillColor: colors.surfaceSubtle,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: KharchaSpacing.s12,
        vertical: KharchaSpacing.s12,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(KharchaRadius.squircle),
        borderSide: BorderSide(color: colors.borderHairline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(KharchaRadius.squircle),
        borderSide: BorderSide(color: colors.borderHairline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(KharchaRadius.squircle),
        borderSide: BorderSide(color: colors.borderFocus, width: 1.5),
      ),
    );
  }
}

class _ModeSwitcher extends StatelessWidget {
  final _SplitMode mode;
  final ValueChanged<_SplitMode> onChanged;

  const _ModeSwitcher({
    required this.mode,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(KharchaRadius.groupedList),
        border: Border.all(color: colors.borderHairline),
      ),
      child: Row(
        children: [
          Expanded(
            child: _SegmentButton(
              label: 'Quick Split',
              selected: mode == _SplitMode.quickSplit,
              onTap: () => onChanged(_SplitMode.quickSplit),
            ),
          ),
          Expanded(
            child: _SegmentButton(
              label: 'Group Settle',
              selected: mode == _SplitMode.groupSettle,
              onTap: () => onChanged(_SplitMode.groupSettle),
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SegmentButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? colors.surfacePrimary : Colors.transparent,
          borderRadius: BorderRadius.circular(KharchaRadius.squircle),
          border: selected ? Border.all(color: colors.borderHairline) : null,
        ),
        child: Text(
          label,
          style: KharchaTypography.bodyDefault.copyWith(
            color: selected ? colors.textPrimary : colors.textSecondary,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _SavedSplitsHistorySection extends StatelessWidget {
  final List<SplitGroupRecord> groups;
  final bool masked;
  final ValueChanged<String> onDelete;

  const _SavedSplitsHistorySection({
    required this.groups,
    required this.masked,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Saved Splits History',
          style: KharchaTypography.titleSection.copyWith(
            color: colors.textPrimary,
          ),
        ),
        const SizedBox(height: KharchaSpacing.s12),
        if (groups.isEmpty)
          Container(
            width: double.infinity,
            decoration: KharchaTheme.cardDecoration(
              context,
              radius: KharchaRadius.heroCard,
            ),
            padding: const EdgeInsets.all(KharchaSpacing.s20),
            child: Row(
              children: [
                Icon(
                  Icons.receipt_long_outlined,
                  size: 20,
                  color: colors.textTertiary,
                ),
                const SizedBox(width: KharchaSpacing.s12),
                Expanded(
                  child: Text(
                    'No saved splits or settlements yet.',
                    style: KharchaTypography.bodyDefault.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          for (final group in groups)
            Padding(
              padding: const EdgeInsets.only(bottom: KharchaSpacing.s12),
              child: Dismissible(
                key: ValueKey(group.id),
                direction: DismissDirection.endToStart,
                onDismissed: (_) => onDelete(group.id),
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: KharchaSpacing.s20),
                  decoration: BoxDecoration(
                    color: colors.semanticDebitAlert,
                    borderRadius: BorderRadius.circular(KharchaRadius.heroCard),
                  ),
                  child: Icon(
                    Icons.delete_outline_rounded,
                    color: colors.brandOnPrimary,
                  ),
                ),
                child: _SavedSplitCard(
                  group: group,
                  masked: masked,
                  onDelete: () => onDelete(group.id),
                ),
              ),
            ),
      ],
    );
  }
}

class _SavedSplitCard extends StatelessWidget {
  final SplitGroupRecord group;
  final bool masked;
  final VoidCallback onDelete;

  const _SavedSplitCard({
    required this.group,
    required this.masked,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final members = _decodeList(group.membersJson);
    final settlements = _decodeList(group.settlementsJson);
    final dateText = _formatDateFromMs(group.createdAtMs);

    final subtitle = settlements.isNotEmpty
        ? '${members.length} people · ${settlements.length} '
            '${settlements.length == 1 ? 'transfer' : 'transfers'}'
        : '${members.length} ${members.length == 1 ? 'person' : 'people'}';

    return Container(
      decoration: KharchaTheme.cardDecoration(
        context,
        radius: KharchaRadius.heroCard,
      ),
      padding: const EdgeInsets.all(KharchaSpacing.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      group.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KharchaTypography.titleCard.copyWith(
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$dateText · $subtitle',
                      style: KharchaTypography.labelMeta.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: KharchaSpacing.s8),
              RupeeAmountText(
                paise: group.totalPaise,
                masked: masked,
              ),
              IconButton(
                tooltip: 'Delete split',
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 18,
                  color: colors.textTertiary,
                ),
                onPressed: onDelete,
              ),
            ],
          ),
          if (settlements.isNotEmpty) ...[
            const SizedBox(height: KharchaSpacing.s8),
            Divider(height: 1, color: colors.borderHairline),
            const SizedBox(height: KharchaSpacing.s8),
            for (final s in settlements)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${s['debtor'] ?? s['from'] ?? ''} → ${s['creditor'] ?? s['to'] ?? ''}',
                        style: KharchaTypography.labelMeta.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                    RupeeAmountText(
                      paise: (s['amountPaise'] as num?)?.toInt() ?? 0,
                      masked: masked,
                      style: KharchaTypography.labelMeta,
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  List<Map<String, dynamic>> _decodeList(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (_) {}
    return const [];
  }
}

const List<String> _shortMonthNames = [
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

String _formatDateFromMs(int ms) {
  final dt = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${dt.day} ${_shortMonthNames[dt.month - 1]} ${dt.year}';
}
