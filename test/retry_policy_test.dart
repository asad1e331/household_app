import 'package:flutter_test/flutter_test.dart';
import 'package:household_app/retry_policy.dart';

void main() {
  final start = DateTime.utc(2026);

  test('delay doubles and then stops', () {
    expect(
      [1, 2, 3, 4, 5].map((n) => backoffDelay(n)?.inSeconds).toList(),
      [2, 4, 8, 16, null],
    );
  });

  test('item is not sent before its delay has passed', () {
    final item = afterFailure({'id': '1', 'attempts': 0}, start);
    expect(isDue(item, start.add(const Duration(seconds: 1))), isFalse);
    expect(isDue(item, start.add(const Duration(seconds: 2))), isTrue);
  });

  test('fifth failure marks the item as failed for good', () {
    var item = <String, dynamic>{'id': '1', 'attempts': 0};
    for (var i = 0; i < maxSyncAttempts; i++) {
      expect(isFailed(item), isFalse);
      item = afterFailure(item, start);
    }
    expect(item['attempts'], 5);
    expect(isFailed(item), isTrue);
    expect(isDue(item, start.add(const Duration(days: 1))), isFalse);
  });
}
