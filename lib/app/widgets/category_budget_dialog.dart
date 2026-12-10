import 'package:flutter/material.dart';

import '../data/repositories/transaction_repository.dart';
import '../theme/category_palette.dart';
import '../theme/kharchalens_theme.dart';

/// Opens a dialog to add, edit, or delete a per-category monthly budget cap
/// for [period] using [repo.upsertBudget] and [repo.deleteBudget].
Future<void> showCategoryBudgetDialog(
  BuildContext context, {
  required TransactionRepository repo,
  required ({int year, int month}) period,
  BudgetRecord? existing,
}) async {
  final periodMonth =
      '${period.year.toString().padLeft(4, '0')}-${period.month.toString().padLeft(2, '0')}';

  final categories = CategoryPalette.all
      .where((c) => c.name != CategoryPalette.income.name)
      .map((c) => c.name)
      .toList();

  var selectedCategory = existing?.category ?? categories.first;
  if (!categories.contains(selectedCategory)) {
    categories.insert(0, selectedCategory);
  }

  final initialRupees =
      existing != null ? (existing.limitPaise / 100).round().toString() : '';
  final controller = TextEditingController(text: initialRupees);

  await showDialog<void>(
    context: context,
    builder: (dialogContext) {
      String? errorText;
      return StatefulBuilder(
        builder: (context, setState) {
          final colors = KharchaColors.of(context);
          return AlertDialog(
            backgroundColor: colors.surfaceElevated,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(KharchaRadius.heroCard),
              side: BorderSide(color: colors.borderHairline),
            ),
            title: Text(
              existing == null
                  ? 'Add category budget'
                  : 'Edit category budget',
              style: KharchaTypography.titleSection.copyWith(
                color: colors.textPrimary,
              ),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Monthly cap for $periodMonth.',
                    style: KharchaTypography.labelMeta.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: KharchaSpacing.s12),
                  DropdownButtonFormField<String>(
                    initialValue: selectedCategory,
                    isExpanded: true,
                    decoration: _fieldDecoration(colors, label: 'CATEGORY'),
                    items: [
                      for (final cat in categories)
                        DropdownMenuItem<String>(
                          value: cat,
                          child: Text(cat),
                        ),
                    ],
                    onChanged: existing != null
                        ? null
                        : (value) {
                            if (value != null) {
                              setState(() => selectedCategory = value);
                            }
                          },
                  ),
                  const SizedBox(height: KharchaSpacing.s12),
                  TextField(
                    controller: controller,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    autofocus: true,
                    style: KharchaTypography.amountRow.copyWith(
                      color: colors.textPrimary,
                    ),
                    decoration: _fieldDecoration(
                      colors,
                      label: 'MONTHLY LIMIT',
                      hint: 'e.g. 5000',
                      prefixText: '₹ ',
                      errorText: errorText,
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              if (existing != null)
                TextButton(
                  onPressed: () {
                    repo.deleteBudget(existing.id);
                    Navigator.of(dialogContext).pop();
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: colors.semanticDebitAlert,
                  ),
                  child: Text(
                    'Delete',
                    style: KharchaTypography.labelMeta.copyWith(
                      color: colors.semanticDebitAlert,
                    ),
                  ),
                ),
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(
                  'Cancel',
                  style: KharchaTypography.labelMeta.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ),
              FilledButton(
                onPressed: () {
                  final parsed = double.tryParse(
                    controller.text.trim().replaceAll(',', ''),
                  );
                  if (parsed == null || parsed <= 0) {
                    setState(() {
                      errorText = 'Enter a valid amount greater than 0';
                    });
                    return;
                  }
                  final limitPaise = (parsed * 100).round();
                  final slug = selectedCategory
                      .toLowerCase()
                      .replaceAll(RegExp(r'[^a-z0-9]+'), '_');
                  final id = existing?.id ?? 'budget_cat_${slug}_$periodMonth';
                  repo.upsertBudget(
                    BudgetRecord(
                      id: id,
                      category: selectedCategory,
                      limitPaise: limitPaise,
                      periodMonth: periodMonth,
                    ),
                  );
                  Navigator.of(dialogContext).pop();
                },
                style: FilledButton.styleFrom(
                  backgroundColor: colors.brandPrimary,
                  foregroundColor: colors.brandOnPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius:
                        BorderRadius.circular(KharchaRadius.button),
                  ),
                ),
                child: const Text('Save'),
              ),
            ],
          );
        },
      );
    },
  );
  controller.dispose();
}

InputDecoration _fieldDecoration(
  KharchaColors colors, {
  required String label,
  String? hint,
  String? prefixText,
  String? errorText,
}) {
  return InputDecoration(
    labelText: label,
    labelStyle: KharchaTypography.labelCaps.copyWith(
      color: colors.textTertiary,
    ),
    floatingLabelStyle: KharchaTypography.labelCaps.copyWith(
      color: colors.textTertiary,
    ),
    hintText: hint,
    prefixText: prefixText,
    errorText: errorText,
    filled: true,
    fillColor: colors.surfacePrimary,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(
      horizontal: KharchaSpacing.s12,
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
  );
}
