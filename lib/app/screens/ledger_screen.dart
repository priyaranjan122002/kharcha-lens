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

  /// Flattens the filtered ledger into ruled lines: one date gutter label per
  /// day, and a single `EARLIER` tear before anything that predates this month.
  List<_LedgerLine> _buildLedgerLines(List<TransactionRecord> transactions) {
    final now = DateTime.now();
    final seenDays = <String>{};
    var tearPlaced = false;
    final lines = <_LedgerLine>[];

    for (final tx in transactions) {
      final dt = DateTime.fromMillisecondsSinceEpoch(tx.timestampMs);
      final dayKey = '${dt.year}-${dt.month}-${dt.day}';
      final firstOfDay = seenDays.add(dayKey);

      final isOlder =
          dt.year < now.year || (dt.year == now.year && dt.month < now.month);
      var tearBefore = false;
      if (!tearPlaced && isOlder) {
        tearBefore = true;
        tearPlaced = true;
      }

      lines.add(
        _LedgerLine(
          transaction: tx,
          dateLabel:
              firstOfDay ? '${dt.day}\n${_monthAbbr[dt.month - 1]}' : '',
          tearBefore: tearBefore,
        ),
      );
    }
    return lines;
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
    final lines = _buildLedgerLines(filtered);
    final totalPaise = filtered
        .where((t) => !t.isIncome && t.ledgerType != 'transfer')
        .fold<int>(0, (sum, t) => sum + t.amountPaise);

    return Scaffold(
      backgroundColor: colors.bgCanvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            PassbookHeader(
              eyebrow: 'LEDGER · ${period.year}',
              title: _monthNames[period.month - 1],
              trailing: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'TOTAL OUT',
                    style: KharchaTypography.labelCaps
                        .copyWith(color: colors.textTertiary),
                  ),
                  const SizedBox(height: 2),
                  RupeeAmountText(
                    paise: totalPaise,
                    masked: masked,
                    style: KharchaTypography.moneyLarge.copyWith(
                      color: colors.textPrimary,
                      fontSize: 20,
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
                    label: 'Debits',
                    color: colors.semanticDebitAlert,
                    selected: _activeFilter == _LedgerFilter.debits,
                    onTap: () => _selectFilter(_LedgerFilter.debits),
                  ),
                  _lane(
                    label: 'Credits',
                    color: colors.semanticCredit,
                    selected: _activeFilter == _LedgerFilter.credits,
                    onTap: () => _selectFilter(_LedgerFilter.credits),
                  ),
                  _lane(
                    label: 'Needs you',
                    color: colors.semanticWarning,
                    selected: _activeFilter == _LedgerFilter.needsReview,
                    onTap: () => _selectFilter(_LedgerFilter.needsReview),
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
              child: lines.isEmpty
                  ? _EmptyLedgerState(
                      hasActiveFilters: _hasActiveFilters,
                      onClearFilters: _clearAllFilters,
                    )
                  : CustomScrollView(
                      slivers: [
                        SliverList.builder(
                          itemCount: lines.length,
                          itemBuilder: (context, index) {
                            final line = lines[index];
                            return _LedgerSliverLine(
                              line: line,
                              masked: masked,
                              paymentRail: _buildPaymentRail(line.transaction),
                              onDismissed: () => _handleDelete(line.transaction),
                              onTap: () => TransactionDetailSheet.show(
                                context,
                                line.transaction,
                              ),
                            );
                          },
                        ),
                        const SliverToBoxAdapter(
                          child: SizedBox(height: KharchaSpacing.s24),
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
    return Container(
      height: 48,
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
          hintText: 'Search merchant, ref, or amount',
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
    );
  }

  Widget _lane({
    required String label,
    required Color color,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: KharchaSpacing.s8),
      child: Center(
        child: LaneChip(
          label: label,
          color: color,
          filled: selected,
          onTap: onTap,
        ),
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

class _LedgerLine {
  final TransactionRecord transaction;
  final String? dateLabel;
  final bool tearBefore;

  const _LedgerLine({
    required this.transaction,
    required this.dateLabel,
    required this.tearBefore,
  });
}

class _LedgerSliverLine extends StatelessWidget {
  final _LedgerLine line;
  final bool masked;
  final String paymentRail;
  final VoidCallback onTap;
  final VoidCallback onDismissed;

  const _LedgerSliverLine({
    required this.line,
    required this.masked,
    required this.paymentRail,
    required this.onTap,
    required this.onDismissed,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final tx = line.transaction;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (line.tearBefore)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: KharchaSpacing.s16,
            ),
            child: const PassbookTear(label: 'EARLIER'),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: KharchaSpacing.s16),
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
                size: 20,
              ),
            ),
            onDismissed: (_) => onDismissed(),
            child: TransactionRow(
              merchant: tx.merchant,
              category: tx.category,
              paymentRail: paymentRail,
              amountPaise: tx.amountPaise,
              isIncome: tx.isIncome,
              needsReview: tx.needsReview,
              masked: masked,
              dateLabel: line.dateLabel,
              onTap: onTap,
            ),
          ),
        ),
      ],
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
