import 'package:flutter_test/flutter_test.dart';
import 'package:splitllm/core/utils/helpers.dart';

void main() {
  group('asMapList', () {
    test('converts a JSON list of objects into typed maps', () {
      final result = asMapList([
        {'id': 1},
        {'id': 2},
      ]);
      expect(result, hasLength(2));
      expect(result.first['id'], 1);
    });

    test('yields an empty list for anything that is not a list of objects', () {
      // A malformed response should render an empty screen, not throw inside
      // setState where there is no recovery.
      expect(asMapList(null), isEmpty);
      expect(asMapList('nope'), isEmpty);
      expect(asMapList({'not': 'a list'}), isEmpty);
      expect(asMapList([1, 'two']), isEmpty);
    });
  });
}
