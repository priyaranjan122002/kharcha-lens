import 'package:flutter/material.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/utils/currency_formatter.dart';

/// Displays an Indian Rupee (`en-IN`) monetary figure from exact integer [paise].
///
/// - Enforces [FontFeature.tabularFigures] to prevent layout jitter.
/// - Renders fractional `.paise` smaller and muted on the same baseline.
/// - Prefixes `+` in [KharchaColors.semanticCredit] when [isIncome] is `true`.
/// - Masks digits as `₹•••••` when [masked] is `true`.
class RupeeAmountText extends StatelessWidget {
  final int paise;
  final bool isIncome;
  final bool? showSign;
  final bool showZeroPaise;
  final bool masked;
  final TextStyle? style;
  final Color? color;
  final TextAlign textAlign;
  final int maxLines;

  const RupeeAmountText({
    super.key,
    required this.paise,
    this.isIncome = false,
    this.showSign,
    this.showZeroPaise = false,
    this.masked = false,
    this.style,
    this.color,
    this.textAlign = TextAlign.end,
    this.maxLines = 1,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final effectiveShowSign = showSign ?? isIncome;

    final resolvedColor = color ??
        (isIncome && !masked ? colors.semanticCredit : colors.textPrimary);

    final baseStyle = (style ?? KharchaTypography.amountRow).copyWith(
      color: resolvedColor,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    if (masked) {
      return Text(
        formatRupees(
          paise,
          isIncome: isIncome,
          showSign: effectiveShowSign,
          masked: true,
        ),
        style: baseStyle,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
      );
    }

    final parts = formatRupeesParts(
      paise,
      isIncome: isIncome,
      showSign: effectiveShowSign,
    );
    final fractional = parts.fractional ?? (showZeroPaise ? '.00' : null);

    if (fractional == null) {
      return Text(
        '${parts.prefix}${parts.whole}',
        style: baseStyle,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
      );
    }

    final baseFontSize = baseStyle.fontSize ?? 15;
    final fractionalStyle = baseStyle.copyWith(
      fontSize: baseFontSize * 0.78,
      color: resolvedColor.withValues(alpha: 0.72),
    );

    return Text.rich(
      TextSpan(
        style: baseStyle,
        children: [
          TextSpan(text: '${parts.prefix}${parts.whole}'),
          TextSpan(text: fractional, style: fractionalStyle),
        ],
      ),
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
    );
  }
}
