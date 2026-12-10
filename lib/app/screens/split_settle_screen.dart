import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/money.dart';
import '../../core/split.dart';
import '../data/repositories/transaction_repository.dart';
import '../providers/app_providers.dart';
import '../theme/category_palette.dart';
import '../theme/kharchalens_theme.dart';
import '../theme/passbook.dart';
import '../utils/currency_formatter.dart';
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
/// - **Saved Splits History**: lists [splitGroupsProvider] with swipe delete.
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
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            0,
            0,
            0,
            112 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            PassbookHeader(
              eyebrow: 'SPLIT & SETTLE',
              title: 'Split & Settle',
              titleSize: 28,
              trailing: SizedBox(
                width: 48,
                height: 48,
                child: IconButton(
                  tooltip: masked ? 'Show amounts' : 'Hide amounts',
                  onPressed: () =>
                      ref.read(privacyMaskProvider.notifier).toggle(),
                  icon: Icon(
                    masked
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 20,
                    color: colors.textSecondary,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: KharchaSpacing.s16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _ModeSwitcher(
                    mode: _mode,
                    onChanged: (next) {
                      HapticFeedback.selectionClick();
                      setState(() => _mode = next);
                    },
                  ),
                  const SizedBox(height: KharchaSpacing.s20),
                  if (_mode == _SplitMode.quickSplit)
                    _buildQuickSplit(context, masked)
                  else
                    _buildGroupSettle(context, masked),
                  const SizedBox(height: KharchaSpacing.s32),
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
          ],
        ),
      ),
    );
  }

  Widget _buildQuickSplit(BuildContext context, bool masked) {
    final colors = KharchaColors.of(context);
    final totalPaise = _parseRupeeInput(_quickAmountCtrl.text);
    final hasValidSplit =
        totalPaise != null && totalPaise > 0 && _participants.isNotEmpty;
    final shares = hasValidSplit
        ? splitBillPaisa(totalPaise, _participants.length)
        : const <int>[];
    final showPaise = hasValidSplit && shares.any((s) => s % 100 != 0);

    final now = DateTime.now();
    final dateLabel = '${now.day} ${_shortMonthNames[now.month - 1]}';
    final receivable =
        hasValidSplit && shares.length > 1
            ? shares.sublist(1).fold<int>(0, (s, v) => s + v)
            : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: KharchaTheme.cardDecoration(context),
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: CategoryPalette.foodAndDining
                          .color(context)
                          .withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.restaurant_rounded,
                      size: 20,
                      color: CategoryPalette.foodAndDining.color(context),
                    ),
                  ),
                  const SizedBox(width: KharchaSpacing.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextField(
                          controller: _quickTitleCtrl,
                          textCapitalization: TextCapitalization.words,
                          style: KharchaTypography.titleCard.copyWith(
                            color: colors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                          decoration: InputDecoration(
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                            hintText: 'Bill title',
                            hintStyle:
                                KharchaTypography.bodyDefault.copyWith(
                                  color: colors.textTertiary,
                                  fontSize: 13,
                                ),
                          ),
                        ),
                        Text(
                          '$dateLabel · ${_participants.length} '
                          '${_participants.length == 1 ? 'person' : 'people'}',
                          style: KharchaTypography.bodyDefault.copyWith(
                            color: colors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: KharchaSpacing.s12),
                  SizedBox(
                    width: 110,
                    child: TextField(
                      controller: _quickAmountCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: (_) => setState(() {}),
                      textAlign: TextAlign.right,
                      style: KharchaTypography.amountRow.copyWith(
                        color: colors.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                        prefixText: '₹ ',
                        hintText: '0',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: KharchaSpacing.s12),
              LedgerRule(color: colors.borderHairline),
              const SizedBox(height: KharchaSpacing.s12),
        for (var i = 0; i < _participants.length; i++)
          _participantRow(
            i,
            hasValidSplit: hasValidSplit,
            shares: shares,
            showPaise: showPaise,
            masked: masked,
            totalPaise: totalPaise,
          ),
        const SizedBox(height: KharchaSpacing.s12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _participantCtrl,
                textCapitalization: TextCapitalization.words,
                onSubmitted: (_) => _addParticipant(),
                style: KharchaTypography.bodyDefault.copyWith(
                  color: colors.textPrimary,
                ),
                decoration: _inputDecoration(
                  context,
                  hint: 'Add a friend',
                ),
              ),
            ),
            const SizedBox(width: KharchaSpacing.s8),
            _SquareAddButton(
              tooltip: 'Add participant',
              onTap: _addParticipant,
            ),
          ],
        ),
            ],
          ),
        ),
        if (hasValidSplit && _participants.length > 1) ...[
          const SizedBox(height: KharchaSpacing.s20),
          Container(
            decoration: BoxDecoration(
              color: colors.semanticCredit.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
            ),
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(
                  Icons.south_west_rounded,
                  size: 22,
                  color: colors.semanticCredit,
                ),
                const SizedBox(width: KharchaSpacing.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'You’ll receive '
                        '${formatRupees(receivable, masked: masked)}',
                        style: KharchaTypography.bodyDefault.copyWith(
                          color: colors.semanticCredit,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${formatRupees(shares[1], showZeroPaise: showPaise, masked: masked)} '
                        '× ${_participants.length - 1} · settles automatically',
                        style: KharchaTypography.bodyDefault.copyWith(
                          color: colors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: KharchaSpacing.s20),
        LedgerButton(label: 'Save split', onTap: _saveQuickSplit),
      ],
    );
  }

  Widget _avatarCircle(String name, int index) {
    final palette = [
      CategoryPalette.transportAndFuel.color(context),
      CategoryPalette.shoppingAndLifestyle.color(context),
      CategoryPalette.groceriesAndEssentials.color(context),
      CategoryPalette.billsAndUtilities.color(context),
    ];
    final tint = palette[index % palette.length];
    final initials = name
        .trim()
        .split(' ')
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w.characters.first.toUpperCase())
        .join();
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Text(
        initials.isEmpty ? '?' : initials,
        style: KharchaTypography.titleCard.copyWith(
          color: tint,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _participantRow(
    int index, {
    required bool hasValidSplit,
    required List<int> shares,
    required bool showPaise,
    required bool masked,
    required int? totalPaise,
  }) {
    final colors = KharchaColors.of(context);
    final name = _participants[index];
    final isFirst = index == 0;
    final shareText =
        hasValidSplit
            ? formatRupees(
              shares[index],
              showZeroPaise: showPaise,
              masked: masked,
            )
            : '';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: KharchaSpacing.s4),
      child: Row(
        children: [
          _avatarCircle(name, index),
          const SizedBox(width: KharchaSpacing.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: KharchaTypography.titleCard.copyWith(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  isFirst && hasValidSplit
                      ? 'Paid ${formatRupees(totalPaise!, masked: masked)}'
                      : 'Share',
                  style: KharchaTypography.bodyDefault.copyWith(
                    color: colors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          if (hasValidSplit)
            Flexible(
              fit: FlexFit.loose,
              child: Text(
                isFirst ? '$shareText share' : 'Owes $shareText',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: KharchaTypography.amountRow.copyWith(
                  color:
                      isFirst ? colors.textPrimary : colors.semanticWarning,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          if (_participants.length > 1)
            IconButton(
              tooltip: 'Remove $name',
              onPressed: () => _removeParticipant(name),
              icon: Icon(
                Icons.close_rounded,
                size: 16,
                color: colors.textTertiary,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildGroupSettle(BuildContext context, bool masked) {
    final colors = KharchaColors.of(context);
    final summary = _computeGroupSettlement();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _groupTitleCtrl,
          textCapitalization: TextCapitalization.words,
          style: KharchaTypography.bodyDefault.copyWith(
            color: colors.textPrimary,
          ),
          decoration: _inputDecoration(
            context,
            label: 'GROUP TITLE',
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
                style: KharchaTypography.bodyDefault.copyWith(
                  color: colors.textPrimary,
                ),
                decoration: _inputDecoration(context, hint: 'Who paid'),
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
                style: KharchaTypography.amountRow.copyWith(
                  color: colors.textPrimary,
                ),
                decoration: _inputDecoration(context, hint: '₹ Amount'),
              ),
            ),
            const SizedBox(width: KharchaSpacing.s8),
            _SquareAddButton(
              tooltip: 'Add paid item',
              onTap: _addPaidItem,
            ),
          ],
        ),
        const SizedBox(height: KharchaSpacing.s8),
        Text(
          'ADD ₹0 FOR A FRIEND WHO JOINED BUT DID NOT PAY',
          style: KharchaTypography.labelCaps.copyWith(
            color: colors.textTertiary,
          ),
        ),
        if (_paidItems.isNotEmpty) ...[
          const SizedBox(height: KharchaSpacing.s20),
          Text(
            'PAID ITEMS',
            style: KharchaTypography.labelCaps.copyWith(
              color: colors.textTertiary,
            ),
          ),
          for (final item in _paidItems)
            _LineRow(
              title: item.payer,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  RupeeAmountText(
                    paise: item.amountPaise,
                    masked: masked,
                    style: KharchaTypography.amountRow.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove item',
                    onPressed: () => _removePaidItem(item.id),
                    icon: Icon(
                      Icons.close_rounded,
                      size: 16,
                      color: colors.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: KharchaSpacing.s12),
          _LineRow(
            title: 'Total spend',
            subtitle:
                '${summary.participants.length} ${summary.participants.length == 1 ? 'PERSON' : 'PEOPLE'}',
            trailing: RupeeAmountText(
              paise: summary.totalPaise,
              masked: masked,
              style: KharchaTypography.moneyLarge.copyWith(
                color: colors.textPrimary,
                fontSize: 20,
              ),
            ),
          ),
          const SizedBox(height: KharchaSpacing.s20),
          Text(
            'SIMPLIFIED SETTLEMENTS',
            style: KharchaTypography.labelCaps.copyWith(
              color: colors.textTertiary,
            ),
          ),
          const SizedBox(height: KharchaSpacing.s4),
          if (summary.settlements.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: KharchaSpacing.s12),
              child: Text(
                summary.participants.length < 2
                    ? 'Add at least 2 people to compute settlements.'
                    : 'Everyone is settled up.',
                style: KharchaTypography.bodyDefault.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            )
          else
            for (final s in summary.settlements)
              _LineRow(
                title: '${s.debtor} → ${s.creditor}',
                trailing: RupeeAmountText(
                  paise: s.amountPaise,
                  masked: masked,
                  style: KharchaTypography.amountRow.copyWith(
                    color: colors.brandPrimary,
                  ),
                ),
              ),
        ],
        const SizedBox(height: KharchaSpacing.s20),
        LedgerButton(
          label: 'Save settlement',
          onTap: _saveGroupSettlement,
        ),
      ],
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
      labelStyle: KharchaTypography.labelCaps.copyWith(
        color: colors.textTertiary,
      ),
      floatingLabelStyle: KharchaTypography.labelCaps.copyWith(
        color: colors.textTertiary,
      ),
      hintText: hint,
      hintStyle: KharchaTypography.bodyDefault.copyWith(
        color: colors.textTertiary,
      ),
      prefixText: prefixText,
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

// ---------------------------------------------------------------------------
// Local paper widgets
// ---------------------------------------------------------------------------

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
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(999),
      ),
      padding: const EdgeInsets.all(3),
      child: Row(
        children: [
          _ModeTab(
            label: 'Split a bill',
            selected: mode == _SplitMode.quickSplit,
            onTap: () => onChanged(_SplitMode.quickSplit),
          ),
          _ModeTab(
            label: 'Settle up',
            selected: mode == _SplitMode.groupSettle,
            onTap: () => onChanged(_SplitMode.groupSettle),
          ),
        ],
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModeTab({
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
          color: selected ? colors.brandPrimary : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          child: InkWell(
            onTap: onTap,
            customBorder: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(999),
            ),
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(
                horizontal: KharchaSpacing.s8,
              ),
              alignment: Alignment.center,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: KharchaTypography.titleCard.copyWith(
                  color:
                      selected
                          ? colors.brandOnPrimary
                          : colors.textSecondary,
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LineRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final bool showRule;

  const _LineRow({
    required this.title,
    this.subtitle,
    this.trailing,
    this.showRule = true,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: KharchaSpacing.s4,
            ),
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
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: KharchaTypography.labelCaps.copyWith(
                            color: colors.textTertiary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: KharchaSpacing.s8),
                  trailing!,
                ],
              ],
            ),
          ),
        ),
        if (showRule) const LedgerRule(indent: KharchaSpacing.s16),
      ],
    );
  }
}

class _SquareAddButton extends StatelessWidget {
  final String tooltip;
  final VoidCallback onTap;

  const _SquareAddButton({required this.tooltip, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: colors.surfacePrimary,
        shape: CircleBorder(
          side: BorderSide(color: colors.borderHairline, width: 1),
        ),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: Icon(
                Icons.add_rounded,
                size: 20,
                color: colors.brandPrimary,
              ),
            ),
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
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'SAVED SPLITS',
          style: KharchaTypography.labelCaps.copyWith(
            color: colors.textTertiary,
          ),
        ),
        const SizedBox(height: KharchaSpacing.s8),
        if (groups.isEmpty)
          _LineRow(
            title: 'No saved splits yet',
            subtitle: 'SAVE A SPLIT OR SETTLEMENT TO KEEP A RECEIPT',
            showRule: false,
          )
        else
          for (final group in groups)
            Dismissible(
              key: ValueKey(group.id),
              direction: DismissDirection.endToStart,
              onDismissed: (_) => onDelete(group.id),
              background: Container(
                color: colors.semanticDebitAlert,
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.symmetric(
                  horizontal: KharchaSpacing.s20,
                ),
                child: Icon(
                  Icons.delete_outline_rounded,
                  color: colors.brandOnPrimary,
                  size: 20,
                ),
              ),
              child: _SavedSplitRow(
                group: group,
                masked: masked,
                onDelete: () => onDelete(group.id),
              ),
            ),
      ],
    );
  }
}

class _SavedSplitRow extends StatelessWidget {
  final SplitGroupRecord group;
  final bool masked;
  final VoidCallback onDelete;

  const _SavedSplitRow({
    required this.group,
    required this.masked,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final members = _decodeList(group.membersJson);
    final dt = DateTime.fromMillisecondsSinceEpoch(group.createdAtMs);
    final initials = group.title
        .trim()
        .split(' ')
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w.characters.first.toUpperCase())
        .join();
    final palette = [
      CategoryPalette.transportAndFuel.color(context),
      CategoryPalette.shoppingAndLifestyle.color(context),
      CategoryPalette.groceriesAndEssentials.color(context),
      CategoryPalette.billsAndUtilities.color(context),
    ];
    final tint = palette[group.title.hashCode.abs() % palette.length];

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: KharchaSpacing.s4),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: tint.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              initials.isEmpty ? '?' : initials,
              style: KharchaTypography.titleCard.copyWith(
                color: tint,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: KharchaSpacing.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  group.title,
                  style: KharchaTypography.titleCard.copyWith(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '${dt.day} ${_shortMonthNames[dt.month - 1]} · '
                  '${members.length} people',
                  style: KharchaTypography.bodyDefault.copyWith(
                    color: colors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          Flexible(
            fit: FlexFit.loose,
            child: RupeeAmountText(
              paise: group.totalPaise,
              masked: masked,
              style: KharchaTypography.amountRow.copyWith(
                color: colors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Delete split',
            onPressed: onDelete,
            icon: Icon(
              Icons.delete_outline_rounded,
              size: 18,
              color: colors.textTertiary,
            ),
          ),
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
