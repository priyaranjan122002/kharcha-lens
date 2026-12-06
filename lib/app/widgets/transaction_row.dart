import 'package:flutter/material.dart';
import 'package:kharcha_lens/app/theme/category_palette.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/theme/merchant_badges.dart';
import 'package:kharcha_lens/app/widgets/rupee_amount_text.dart';

/// Apple-grade 3-zone transaction row (`64dp+` height).
///
/// 1. Leading: `40x40dp` `12dp`-radius squircle with 14% category tint & icon.
/// 2. Center: Cleaned merchant name + `Category • Payment Rail`.
/// 3. Trailing: Right-aligned [RupeeAmountText] + optional `Review` pill.
class TransactionRow extends StatelessWidget {
  final String merchant;
  final String category;
  final String? paymentRail;
  final int amountPaise;
  final bool isIncome;
  final bool needsReview;
  final bool masked;
  final bool showDivider;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const TransactionRow({
    super.key,
    required this.merchant,
    required this.category,
    this.paymentRail,
    required this.amountPaise,
    this.isIncome = false,
    this.needsReview = false,
    this.masked = false,
    this.showDivider = false,
    this.onTap,
    this.onLongPress,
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
            highlightColor: colors.textPrimary.withValues(alpha: 0.04),
            splashColor: colors.textPrimary.withValues(alpha: 0.04),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 64),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: KharchaSpacing.s16,
                  vertical: KharchaSpacing.s12,
                ),
                child: Row(
                  children: [
                    // Zone 1: 40x40 12dp squircle with 14% merchant/category tint
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: leadingColor.withValues(alpha: 0.14),
                        borderRadius:
                            BorderRadius.circular(KharchaRadius.squircle),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        leadingIcon,
                        size: 20,
                        color: leadingColor,
                      ),
                    ),
                    const SizedBox(width: KharchaSpacing.s12),

                    // Zone 2: Merchant + Category • Payment Rail
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            merchant,
                            style: KharchaTypography.titleCard.copyWith(
                              color: colors.textPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  subtitle,
                                  style: KharchaTypography.labelMeta.copyWith(
                                    color: colors.textSecondary,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: KharchaSpacing.s12),

                    // Zone 3: Right-aligned amount + optional Review pill
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        RupeeAmountText(
                          paise: amountPaise,
                          isIncome: isIncome,
                          masked: masked,
                        ),
                        if (needsReview) ...[
                          const SizedBox(height: KharchaSpacing.s4),
                          _ReviewPill(color: colors.semanticWarning),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (showDivider)
          Divider(
            height: 1,
            thickness: 1,
            indent: 68, // 16dp horizontal padding + 40dp avatar + 12dp gap
            color: colors.borderHairline,
          ),
      ],
    );
  }
}

class _ReviewPill extends StatelessWidget {
  final Color color;

  const _ReviewPill({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: KharchaSpacing.s8,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(KharchaRadius.pill),
      ),
      child: Text(
        'Review',
        style: KharchaTypography.labelCaps.copyWith(
          color: color,
          fontSize: 10,
          height: 1.2,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}
