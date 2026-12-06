import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../data/repositories/transaction_repository.dart';
import '../theme/category_palette.dart';
import '../theme/kharchalens_theme.dart';
import '../utils/currency_formatter.dart';

/// Apple-Wallet-inspired Dark OLED shareable month summary card.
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
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  KharchaSpacing.s20,
                  KharchaSpacing.s16,
                  KharchaSpacing.s20,
                  KharchaSpacing.s24,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: colors.borderHairline,
                          borderRadius: BorderRadius.circular(KharchaRadius.pill),
                        ),
                      ),
                    ),
                    const SizedBox(height: KharchaSpacing.s16),
                    Text(
                      'Share Month Summary',
                      style: KharchaTypography.titleCard.copyWith(
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: KharchaSpacing.s4),
                    Text(
                      'High-resolution 3x Dark OLED card ready to export',
                      style: KharchaTypography.labelMeta.copyWith(
                        color: colors.textSecondary,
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
                    FilledButton.icon(
                      onPressed: isExporting
                          ? null
                          : () async {
                              final messenger = ScaffoldMessenger.of(context);
                              final navigator = Navigator.of(context);
                              setState(() => isExporting = true);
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
                      icon: isExporting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.download_rounded, size: 18),
                      label: Text(isExporting ? 'Rendering...' : 'Export PNG'),
                      style: FilledButton.styleFrom(
                        backgroundColor: colors.brandPrimary,
                        foregroundColor: colors.brandOnPrimary,
                        padding: const EdgeInsets.symmetric(
                          vertical: KharchaSpacing.s16,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(KharchaRadius.button),
                        ),
                      ),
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
    const cardBg = Color(0xFF0A0D12);
    const cardSurface = Color(0xFF121720);
    const emeraldAccent = Color(0xFF2DD49E);
    const hairline = Color(0xFF232B36);
    const textPrimary = Color(0xFFF3F5F7);
    const textSecondary = Color(0xFF9BA3AE);
    const textTertiary = Color(0xFF6E7681);

    final monthIndex = (month - 1).clamp(0, 11);
    final periodLabel = '${_monthNames[monthIndex]} $year';

    final sortedCategories = List<CategoryBreakdownItem>.from(categories)
      ..sort((a, b) => b.totalPaise.compareTo(a.totalPaise));
    final topThree = sortedCategories.take(3).toList();
    final denominator = totalSpendPaise > 0
        ? totalSpendPaise
        : sortedCategories.fold<int>(0, (sum, item) => sum + item.totalPaise);

    final formattedTotal = formatRupees(
      totalSpendPaise,
      showSign: false,
      masked: masked,
    );

    final txnLabel = transactionCount == 1
        ? '1 transaction'
        : '$transactionCount transactions';

    return RepaintBoundary(
      key: boundaryKey,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(KharchaRadius.heroCard),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF0F1917),
              cardBg,
              Color(0xFF07090D),
            ],
          ),
          border: Border.all(color: hairline, width: 1),
        ),
        padding: const EdgeInsets.all(KharchaSpacing.s20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header row: Month/Year pill + emerald accent badge
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'MONTHLY SUMMARY',
                      style: KharchaTypography.labelCaps.copyWith(
                        color: emeraldAccent,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: KharchaSpacing.s4),
                    Text(
                      periodLabel,
                      style: KharchaTypography.titleCard.copyWith(
                        color: textPrimary,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: KharchaSpacing.s12,
                    vertical: KharchaSpacing.s4,
                  ),
                  decoration: BoxDecoration(
                    color: emeraldAccent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(KharchaRadius.pill),
                    border: Border.all(
                      color: emeraldAccent.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    txnLabel,
                    style: KharchaTypography.labelMeta.copyWith(
                      color: emeraldAccent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: KharchaSpacing.s20),

            // Total Spent
            Text(
              'Total Spent',
              style: KharchaTypography.labelMeta.copyWith(
                color: textSecondary,
              ),
            ),
            const SizedBox(height: KharchaSpacing.s4),
            Text(
              formattedTotal,
              style: KharchaTypography.displayHero.copyWith(
                color: textPrimary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),

            const SizedBox(height: KharchaSpacing.s20),

            // Top 3 Categories with percentage bars
            Container(
              padding: const EdgeInsets.all(KharchaSpacing.s12),
              decoration: BoxDecoration(
                color: cardSurface,
                borderRadius: BorderRadius.circular(KharchaRadius.squircle),
                border: Border.all(color: hairline, width: 1),
              ),
              child: topThree.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: KharchaSpacing.s8,
                      ),
                      child: Text(
                        'No categorized expenses for this month yet',
                        style: KharchaTypography.labelMeta.copyWith(
                          color: textSecondary,
                        ),
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'TOP CATEGORIES',
                          style: KharchaTypography.labelCaps.copyWith(
                            color: textTertiary,
                          ),
                        ),
                        const SizedBox(height: KharchaSpacing.s12),
                        for (var i = 0; i < topThree.length; i++) ...[
                          _CategoryBarRow(
                            item: topThree[i],
                            totalPaise: denominator,
                            masked: masked,
                            accentColor: i == 0
                                ? emeraldAccent
                                : CategoryPalette.of(topThree[i].category)
                                    .darkColor,
                          ),
                          if (i < topThree.length - 1)
                            const SizedBox(height: KharchaSpacing.s12),
                        ],
                      ],
                    ),
            ),

            const SizedBox(height: KharchaSpacing.s16),

            // Footer
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: emeraldAccent,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: KharchaSpacing.s8),
                    Text(
                      'Tracked 100% offline • KharchaLens',
                      style: KharchaTypography.labelMeta.copyWith(
                        color: textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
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
  final Color accentColor;

  const _CategoryBarRow({
    required this.item,
    required this.totalPaise,
    required this.masked,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final ratio =
        totalPaise > 0 ? (item.totalPaise / totalPaise).clamp(0.0, 1.0) : 0.0;
    final pct = (ratio * 100).round();
    final amountText = formatRupees(
      item.totalPaise,
      showSign: false,
      masked: masked,
    );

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
                  color: const Color(0xFFF3F5F7),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: KharchaSpacing.s8),
            Text(
              '$amountText • $pct%',
              style: KharchaTypography.labelMeta.copyWith(
                color: const Color(0xFF9BA3AE),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: KharchaSpacing.s4),
        ClipRRect(
          borderRadius: BorderRadius.circular(KharchaRadius.pill),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 5,
            backgroundColor: const Color(0xFF1E2530),
            valueColor: AlwaysStoppedAnimation<Color>(accentColor),
          ),
        ),
      ],
    );
  }
}
