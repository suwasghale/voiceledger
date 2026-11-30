import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Where a receipt photo comes from.
enum PhotoSource {
  /// Take a new photo with the camera.
  camera,

  /// Choose an existing photo.
  gallery,
}

/// Receipt photos. An interface so tests can fake it.
abstract interface class PhotoService {
  /// Lets the user take/choose a photo and stores it; returns the stored
  /// file path, or null if the user cancelled.
  Future<String?> takeReceipt(PhotoSource source);

  /// Deletes a stored receipt file (missing files are ignored).
  Future<void> delete(String path);
}

/// [PhotoService] with the official `image_picker` and `path_provider`
/// packages.
///
/// image_picker opens Android's camera app (no CAMERA permission needed,
/// because the camera app takes the picture, not us) and returns a file in
/// a *cache* folder that Android may empty at any time. So we **copy** it
/// into the app's private documents folder (`.../app_flutter/receipts/`),
/// and only that path goes into the database.
class PlatformPhotoService implements PhotoService {
  /// Creates the service. Tests can pass a different documents folder.
  PlatformPhotoService({
    ImagePicker? picker,
    Future<Directory> Function()? documents,
  }) : _picker = picker ?? ImagePicker(),
       _documents = documents ?? getApplicationDocumentsDirectory;

  final ImagePicker _picker;
  final Future<Directory> Function() _documents;

  @override
  Future<String?> takeReceipt(PhotoSource source) async {
    final XFile? picked = await _picker.pickImage(
      source: source == PhotoSource.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      // A receipt does not need 12 megapixels: smaller files, same detail.
      maxWidth: 1600,
      imageQuality: 80,
    );
    if (picked == null) return null; // user pressed Back
    return saveReceipt(picked.path);
  }

  /// Copies [sourcePath] into `documents/receipts/` with a unique name.
  @visibleForTesting
  Future<String> saveReceipt(String sourcePath) async {
    final Directory folder = Directory(
      p.join((await _documents()).path, 'receipts'),
    );
    await folder.create(recursive: true);
    final String ext = p.extension(sourcePath).isEmpty
        ? '.jpg'
        : p.extension(sourcePath);
    final String name = 'receipt_${DateTime.now().microsecondsSinceEpoch}$ext';
    final File copy = await File(sourcePath).copy(p.join(folder.path, name));
    return copy.path;
  }

  @override
  Future<void> delete(String path) async {
    final File file = File(path);
    if (await file.exists()) await file.delete();
  }
}
