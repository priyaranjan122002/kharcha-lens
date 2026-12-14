import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_shell.dart';
import '../services/sdui_service.dart';

/// Renders a list of Server-Driven UI [SduiSection]s on the Home screen.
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
          if (i < sections.length - 1) const SizedBox(height: 12),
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

  Color _resolveAccent(BuildContext context) {
    final hex = section.accentHex;
    if (hex != null && hex.isNotEmpty) {
      final cleaned = hex.replaceFirst('#', '');
      final value = int.tryParse(
        cleaned.length == 6 ? 'FF$cleaned' : cleaned,
        radix: 16,
      );
      if (value != null) return Color(value);
    }
    return Theme.of(context).colorScheme.primary;
  }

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
    final theme = Theme.of(context);
    final accent = _resolveAccent(context);
    final hasAction = section.action.type != SduiActionType.none;

    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: hasAction ? () => onAction(section.action) : null,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              accent.withValues(alpha: 0.14),
              theme.colorScheme.surfaceContainerHigh.withValues(alpha: 0.92),
            ],
          ),
          border: Border.all(
            color: accent.withValues(alpha: 0.24),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (section.badge != null && section.badge!.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        section.badge!,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: accent,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  if (section.title.isNotEmpty)
                    Text(
                      section.title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  if (section.subtitle.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      section.subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (hasAction) ...[
              const SizedBox(width: 12),
              FilledButton.tonal(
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
      ),
    );
  }

  Widget _buildKpiStrip(BuildContext context) {
    final theme = Theme.of(context);
    if (section.items.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (section.title.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              section.title,
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        Row(
          children: [
            for (var i = 0; i < section.items.length; i++) ...[
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: theme.colorScheme.outlineVariant
                          .withValues(alpha: 0.4),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        section.items[i].label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        section.items[i].value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontFamily: 'SpaceMono',
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (i < section.items.length - 1) const SizedBox(width: 8),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildQuickActions(BuildContext context) {
    final theme = Theme.of(context);
    if (section.items.isEmpty) return const SizedBox.shrink();

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final item in section.items)
          ActionChip(
            avatar: Icon(
              _iconFor(item.icon),
              size: 16,
              color: theme.colorScheme.primary,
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
    final theme = Theme.of(context);
    final accent = _resolveAccent(context);
    final hasAction = section.action.type != SduiActionType.none;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.28)),
      ),
      child: Row(
        children: [
          Icon(Icons.auto_awesome_rounded, color: accent, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (section.title.isNotEmpty)
                  Text(
                    section.title,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                if (section.subtitle.isNotEmpty)
                  Text(
                    section.subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          if (hasAction)
            TextButton(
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
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.tips_and_updates_outlined,
            size: 18,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              section.subtitle.isNotEmpty ? section.subtitle : section.title,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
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
