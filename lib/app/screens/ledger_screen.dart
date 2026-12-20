import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/theme/category_palette.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/utils/currency_formatter.dart';
import 'package:kharcha_lens/app/widgets/grouped_list.dart';
import 'package:kharcha_lens/app/widgets/quick_add_sheet.dart';
import 'package:kharcha_lens/app/widgets/rupee_amount_text.dart';
import 'package:kharcha_lens/app/widgets/transaction_detail_sheet.dart';
import 'package:kharcha_lens/app/widgets/transaction_row.dart';

enum _LedgerFilter { all, debits, income, transfers, review, unsorted }

enum _LedgerSort { newest, oldest, amountDesc, amountAsc, nameAsc }

/// Searchable, filterable, multi-selectable transaction ledger.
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
  _LedgerSort _sort = _LedgerSort.newest;
  String? _selectedCategory;
  final Set<String> _selectedIds = {};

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
        ? _LedgerFilter.review
        : _LedgerFilter.all;
    _selectedCategory = _normalizeCategory(widget.initialCategory);
  }

  @override
  void didUpdateWidget(covariant LedgerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialNeedsReviewOnly != oldWidget.initialNeedsReviewOnly) {
      _activeFilter = widget.initialNeedsReviewOnly
          ? _LedgerFilter.review
          : _LedgerFilter.all;
    }
    if (widget.initialCategory != oldWidget.initialCategory) {
      _selectedCategory = _normalizeCategory(widget.initialCategory);
    }
  }

  String? _normalizeCategory(String? category) {
    if (category == null || category.trim().isEmpty) return null;
    return category.trim();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool get _isSelecting => _selectedIds.isNotEmpty;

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
        _activeFilter = _activeFilter == filter ? _LedgerFilter.all : filter;
      }
    });
  }

  void _toggleSelection(String id) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  void _clearSelection() {
    HapticFeedback.selectionClick();
    setState(() => _selectedIds.clear());
  }

  List<TransactionRecord> _applyFilters(List<TransactionRecord> input) {
    final query = _searchQuery.trim().toLowerCase();
    return input.where((tx) {
      if (!_matchesFilterChip(tx)) return false;
      if (!_matchesCategory(tx)) return false;
      if (query.isNotEmpty && !_matchesSearch(tx, query)) return false;
      return true;
    }).toList();
  }

  bool _matchesFilterChip(TransactionRecord tx) {
    return switch (_activeFilter) {
      _LedgerFilter.all => true,
      _LedgerFilter.debits => !tx.isIncome && tx.ledgerType != 'transfer',
      _LedgerFilter.income => tx.isIncome,
      _LedgerFilter.transfers =>
        tx.ledgerType == 'transfer' ||
            CategoryPalette.of(tx.category).name ==
                CategoryPalette.transfer.name,
      _LedgerFilter.review => tx.needsReview,
      _LedgerFilter.unsorted =>
        tx.category.trim().isEmpty ||
            CategoryPalette.of(tx.category).name ==
                CategoryPalette.uncategorized.name,
    };
  }

  bool _matchesCategory(TransactionRecord tx) {
    if (_selectedCategory == null) return true;
    final target = CategoryPalette.of(_selectedCategory).name;
    final current = CategoryPalette.of(tx.category).name;
    return current == target ||
        tx.category.trim().toLowerCase() ==
            _selectedCategory!.trim().toLowerCase();
  }

  bool _matchesSearch(TransactionRecord tx, String query) {
    if (tx.merchant.toLowerCase().contains(query)) return true;
    if (tx.rawMerchant?.toLowerCase().contains(query) ?? false) return true;
    if (tx.category.toLowerCase().contains(query)) return true;
    if (tx.upiRef?.toLowerCase().contains(query) ?? false) return true;

    final numericQuery = query.replaceAll('₹', '').replaceAll(',', '').trim();
    if (numericQuery.isEmpty) return false;
    final rupeesWhole = (tx.amountPaise ~/ 100).toString();
    final rupeesExact = (tx.amountPaise / 100).toStringAsFixed(2);
    final formatted = formatRupees(tx.amountPaise)
        .replaceAll('₹', '')
        .replaceAll(',', '')
        .toLowerCase();
    return rupeesWhole.contains(numericQuery) ||
        rupeesExact.contains(numericQuery) ||
        formatted.contains(numericQuery);
  }

  List<TransactionRecord> _applySort(List<TransactionRecord> items) {
    final sorted = List<TransactionRecord>.from(items);
    sorted.sort((a, b) => switch (_sort) {
          _LedgerSort.newest => b.timestampMs.compareTo(a.timestampMs),
          _LedgerSort.oldest => a.timestampMs.compareTo(b.timestampMs),
          _LedgerSort.amountDesc => b.amountPaise.compareTo(a.amountPaise),
          _LedgerSort.amountAsc => a.amountPaise.compareTo(b.amountPaise),
          _LedgerSort.nameAsc =>
            a.merchant.toLowerCase().compareTo(b.merchant.toLowerCase()),
        });
    return sorted;
  }

  List<_LedgerGroup> _buildLedgerGroups(List<TransactionRecord> sorted) {
    if (sorted.isEmpty) return const [];
    if (_sort != _LedgerSort.newest && _sort != _LedgerSort.oldest) {
      final total = _sumExpenses(sorted);
      return [
        _LedgerGroup(
          label: _sortLabel(_sort).toUpperCase(),
          totalPaise: total,
          transactions: sorted,
        ),
      ];
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final byDay = <DateTime, List<TransactionRecord>>{};

    for (final tx in sorted) {
      final dt = DateTime.fromMillisecondsSinceEpoch(tx.timestampMs);
      final day = DateTime(dt.year, dt.month, dt.day);
      byDay.putIfAbsent(day, () => []).add(tx);
    }

    final days = byDay.keys.toList()
      ..sort((a, b) => _sort == _LedgerSort.newest
          ? b.compareTo(a)
          : a.compareTo(b));

    return days.map((day) {
      final txs = byDay[day]!;
      return _LedgerGroup(
        label: _formatDayLabel(day, today, yesterday),
        totalPaise: _sumExpenses(txs),
        transactions: txs,
      );
    }).toList();
  }

  String _formatDayLabel(DateTime day, DateTime today, DateTime yesterday) {
    if (day == today) return 'TODAY';
    if (day == yesterday) return 'YESTERDAY';
    return '${day.day} ${_monthAbbr[day.month - 1]}'.toUpperCase();
  }

  int _sumExpenses(List<TransactionRecord> txs) {
    return txs
        .where((t) => !t.isIncome && t.ledgerType != 'transfer')
        .fold<int>(0, (sum, t) => sum + t.amountPaise);
  }

  int _sumIncome(List<TransactionRecord> txs) {
    return txs
        .where((t) => t.isIncome)
        .fold<int>(0, (sum, t) => sum + t.amountPaise);
  }

  String _sortLabel(_LedgerSort sort) => switch (sort) {
        _LedgerSort.newest => 'Newest',
        _LedgerSort.oldest => 'Oldest',
        _LedgerSort.amountDesc => 'Amount ↓',
        _LedgerSort.amountAsc => 'Amount ↑',
        _LedgerSort.nameAsc => 'Name A–Z',
      };

  Future<void> _openSortDialog() async {
    HapticFeedback.selectionClick();
    final picked = await showDialog<_LedgerSort>(
      context: context,
      builder: (ctx) => _SortModalDialog(
        current: _sort,
        labelFor: _sortLabel,
      ),
    );
    if (picked != null && mounted) {
      setState(() => _sort = picked);
    }
  }

  void _handleDelete(TransactionRecord tx) {
    _deleteMany([tx]);
  }

  void _handleBatchDelete(List<TransactionRecord> allTransactions) {
    final toDelete =
        allTransactions.where((t) => _selectedIds.contains(t.id)).toList();
    if (toDelete.isEmpty) return;
    _clearSelection();
    _deleteMany(toDelete);
  }

  void _deleteMany(List<TransactionRecord> items) {
    HapticFeedback.mediumImpact();
    final repo = ref.read(repositoryProvider);
    final ids = items.map((e) => e.id).toList();
    for (final id in ids) {
      repo.softDeleteTransaction(id);
    }

    final message = items.length == 1
        ? 'Deleted ${items.first.merchant}'
        : 'Deleted ${items.length} transactions';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () {
              for (final id in ids) {
                repo.restoreTransaction(id);
              }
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
    final filtered = _applySort(_applyFilters(allTransactions));
    final groups = _buildLedgerGroups(filtered);

    return Scaffold(
      backgroundColor: colors.bgCanvas,
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            _buildMainColumn(allTransactions, filtered, groups, masked, period),
            if (_isSelecting)
              Positioned(
                left: KharchaSpacing.s16,
                right: KharchaSpacing.s16,
                bottom: 92 + MediaQuery.paddingOf(context).bottom,
                child: _BatchActionBar(
                  selectedCount: _selectedIds.length,
                  onDelete: () => _handleBatchDelete(allTransactions),
                  onCancel: _clearSelection,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildMainColumn(
    List<TransactionRecord> allTransactions,
    List<TransactionRecord> filtered,
    List<_LedgerGroup> groups,
    bool masked,
    ({int year, int month}) period,
  ) {
    return Column(
      children: [
        _LedgerHeader(
          periodLabel: _monthNames[period.month - 1],
          onPeriodTap: _showPeriodPicker,
        ),
        _SearchAndMaskBar(
          controller: _searchController,
          searchQuery: _searchQuery,
          masked: masked,
          onChanged: (v) => setState(() => _searchQuery = v),
          onClearSearch: () {
            _searchController.clear();
            setState(() => _searchQuery = '');
          },
          onToggleMask: () {
            HapticFeedback.selectionClick();
            ref.read(privacyMaskProvider.notifier).toggle();
          },
        ),
        _FilterChipsRow(
          activeFilter: _activeFilter,
          selectedCategory: _selectedCategory,
          onSelectFilter: _selectFilter,
          onClearCategory: () => setState(() => _selectedCategory = null),
        ),
        _LedgerMetaToolbar(
          count: filtered.length,
          spentPaise: _sumExpenses(filtered),
          incomePaise: _sumIncome(filtered),
          masked: masked,
          sortLabel: _sortLabel(_sort),
          onSortTap: _openSortDialog,
        ),
        Expanded(child: _buildListContent(groups, masked)),
      ],
    );
  }

  Widget _buildListContent(List<_LedgerGroup> groups, bool masked) {
    if (groups.isEmpty) {
      return _EmptyLedgerState(
        hasActiveFilters: _hasActiveFilters,
        onClearFilters: _clearAllFilters,
        onQuickAdd: () => QuickAddSheet.show(context),
      );
    }

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: KharchaSpacing.s16),
          sliver: SliverList.builder(
            itemCount: groups.length,
            itemBuilder: (context, index) => _LedgerDayGroup(
              group: groups[index],
              masked: masked,
              isSelecting: _isSelecting,
              selectedIds: _selectedIds,
              onDismissed: _handleDelete,
              onTap: (tx) => _isSelecting
                  ? _toggleSelection(tx.id)
                  : TransactionDetailSheet.show(context, tx),
              onLongPress: (tx) => _toggleSelection(tx.id),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(height: 120 + MediaQuery.paddingOf(context).bottom),
        ),
      ],
    );
  }

  void _showPeriodPicker() {
    final period = ref.read(selectedPeriodProvider);
    final now = DateTime.now();
    final options = List.generate(6, (i) {
      final dt = DateTime(now.year, now.month - i, 1);
      return (year: dt.year, month: dt.month);
    });
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: KharchaColors.of(context).surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(KharchaRadius.bottomSheet),
        ),
      ),
      builder: (ctx) => _PeriodPickerSheet(
        options: options,
        monthNames: _monthNames,
        currentYear: period.year,
        currentMonth: period.month,
        onSelect: (y, m) {
          ref.read(selectedPeriodProvider.notifier).setPeriod(y, m);
          Navigator.of(ctx).pop();
        },
      ),
    );
  }
}

