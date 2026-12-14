import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_shell.dart';
import '../services/sdui_service.dart';
import '../theme/kharchalens_theme.dart';

/// Renders a list of Server-Driven UI [SduiSection]s on the Home screen
/// using Passbook/Cashew design tokens and WCAG-compliant touch targets.
class SduiSectionList extends ConsumerWidget {
  final List<SduiSection> sections;
  final void Function(SduiAction action)? onAction;

  const SduiSectionList({
    super.key,
    required this.sections,
    this.onAction,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (sections.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < sections.length; i++) ...[
          _SduiSectionCard(
            section: sections[i],
            onAction: (action) => _dispatchAction(context, ref, action),
          ),
          if (i < sections.length - 1) const SizedBox(height: KharchaSpacing.s12),
        ],
      ],
    );
  }

  void _dispatchAction(
    BuildContext context,
    WidgetRef ref,
    SduiAction action,
  ) {
    if (onAction != null) {
      onAction!(action);
      return;
    }

    switch (action.type) {
      case SduiActionType.navigateTab:
        final tabIndex = int.tryParse(action.target);
        if (tabIndex != null && tabIndex >= 0 && tabIndex <= 3) {
          ref.read(appTabIndexProvider.notifier).setTab(tabIndex);
        }
      case SduiActionType.filterLedger:
      case SduiActionType.openSheet:
        ref.read(appTabIndexProvider.notifier).setTab(1);
      case SduiActionType.none:
        break;
    }
  }
}

class _SduiSectionCard extends StatelessWidget {
  final SduiSection section;
  final void Function(SduiAction action) onAction;

  const _SduiSectionCard({
    required this.section,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    switch (section.type) {
      case SduiSectionType.heroBanner:
        return _buildHeroBanner(context);
      case SduiSectionType.kpiStrip:
        return _buildKpiStrip(context);
      case SduiSectionType.quickActions:
        return _buildQuickActions(context);
      case SduiSectionType.insightNudge:
        return _buildInsightNudge(context);
      case SduiSectionType.promoTip:
        return _buildPromoTip(context);
    }
  }

  Widget _buildHeroBanner(BuildContext context) {
    final colors = KharchaColors.of(context);
    final hasAction = section.action.type != SduiActionType.none;

    return Container(
      padding: const EdgeInsets.all(KharchaSpacing.s16),
      decoration: BoxDecoration(
        color: colors.surfacePrimary,
        borderRadius: BorderRadius.circular(KharchaRadius.heroCard),
        border: Border.all(color: colors.borderHairline),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (section.badge != null && section.badge!.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(bottom: KharchaSpacing.s8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: KharchaSpacing.s8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfacePrimary,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: colors.borderHairline),
                    ),
                    child: Text(
                      section.badge!,
                      style: KharchaTypography.labelMeta.copyWith(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                if (section.title.isNotEmpty)
                  Text(
                    section.title,
                    style: KharchaTypography.titleCard.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                if (section.subtitle.isNotEmpty) ...[
                  const SizedBox(height: KharchaSpacing.s4),
                  Text(
                    section.subtitle,
                    style: KharchaTypography.bodyDefault.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (hasAction) ...[
            const SizedBox(width: KharchaSpacing.s12),
            FilledButton.tonal(
              style: FilledButton.styleFrom(
                minimumSize: const Size(48, 48),
              ),
              onPressed: () => onAction(section.action),
              child: Text(
                section.action.label.isNotEmpty
                    ? section.action.label
                    : 'Open',
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildKpiStrip(BuildContext context) {
    final colors = KharchaColors.of(context);
    if (section.items.isEmpty) return const SizedBox.shrink();
    final visibleItems = section.items.take(3).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (section.title.isNotEmpty)
          Semantics(
            header: true,
            child: Padding(
              padding: const EdgeInsets.only(bottom: KharchaSpacing.s8),
              child: Text(
                section.title,
                style: KharchaTypography.labelCaps.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ),
          ),
        Row(
          children: [
            for (var i = 0; i < visibleItems.length; i++) ...[
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: KharchaSpacing.s12,
                    vertical: KharchaSpacing.s8,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfacePrimary,
                    borderRadius: BorderRadius.circular(KharchaRadius.heroCard),
                    border: Border.all(color: colors.borderHairline),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        visibleItems[i].label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: KharchaTypography.labelMeta.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: KharchaSpacing.s4),
                      Text(
                        visibleItems[i].value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KharchaTypography.moneyHero.copyWith(fontSize: 16).copyWith(
                          color: colors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (i < visibleItems.length - 1)
                const SizedBox(width: KharchaSpacing.s8),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildQuickActions(BuildContext context) {
    final colors = KharchaColors.of(context);
    if (section.items.isEmpty) return const SizedBox.shrink();

    return Wrap(
      spacing: KharchaSpacing.s8,
      runSpacing: KharchaSpacing.s8,
      children: [
        for (final item in section.items)
          ActionChip(
            materialTapTargetSize: MaterialTapTargetSize.padded,
            avatar: ExcludeSemantics(
              child: Icon(
                _iconFor(item.icon),
                size: 16,
                color: colors.brandPrimary,
              ),
            ),
            label: Text(item.label),
            onPressed: item.action.type == SduiActionType.none
                ? null
                : () => onAction(item.action),
          ),
      ],
    );
  }

  Widget _buildInsightNudge(BuildContext context) {
    final colors = KharchaColors.of(context);
    final hasAction = section.action.type != SduiActionType.none;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: KharchaSpacing.s12,
        vertical: KharchaSpacing.s12,
      ),
      decoration: BoxDecoration(
        color: colors.surfacePrimary,
        borderRadius: BorderRadius.circular(KharchaRadius.heroCard),
        border: Border.all(color: colors.borderHairline),
      ),
      child: Row(
        children: [
          ExcludeSemantics(
            child: Icon(
              Icons.insights_rounded,
              color: colors.brandPrimary,
              size: 20,
            ),
          ),
          const SizedBox(width: KharchaSpacing.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (section.title.isNotEmpty)
                  Text(
                    section.title,
                    style: KharchaTypography.titleCard.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                if (section.subtitle.isNotEmpty)
                  Text(
                    section.subtitle,
                    style: KharchaTypography.bodyDefault.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          if (hasAction)
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
              ),
              onPressed: () => onAction(section.action),
              child: Text(
                section.action.label.isNotEmpty
                    ? section.action.label
                    : 'View',
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPromoTip(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Container(
      padding: const EdgeInsets.all(KharchaSpacing.s12),
      decoration: BoxDecoration(
        color: colors.surfacePrimary,
        borderRadius: BorderRadius.circular(KharchaRadius.heroCard),
        border: Border.all(color: colors.borderHairline),
      ),
      child: Row(
        children: [
          ExcludeSemantics(
            child: Icon(
              Icons.info_outline_rounded,
              size: 18,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(width: KharchaSpacing.s12),
          Expanded(
            child: Text(
              section.subtitle.isNotEmpty ? section.subtitle : section.title,
              style: KharchaTypography.bodyDefault.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static IconData _iconFor(String name) {
    switch (name.trim().toLowerCase()) {
      case 'budget':
      case 'pie':
        return Icons.pie_chart_outline_rounded;
      case 'split':
      case 'group':
        return Icons.group_outlined;
      case 'ledger':
      case 'list':
        return Icons.receipt_long_outlined;
      case 'add':
        return Icons.add_circle_outline_rounded;
      default:
        return Icons.bolt_rounded;
    }
  }
}
