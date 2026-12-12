import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// The fake backend's file storage (profile photos and other uploads).
///
/// A real backend would put uploads in object storage and hand back a URL;
/// here they are written to the app's support folder and the API returns the
/// file's absolute path, which `AppImage` shows like any other picture.
/// Files survive restarts along with the rest of the mock data.
class MockMediaStore {
  MockMediaStore({Future<Directory> Function()? root})
    : _root = root ?? _defaultRoot;

  final Future<Directory> Function() _root;

  static Future<Directory> _defaultRoot() async =>
      Directory('${(await getApplicationSupportDirectory()).path}/mock_media');

  /// Largest upload accepted (5 MB).
  static const int maxBytes = 5 * 1024 * 1024;

  /// Writes [bytes] as [name] and returns its path.
  Future<String> save(String name, List<int> bytes) async {
    if (name.isEmpty || name.contains('/') || name.startsWith('.')) {
      throw ArgumentError.value(name, 'name', 'must be a plain file name');
    }
    final dir = await _root();
    await dir.create(recursive: true);
    final file = File('${dir.path}/$name');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  /// Deletes an upload. Anything outside the store (bundled assets, URLs)
  /// is left alone, so this is safe to call with any avatar value.
  Future<void> delete(String? path) async {
    // Assets and URLs were never uploaded: nothing to look up.
    if (path == null || !path.startsWith('/')) return;
    final dir = await _root();
    // Only files directly inside the store: no `..` escapes, no folders.
    if (!path.startsWith('${dir.path}/')) return;
    final name = path.substring(dir.path.length + 1);
    if (name.isEmpty || name.contains('/') || name.startsWith('.')) return;
    final file = File(path);
    if (file.existsSync()) await file.delete();
  }

  /// Whether [bytes] start like a PNG or JPEG.
  static bool isImage(List<int> bytes) {
    bool startsWith(List<int> magic) =>
        bytes.length >= magic.length &&
        Iterable<int>.generate(magic.length).every((i) => bytes[i] == magic[i]);
    return startsWith(const [0x89, 0x50, 0x4E, 0x47]) ||
        startsWith(const [0xFF, 0xD8, 0xFF]);
  }
}