class _LedgerHeader extends StatelessWidget {
  final String periodLabel;
  final VoidCallback onPeriodTap;

  const _LedgerHeader({
    required this.periodLabel,
    required this.onPeriodTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Padding(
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
          _buildPeriodChip(colors),
        ],
      ),
    );
  }

  Widget _buildPeriodChip(KharchaColors colors) {
    return Semantics(
      button: true,
      label: 'Select period, $periodLabel',
      child: Material(
        color: colors.surfacePrimary,
        borderRadius: BorderRadius.circular(KharchaRadius.pill),
        child: InkWell(
          onTap: onPeriodTap,
          customBorder: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(KharchaRadius.pill),
          ),
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(
              horizontal: KharchaSpacing.s12,
              vertical: KharchaSpacing.s8,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(KharchaRadius.pill),
              border: Border.all(color: colors.borderHairline),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  periodLabel,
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
    );
  }
}

class _SearchAndMaskBar extends StatelessWidget {
  final TextEditingController controller;
  final String searchQuery;
  final bool masked;
  final ValueChanged<String> onChanged;
  final VoidCallback onClearSearch;
  final VoidCallback onToggleMask;

  const _SearchAndMaskBar({
    required this.controller,
    required this.searchQuery,
    required this.masked,
    required this.onChanged,
    required this.onClearSearch,
    required this.onToggleMask,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        KharchaSpacing.s16,
        KharchaSpacing.s4,
        KharchaSpacing.s8,
        KharchaSpacing.s8,
      ),
      child: Row(
        children: [
          Expanded(child: _buildSearchBox(colors)),
          const SizedBox(width: KharchaSpacing.s4),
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
      ),
    );
  }

  Widget _buildSearchBox(KharchaColors colors) {
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      decoration: BoxDecoration(
        color: colors.surfacePrimary,
        borderRadius: BorderRadius.circular(KharchaRadius.pill),
        border: Border.all(color: colors.borderHairline, width: 1),
      ),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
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
          suffixIcon: searchQuery.isNotEmpty
              ? IconButton(
                  tooltip: 'Clear search',
                  onPressed: onClearSearch,
                  icon: Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: colors.textSecondary,
                  ),
                )
              : null,
        ),
      ),
    );
  }
}

