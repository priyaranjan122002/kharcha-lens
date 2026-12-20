import 'dart:convert';
import 'dart:math' as math;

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
import '../utils/currency_formatter.dart';
import '../widgets/grouped_list.dart';
import '../widgets/pressable_scale.dart';
import '../widgets/rupee_amount_text.dart';

enum _SplitMode { splitBill, settleUp }

class _SettleRowState {
  final String id;
  final TextEditingController nameCtrl;
  final TextEditingController amountCtrl;
  bool isCreditor;

  _SettleRowState({
    required this.id,
    String name = '',
    String amount = '',
    this.isCreditor = true,
  }) : nameCtrl = TextEditingController(text: name),
       amountCtrl = TextEditingController(text: amount);

  void dispose() {
    nameCtrl.dispose();
    amountCtrl.dispose();
  }
}

/// Split & Settle screen for KharchaLens.
///
/// Supports even bill splitting, participant net-balance settlement with live
/// sum-to-zero validation, and a `GroupedList` receipt history.
class SplitSettleScreen extends ConsumerStatefulWidget {
  const SplitSettleScreen({super.key});

  @override
  ConsumerState<SplitSettleScreen> createState() => _SplitSettleScreenState();
}

class _SplitSettleScreenState extends ConsumerState<SplitSettleScreen> {
  static const Uuid _uuid = Uuid();
  static const double _cardRadius = 22.0;

  _SplitMode _mode = _SplitMode.splitBill;

  final TextEditingController _quickTitleCtrl = TextEditingController();
  final TextEditingController _quickAmountCtrl = TextEditingController();
  final TextEditingController _participantCtrl = TextEditingController();
  final List<String> _participants = ['You'];

  final TextEditingController _groupTitleCtrl = TextEditingController();
  late final List<_SettleRowState> _settleRows;

  @override
  void initState() {
    super.initState();
    _settleRows = [
      _SettleRowState(id: _uuid.v4(), name: 'You', isCreditor: true),
      _SettleRowState(id: _uuid.v4(), name: 'Friend', isCreditor: false),
    ];
  }

  @override
  void dispose() {
    _quickTitleCtrl.dispose();
    _quickAmountCtrl.dispose();
    _participantCtrl.dispose();
    _groupTitleCtrl.dispose();
    for (final row in _settleRows) {
      row.dispose();
    }
    super.dispose();
  }

  int? _parseRupeeInput(String raw) {
    final cleaned = raw.replaceAll(',', '').replaceAll('₹', '').trim();
    return parseAmountPaise(cleaned);
  }

  String _formatAmountInput(int paise) {
    if (paise % 100 == 0) return (paise ~/ 100).toString();
    return (paise / 100).toStringAsFixed(2);
  }

  void _showSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _setParticipantCount(int targetCount) {
    final clamped = targetCount.clamp(1, 50);
    HapticFeedback.selectionClick();
    setState(() {
      while (_participants.length > clamped) {
        _participants.removeLast();
      }
      var suffix = _participants.length + 1;
      while (_participants.length < clamped) {
        final candidate = 'P$suffix';
        suffix++;
        if (!_participants.any(
          (p) => p.toLowerCase() == candidate.toLowerCase(),
        )) {
          _participants.add(candidate);
        }
      }
    });
  }

