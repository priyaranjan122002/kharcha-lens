import 'package:flutter/material.dart';
import 'package:kharcha_lens/app/theme/category_palette.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/theme/merchant_badges.dart';
import 'package:kharcha_lens/app/widgets/rupee_amount_text.dart';

/// A single line of the ledger.
///
/// No padded icon tile, no card per transaction: a small category glyph, the
/// particulars, and a right-aligned mono figure. When [dateLabel] is provided
/// the row grows the fixed date gutter and the red margin rail.
class TransactionRow extends StatelessWidget {
  final String merchant;
  final String category;
  final String? paymentRail;
  final int amountPaise;
  final bool isIncome;
  final bool needsReview;
  final bool masked;
  final bool showDivider;
  final String? dateLabel;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Modern mockup mode: tinted icon circle instead of the date gutter +
  /// rail, and a sans (Allo) amount instead of mono. Default preserves
  /// the ledger-rail row used by Ledger/search surfaces.
  final bool iconCircle;

  const TransactionRow({
    super.key,
    required this.merchant,
    required this.category,
    this.paymentRail,
    required this.amountPaise,
    this.isIncome = false,
    this.needsReview = false,
    this.masked = false,
    this.showDivider = true,
    this.dateLabel,
    this.onTap,
    this.onLongPress,
    this.iconCircle = false,
  });

  static const Map<String, String> _bankShortNames = {
    'state bank of india': 'SBI',
    'hdfc bank': 'HDFC',
    'icici bank': 'ICICI',
    'axis bank': 'Axis',
    'kotak mahindra bank': 'Kotak',
    'punjab national bank': 'PNB',
    'bank of baroda': 'BOB',
  };

  static const Set<String> _uppercaseMethods = {
    'upi',
    'card',
    'neft',
    'imps',
    'rtgs',
    'atm',
    'emi',
    'nach',
    'ecs',
    'cash',
    'wallet',
    'netbanking',
  };

  static String _formatPaymentRail(String raw) {
    final segments = raw
        .split('•')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .map((segment) {
      final lower = segment.toLowerCase();
      final shortBank = _bankShortNames[lower];
      if (shortBank != null) return shortBank;
      if (_uppercaseMethods.contains(lower)) return segment.toUpperCase();
      return segment;
    }).toList();
    return segments.join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final badge = MerchantBadges.resolve(merchant);
    final categoryMeta = CategoryPalette.of(category);
    final leadingColor =
        badge != null ? badge.color(context) : categoryMeta.color(context);
    final leadingIcon = badge != null ? badge.icon : categoryMeta.icon;

    final formattedRail = (paymentRail != null && paymentRail!.trim().isNotEmpty)
        ? _formatPaymentRail(paymentRail!)
        : '';
    final subtitle =
        formattedRail.isNotEmpty ? '$category • $formattedRail' : category;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            onLongPress: onLongPress,
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(minHeight: KharchaSpacing.ledgerRow),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (dateLabel != null && !iconCircle) ...[
                    SizedBox(
                      width: 44,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Text(
                          dateLabel!,
                          textAlign: TextAlign.right,
                          style: KharchaTypography.labelCaps.copyWith(
                            color: colors.textTertiary,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 30,
                      color: colors.accentMargin.withValues(alpha: 0.55),
                    ),
                    const SizedBox(width: KharchaSpacing.s12),
                  ] else
                    const SizedBox(width: KharchaSpacing.s16),

                  // A glyph, not a tile: colour carries the category.
                  // In iconCircle mode the glyph sits in a tinted disc.
                  if (iconCircle)
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: leadingColor.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(leadingIcon, size: 20, color: leadingColor),
                    )
                  else
                    Icon(leadingIcon, size: 17, color: leadingColor),
                  const SizedBox(width: 10),

                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            merchant,
                            style: KharchaTypography.titleCard.copyWith(
                              color: colors.textPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 1),
                          Text(
                            subtitle,
                            style: KharchaTypography.labelMeta.copyWith(
                              color: colors.textSecondary,
                              fontSize: 11.5,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: KharchaSpacing.s12),

                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      RupeeAmountText(
                        paise: amountPaise,
                        isIncome: isIncome,
                        masked: masked,
                        style:
                            iconCircle
                                ? KharchaTypography.titleCard.copyWith(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color:
                                      isIncome
                                          ? colors.semanticCredit
                                          : colors.textPrimary,
                                )
                                : KharchaTypography.amountRow.copyWith(
                                  fontSize: 15,
                                  color:
                                      isIncome
                                          ? colors.semanticCredit
                                          : colors.textPrimary,
                                ),
                      ),
                      if (needsReview) ...[
                        const SizedBox(height: 3),
                        Text(
                          'NEEDS YOU',
                          style: KharchaTypography.labelCaps.copyWith(
                            color: colors.semanticWarning,
                            fontSize: 9,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(width: KharchaSpacing.s16),
                ],
              ),
            ),
          ),
        ),
        if (showDivider)
          Padding(
            padding: EdgeInsets.only(
              left: dateLabel != null && !iconCircle ? 56 : 16,
            ),
            child: const _RowRule(),
          ),
      ],
    );
  }
}

/// Local copy of the hairline so this row has no dependency on passbook.dart.
class _RowRule extends StatelessWidget {
  const _RowRule();

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Container(height: 0.75, color: colors.borderHairline);
  }
}