class _FilterChipsRow extends StatelessWidget {
  final _LedgerFilter activeFilter;
  final String? selectedCategory;
  final ValueChanged<_LedgerFilter> onSelectFilter;
  final VoidCallback onClearCategory;

  const _FilterChipsRow({
    required this.activeFilter,
    required this.selectedCategory,
    required this.onSelectFilter,
    required this.onClearCategory,
  });

  static const List<({_LedgerFilter filter, String label})> _chips = [
    (filter: _LedgerFilter.all, label: 'All'),
    (filter: _LedgerFilter.debits, label: 'Debits'),
    (filter: _LedgerFilter.income, label: 'Income'),
    (filter: _LedgerFilter.transfers, label: 'Transfers'),
    (filter: _LedgerFilter.review, label: 'Review'),
    (filter: _LedgerFilter.unsorted, label: 'Unsorted'),
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: KharchaSpacing.s16),
        children: [
          for (final item in _chips)
            _FilterPill(
              label: item.label,
              selected: item.filter == _LedgerFilter.all
                  ? activeFilter == _LedgerFilter.all &&
                      selectedCategory == null
                  : activeFilter == item.filter,
              onTap: () => onSelectFilter(item.filter),
            ),
          if (selectedCategory != null)
            _FilterPill(
              label: '$selectedCategory ×',
              selected: true,
              onTap: onClearCategory,
            ),
        ],
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(right: KharchaSpacing.s8),
      child: Center(
        child: Material(
          color: selected ? colors.textPrimary : colors.surfacePrimary,
          borderRadius: BorderRadius.circular(KharchaRadius.pill),
          child: InkWell(
            onTap: onTap,
            customBorder: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(KharchaRadius.pill),
            ),
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(KharchaRadius.pill),
                border: Border.all(
                  color: selected ? Colors.transparent : colors.borderHairline,
                ),
              ),
              child: Text(
                label,
                style: KharchaTypography.titleCard.copyWith(
                  color:
                      selected ? colors.surfacePrimary : colors.textSecondary,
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

class _LedgerMetaToolbar extends StatelessWidget {
  final int count;
  final int spentPaise;
  final int incomePaise;
  final bool masked;
  final String sortLabel;
  final VoidCallback onSortTap;

  const _LedgerMetaToolbar({
    required this.count,
    required this.spentPaise,
    required this.incomePaise,
    required this.masked,
    required this.sortLabel,
    required this.onSortTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final countText = count == 1 ? '1 transaction' : '$count transactions';
    final spentStr = formatRupees(spentPaise, masked: masked);
    final incomeStr =
        formatRupees(incomePaise, isIncome: true, showSign: true, masked: masked);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        KharchaSpacing.s16,
        KharchaSpacing.s8,
        KharchaSpacing.s16,
        KharchaSpacing.s8,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  countText,
                  style: KharchaTypography.titleCard.copyWith(
                    color: colors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Spent $spentStr · Income $incomeStr',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KharchaTypography.labelMeta.copyWith(
                    color: colors.textSecondary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: KharchaSpacing.s8),
          _buildSortPill(colors),
        ],
      ),
    );
  }

  Widget _buildSortPill(KharchaColors colors) {
    return Material(
      color: colors.surfacePrimary,
      borderRadius: BorderRadius.circular(KharchaRadius.pill),
      child: InkWell(
        onTap: onSortTap,
        customBorder: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(KharchaRadius.pill),
        ),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(KharchaRadius.pill),
            border: Border.all(color: colors.borderHairline),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.swap_vert_rounded, size: 16, color: colors.textSecondary),
              const SizedBox(width: KharchaSpacing.s4),
              Text(
                sortLabel,
                style: KharchaTypography.labelMeta.copyWith(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SortModalDialog extends StatelessWidget {
  final _LedgerSort current;
  final String Function(_LedgerSort) labelFor;

  const _SortModalDialog({
    required this.current,
    required this.labelFor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Dialog(
      backgroundColor: colors.surfaceElevated,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KharchaRadius.heroCard),
        side: BorderSide(color: colors.borderHairline),
      ),
      child: Padding(
        padding: const EdgeInsets.all(KharchaSpacing.s20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Sort transactions',
              style: KharchaTypography.titleSection.copyWith(
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: KharchaSpacing.s12),
            for (final option in _LedgerSort.values)
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => Navigator.of(context).pop(option),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            labelFor(option),
                            style: KharchaTypography.titleCard.copyWith(
                              color: colors.textPrimary,
                              fontWeight: option == current
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                        if (option == current)
                          Icon(
                            Icons.check_rounded,
                            size: 18,
                            color: colors.brandPrimary,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _LedgerGroup {
  final String label;
  final int totalPaise;
  final List<TransactionRecord> transactions;

  const _LedgerGroup({
    required this.label,
    required this.totalPaise,
    required this.transactions,
  });
}

class _LedgerDayGroup extends StatelessWidget {
  final _LedgerGroup group;
  final bool masked;
  final bool isSelecting;
  final Set<String> selectedIds;
  final ValueChanged<TransactionRecord> onDismissed;
  final ValueChanged<TransactionRecord> onTap;
  final ValueChanged<TransactionRecord> onLongPress;

  const _LedgerDayGroup({
    required this.group,
    required this.masked,
    required this.isSelecting,
    required this.selectedIds,
    required this.onDismissed,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
        GroupedList(
          children: [
            for (final tx in group.transactions) _buildRow(context, colors, tx),
          ],
        ),
        const SizedBox(height: KharchaSpacing.s16),
      ],
    );
  }

  Widget _buildRow(
    BuildContext context,
    KharchaColors colors,
    TransactionRecord tx,
  ) {
    final isSelected = selectedIds.contains(tx.id);
    final row = ColoredBox(
      color: isSelected ? colors.brandTint : Colors.transparent,
      child: Row(
        children: [
          if (isSelecting)
            Padding(
              padding: const EdgeInsets.only(left: KharchaSpacing.s12),
              child: Icon(
                isSelected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 20,
                color: isSelected ? colors.brandPrimary : colors.textTertiary,
              ),
            ),
          Expanded(
            child: TransactionRow(
              merchant: tx.merchant,
              category: tx.category,
              paymentRail: null,
              iconCircle: true,
              amountPaise: tx.amountPaise,
              isIncome: tx.isIncome,
              needsReview: tx.needsReview,
              masked: masked,
              showDivider: false,
              onTap: () => onTap(tx),
              onLongPress: () => onLongPress(tx),
            ),
          ),
        ],
      ),
    );

    if (isSelecting) return row;

    return Dismissible(
      key: ValueKey(tx.id),
      direction: DismissDirection.endToStart,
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
      onDismissed: (_) => onDismissed(tx),
      child: row,
    );
  }
}

class _BatchActionBar extends StatelessWidget {
  final int selectedCount;
  final VoidCallback onDelete;
  final VoidCallback onCancel;

  const _BatchActionBar({
    required this.selectedCount,
    required this.onDelete,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Material(
      elevation: 4,
      color: colors.surfaceElevated,
      borderRadius: BorderRadius.circular(KharchaRadius.pill),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: KharchaSpacing.s16,
          vertical: KharchaSpacing.s8,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(KharchaRadius.pill),
          border: Border.all(color: colors.borderHairline),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '$selectedCount selected',
                style: KharchaTypography.titleCard.copyWith(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            TextButton(
              onPressed: onCancel,
              style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
              child: Text(
                'Cancel',
                style: KharchaTypography.labelMeta.copyWith(
                  color: colors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: KharchaSpacing.s4),
            FilledButton(
              onPressed: onDelete,
              style: FilledButton.styleFrom(
                minimumSize: const Size(44, 44),
                backgroundColor: colors.semanticDebitAlert,
                foregroundColor: colors.brandOnPrimary,
                shape: const StadiumBorder(),
              ),
              child: const Text('Delete'),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyLedgerState extends StatelessWidget {
  final bool hasActiveFilters;
  final VoidCallback onClearFilters;
  final VoidCallback onQuickAdd;

  const _EmptyLedgerState({
    required this.hasActiveFilters,
    required this.onClearFilters,
    required this.onQuickAdd,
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
            const SizedBox(height: KharchaSpacing.s16),
            FilledButton(
              onPressed: hasActiveFilters ? onClearFilters : onQuickAdd,
              style: FilledButton.styleFrom(
                minimumSize: const Size(48, 44),
                backgroundColor: colors.textPrimary,
                foregroundColor: colors.surfacePrimary,
                shape: const StadiumBorder(),
              ),
              child: Text(hasActiveFilters ? 'Clear filters' : 'Quick Add'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PeriodPickerSheet extends StatelessWidget {
  final List<({int year, int month})> options;
  final List<String> monthNames;
  final int currentYear;
  final int currentMonth;
  final void Function(int year, int month) onSelect;

  const _PeriodPickerSheet({
    required this.options,
    required this.monthNames,
    required this.currentYear,
    required this.currentMonth,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return SafeArea(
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
                    '${monthNames[opt.month - 1]} ${opt.year}',
                    style: KharchaTypography.titleCard.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                  trailing: (opt.year == currentYear && opt.month == currentMonth)
                      ? Icon(Icons.check_rounded, color: colors.brandPrimary)
                      : null,
                  onTap: () => onSelect(opt.year, opt.month),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
