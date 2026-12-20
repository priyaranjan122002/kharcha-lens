import 'package:flutter/material.dart';
import 'package:kharcha_lens/app/theme/category_palette.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/theme/merchant_badges.dart';
import 'package:kharcha_lens/app/widgets/pressable_scale.dart';
import 'package:kharcha_lens/app/widgets/rupee_amount_text.dart';

/// A single transaction row styled to Kharcha's Atelier Ledger spec.
///
/// Wraps in [PressableScale] (`PressableMode.tint`) so full-width rows flash a
/// subtle `brandTint` overlay without layout jitter. Defaults to `iconCircle:
/// true` (`40×40` squircle + optional corner badge) and `showDivider: false`.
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
  final DateTime? date;
  final bool isSelected;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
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
    this.showDivider = false,
    this.dateLabel,
    this.date,
    this.isSelected = false,
    this.onTap,
    this.onLongPress,
    this.iconCircle = true,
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

  static const List<String> _months = [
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

  static String? _extractRailPill(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final lower = raw.toLowerCase();
    if (lower.contains('upi')) return 'UPI';
    if (lower.contains('card')) return 'Card';
    return null;
  }

  static String _formatRelativeTime(DateTime timestamp) {
    final diff = DateTime.now().difference(timestamp);
    if (diff.isNegative || diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays == 1) return 'Yesterday';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${timestamp.day} ${_months[timestamp.month - 1]}';
  }

  String _buildSubtitle(String formattedRail) {
    final timePart = date != null
        ? _formatRelativeTime(date!)
        : (iconCircle && dateLabel != null && dateLabel!.trim().isNotEmpty
            ? dateLabel!.trim()
            : '');
    final parts = <String>[
      category,
      if (timePart.isNotEmpty) timePart,
      if (formattedRail.isNotEmpty) formattedRail,
    ];
    return parts.join(' · ');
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
    final railPill = _extractRailPill(paymentRail);
    final subtitle = _buildSubtitle(formattedRail);

    final rowContent = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: KharchaSpacing.ledgerRow),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _buildLeadingSlot(colors, leadingColor, leadingIcon, railPill),
          const SizedBox(width: KharchaSpacing.s12),
          _buildMiddleColumn(context, colors, subtitle),
          const SizedBox(width: KharchaSpacing.s12),
          _buildTrailingColumn(colors, railPill),
          const SizedBox(width: KharchaSpacing.s16),
        ],
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        PressableScale(
          mode: PressableMode.tint,
          onTap: onTap,
          onLongPress: onLongPress,
          child: rowContent,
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

  Widget _buildLeadingSlot(
    KharchaColors colors,
    Color leadingColor,
    IconData leadingIcon,
    String? railPill,
  ) {
    if (!iconCircle) {
      return _LegacyRailLeading(
        colors: colors,
        dateLabel: dateLabel,
        leadingIcon: leadingIcon,
        leadingColor: leadingColor,
      );
    }

    return Padding(
      padding: const EdgeInsets.only(left: KharchaSpacing.s16),
      child: _SquircleLeading(
        colors: colors,
        leadingColor: leadingColor,
        leadingIcon: leadingIcon,
        isSelected: isSelected,
        needsReview: needsReview,
        railPill: railPill,
      ),
    );
  }

  Widget _buildMiddleColumn(
    BuildContext context,
    KharchaColors colors,
    String subtitle,
  ) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    return Expanded(
      flex: 2,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              merchant,
              style: KharchaTypography.titleCard.copyWith(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: colors.textPrimary,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: KharchaTypography.labelMeta.copyWith(
                color: colors.textSecondary,
                fontSize: 12,
              ),
              maxLines: textScale > 1.3 ? 2 : 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTrailingColumn(KharchaColors colors, String? railPill) {
    final pillLabel = needsReview ? 'Review' : railPill;

    return Flexible(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          RupeeAmountText(
            paise: amountPaise,
            isIncome: isIncome,
            masked: masked,
            style: KharchaTypography.amountRow.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: isIncome ? colors.semanticCredit : colors.textPrimary,
            ),
          ),
          if (pillLabel != null) ...[
            const SizedBox(height: 3),
            _TrailingPill(
              label: pillLabel,
              isWarning: needsReview,
              colors: colors,
            ),
          ],
        ],
      ),
    );
  }
}

class _LegacyRailLeading extends StatelessWidget {
  final KharchaColors colors;
  final String? dateLabel;
  final IconData leadingIcon;
  final Color leadingColor;

  const _LegacyRailLeading({
    required this.colors,
    required this.dateLabel,
    required this.leadingIcon,
    required this.leadingColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (dateLabel != null) ...[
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
        Icon(leadingIcon, size: 17, color: leadingColor),
      ],
    );
  }
}

class _SquircleLeading extends StatelessWidget {
  final KharchaColors colors;
  final Color leadingColor;
  final IconData leadingIcon;
  final bool isSelected;
  final bool needsReview;
  final String? railPill;

  const _SquircleLeading({
    required this.colors,
    required this.leadingColor,
    required this.leadingIcon,
    required this.isSelected,
    required this.needsReview,
    required this.railPill,
  });

  @override
  Widget build(BuildContext context) {
    final showBadge = !isSelected && (needsReview || railPill != null);

    return SizedBox(
      width: 40,
      height: 40,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            key: const Key('transaction_row_squircle'),
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: isSelected
                  ? colors.brandPrimary
                  : leadingColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: isSelected ? colors.brandPrimary : colors.borderHairline,
                width: 1,
              ),
            ),
            child: Icon(
              isSelected ? Icons.check_rounded : leadingIcon,
              size: 20,
              color: isSelected ? colors.brandOnPrimary : leadingColor,
            ),
          ),
          if (showBadge)
            Positioned(
              right: -2,
              bottom: -2,
              child: _CornerBadge(
                colors: colors,
                needsReview: needsReview,
                railPill: railPill,
              ),
            ),
        ],
      ),
    );
  }
}

class _CornerBadge extends StatelessWidget {
  final KharchaColors colors;
  final bool needsReview;
  final String? railPill;

  const _CornerBadge({
    required this.colors,
    required this.needsReview,
    required this.railPill,
  });

  @override
  Widget build(BuildContext context) {
    final icon = needsReview
        ? Icons.warning_amber_rounded
        : (railPill == 'Card'
            ? Icons.credit_card_rounded
            : Icons.qr_code_2_rounded);

    return Container(
      key: needsReview ? const Key('transaction_row_review_badge') : null,
      width: 16,
      height: 16,
      decoration: BoxDecoration(
        color: colors.surfacePrimary,
        shape: BoxShape.circle,
        border: Border.all(
          color: needsReview ? colors.semanticWarning : colors.borderHairline,
          width: 1,
        ),
      ),
      child: Icon(
        icon,
        size: 10,
        color: needsReview ? colors.semanticWarning : colors.textSecondary,
      ),
    );
  }
}

class _TrailingPill extends StatelessWidget {
  final String label;
  final bool isWarning;
  final KharchaColors colors;

  const _TrailingPill({
    required this.label,
    required this.isWarning,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    final fg = isWarning ? colors.semanticWarning : colors.textSecondary;
    final bg = isWarning
        ? colors.semanticWarning.withValues(alpha: 0.14)
        : colors.surfaceSubtle;
    final border = isWarning
        ? colors.semanticWarning.withValues(alpha: 0.35)
        : colors.borderHairline;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(KharchaRadius.pill),
        border: Border.all(color: border, width: 0.75),
      ),
      child: Text(
        label,
        maxLines: 1,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          height: 1.15,
          color: fg,
        ),
      ),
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
