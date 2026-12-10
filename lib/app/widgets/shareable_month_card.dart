import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../data/repositories/transaction_repository.dart';
import '../theme/category_palette.dart';
import '../theme/kharchalens_theme.dart';
import '../theme/passbook.dart';
import '../widgets/rupee_amount_text.dart';

/// A paper month summary card, ruled like a passbook page.
///
/// Wrapped in a [RepaintBoundary] so [capturePng] can rasterize it at 3.0x
/// pixel density on both Web and Native platforms.
class ShareableMonthCard extends StatelessWidget {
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

  final GlobalKey? boundaryKey;
  final int year;
  final int month;
  final int totalSpendPaise;
  final int transactionCount;
  final List<CategoryBreakdownItem> categories;
  final bool masked;

  const ShareableMonthCard({
    super.key,
    this.boundaryKey,
    required this.year,
    required this.month,
    required this.totalSpendPaise,
    required this.transactionCount,
    required this.categories,
    this.masked = false,
  });

  /// Captures the [RepaintBoundary] referenced by [boundaryKey] as PNG bytes
  /// at `pixelRatio: 3.0`. Returns `null` if the boundary is not ready or fails.
  static Future<Uint8List?> capturePng(GlobalKey boundaryKey) async {
    try {
      final renderObject = boundaryKey.currentContext?.findRenderObject();
      if (renderObject is! RenderRepaintBoundary ||
          renderObject.debugNeedsPaint) {
        return null;
      }
      final image = await renderObject.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      return byteData?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  /// Opens a modal bottom sheet previewing the [ShareableMonthCard] with an
  /// `"Export PNG"` action that safely works on both Web and Native.
  static Future<void> showPreviewSheet(
    BuildContext context, {
    required int year,
    required int month,
    required int totalSpendPaise,
    required int transactionCount,
    required List<CategoryBreakdownItem> categories,
    bool masked = false,
  }) {
    final cardKey = GlobalKey();
    final colors = KharchaColors.of(context);

    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(KharchaRadius.bottomSheet),
        ),
      ),
      builder: (sheetContext) {
        var isExporting = false;
        return StatefulBuilder(
          builder: (context, setState) {
            final sheetColors = KharchaColors.of(context);
            return SafeArea(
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
                    Text(
                      'Share month',
                      style: KharchaTypography.displaySerif.copyWith(
                        color: sheetColors.textPrimary,
                        fontSize: 28,
                      ),
                    ),
                    const SizedBox(height: KharchaSpacing.s4),
                    Text(
                      'A 3× paper card, ready to export',
                      style: KharchaTypography.labelCaps.copyWith(
                        color: sheetColors.textTertiary,
                      ),
                    ),
                    const SizedBox(height: KharchaSpacing.s16),
                    ShareableMonthCard(
                      boundaryKey: cardKey,
                      year: year,
                      month: month,
                      totalSpendPaise: totalSpendPaise,
                      transactionCount: transactionCount,
                      categories: categories,
                      masked: masked,
                    ),
                    const SizedBox(height: KharchaSpacing.s20),
                    LedgerButton(
                      label: isExporting ? 'Rendering…' : 'Export PNG',
                      icon: Icons.download_rounded,
                      onTap: isExporting
                          ? null
                          : () async {
                              final messenger = ScaffoldMessenger.of(context);
                              final navigator = Navigator.of(context);
                              setState(() => isExporting = true);
                              await WidgetsBinding.instance.endOfFrame;
                              final bytes = await capturePng(cardKey);
                              if (!context.mounted) return;
                              setState(() => isExporting = false);

                              if (bytes == null || bytes.isEmpty) {
                                messenger.showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Could not render PNG. Please try again.',
                                    ),
                                  ),
                                );
                                return;
                              }

                              final kb = (bytes.lengthInBytes / 1024)
                                  .toStringAsFixed(1);
                              try {
                                final dataUri =
                                    'data:image/png;base64,${base64Encode(bytes)}';
                                await Clipboard.setData(
                                  ClipboardData(text: dataUri),
                                );
                              } catch (_) {
                                // Clipboard may be restricted in headless tests.
                              }

                              if (!context.mounted) return;
                              navigator.pop();
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    kIsWeb
                                        ? 'Exported PNG ($kb KB) — data URI copied'
                                        : 'Exported PNG ($kb KB) — ready to share',
                                  ),
                                ),
                              );
                            },
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final monthIndex = (month - 1).clamp(0, 11);
    final periodLabel = '${_monthNames[monthIndex]} $year';

