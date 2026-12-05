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
    lightColor: Color(0xFFD97742),
    darkColor: Color(0xFFE89262),
    icon: Icons.restaurant_rounded,
  );

  static const CategoryMeta groceriesAndEssentials = CategoryMeta(
    name: 'Groceries & Essentials',
    lightColor: Color(0xFF2E8B6E),
    darkColor: Color(0xFF49B591),
    icon: Icons.shopping_basket_rounded,
  );

  static const CategoryMeta transportAndFuel = CategoryMeta(
    name: 'Transport & Fuel',
    lightColor: Color(0xFF3B76D6),
    darkColor: Color(0xFF639BFF),
    icon: Icons.directions_car_rounded,
  );

  static const CategoryMeta billsAndUtilities = CategoryMeta(
    name: 'Bills & Utilities',
    lightColor: Color(0xFF7C5CBF),
    darkColor: Color(0xFFA388E6),
    icon: Icons.receipt_long_rounded,
  );

  static const CategoryMeta shoppingAndLifestyle = CategoryMeta(
    name: 'Shopping & Lifestyle',
    lightColor: Color(0xFFC75B8A),
    darkColor: Color(0xFFE57FA9),
    icon: Icons.shopping_bag_rounded,
  );

  static const CategoryMeta subscriptions = CategoryMeta(
    name: 'Subscriptions',
    lightColor: Color(0xFF5B6AD0),
    darkColor: Color(0xFF8191F5),
    icon: Icons.autorenew_rounded,
  );

  static const CategoryMeta health = CategoryMeta(
    name: 'Health',
    lightColor: Color(0xFFBF4E5A),
    darkColor: Color(0xFFE27883),
    icon: Icons.medical_services_rounded,
  );

  static const CategoryMeta income = CategoryMeta(
    name: 'Income',
    lightColor: Color(0xFF0E8A5D),
    darkColor: Color(0xFF34D399),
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