  void _addParticipant() {
    final name = _participantCtrl.text.trim();
    if (name.isEmpty) return;
    final exists = _participants.any(
      (p) => p.toLowerCase() == name.toLowerCase(),
    );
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

  void _removeParticipant(int index) {
    if (_participants.length <= 1) return;
    HapticFeedback.selectionClick();
    setState(() => _participants.removeAt(index));
  }

  void _applyRecentExpense(TransactionRecord tx) {
    HapticFeedback.selectionClick();
    setState(() {
      _quickTitleCtrl.text = tx.merchant;
      _quickAmountCtrl.text = _formatAmountInput(tx.amountPaise);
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

  void _addSettlePerson() {
    HapticFeedback.lightImpact();
    setState(() {
      _settleRows.add(
        _SettleRowState(
          id: _uuid.v4(),
          name: 'Person ${_settleRows.length + 1}',
          isCreditor: false,
        ),
      );
    });
  }

  void _removeSettlePerson(int index) {
    if (_settleRows.length <= 1) {
      setState(() {
        _settleRows[0].nameCtrl.clear();
        _settleRows[0].amountCtrl.clear();
      });
      return;
    }
    HapticFeedback.selectionClick();
    late _SettleRowState removed;
    setState(() => removed = _settleRows.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  ({
    List<(String, int)> balances,
    int sumPaise,
    int grossPaise,
    bool hasNonZero,
    List<DebtSettlement> settlements,
  }) _computeSettleSummary() {
    final balances = <(String, int)>[];
    var sumPaise = 0;
    var grossPaise = 0;
    var hasNonZero = false;
    for (var i = 0; i < _settleRows.length; i++) {
      final row = _settleRows[i];
      final rawName = row.nameCtrl.text.trim();
      final name = rawName.isEmpty ? 'Person ${i + 1}' : rawName;
      final mag = _parseRupeeInput(row.amountCtrl.text) ?? 0;
      if (mag > 0) hasNonZero = true;
      final signed = row.isCreditor ? mag : -mag;
      if (row.isCreditor) grossPaise += mag;
      sumPaise += signed;
      balances.add((name, signed));
    }
    final settlements =
        (sumPaise == 0 && hasNonZero) ? simplifyDebts(balances) : const <DebtSettlement>[];
    return (
      balances: balances,
      sumPaise: sumPaise,
      grossPaise: grossPaise,
      hasNonZero: hasNonZero,
      settlements: settlements,
    );
  }

  void _logSettlement(DebtSettlement s) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final txn = TransactionRecord(
      id: _uuid.v4(),
      amountPaise: s.amountPaise,
      isIncome: false,
      ledgerType: 'transfer',
      merchant: '${s.debtor} → ${s.creditor}',
      category: 'Transfers',
      paymentMethod: 'UPI',
      note: 'Logged from Split & Settle',
      timestampMs: nowMs,
      parseSource: 'manual',
      createdAtMs: nowMs,
    );
    HapticFeedback.mediumImpact();
    ref.read(repositoryProvider).insertTransaction(txn);
    _showSnackBar(
      'Logged settlement: ${s.debtor} paid ${s.creditor} '
      '${formatRupees(s.amountPaise)}',
    );
  }

  void _saveGroupSettlement() {
    final title = _groupTitleCtrl.text.trim().isEmpty
        ? 'Group Settlement'
        : _groupTitleCtrl.text.trim();
    final summary = _computeSettleSummary();
    if (!summary.hasNonZero || summary.sumPaise != 0) {
      _showSnackBar('Net balances must be non-zero and sum to ₹0.');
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
      totalPaise: summary.grossPaise,
      membersJson: jsonEncode(members),
      settlementsJson: jsonEncode(settlements),
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    HapticFeedback.mediumImpact();
    ref.read(repositoryProvider).insertSplitGroup(record);
    _showSnackBar('Saved settlement "$title".');
  }

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final masked = ref.watch(privacyMaskProvider);
    final splitGroups = ref.watch(splitGroupsProvider);
    final recentTxns = ref
        .watch(transactionsListProvider)
        .where((t) => !t.isDeleted && !t.isIncome && t.amountPaise > 0)
        .take(8)
        .toList();

    return Scaffold(
      backgroundColor: colors.bgCanvas,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            KharchaSpacing.s16,
            KharchaSpacing.s12,
            KharchaSpacing.s16,
            112 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            _SplitHeader(
              masked: masked,
              onToggleMask: () =>
                  ref.read(privacyMaskProvider.notifier).toggle(),
            ),
            const SizedBox(height: KharchaSpacing.s16),
            _ModePillSwitch(
              mode: _mode,
              onChanged: (next) {
                HapticFeedback.selectionClick();
                setState(() => _mode = next);
              },
            ),
            const SizedBox(height: KharchaSpacing.s16),
            if (_mode == _SplitMode.splitBill)
              _buildSplitBillCard(context, masked, recentTxns)
            else
              _buildSettleUpCard(context, masked),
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

  Widget _buildSplitBillCard(
    BuildContext context,
    bool masked,
    List<TransactionRecord> recentTxns,
  ) {
    final colors = KharchaColors.of(context);
    final totalPaise = _parseRupeeInput(_quickAmountCtrl.text);
    final hasValidSplit =
        totalPaise != null && totalPaise > 0 && _participants.isNotEmpty;
    final shares = hasValidSplit
        ? splitBillPaisa(totalPaise, _participants.length)
        : const <int>[];
    final showPaise = hasValidSplit && shares.any((s) => s % 100 != 0);
    return Container(
      decoration: _splitCardDecoration(colors),
      padding: const EdgeInsets.all(KharchaSpacing.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildBillTitleField(colors),
          const SizedBox(height: KharchaSpacing.s12),
          _TotalAndStepperRow(
            amountController: _quickAmountCtrl,
            peopleCount: _participants.length,
            onAmountChanged: (_) => setState(() {}),
            onDecrement: () => _setParticipantCount(_participants.length - 1),
            onIncrement: () => _setParticipantCount(_participants.length + 1),
          ),
          const SizedBox(height: KharchaSpacing.s12),
          _PresetCountChips(
            selectedCount: _participants.length,
            onSelect: _setParticipantCount,
          ),
          ..._buildSplitDetailsAndCta(
            masked: masked,
            recentTxns: recentTxns,
            shares: shares,
            hasValidSplit: hasValidSplit,
            showPaise: showPaise,
          ),
        ],
      ),
    );
  }

  List<Widget> _buildSplitDetailsAndCta({
    required bool masked,
    required List<TransactionRecord> recentTxns,
    required List<int> shares,
    required bool hasValidSplit,
    required bool showPaise,
  }) {
    final receivable = hasValidSplit && shares.length > 1
        ? shares.sublist(1).fold<int>(0, (s, v) => s + v)
        : 0;
    return [
      if (recentTxns.isNotEmpty) ...[
        const SizedBox(height: KharchaSpacing.s16),
        _RecentExpensesStrip(
          transactions: recentTxns,
          masked: masked,
          onSelect: _applyRecentExpense,
        ),
      ],
      const SizedBox(height: KharchaSpacing.s16),
      _SharePillsWrap(
        participants: _participants,
        shares: shares,
        hasValidSplit: hasValidSplit,
        showPaise: showPaise,
        masked: masked,
        onRemove: _removeParticipant,
      ),
      const SizedBox(height: KharchaSpacing.s12),
      _FriendAddRow(controller: _participantCtrl, onAdd: _addParticipant),
      if (hasValidSplit && _participants.length > 1) ...[
        const SizedBox(height: KharchaSpacing.s12),
        _ReceivableBanner(
          receivablePaise: receivable,
          perPersonPaise: shares[1],
          othersCount: _participants.length - 1,
          showPaise: showPaise,
          masked: masked,
        ),
      ],
      const SizedBox(height: KharchaSpacing.s16),
      _PrimaryPillButton(label: 'Save split', onTap: _saveQuickSplit),
    ];
  }

  Widget _buildBillTitleField(KharchaColors colors) {
    return TextField(
      controller: _quickTitleCtrl,
      textCapitalization: TextCapitalization.words,
      style: KharchaTypography.titleCard.copyWith(
        color: colors.textPrimary,
        fontWeight: FontWeight.w600,
      ),
      decoration: _splitInputDecoration(colors, hint: 'Bill title'),
    );
  }

  Widget _buildSettleUpCard(BuildContext context, bool masked) {
    final colors = KharchaColors.of(context);
    final summary = _computeSettleSummary();

    return Container(
      decoration: _splitCardDecoration(colors),
      padding: const EdgeInsets.all(KharchaSpacing.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _groupTitleCtrl,
            textCapitalization: TextCapitalization.words,
            style: KharchaTypography.titleCard.copyWith(
              color: colors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
            decoration: _splitInputDecoration(
              colors,
              hint: 'Group title (e.g. Goa Trip)',
            ),
          ),
          const SizedBox(height: KharchaSpacing.s12),
          for (var i = 0; i < _settleRows.length; i++) ...[
            if (i > 0) const SizedBox(height: KharchaSpacing.s8),
            _SettleParticipantRow(
              row: _settleRows[i],
              onToggleSign: () {
                HapticFeedback.selectionClick();
                setState(
                  () => _settleRows[i].isCreditor = !_settleRows[i].isCreditor,
                );
              },
              onChanged: () => setState(() {}),
              onRemove: () => _removeSettlePerson(i),
            ),
          ],
          const SizedBox(height: KharchaSpacing.s12),
          _DashedAddPersonButton(onTap: _addSettlePerson),
          const SizedBox(height: KharchaSpacing.s12),
          _ValidationBanner(
            hasNonZero: summary.hasNonZero,
            sumPaise: summary.sumPaise,
            settlementCount: summary.settlements.length,
            masked: masked,
          ),
          if (summary.settlements.isNotEmpty)
            ..._buildSettlementResults(masked, summary.settlements),
        ],
      ),
    );
  }

  List<Widget> _buildSettlementResults(
    bool masked,
    List<DebtSettlement> settlements,
  ) {
    return [
      const SizedBox(height: KharchaSpacing.s12),
      for (var i = 0; i < settlements.length; i++) ...[
        if (i > 0) const SizedBox(height: KharchaSpacing.s8),
        _SettlementCard(
          settlement: settlements[i],
          masked: masked,
          onLog: () => _logSettlement(settlements[i]),
        ),
      ],
      const SizedBox(height: KharchaSpacing.s16),
      _PrimaryPillButton(
        label: 'Save settlement',
        onTap: _saveGroupSettlement,
      ),
    ];
  }

  BoxDecoration _splitCardDecoration(KharchaColors colors) {
    return BoxDecoration(
      color: colors.surfacePrimary,
      borderRadius: BorderRadius.circular(_cardRadius),
      border: Border.all(color: colors.borderHairline, width: 1),
    );
  }
}

InputDecoration _splitInputDecoration(
  KharchaColors colors, {
  required String hint,
  String? prefixText,
}) {
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: BorderSide(color: colors.borderHairline, width: 1),
  );
  return InputDecoration(
    hintText: hint,
    hintStyle: KharchaTypography.bodyDefault.copyWith(
      color: colors.textTertiary,
    ),
    prefixText: prefixText,
    prefixStyle: KharchaTypography.amountRow.copyWith(
      color: colors.textSecondary,
    ),
    filled: true,
    fillColor: colors.surfaceSubtle,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(
      horizontal: KharchaSpacing.s12,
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

class _SplitHeader extends StatelessWidget {
  final bool masked;
  final VoidCallback onToggleMask;

  const _SplitHeader({required this.masked, required this.onToggleMask});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            'Split & Settle',
            style: KharchaTypography.displayHero.copyWith(
              color: colors.textPrimary,
              fontSize: 28,
            ),
          ),
        ),
        SizedBox(
          width: 48,
          height: 48,
          child: IconButton(
            tooltip: masked ? 'Show amounts' : 'Hide amounts',
            onPressed: onToggleMask,
            icon: Icon(
              masked
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              size: 20,
              color: colors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

class _ModePillSwitch extends StatelessWidget {
  final _SplitMode mode;
  final ValueChanged<_SplitMode> onChanged;

  const _ModePillSwitch({required this.mode, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(KharchaRadius.pill),
        border: Border.all(color: colors.borderHairline, width: 1),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          _ModeSegment(
            label: 'Split Bill',
            selected: mode == _SplitMode.splitBill,
            onTap: () => onChanged(_SplitMode.splitBill),
          ),
          _ModeSegment(
            label: 'Settle Up',
            selected: mode == _SplitMode.settleUp,
            onTap: () => onChanged(_SplitMode.settleUp),
          ),
        ],
      ),
    );
  }
}

class _ModeSegment extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModeSegment({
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
        child: PressableScale(
          onTap: onTap,
          child: AnimatedContainer(
            duration: KharchaMotion.micro,
            curve: KharchaMotion.out,
            constraints: const BoxConstraints(minHeight: 44),
            decoration: BoxDecoration(
              color: selected ? colors.brandPrimary : Colors.transparent,
              borderRadius: BorderRadius.circular(KharchaRadius.pill),
            ),
            alignment: Alignment.center,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: KharchaTypography.titleCard.copyWith(
                color: selected ? colors.brandOnPrimary : colors.textSecondary,
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TotalAndStepperRow extends StatelessWidget {
  final TextEditingController amountController;
  final int peopleCount;
  final ValueChanged<String> onAmountChanged;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;

  const _TotalAndStepperRow({
    required this.amountController,
    required this.peopleCount,
    required this.onAmountChanged,
    required this.onDecrement,
    required this.onIncrement,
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
                'Total (₹)',
                style: KharchaTypography.labelMeta.copyWith(
                  color: colors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: KharchaSpacing.s4),
              TextField(
                controller: amountController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: onAmountChanged,
                style: KharchaTypography.amountRow.copyWith(
                  color: colors.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
                decoration: _splitInputDecoration(
                  colors,
                  hint: '0',
                  prefixText: '₹ ',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: KharchaSpacing.s12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'People',
              style: KharchaTypography.labelMeta.copyWith(
                color: colors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: KharchaSpacing.s4),
            _PeopleStepper(
              count: peopleCount,
              onDecrement: onDecrement,
              onIncrement: onIncrement,
            ),
          ],
        ),
      ],
    );
  }
}

class _PeopleStepper extends StatelessWidget {
  final int count;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;

  const _PeopleStepper({
    required this.count,
    required this.onDecrement,
    required this.onIncrement,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.borderHairline, width: 1),
      ),
      padding: const EdgeInsets.all(2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _StepperButton(
            symbol: '−',
            tooltip: 'Decrease people',
            enabled: count > 1,
            onTap: onDecrement,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: KharchaSpacing.s12),
            child: Text(
              '$count',
              style: KharchaTypography.amountRow.copyWith(
                color: colors.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          _StepperButton(
            symbol: '+',
            tooltip: 'Increase people',
            enabled: true,
            onTap: onIncrement,
          ),
        ],
      ),
    );
  }
}

class _StepperButton extends StatelessWidget {
  final String symbol;
  final String tooltip;
  final bool enabled;
  final VoidCallback onTap;

  const _StepperButton({
    required this.symbol,
    required this.tooltip,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Tooltip(
      message: tooltip,
      child: PressableScale(
        onTap: enabled ? onTap : null,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: colors.surfacePrimary,
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: Text(
            symbol,
            style: KharchaTypography.titleSection.copyWith(
              color: enabled ? colors.textPrimary : colors.textTertiary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _PresetCountChips extends StatelessWidget {
  final int selectedCount;
  final ValueChanged<int> onSelect;

  const _PresetCountChips({
    required this.selectedCount,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    const presets = [2, 3, 4, 5];

    return Row(
      children: [
        for (var i = 0; i < presets.length; i++) ...[
          if (i > 0) const SizedBox(width: KharchaSpacing.s8),
          Expanded(
            child: PressableScale(
              onTap: () => onSelect(presets[i]),
              child: Container(
                constraints: const BoxConstraints(minHeight: 40),
                decoration: BoxDecoration(
                  color: selectedCount == presets[i]
                      ? colors.brandTint
                      : colors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(KharchaRadius.pill),
                  border: Border.all(
                    color: selectedCount == presets[i]
                        ? colors.brandPrimary
                        : colors.borderHairline,
                    width: selectedCount == presets[i] ? 1.5 : 1,
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  '${presets[i]} people',
                  style: KharchaTypography.labelMeta.copyWith(
                    color: selectedCount == presets[i]
                        ? colors.brandPrimary
                        : colors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _RecentExpensesStrip extends StatelessWidget {
  final List<TransactionRecord> transactions;
  final bool masked;
  final ValueChanged<TransactionRecord> onSelect;

  const _RecentExpensesStrip({
    required this.transactions,
    required this.masked,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Pick from recent',
          style: KharchaTypography.labelMeta.copyWith(
            color: colors.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: KharchaSpacing.s8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < transactions.length; i++) ...[
                if (i > 0) const SizedBox(width: KharchaSpacing.s8),
                PressableScale(
                  onTap: () => onSelect(transactions[i]),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: KharchaSpacing.s12,
                      vertical: KharchaSpacing.s8,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(KharchaRadius.pill),
                      border: Border.all(color: colors.borderHairline),
                    ),
                    child: Text(
                      '${transactions[i].merchant} · '
                      '${formatRupees(transactions[i].amountPaise, masked: masked)}',
                      style: KharchaTypography.labelMeta.copyWith(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SharePillsWrap extends StatelessWidget {
  final List<String> participants;
  final List<int> shares;
  final bool hasValidSplit;
  final bool showPaise;
  final bool masked;
  final ValueChanged<int> onRemove;

  const _SharePillsWrap({
    required this.participants,
    required this.shares,
    required this.hasValidSplit,
    required this.showPaise,
    required this.masked,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Wrap(
      spacing: KharchaSpacing.s8,
      runSpacing: KharchaSpacing.s8,
      children: [
        for (var i = 0; i < participants.length; i++)
          _SharePill(
            name: participants[i],
            isFirst: i == 0,
            shareText: hasValidSplit
                ? formatRupees(
                    shares[i],
                    showZeroPaise: showPaise,
                    masked: masked,
                  )
                : null,
            canRemove: participants.length > 1,
            onRemove: () => onRemove(i),
            colors: colors,
          ),
      ],
    );
  }
}

class _SharePill extends StatelessWidget {
  final String name;
  final bool isFirst;
  final String? shareText;
  final bool canRemove;
  final VoidCallback onRemove;
  final KharchaColors colors;

  const _SharePill({
    required this.name,
    required this.isFirst,
    required this.shareText,
    required this.canRemove,
    required this.onRemove,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: KharchaSpacing.s12,
        vertical: KharchaSpacing.s8,
      ),
      decoration: BoxDecoration(
        color: isFirst ? colors.brandTint : colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isFirst ? colors.brandPrimary : colors.borderHairline,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildShareInfo(),
          if (canRemove) ...[
            const SizedBox(width: 6),
            GestureDetector(
              onTap: onRemove,
              child: Tooltip(
                message: 'Remove $name',
                child: Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: colors.textTertiary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildShareInfo() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              name,
              style: KharchaTypography.labelMeta.copyWith(
                color: colors.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              'Share',
              style: KharchaTypography.labelMeta.copyWith(
                color: colors.textTertiary,
                fontSize: 11,
              ),
            ),
          ],
        ),
        if (shareText != null)
          Text(
            shareText!,
            style: KharchaTypography.amountRow.copyWith(
              color: isFirst ? colors.brandPrimary : colors.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
      ],
    );
  }
}

class _FriendAddRow extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback onAdd;

  const _FriendAddRow({required this.controller, required this.onAdd});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            textCapitalization: TextCapitalization.words,
            onSubmitted: (_) => onAdd(),
            style: KharchaTypography.bodyDefault.copyWith(
              color: colors.textPrimary,
            ),
            decoration: _splitInputDecoration(colors, hint: 'Add a friend'),
          ),
        ),
        const SizedBox(width: KharchaSpacing.s8),
        Tooltip(
          message: 'Add participant',
          child: PressableScale(
            onTap: onAdd,
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: colors.brandTint,
                shape: BoxShape.circle,
                border: Border.all(color: colors.borderHairline),
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.add_rounded,
                size: 20,
                color: colors.brandPrimary,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ReceivableBanner extends StatelessWidget {
  final int receivablePaise;
  final int perPersonPaise;
  final int othersCount;
  final bool showPaise;
  final bool masked;

  const _ReceivableBanner({
    required this.receivablePaise,
    required this.perPersonPaise,
    required this.othersCount,
    required this.showPaise,
    required this.masked,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: colors.semanticCredit.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Icon(
            Icons.south_west_rounded,
            size: 20,
            color: colors.semanticCredit,
          ),
          const SizedBox(width: KharchaSpacing.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'You’ll receive ${formatRupees(receivablePaise, masked: masked)}',
                  style: KharchaTypography.bodyDefault.copyWith(
                    color: colors.semanticCredit,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${formatRupees(perPersonPaise, showZeroPaise: showPaise, masked: masked)} '
                  '× $othersCount · settles automatically',
                  style: KharchaTypography.labelMeta.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SettleParticipantRow extends StatelessWidget {
  final _SettleRowState row;
  final VoidCallback onToggleSign;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  const _SettleParticipantRow({
    required this.row,
    required this.onToggleSign,
    required this.onChanged,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final signColor =
        row.isCreditor ? colors.semanticCredit : colors.semanticDebitAlert;
    return Row(
      children: [
        Expanded(
          flex: 3,
          child: TextField(
            controller: row.nameCtrl,
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => onChanged(),
            style: KharchaTypography.bodyDefault.copyWith(
              color: colors.textPrimary,
            ),
            decoration: _splitInputDecoration(colors, hint: 'Name'),
          ),
        ),
        const SizedBox(width: KharchaSpacing.s8),
        _SignToggleChip(
          isCreditor: row.isCreditor,
          signColor: signColor,
          onTap: onToggleSign,
        ),
        const SizedBox(width: KharchaSpacing.s8),
        Expanded(
          flex: 3,
          child: TextField(
            controller: row.amountCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => onChanged(),
            style: KharchaTypography.amountRow.copyWith(
              color: colors.textPrimary,
            ),
            decoration: _splitInputDecoration(
              colors,
              hint: '0',
              prefixText: '₹ ',
            ),
          ),
        ),
        IconButton(
          tooltip: 'Remove person',
          onPressed: onRemove,
          icon: Icon(
            Icons.close_rounded,
            size: 18,
            color: colors.textTertiary,
          ),
        ),
      ],
    );
  }
}

class _SignToggleChip extends StatelessWidget {
  final bool isCreditor;
  final Color signColor;
  final VoidCallback onTap;

  const _SignToggleChip({
    required this.isCreditor,
    required this.signColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: isCreditor ? 'Owed (+)' : 'Owes (−)',
      child: PressableScale(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: signColor.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: signColor.withValues(alpha: 0.45)),
          ),
          alignment: Alignment.center,
          child: Text(
            isCreditor ? '+' : '−',
            style: KharchaTypography.titleSection.copyWith(
              color: signColor,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedAddPersonButton extends StatelessWidget {
  final VoidCallback onTap;

  const _DashedAddPersonButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return PressableScale(
      onTap: onTap,
      child: CustomPaint(
        painter: _DashedBorderPainter(
          color: colors.borderHairline,
          radius: 16,
        ),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          alignment: Alignment.center,
          child: Text(
            '+ Add person',
            style: KharchaTypography.titleCard.copyWith(
              color: colors.brandPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  final Color color;
  final double radius;

  const _DashedBorderPainter({required this.color, required this.radius});

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      const dash = 6.0;
      const gap = 4.0;
      while (distance < metric.length) {
        final next = math.min(distance + dash, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}

class _ValidationBanner extends StatelessWidget {
  final bool hasNonZero;
  final int sumPaise;
  final int settlementCount;
  final bool masked;

  const _ValidationBanner({
    required this.hasNonZero,
    required this.sumPaise,
    required this.settlementCount,
    required this.masked,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    if (!hasNonZero) {
      return Container(
        padding: const EdgeInsets.all(KharchaSpacing.s12),
        decoration: BoxDecoration(
          color: colors.surfaceSubtle,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          'Toggle + (owed) or − (owes) and enter net balances.',
          style: KharchaTypography.labelMeta.copyWith(
            color: colors.textSecondary,
          ),
        ),
      );
    }
    final balanced = sumPaise == 0;
    final tint = balanced ? colors.semanticCredit : colors.semanticWarning;
    final label = balanced
        ? 'Balances sum to ₹0 · $settlementCount '
            'transfer${settlementCount == 1 ? '' : 's'}'
        : 'Balances must sum to ₹0 (off by '
            '${formatRupees(sumPaise.abs(), masked: masked)})';
    return Container(
      padding: const EdgeInsets.all(KharchaSpacing.s12),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(
            balanced
                ? Icons.check_circle_outline_rounded
                : Icons.info_outline_rounded,
            size: 18,
            color: tint,
          ),
          const SizedBox(width: KharchaSpacing.s8),
          Expanded(
            child: Text(
              label,
              style: KharchaTypography.labelMeta.copyWith(
                color: tint,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SettlementCard extends StatelessWidget {
  final DebtSettlement settlement;
  final bool masked;
  final VoidCallback onLog;

  const _SettlementCard({
    required this.settlement,
    required this.masked,
    required this.onLog,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Container(
      padding: const EdgeInsets.all(KharchaSpacing.s12),
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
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
                  '${settlement.debtor} pays ${settlement.creditor}',
                  style: KharchaTypography.titleCard.copyWith(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                RupeeAmountText(
                  paise: settlement.amountPaise,
                  masked: masked,
                  style: KharchaTypography.amountRow.copyWith(
                    color: colors.brandPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: KharchaSpacing.s8),
          PressableScale(
            onTap: onLog,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: KharchaSpacing.s12,
                vertical: KharchaSpacing.s8,
              ),
              decoration: BoxDecoration(
                color: colors.brandPrimary,
                borderRadius: BorderRadius.circular(KharchaRadius.pill),
              ),
              child: Text(
                'Log settlement',
                style: KharchaTypography.labelMeta.copyWith(
                  color: colors.brandOnPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PrimaryPillButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _PrimaryPillButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return PressableScale(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 50),
        decoration: BoxDecoration(
          color: colors.brandPrimary,
          borderRadius: BorderRadius.circular(KharchaRadius.pill),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: KharchaTypography.titleCard.copyWith(
            color: colors.brandOnPrimary,
            fontWeight: FontWeight.w700,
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
    final children = groups.isEmpty
        ? [_buildEmptyTile(colors)]
        : [
            for (final group in groups)
              _buildDismissibleTile(colors, group),
          ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'SAVED SPLITS',
          style: KharchaTypography.bodyDefault.copyWith(
            color: colors.textTertiary,
            fontSize: 13,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
          ),
        ),
        const SizedBox(height: KharchaSpacing.s8),
        GroupedList(children: children),
      ],
    );
  }

  Widget _buildEmptyTile(KharchaColors colors) {
    return Padding(
      padding: const EdgeInsets.all(KharchaSpacing.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'No saved splits yet',
            style: KharchaTypography.titleCard.copyWith(
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Save a split or settlement to keep a receipt',
            style: KharchaTypography.labelMeta.copyWith(
              color: colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDismissibleTile(KharchaColors colors, SplitGroupRecord group) {
    return Dismissible(
      key: ValueKey(group.id),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onDelete(group.id),
      background: Container(
        color: colors.semanticDebitAlert,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: KharchaSpacing.s20),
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
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: KharchaSpacing.s16,
        vertical: KharchaSpacing.s12,
      ),
      child: Row(
        children: [
          _buildBadge(context),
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
                  style: KharchaTypography.labelMeta.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          RupeeAmountText(
            paise: group.totalPaise,
            masked: masked,
            style: KharchaTypography.amountRow.copyWith(
              color: colors.textPrimary,
              fontWeight: FontWeight.w600,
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

  Widget _buildBadge(BuildContext context) {
    final palette = [
      CategoryPalette.transportAndFuel.color(context),
      CategoryPalette.shoppingAndLifestyle.color(context),
      CategoryPalette.groceriesAndEssentials.color(context),
      CategoryPalette.billsAndUtilities.color(context),
    ];
    final tint = palette[group.title.hashCode.abs() % palette.length];
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Text(
        _initialsFor(group.title),
        style: KharchaTypography.titleCard.copyWith(
          color: tint,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  String _initialsFor(String raw) {
    final chars = raw
        .trim()
        .split(' ')
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w.characters.first.toUpperCase())
        .join();
    return chars.isEmpty ? '?' : chars;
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