    final sortedCategories = List<CategoryBreakdownItem>.from(categories)
      ..sort((a, b) => b.totalPaise.compareTo(a.totalPaise));
    final topThree = sortedCategories.take(3).toList();
    final denominator = totalSpendPaise > 0
        ? totalSpendPaise
        : sortedCategories.fold<int>(0, (sum, item) => sum + item.totalPaise);

    final txnLabel = transactionCount == 1
        ? '1 transaction'
        : '$transactionCount transactions';

    return RepaintBoundary(
      key: boundaryKey,
      child: Container(
        decoration: BoxDecoration(
          color: colors.surfacePrimary,
          borderRadius: BorderRadius.circular(KharchaRadius.heroCard),
          border: Border.all(color: colors.borderHairline, width: 1),
        ),
        padding: const EdgeInsets.all(KharchaSpacing.s20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'MONTHLY SUMMARY',
                        style: KharchaTypography.labelCaps.copyWith(
                          color: colors.textTertiary,
                        ),
                      ),
                      const SizedBox(height: KharchaSpacing.s4),
                      Text(
                        periodLabel,
                        style: KharchaTypography.displaySerif.copyWith(
                          color: colors.textPrimary,
                          fontSize: 30,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: KharchaSpacing.s12),
                Text(
                  txnLabel,
                  textAlign: TextAlign.end,
                  style: KharchaTypography.labelCaps.copyWith(
                    color: colors.textTertiary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: KharchaSpacing.s20),
            Text(
              'TOTAL SPENT',
              style: KharchaTypography.labelCaps.copyWith(
                color: colors.textTertiary,
              ),
            ),
            const SizedBox(height: KharchaSpacing.s4),
            RupeeAmountText(
              paise: totalSpendPaise,
              masked: masked,
              style: KharchaTypography.moneyHero.copyWith(
                color: colors.textPrimary,
                fontSize: 36,
              ),
              textAlign: TextAlign.start,
            ),
            const SizedBox(height: KharchaSpacing.s16),
            LedgerRule(color: colors.borderHairline),
            if (topThree.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: KharchaSpacing.s16,
                ),
                child: Text(
                  'No categorized expenses for this month yet.',
                  style: KharchaTypography.bodyDefault.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              )
            else ...[
              Padding(
                padding: const EdgeInsets.only(top: KharchaSpacing.s12),
                child: Text(
                  'TOP CATEGORIES',
                  style: KharchaTypography.labelCaps.copyWith(
                    color: colors.textTertiary,
                  ),
                ),
              ),
              for (var i = 0; i < topThree.length; i++) ...[
                const SizedBox(height: KharchaSpacing.s12),
                _CategoryBarRow(
                  item: topThree[i],
                  totalPaise: denominator,
                  masked: masked,
                ),
              ],
            ],
            const SizedBox(height: KharchaSpacing.s16),
            LedgerRule(color: colors.borderHairline),
            const SizedBox(height: KharchaSpacing.s8),
            Text(
              'Tracked 100% offline • KharchaLens',
              style: KharchaTypography.labelCaps.copyWith(
                color: colors.textTertiary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryBarRow extends StatelessWidget {
  final CategoryBreakdownItem item;
  final int totalPaise;
  final bool masked;

  const _CategoryBarRow({
    required this.item,
    required this.totalPaise,
    required this.masked,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final ratio =
        totalPaise > 0 ? (item.totalPaise / totalPaise).clamp(0.0, 1.0) : 0.0;
    final pct = (ratio * 100).round();
    final accent = CategoryPalette.of(item.category).color(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                item.category,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: KharchaTypography.bodyDefault.copyWith(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: KharchaSpacing.s8),
            RupeeAmountText(
              paise: item.totalPaise,
              masked: masked,
              style: KharchaTypography.amountRow.copyWith(
                color: colors.textPrimary,
                fontSize: 12,
              ),
            ),
            const SizedBox(width: KharchaSpacing.s8),
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 34),
              child: Text(
                '$pct%',
                textAlign: TextAlign.end,
                style: KharchaTypography.labelCaps.copyWith(
                  color: colors.textTertiary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: KharchaSpacing.s8),
        LinearProgressIndicator(
          value: ratio,
          minHeight: 2,
          backgroundColor: colors.borderHairline,
          valueColor: AlwaysStoppedAnimation<Color>(accent),
        ),
      ],
    );
  }
}
