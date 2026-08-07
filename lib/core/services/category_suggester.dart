import 'dart:async';

import 'api_client.dart';

/// A guessed category, and where the guess came from.
class CategorySuggestion {
  final String category;

  /// 'you' — your own past choices; 'community' — what everyone files this
  /// under; 'keyword' — the built-in seed table.
  final String source;
  final double confidence;

  const CategorySuggestion({
    required this.category,
    required this.source,
    this.confidence = 0,
  });

  static CategorySuggestion? fromJson(Map<String, dynamic> json) {
    final category = json['category'];
    if (category == null || '$category'.isEmpty) return null;
    return CategorySuggestion(
      category: '$category',
      source: '${json['source'] ?? 'keyword'}',
      confidence: (json['confidence'] ?? 0).toDouble(),
    );
  }

  /// Shown under the picker, so an auto-filled category is never a mystery.
  String get explanation {
    switch (source) {
      case 'you':
        return 'You usually file this under $category';
      case 'community':
        return 'Most people file this under $category';
      default:
        return 'Suggested: $category';
    }
  }
}

/// Guesses an expense's category from its title.
///
/// The table lives on the backend and grows with every expense anyone saves,
/// so it is asked rather than mirrored here — a copy in the app would drift
/// the moment somebody categorised something new.
class CategorySuggester {
  static const Duration _idleDelay = Duration(milliseconds: 450);
  static const int _minLength = 3;

  final ApiClient _api;
  Timer? _debounce;
  int _requestId = 0;

  CategorySuggester(this._api);

  void dispose() => _debounce?.cancel();

  /// Ask once the typing stops, and only deliver the answer if the title has
  /// not moved on since.
  void onTitleChanged(
    String title,
    void Function(CategorySuggestion suggestion) onSuggestion,
  ) {
    _debounce?.cancel();
    if (title.trim().length < _minLength) return;

    _debounce = Timer(_idleDelay, () async {
      final requestId = ++_requestId;
      final suggestion = await suggest(title);
      if (suggestion != null && requestId == _requestId) {
        onSuggestion(suggestion);
      }
    });
  }

  Future<CategorySuggestion?> suggest(String title) async {
    try {
      final response = await _api.get(
        '/db/expense/category-suggestion',
        queryParameters: {'name': title.trim()},
      );
      return CategorySuggestion.fromJson(Map<String, dynamic>.from(response.data));
    } catch (_) {
      // No guess is fine — the picker keeps whatever it had.
      return null;
    }
  }
}
