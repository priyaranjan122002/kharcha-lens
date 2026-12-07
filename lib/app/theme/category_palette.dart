import 'package:flutter/material.dart';

/// Desaturated Light & Dark OLED visual metadata for a KharchaLens category.
@immutable
class CategoryMeta {
  final String name;
  final Color lightColor;
  final Color darkColor;
  final IconData icon;

  const CategoryMeta({
    required this.name,
    required this.lightColor,
    required this.darkColor,
    required this.icon,
  });

  Color colorFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkColor : lightColor;

  Color color(BuildContext context) =>
      colorFor(Theme.of(context).brightness);
}

/// Canonical desaturated category palette (zero emoji slop, crisp vector icons).
abstract final class CategoryPalette {
  static const CategoryMeta foodAndDining = CategoryMeta(
    name: 'Food & Dining',
    lightColor: Color(0xFFA9502F),
    darkColor: Color(0xFFE08A63),
    icon: Icons.restaurant_rounded,
  );

  static const CategoryMeta groceriesAndEssentials = CategoryMeta(
    name: 'Groceries & Essentials',
    lightColor: Color(0xFF4F6B4A),
    darkColor: Color(0xFF8FB08A),
    icon: Icons.shopping_basket_rounded,
  );

  static const CategoryMeta transportAndFuel = CategoryMeta(
    name: 'Transport & Fuel',
    lightColor: Color(0xFF2B5FA8),
    darkColor: Color(0xFF7FB2F0),
    icon: Icons.directions_car_rounded,
  );

  static const CategoryMeta billsAndUtilities = CategoryMeta(
    name: 'Bills & Utilities',
    lightColor: Color(0xFF6B4FA0),
    darkColor: Color(0xFFB39BE0),
    icon: Icons.receipt_long_rounded,
  );

  static const CategoryMeta shoppingAndLifestyle = CategoryMeta(
    name: 'Shopping & Lifestyle',
    lightColor: Color(0xFFA63D63),
    darkColor: Color(0xFFE080A2),
    icon: Icons.shopping_bag_rounded,
  );

  static const CategoryMeta subscriptions = CategoryMeta(
    name: 'Subscriptions',
    lightColor: Color(0xFF4A5A80),
    darkColor: Color(0xFF94A6CC),
    icon: Icons.autorenew_rounded,
  );

  static const CategoryMeta health = CategoryMeta(
    name: 'Health',
    lightColor: Color(0xFF7A3E52),
    darkColor: Color(0xFFD08FA4),
    icon: Icons.medical_services_rounded,
  );

  static const CategoryMeta income = CategoryMeta(
    name: 'Income',
    lightColor: Color(0xFF1B6B4A),
    darkColor: Color(0xFF6ED3A8),
    icon: Icons.south_west_rounded,
  );

  static const CategoryMeta transfer = CategoryMeta(
    name: 'Transfer',
    lightColor: Color(0xFF475569),
    darkColor: Color(0xFF94A3B8),
    icon: Icons.swap_horiz_rounded,
  );

  static const CategoryMeta uncategorized = CategoryMeta(
    name: 'Uncategorized',
    lightColor: Color(0xFF6B7280),
    darkColor: Color(0xFF8B949E),
    icon: Icons.sell_rounded,
  );

  static const List<CategoryMeta> all = [
    foodAndDining,
    groceriesAndEssentials,
    transportAndFuel,
    billsAndUtilities,
    shoppingAndLifestyle,
    subscriptions,
    health,
    income,
    transfer,
    uncategorized,
  ];

  static final Map<String, CategoryMeta> _byNormalizedName = {
    'food & dining': foodAndDining,
    'food': foodAndDining,
    'dining': foodAndDining,
    'groceries & essentials': groceriesAndEssentials,
    'groceries': groceriesAndEssentials,
    'transport & fuel': transportAndFuel,
    'transport': transportAndFuel,
    'travel': transportAndFuel,
    'bills & utilities': billsAndUtilities,
    'bills': billsAndUtilities,
    'utilities': billsAndUtilities,
    'shopping & lifestyle': shoppingAndLifestyle,
    'shopping': shoppingAndLifestyle,
    'subscriptions': subscriptions,
    'subscription': subscriptions,
    'health': health,
    'medical': health,
    'pharmacy': health,
    'income': income,
    'salary': income,
    'refund': income,
    'transfer': transfer,
    'uncategorized': uncategorized,
    'other': uncategorized,
    'other / uncategorized': uncategorized,
  };

  /// Looks up [CategoryMeta] for [category], falling back to [uncategorized].
  static CategoryMeta of(String? category) {
    if (category == null) return uncategorized;
    final key = category.trim().toLowerCase();
    return _byNormalizedName[key] ?? uncategorized;
  }
}
