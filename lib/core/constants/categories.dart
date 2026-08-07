import 'package:flutter/material.dart';

/// The one expense-category vocabulary.
///
/// Kept in sync with the backend's `category_service.CATEGORIES` (also served
/// at `GET /db/categories`). The app used to carry two different lists plus a
/// third in the receipt-scanner prompt, which is why scanned receipts needed
/// hand-mapping onto something the picker recognised.
class Categories {
  Categories._();

  static const String defaultCode = 'General';

  static const List<String> all = [
    'General',
    'Food',
    'Groceries',
    'Transport',
    'Travel',
    'Accommodation',
    'Shopping',
    'Entertainment',
    'Utilities',
    'Health',
  ];

  /// Older spellings, Splitwise's names and receipt-scanner output.
  static const Map<String, String> _aliases = {
    'other': 'General',
    'misc': 'General',
    'miscellaneous': 'General',
    'uncategorized': 'General',
    'uncategorised': 'General',
    'dining out': 'Food',
    'dining': 'Food',
    'restaurant': 'Food',
    'eating out': 'Food',
    'liquor': 'Food',
    'grocery': 'Groceries',
    'household supplies': 'Groceries',
    'supplies': 'Groceries',
    'taxi': 'Transport',
    'cab': 'Transport',
    'car': 'Transport',
    'gas/fuel': 'Transport',
    'fuel': 'Transport',
    'petrol': 'Transport',
    'parking': 'Transport',
    'bus/train': 'Transport',
    'bus': 'Transport',
    'train': 'Transport',
    'transportation': 'Transport',
    'plane': 'Travel',
    'flight': 'Travel',
    'flights': 'Travel',
    'trip': 'Travel',
    'vacation': 'Travel',
    'hotel': 'Accommodation',
    'rent': 'Accommodation',
    'lodging': 'Accommodation',
    'stay': 'Accommodation',
    'home': 'Accommodation',
    'airbnb': 'Accommodation',
    'clothing': 'Shopping',
    'clothes': 'Shopping',
    'gifts': 'Shopping',
    'electronics': 'Shopping',
    'music': 'Entertainment',
    'movies': 'Entertainment',
    'games': 'Entertainment',
    'sports': 'Entertainment',
    'activities': 'Entertainment',
    'electricity': 'Utilities',
    'water': 'Utilities',
    'internet': 'Utilities',
    'phone': 'Utilities',
    'tv/phone/internet': 'Utilities',
    'bills': 'Utilities',
    'medical expenses': 'Health',
    'medical': 'Health',
    'pharmacy': 'Health',
    'doctor': 'Health',
    'insurance': 'Health',
  };

  /// Fold any spelling onto the canonical list.
  static String normalize(String? value) {
    final raw = (value ?? '').trim();
    if (raw.isEmpty) return defaultCode;
    for (final category in all) {
      if (category.toLowerCase() == raw.toLowerCase()) return category;
    }
    return _aliases[raw.toLowerCase()] ?? defaultCode;
  }

  static const Map<String, IconData> _icons = {
    'General': Icons.receipt,
    'Food': Icons.restaurant,
    'Groceries': Icons.local_grocery_store,
    'Transport': Icons.directions_car,
    'Travel': Icons.flight,
    'Accommodation': Icons.hotel,
    'Shopping': Icons.shopping_bag,
    'Entertainment': Icons.movie,
    'Utilities': Icons.bolt,
    'Health': Icons.medical_services,
  };

  static IconData iconFor(String? category) =>
      _icons[normalize(category)] ?? Icons.receipt;
}
