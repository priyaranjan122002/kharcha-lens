import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/theme/category_palette.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/theme/passbook.dart';
import 'package:kharcha_lens/app/utils/currency_formatter.dart';
import 'package:kharcha_lens/app/widgets/rupee_amount_text.dart';
import 'package:kharcha_lens/app/widgets/transaction_detail_sheet.dart';
import 'package:kharcha_lens/app/widgets/transaction_row.dart';

enum _LedgerFilter {
  all,
  debits,
  credits,
  needsReview,
  upi,
  card,
}

/// Full-featured searchable, filterable, flat passbook ledger.
class LedgerScreen extends ConsumerStatefulWidget {
  final bool initialNeedsReviewOnly;
  final String? initialCategory;

  const LedgerScreen({
    super.key,
    this.initialNeedsReviewOnly = false,
    this.initialCategory,
  });

  @override
  ConsumerState<LedgerScreen> createState() => _LedgerScreenState();
}

class _LedgerScreenState extends ConsumerState<LedgerScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  late _LedgerFilter _activeFilter;
  String? _selectedCategory;

  static const List<String> _monthAbbr = [
    'JAN',
    'FEB',
    'MAR',
    'APR',
    'MAY',
    'JUN',
    'JUL',
    'AUG',
    'SEP',
    'OCT',
    'NOV',
    'DEC',
  ];

  static const List<String> _monthNames = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  @override
  void initState() {
    super.initState();
    _activeFilter = widget.initialNeedsReviewOnly
        ? _LedgerFilter.needsReview
        : _LedgerFilter.all;
    _selectedCategory = _normalizeInitialCategory(widget.initialCategory);
  }

  @override
  void didUpdateWidget(covariant LedgerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialNeedsReviewOnly != oldWidget.initialNeedsReviewOnly) {
      _activeFilter = widget.initialNeedsReviewOnly
          ? _LedgerFilter.needsReview
          : _LedgerFilter.all;
    }
    if (widget.initialCategory != oldWidget.initialCategory) {
      _selectedCategory = _normalizeInitialCategory(widget.initialCategory);
    }
  }

  String? _normalizeInitialCategory(String? category) {
    if (category == null || category.trim().isEmpty) return null;
    return category.trim();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool get _hasActiveFilters =>
      _searchQuery.trim().isNotEmpty ||
      _activeFilter != _LedgerFilter.all ||
      _selectedCategory != null;

  void _clearAllFilters() {
    HapticFeedback.selectionClick();
    setState(() {
      _searchController.clear();
      _searchQuery = '';
      _activeFilter = _LedgerFilter.all;
      _selectedCategory = null;
    });
  }

  void _selectFilter(_LedgerFilter filter) {
    HapticFeedback.selectionClick();
    setState(() {
      if (filter == _LedgerFilter.all) {
        _activeFilter = _LedgerFilter.all;
        _selectedCategory = null;
      } else {
        _activeFilter =
            _activeFilter == filter ? _LedgerFilter.all : filter;
      }
    });
  }

  List<TransactionRecord> _applyFilters(List<TransactionRecord> input) {
    final query = _searchQuery.trim().toLowerCase();
    final numericQuery = query.replaceAll('₹', '').replaceAll(',', '').trim();

    return input.where((tx) {
      // Chip filter
      switch (_activeFilter) {
        case _LedgerFilter.all:
          break;
        case _LedgerFilter.debits:
          if (tx.isIncome) return false;
        case _LedgerFilter.credits:
          if (!tx.isIncome) return false;
        case _LedgerFilter.needsReview:
          if (!tx.needsReview) return false;
        case _LedgerFilter.upi:
          if (!tx.paymentMethod.toUpperCase().contains('UPI')) return false;
        case _LedgerFilter.card:
          final pm = tx.paymentMethod.toUpperCase();
          if (!pm.contains('CARD')) return false;
      }

      // Category filter
      if (_selectedCategory != null) {
        final target = CategoryPalette.of(_selectedCategory).name;
        final current = CategoryPalette.of(tx.category).name;
        if (current != target &&
            tx.category.trim().toLowerCase() !=
                _selectedCategory!.trim().toLowerCase()) {
          return false;
        }
      }

      // Search query filter
      if (query.isNotEmpty) {
        final merchantMatch = tx.merchant.toLowerCase().contains(query);
        final rawMerchantMatch =
            tx.rawMerchant?.toLowerCase().contains(query) ?? false;
        final categoryMatch = tx.category.toLowerCase().contains(query);
        final upiRefMatch = tx.upiRef?.toLowerCase().contains(query) ?? false;

        var amountMatch = false;
        if (numericQuery.isNotEmpty) {
          final rupeesWhole = (tx.amountPaise ~/ 100).toString();
          final rupeesExact = (tx.amountPaise / 100).toStringAsFixed(2);
          final formatted = formatRupees(tx.amountPaise)
              .replaceAll('₹', '')
              .replaceAll(',', '')
              .toLowerCase();
          amountMatch = rupeesWhole.contains(numericQuery) ||
              rupeesExact.contains(numericQuery) ||
              formatted.contains(numericQuery);
        }

        if (!merchantMatch &&
            !rawMerchantMatch &&
            !categoryMatch &&
            !upiRefMatch &&
            !amountMatch) {
          return false;
        }
      }

      return true;
    }).toList();
  }

  /// Groups the filtered ledger by day (newest first) for day cards:
  /// header label + day total, and a single `EARLIER` tear before the
  /// first group that predates this month.
  List<_LedgerGroup> _buildLedgerGroups(
    List<TransactionRecord> transactions,
  ) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));

    final byDay = <DateTime, List<TransactionRecord>>{};
    for (final tx in transactions) {
      final dt = DateTime.fromMillisecondsSinceEpoch(tx.timestampMs);
      final day = DateTime(dt.year, dt.month, dt.day);
      byDay.putIfAbsent(day, () => []).add(tx);
    }

    final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
    var tearPlaced = false;
    return days.map((day) {
      final txs = byDay[day]!;
      final label =
          day == today
              ? 'TODAY'
              : day == yesterday
              ? 'YESTERDAY'
              : '${day.day} ${_monthAbbr[day.month - 1]}'.toUpperCase();
      final total = txs
          .where((t) => !t.isIncome && t.ledgerType != 'transfer')
          .fold<int>(0, (sum, t) => sum + t.amountPaise);
      final isOlder =
          day.year < now.year || (day.year == now.year && day.month < now.month);
      var tearBefore = false;
      if (!tearPlaced && isOlder) {
        tearBefore = true;
        tearPlaced = true;
      }
      return _LedgerGroup(
        label: label,
        totalPaise: total,
        transactions: txs,
        tearBefore: tearBefore,
      );
    }).toList();
  }

  Future<void> _openCategoryPicker() async {
    HapticFeedback.selectionClick();
    final colors = KharchaColors.of(context);

    final picked = await showModalBottomSheet<String?>(
      context: context,
      backgroundColor: colors.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(KharchaRadius.bottomSheet),
        ),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              KharchaSpacing.s20,
              KharchaSpacing.s8,
              KharchaSpacing.s20,
              KharchaSpacing.s20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Category',
                      style: KharchaTypography.displaySerif.copyWith(
                        color: colors.textPrimary,
                        fontSize: 26,
                      ),
                    ),
                    if (_selectedCategory != null)
                      TextButton(
                        onPressed: () => Navigator.of(sheetContext).pop(''),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        child: Text(
                          'Reset',
                          style: KharchaTypography.labelCaps.copyWith(
                            color: colors.brandPrimary,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: KharchaSpacing.s12),
                Flexible(
                  child: SingleChildScrollView(
                    child: Wrap(
                      spacing: KharchaSpacing.s8,
                      runSpacing: KharchaSpacing.s8,
                      children: CategoryPalette.all.map((meta) {
                        final isSelected = _selectedCategory != null &&
                            CategoryPalette.of(_selectedCategory).name ==
                                meta.name;

                        return InkWell(
                          borderRadius:
                              BorderRadius.circular(KharchaRadius.button),
                          onTap: () {
                            HapticFeedback.selectionClick();
                            Navigator.of(sheetContext).pop(
                              isSelected ? '' : meta.name,
                            );
                          },
                          child: Container(
                            height: 48,
                            padding: const EdgeInsets.symmetric(
                              horizontal: KharchaSpacing.s12,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? colors.brandTint
                                  : Colors.transparent,
                              borderRadius:
                                  BorderRadius.circular(KharchaRadius.button),
                              border: Border.all(
                                color: isSelected
                                    ? colors.brandPrimary
                                    : colors.borderHairline,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  meta.icon,
                                  size: 15,
                                  color: isSelected
                                      ? colors.brandPrimary
                                      : colors.textTertiary,
                                ),
                                const SizedBox(width: KharchaSpacing.s8),
                                Text(
                                  meta.name,
                                  style: KharchaTypography.labelMeta.copyWith(
                                    color: isSelected
                                        ? colors.brandPrimary
                                        : colors.textPrimary,
                                    fontWeight: isSelected
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (picked == null || !mounted) return;
    setState(() {
      _selectedCategory = picked.isEmpty ? null : picked;
    });
  }

  void _handleDelete(TransactionRecord tx) {
    HapticFeedback.mediumImpact();
    final repo = ref.read(repositoryProvider);
    repo.softDeleteTransaction(tx.id);

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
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
    final allTransactions = ref.watch(transactionsListProvider);
    final masked = ref.watch(privacyMaskProvider);
    final period = ref.watch(selectedPeriodProvider);

    final filtered = _applyFilters(allTransactions)
      ..sort((a, b) => b.timestampMs.compareTo(a.timestampMs));
    final groups = _buildLedgerGroups(filtered);
    // Day-group totals are computed in _buildLedgerGroups.

    return Scaffold(
      backgroundColor: colors.bgCanvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                KharchaSpacing.s16,
                KharchaSpacing.s12,
                KharchaSpacing.s16,
                KharchaSpacing.s8,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Ledger',
                      style: KharchaTypography.displaySerif.copyWith(
                        color: colors.textPrimary,
                        fontSize: 28,
                      ),
                    ),
                  ),
                  Semantics(
                    button: true,
                    label: 'Select period, ${_monthNames[period.month - 1]}',
                    child: Material(
                      color: colors.surfacePrimary,
                      borderRadius: BorderRadius.circular(999),
                      child: InkWell(
                        onTap: _showPeriodPicker,
                        customBorder: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: KharchaSpacing.s12,
                              vertical: KharchaSpacing.s8,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: colors.borderHairline),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _monthNames[period.month - 1],
                                  style: KharchaTypography.bodyDefault.copyWith(
                                    color: colors.textPrimary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(width: KharchaSpacing.s4),
                                Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 18,
                                  color: colors.textTertiary,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                KharchaSpacing.s16,
                KharchaSpacing.s4,
                KharchaSpacing.s8,
                KharchaSpacing.s8,
              ),
              child: Row(
                children: [
                  Expanded(child: _buildSearchField(colors)),
                  const SizedBox(width: KharchaSpacing.s4),
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: IconButton(
                      tooltip: masked ? 'Show amounts' : 'Hide amounts',
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        ref.read(privacyMaskProvider.notifier).toggle();
                      },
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
              ),
            ),
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: KharchaSpacing.s16,
                ),
                children: [
                  _lane(
                    label: 'All',
                    color: colors.brandPrimary,
                    selected: _activeFilter == _LedgerFilter.all &&
                        _selectedCategory == null,
                    onTap: () => _selectFilter(_LedgerFilter.all),
                  ),
                  _lane(
                    label: 'Income',
                    color: colors.semanticCredit,
                    selected: _activeFilter == _LedgerFilter.credits,
                    onTap: () => _selectFilter(_LedgerFilter.credits),
                  ),
                  _lane(
                    label: 'Expenses',
                    color: colors.semanticDebitAlert,
                    selected: _activeFilter == _LedgerFilter.debits,
                    onTap: () => _selectFilter(_LedgerFilter.debits),
                  ),
                  _lane(
                    label: 'UPI',
                    color: colors.brandPrimary,
                    selected: _activeFilter == _LedgerFilter.upi,
                    onTap: () => _selectFilter(_LedgerFilter.upi),
                  ),
                  _lane(
                    label: 'Card',
                    color: colors.textTertiary,
                    selected: _activeFilter == _LedgerFilter.card,
                    onTap: () => _selectFilter(_LedgerFilter.card),
                  ),
                  _lane(
                    label: _selectedCategory ?? 'Category',
                    color: colors.accentMargin,
                    selected: _selectedCategory != null,
                    onTap: _openCategoryPicker,
                  ),
                  if (_hasActiveFilters) ...[
                    const SizedBox(width: KharchaSpacing.s4),
                    SizedBox(
                      height: 48,
                      child: TextButton(
                        onPressed: _clearAllFilters,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: KharchaSpacing.s8,
                          ),
                        ),
                        child: Text(
                          'CLEAR',
                          style: KharchaTypography.labelCaps
                              .copyWith(color: colors.brandPrimary),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: groups.isEmpty
                  ? _EmptyLedgerState(
                      hasActiveFilters: _hasActiveFilters,
                      onClearFilters: _clearAllFilters,
                    )
                  : CustomScrollView(
                      slivers: [
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: KharchaSpacing.s16,
                          ),
                          sliver: SliverList.builder(
                            itemCount: groups.length,
                            itemBuilder: (context, index) {
                              final group = groups[index];
                              return _LedgerDayGroup(
                                group: group,
                                masked: masked,
                                onDismissed: _handleDelete,
                                onTap:
                                    (tx) => TransactionDetailSheet.show(
                                      context,
                                      tx,
                                    ),
                              );
                            },
                          ),
                        ),
                        SliverToBoxAdapter(
                          child: SizedBox(
                            height: 112 + MediaQuery.paddingOf(context).bottom,
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchField(KharchaColors colors) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Container(
        decoration: BoxDecoration(
          color: colors.surfacePrimary,
          borderRadius: BorderRadius.circular(KharchaRadius.button),
          border: Border.all(color: colors.borderHairline, width: 1),
        ),
        child: TextField(
        controller: _searchController,
        onChanged: (value) => setState(() => _searchQuery = value),
        style: KharchaTypography.bodyDefault.copyWith(color: colors.textPrimary),
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          isDense: true,
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
          hintText: 'Search transactions',
          hintStyle: KharchaTypography.bodyDefault.copyWith(
            color: colors.textTertiary,
          ),
          prefixIcon: Icon(
            Icons.search_rounded,
            size: 18,
            color: colors.textTertiary,
          ),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  tooltip: 'Clear search',
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                  icon: Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: colors.textSecondary,
                  ),
                )
              : null,
        ),
        ),
      ),
    );
  }

  Widget _lane({
    required String label,
    required Color color,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final colors = KharchaColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(right: KharchaSpacing.s8),
      child: Center(
        child: Material(
          color: selected ? colors.brandPrimary : colors.surfacePrimary,
          borderRadius: BorderRadius.circular(999),
          child: InkWell(
            onTap: onTap,
            customBorder: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(999),
            ),
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color:
                      selected ? Colors.transparent : colors.borderHairline,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: KharchaTypography.titleCard.copyWith(
                      color:
                          selected
                              ? colors.brandOnPrimary
                              : colors.textSecondary,
                      fontSize: 13,
                      fontWeight:
                          selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showPeriodPicker() {
    final colors = KharchaColors.of(context);
    final period = ref.read(selectedPeriodProvider);
    final now = DateTime.now();
    final options = List.generate(6, (i) {
      final dt = DateTime(now.year, now.month - i, 1);
      return (year: dt.year, month: dt.month);
    });
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(KharchaRadius.bottomSheet),
        ),
      ),
      builder:
          (ctx) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: KharchaSpacing.s20,
                vertical: KharchaSpacing.s16,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'PERIOD',
                    style: KharchaTypography.labelCaps.copyWith(
                      color: colors.textTertiary,
                    ),
                  ),
                  const SizedBox(height: KharchaSpacing.s4),
                  Text(
                    'Select period',
                    style: KharchaTypography.displaySerif.copyWith(
                      color: colors.textPrimary,
                      fontSize: 26,
                    ),
                  ),
                  const SizedBox(height: KharchaSpacing.s8),
                  for (final opt in options)
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${_monthNames[opt.month - 1]} ${opt.year}',
                          style: KharchaTypography.titleCard.copyWith(
                            color: colors.textPrimary,
                          ),
                        ),
                        trailing:
                            (opt.year == period.year &&
                                    opt.month == period.month)
                                ? Icon(
                                  Icons.check_rounded,
                                  color: colors.brandPrimary,
                                )
                                : null,
                        onTap: () {
                          ref
                              .read(selectedPeriodProvider.notifier)
                              .setPeriod(opt.year, opt.month);
                          Navigator.of(ctx).pop();
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
    );
  }

  // Payment-rail strings are not shown in the modern row design
  // (category only), so _buildPaymentRail was removed with the day cards.
}

class _LedgerGroup {
  final String label;
  final int totalPaise;
  final List<TransactionRecord> transactions;
  final bool tearBefore;

  const _LedgerGroup({
    required this.label,
    required this.totalPaise,
    required this.transactions,
    required this.tearBefore,
  });
}

/// One day of the ledger: header (label + day total) over a white card
/// of transaction rows. Swipe-to-delete per row is preserved.
class _LedgerDayGroup extends StatelessWidget {
  final _LedgerGroup group;
  final bool masked;
  final ValueChanged<TransactionRecord> onDismissed;
  final ValueChanged<TransactionRecord> onTap;

  const _LedgerDayGroup({
    required this.group,
    required this.masked,
    required this.onDismissed,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (group.tearBefore) const PassbookTear(label: 'EARLIER'),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            2,
            KharchaSpacing.s8,
            2,
            KharchaSpacing.s8,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  group.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KharchaTypography.labelCaps.copyWith(
                    color: colors.textTertiary,
                  ),
                ),
              ),
              const SizedBox(width: KharchaSpacing.s8),
              RupeeAmountText(
                paise: group.totalPaise,
                masked: masked,
                style: KharchaTypography.amountRow.copyWith(
                  color: colors.textSecondary,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
        Container(
          decoration: KharchaTheme.cardDecoration(context),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < group.transactions.length; i++) _row(i),
            ],
          ),
        ),
        const SizedBox(height: KharchaSpacing.s16),
      ],
    );
  }

  Widget _row(int index) {
    final tx = group.transactions[index];
    return Builder(
      builder: (context) {
        final colors = KharchaColors.of(context);
        return Dismissible(
          key: ValueKey(tx.id),
          direction: DismissDirection.endToStart,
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
          onDismissed: (_) => onDismissed(tx),
          child: TransactionRow(
            merchant: tx.merchant,
            category: tx.category,
            paymentRail: null,
            iconCircle: true,
            amountPaise: tx.amountPaise,
            isIncome: tx.isIncome,
            needsReview: tx.needsReview,
            masked: masked,
            showDivider: index != group.transactions.length - 1,
            onTap: () => onTap(tx),
          ),
        );
      },
    );
  }
}

class _EmptyLedgerState extends StatelessWidget {
  final bool hasActiveFilters;
  final VoidCallback onClearFilters;

  const _EmptyLedgerState({
    required this.hasActiveFilters,
    required this.onClearFilters,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(KharchaSpacing.s32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              hasActiveFilters ? 'No line matches.' : 'This page is blank.',
              textAlign: TextAlign.center,
              style: KharchaTypography.displaySerif.copyWith(
                color: colors.textPrimary,
                fontSize: 28,
              ),
            ),
            const SizedBox(height: KharchaSpacing.s8),
            Text(
              hasActiveFilters
                  ? 'LOOSEN A FILTER OR SEARCH AGAIN'
                  : 'ENTRIES APPEAR HERE AS YOU SPEND',
              textAlign: TextAlign.center,
              style: KharchaTypography.labelCaps.copyWith(
                color: colors.textTertiary,
              ),
            ),
            if (hasActiveFilters) ...[
              const SizedBox(height: KharchaSpacing.s16),
              TextButton(
                onPressed: onClearFilters,
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                ),
                child: Text(
                  'CLEAR FILTERS',
                  style: KharchaTypography.labelCaps.copyWith(
                    color: colors.brandPrimary,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
