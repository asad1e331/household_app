import 'dart:io';

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';

import 'photo_compressor.dart';
import 'visit_photo.dart';

class PhotoService {
  PhotoService(this.root);

  final Directory root; // app documents directory
  final _picker = ImagePicker();

  File fileFor(VisitPhoto photo) => File('${root.path}/${photo.path}');

  /// Opens the camera. Returns null if the user cancels.
  Future<File?> capture() async {
    final picked = await _picker.pickImage(source: ImageSource.camera);
    return picked == null ? null : File(picked.path);
  }

  /// Compresses first, so only the small file is ever stored.
  Future<VisitPhoto> save(File original, String householdId) async {
    final bytes = await compressUnderLimit(
      (side, quality) => FlutterImageCompress.compressWithFile(
        original.absolute.path,
        minWidth: side,
        minHeight: side,
        quality: quality,
        format: CompressFormat.jpeg,
      ),
    );

    final id = DateTime.now().microsecondsSinceEpoch.toString();
    final photo = VisitPhoto(
      id: id,
      householdId: householdId,
      path: 'visit_photos/$id.jpg',
      bytes: bytes.length,
    );
    final file = fileFor(photo);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);

    // Remove the camera's temporary original.
    try {
      await original.delete();
    } on FileSystemException {
      // The system clears its cache later.
    }
    return photo;
  }

  Future<void> delete(VisitPhoto photo) async {
    final file = fileFor(photo);
    if (await file.exists()) await file.delete();
  }
}
