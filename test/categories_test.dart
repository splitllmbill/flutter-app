import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:splitllm/core/constants/categories.dart';

void main() {
  group('Categories vocabulary', () {
    test('defaultCode is a real entry in the list', () {
      expect(Categories.all.contains(Categories.defaultCode), isTrue);
    });

    test('entries are unique and non-empty', () {
      expect(Categories.all.toSet().length, Categories.all.length);
      for (final category in Categories.all) {
        expect(category.trim(), isNotEmpty);
      }
    });

    test('stays in sync with the backend CATEGORIES list', () {
      // Mirror of app/services/category_service.py CATEGORIES. If this fails,
      // the Flutter and backend vocabularies have drifted — update both.
      const backend = [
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
      expect(Categories.all, backend);
    });

    test('every alias points at a real category', () {
      for (final category in Categories.all) {
        expect(Categories.normalize(category), category);
      }
      // Receipt-scanner output, Splitwise names and the app's older list.
      expect(Categories.normalize('Dining out'), 'Food');
      expect(Categories.normalize('gas/fuel'), 'Transport');
      expect(Categories.normalize('Medical expenses'), 'Health');
      expect(Categories.normalize('Music'), 'Entertainment');
      expect(Categories.normalize('Other'), 'General');
    });

    test('normalize is case-insensitive and safe on junk', () {
      expect(Categories.normalize('groceries'), 'Groceries');
      expect(Categories.normalize('  FOOD  '), 'Food');
      expect(Categories.normalize('Zorbing'), 'General');
      expect(Categories.normalize(''), 'General');
      expect(Categories.normalize(null), 'General');
    });

    test('every category has its own icon', () {
      final icons = <IconData>{};
      for (final category in Categories.all) {
        icons.add(Categories.iconFor(category));
      }
      expect(icons.length, Categories.all.length);
      // Unknown values still render something rather than throwing.
      expect(Categories.iconFor('Zorbing'), Categories.iconFor('General'));
    });
  });
}
