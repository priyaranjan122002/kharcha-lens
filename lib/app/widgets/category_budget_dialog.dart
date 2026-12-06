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
            title: Text(
              existing == null
                  ? 'Add Category Budget'
                  : 'Edit Category Budget',
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Monthly spending cap for $periodMonth.',
                    style: KharchaTypography.labelMeta.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: KharchaSpacing.s12),
                  DropdownButtonFormField<String>(
                    initialValue: selectedCategory,
                    decoration: const InputDecoration(
                      labelText: 'Category',
                      border: OutlineInputBorder(),
                    ),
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
                    decoration: InputDecoration(
                      labelText: 'Monthly Limit',
                      prefixText: '₹ ',
                      hintText: 'e.g. 5000',
                      errorText: errorText,
                      border: const OutlineInputBorder(),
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
                  child: const Text('Delete'),
                ),
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Cancel'),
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
