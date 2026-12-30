import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:household_app/photo_compressor.dart';

void main() {
  test('keeps trying until the result is under the limit', () async {
    var calls = 0;
    final result = await compressUnderLimit((side, quality) async {
      calls++;
      return Uint8List(calls < 3 ? 500000 : 100000);
    });
    expect(calls, 3);
    expect(result.length, lessThan(maxPhotoBytes));
  });

  test('never returns a photo over the limit', () {
    expect(
      compressUnderLimit((side, quality) async => Uint8List(500000)),
      throwsException,
    );
  });
}
