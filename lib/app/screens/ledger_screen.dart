import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharcha_lens/app/data/repositories/transaction_repository.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/theme/category_palette.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/utils/currency_formatter.dart';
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

/// Full-featured searchable, filterable, sticky date-grouped Transactions Ledger.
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

  List<_DateGroup> _groupByDate(List<TransactionRecord> transactions) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));

    final groups = <DateTime, List<TransactionRecord>>{};
    for (final tx in transactions) {
      final dt = DateTime.fromMillisecondsSinceEpoch(tx.timestampMs);
      final dayKey = DateTime(dt.year, dt.month, dt.day);
      groups.putIfAbsent(dayKey, () => <TransactionRecord>[]).add(tx);
    }

    final sortedKeys = groups.keys.toList()
      ..sort((a, b) => b.compareTo(a));

    return sortedKeys.map((day) {
      final items = groups[day]!;
      final spendPaise = items
          .where((t) => !t.isIncome && t.ledgerType != 'transfer')
          .fold<int>(0, (sum, t) => sum + t.amountPaise);

      final String label;
      if (day == today) {
        label = 'TODAY';
      } else if (day == yesterday) {
        label = 'YESTERDAY';
      } else {
        final dd = day.day.toString().padLeft(2, '0');
        final mmm = _monthAbbr[day.month - 1];
        label = '$dd $mmm ${day.year}';
      }

      return _DateGroup(
        dateLabel: label,
        spendPaise: spendPaise,
        transactions: items,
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
              KharchaSpacing.s12,
              KharchaSpacing.s20,
              KharchaSpacing.s20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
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
                const SizedBox(height: KharchaSpacing.s16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Filter by Category',
                      style: KharchaTypography.titleSection.copyWith(
                        color: colors.textPrimary,
                      ),
                    ),
                    if (_selectedCategory != null)
                      TextButton(
                        onPressed: () => Navigator.of(sheetContext).pop(''),
                        child: Text(
                          'Reset',
                          style: KharchaTypography.labelMeta.copyWith(
                            color: colors.brandPrimary,
                            fontWeight: FontWeight.w600,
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
                        final catColor = meta.color(sheetContext);

                        return InkWell(
                          borderRadius:
                              BorderRadius.circular(KharchaRadius.pill),
                          onTap: () {
                            HapticFeedback.selectionClick();
                            Navigator.of(sheetContext).pop(
                              isSelected ? '' : meta.name,
                            );
                          },
                          child: Container(
                            height: 36,
                            padding: const EdgeInsets.symmetric(
                              horizontal: KharchaSpacing.s12,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? colors.brandTint
                                  : colors.surfaceSubtle,
                              borderRadius:
                                  BorderRadius.circular(KharchaRadius.pill),
                              border: Border.all(
                                color: isSelected
                                    ? colors.borderFocus
                                    : colors.borderHairline,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(meta.icon, size: 16, color: catColor),
                                const SizedBox(width: KharchaSpacing.s8),
                                Text(
                                  meta.name,
                                  style: KharchaTypography.labelMeta.copyWith(
                                    color: isSelected
                                        ? colors.brandPrimary
                                        : colors.textPrimary,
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
    final filtered = _applyFilters(allTransactions);
    final dateGroups = _groupByDate(filtered);

    return Scaffold(
      backgroundColor: colors.bgCanvas,
      appBar: AppBar(
        title: const Text('Transactions'),
        actions: [
          if (_hasActiveFilters)
            TextButton(
              onPressed: _clearAllFilters,
              child: Text(
                'Clear',
                style: KharchaTypography.labelMeta.copyWith(
                  color: colors.brandPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          SizedBox(
            width: 44,
            height: 44,
            child: IconButton(
              padding: EdgeInsets.zero,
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
      body: Column(
        children: [
          // Search Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(
              KharchaSpacing.s16,
              KharchaSpacing.s8,
              KharchaSpacing.s16,
              KharchaSpacing.s12,
            ),
            child: TextField(
              controller: _searchController,
              onChanged: (value) => setState(() => _searchQuery = value),
              style: KharchaTypography.bodyDefault.copyWith(
                color: colors.textPrimary,
              ),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search merchant, UPI ref, category, or amount',
                hintStyle: KharchaTypography.bodyDefault.copyWith(
                  color: colors.textTertiary,
                ),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  size: 20,
                  color: colors.textSecondary,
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
                          size: 18,
                          color: colors.textSecondary,
                        ),
                      )
                    : null,
                filled: true,
                fillColor: colors.surfacePrimary,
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
              ),
            ),
          ),

          // Horizontal Filter Chips (36dp height)
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(
                horizontal: KharchaSpacing.s16,
              ),
              children: [
                _FilterChip(
                  label: 'All',
                  selected: _activeFilter == _LedgerFilter.all &&
                      _selectedCategory == null,
                  onTap: () => _selectFilter(_LedgerFilter.all),
                ),
                const SizedBox(width: KharchaSpacing.s8),
                _FilterChip(
                  label: 'Debits',
                  selected: _activeFilter == _LedgerFilter.debits,
                  onTap: () => _selectFilter(_LedgerFilter.debits),
                ),
                const SizedBox(width: KharchaSpacing.s8),
                _FilterChip(
                  label: 'Credits',
                  selected: _activeFilter == _LedgerFilter.credits,
                  onTap: () => _selectFilter(_LedgerFilter.credits),
                ),
                const SizedBox(width: KharchaSpacing.s8),
                _FilterChip(
                  label: 'Needs Review',
                  selected: _activeFilter == _LedgerFilter.needsReview,
                  onTap: () => _selectFilter(_LedgerFilter.needsReview),
                ),
                const SizedBox(width: KharchaSpacing.s8),
                _FilterChip(
                  label: 'UPI',
                  selected: _activeFilter == _LedgerFilter.upi,
                  onTap: () => _selectFilter(_LedgerFilter.upi),
                ),
                const SizedBox(width: KharchaSpacing.s8),
                _FilterChip(
                  label: 'Card',
                  selected: _activeFilter == _LedgerFilter.card,
                  onTap: () => _selectFilter(_LedgerFilter.card),
                ),
                const SizedBox(width: KharchaSpacing.s8),
                _FilterChip(
                  label: _selectedCategory ?? 'Category',
                  selected: _selectedCategory != null,
                  trailingIcon: Icons.keyboard_arrow_down_rounded,
                  onTap: _openCategoryPicker,
                ),
              ],
            ),
          ),
          const SizedBox(height: KharchaSpacing.s12),

          // Sticky Date-Grouped Transaction List or Empty State
          Expanded(
            child: dateGroups.isEmpty
                ? _EmptyLedgerState(
                    hasActiveFilters: _hasActiveFilters,
                    onClearFilters: _clearAllFilters,
                  )
                : CustomScrollView(
                    slivers: [
                      for (final group in dateGroups)
                        SliverMainAxisGroup(
                          slivers: [
                            SliverPersistentHeader(
                              pinned: true,
                              delegate: _StickyDateHeaderDelegate(
                                label: group.dateLabel,
                                formattedSpend: formatRupees(
                                  group.spendPaise,
                                  masked: masked,
                                ),
                                colors: colors,
                              ),
                            ),
                            SliverPadding(
                              padding: const EdgeInsets.fromLTRB(
                                KharchaSpacing.s16,
                                KharchaSpacing.s4,
                                KharchaSpacing.s16,
                                KharchaSpacing.s16,
                              ),
                              sliver: SliverList.builder(
                                itemCount: group.transactions.length,
                                itemBuilder: (context, index) {
                                  final tx = group.transactions[index];
                                  final isFirst = index == 0;
                                  final isLast =
                                      index == group.transactions.length - 1;

                                  return Container(
                                    decoration: BoxDecoration(
                                      color: colors.surfacePrimary,
                                      borderRadius: BorderRadius.vertical(
                                        top: isFirst
                                            ? const Radius.circular(
                                                KharchaRadius.groupedList,
                                              )
                                            : Radius.zero,
                                        bottom: isLast
                                            ? const Radius.circular(
                                                KharchaRadius.groupedList,
                                              )
                                            : Radius.zero,
                                      ),
                                      border: Border(
                                        left: BorderSide(
                                          color: colors.borderHairline,
                                        ),
                                        right: BorderSide(
                                          color: colors.borderHairline,
                                        ),
                                        top: isFirst
                                            ? BorderSide(
                                                color: colors.borderHairline,
                                              )
                                            : BorderSide.none,
                                        bottom: isLast
                                            ? BorderSide(
                                                color: colors.borderHairline,
                                              )
                                            : BorderSide.none,
                                      ),
                                    ),
                                    clipBehavior: (isFirst || isLast)
                                        ? Clip.antiAlias
                                        : Clip.none,
                                    child: Dismissible(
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
                                        ),
                                      ),
                                      onDismissed: (_) => _handleDelete(tx),
                                      child: TransactionRow(
                                        merchant: tx.merchant,
                                        category: tx.category,
                                        paymentRail: _buildPaymentRail(tx),
                                        amountPaise: tx.amountPaise,
                                        isIncome: tx.isIncome,
                                        needsReview: tx.needsReview,
                                        masked: masked,
                                        showDivider: !isLast,
                                        onTap: () =>
                                            TransactionDetailSheet.show(
                                          context,
                                          tx,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      const SliverToBoxAdapter(
                        child: SizedBox(height: KharchaSpacing.s24),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  String _buildPaymentRail(TransactionRecord tx) {
    final parts = <String>[];
    if (tx.paymentMethod.trim().isNotEmpty) {
      parts.add(tx.paymentMethod.trim());
    }
    if (tx.bankName != null && tx.bankName!.trim().isNotEmpty) {
      final mask = (tx.accountLast4 != null && tx.accountLast4!.trim().isNotEmpty)
          ? '${tx.bankName!.trim()} ••${tx.accountLast4!.trim()}'
          : tx.bankName!.trim();
      parts.add(mask);
    }
    return parts.join(' • ');
  }
}

class _DateGroup {
  final String dateLabel;
  final int spendPaise;
  final List<TransactionRecord> transactions;

  const _DateGroup({
    required this.dateLabel,
    required this.spendPaise,
    required this.transactions,
  });
}

class _StickyDateHeaderDelegate extends SliverPersistentHeaderDelegate {
  final String label;
  final String formattedSpend;
  final KharchaColors colors;

  const _StickyDateHeaderDelegate({
    required this.label,
    required this.formattedSpend,
    required this.colors,
  });

  @override
  double get minExtent => 40;

  @override
  double get maxExtent => 40;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return SizedBox.expand(
      child: ColoredBox(
        color: colors.bgCanvas,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            KharchaSpacing.s20,
            KharchaSpacing.s8,
            KharchaSpacing.s20,
            KharchaSpacing.s8,
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '$label • $formattedSpend',
              style: KharchaTypography.labelCaps.copyWith(
                color: colors.textSecondary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _StickyDateHeaderDelegate oldDelegate) {
    return label != oldDelegate.label ||
        formattedSpend != oldDelegate.formattedSpend ||
        colors != oldDelegate.colors;
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final IconData? trailingIcon;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.selected,
    this.trailingIcon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);

    return Material(
      color: selected ? colors.brandTint : colors.surfacePrimary,
      borderRadius: BorderRadius.circular(KharchaRadius.pill),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(KharchaRadius.pill),
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: KharchaSpacing.s12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(KharchaRadius.pill),
            border: Border.all(
              color: selected ? colors.borderFocus : colors.borderHairline,
            ),
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: KharchaTypography.labelMeta.copyWith(
                  color: selected ? colors.brandPrimary : colors.textPrimary,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
              if (trailingIcon != null) ...[
                const SizedBox(width: KharchaSpacing.s4),
                Icon(
                  trailingIcon,
                  size: 16,
                  color: selected ? colors.brandPrimary : colors.textSecondary,
                ),
              ],
            ],
          ),
        ),
      ),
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
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: colors.surfaceSubtle,
                borderRadius: BorderRadius.circular(KharchaRadius.groupedList),
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.receipt_long_rounded,
                size: 28,
                color: colors.textTertiary,
              ),
            ),
            const SizedBox(height: KharchaSpacing.s16),
            Text(
              hasActiveFilters
                  ? 'No matching transactions'
                  : 'No transactions yet',
              style: KharchaTypography.titleCard.copyWith(
                color: colors.textPrimary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: KharchaSpacing.s8),
            Text(
              hasActiveFilters
                  ? 'Try adjusting your search or active filters.'
                  : 'Transactions for this period will appear here.',
              style: KharchaTypography.bodyDefault.copyWith(
                color: colors.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
            if (hasActiveFilters) ...[
              const SizedBox(height: KharchaSpacing.s20),
              OutlinedButton(
                onPressed: onClearFilters,
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.brandPrimary,
                  side: BorderSide(color: colors.borderFocus),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(KharchaRadius.button),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: KharchaSpacing.s20,
                    vertical: KharchaSpacing.s12,
                  ),
                ),
                child: const Text('Clear Filters'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
