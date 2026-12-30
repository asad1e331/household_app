import 'dart:typed_data';

/// Every stored photo is smaller than this (under 200KB in either unit).
const maxPhotoBytes = 200 * 1000;

const photoSides = [1600, 1280, 1024, 800, 640, 480, 320];
const photoQualities = [80, 65, 50, 35];

typedef Encoder = Future<Uint8List?> Function(int side, int quality);

/// Tries lower quality first, then a smaller size, until the result fits.
Future<Uint8List> compressUnderLimit(Encoder encode) async {
  for (final side in photoSides) {
    for (final quality in photoQualities) {
      final bytes = await encode(side, quality);
      if (bytes == null || bytes.isEmpty) {
        throw Exception('Could not compress the photo');
      }
      if (bytes.length < maxPhotoBytes) return bytes;
    }
  }
  throw Exception('Photo is still over 200KB');
}
