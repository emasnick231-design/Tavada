import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:meta/meta.dart';

/// One stored response. [body] is the JSON-encoded payload, so every read
/// decodes its own copy and no caller can mutate what another one sees.
@immutable
class CacheEntry {
  const CacheEntry({
    required this.key,
    required this.statusCode,
    required this.body,
    required this.storedAt,
    this.keepOnWrite = false,
  });

  factory CacheEntry.fromJson(Map<String, dynamic> json) => CacheEntry(
    key: json['key'] as String,
    statusCode: json['status'] as int,
    body: json['body'] as String,
    storedAt: DateTime.fromMillisecondsSinceEpoch(json['stored_at'] as int),
    keepOnWrite: json['keep_on_write'] as bool? ?? false,
  );

  final String key;
  final int statusCode;
  final String body;
  final DateTime storedAt;

  /// Survives [CacheStore.removeVolatile] (reference data).
  final bool keepOnWrite;

  Duration ageAt(DateTime now) => now.difference(storedAt);

  Map<String, dynamic> toJson() => {
    'key': key,
    'status': statusCode,
    'body': body,
    'stored_at': storedAt.millisecondsSinceEpoch,
    'keep_on_write': keepOnWrite,
  };
}

/// Storage behind the response cache.
abstract interface class CacheStore {
  Future<CacheEntry?> read(String key);
  Future<void> write(CacheEntry entry);

  /// Drops every entry that is not [CacheEntry.keepOnWrite].
  Future<void> removeVolatile();
  Future<void> clear();
}

/// Bounded in-memory LRU store.
class MemoryCacheStore implements CacheStore {
  MemoryCacheStore({this.maxEntries = 256})
    : assert(maxEntries > 0, 'maxEntries must be positive');

  final int maxEntries;

  // Insertion-ordered: moving an entry to the end on every read makes the
  // first key the least recently used one.
  final LinkedHashMap<String, CacheEntry> _entries = LinkedHashMap();

  @visibleForTesting
  int get length => _entries.length;

  @override
  Future<CacheEntry?> read(String key) async {
    final entry = _entries.remove(key);
    if (entry != null) _entries[key] = entry;
    return entry;
  }

  @override
  Future<void> write(CacheEntry entry) async {
    _entries
      ..remove(entry.key)
      ..[entry.key] = entry;
    while (_entries.length > maxEntries) {
      _entries.remove(_entries.keys.first);
    }
  }

  @override
  Future<void> removeVolatile() async =>
      _entries.removeWhere((_, e) => !e.keepOnWrite);

  @override
  Future<void> clear() async => _entries.clear();
}

/// One JSON file per entry, named after a stable hash of its key.
///
/// The name also says whether the entry survives writes (`k_`) or not
/// (`v_`), so invalidation is a directory listing rather than a read of
/// every file. Any I/O problem is treated as a miss: a broken cache must
/// never break a request. The OS may purge the directory at any time; it is
/// simply created again.
///
/// Not safe for overlapping calls on the same key: `ResponseCache` runs
/// them one at a time.
class FileCacheStore implements CacheStore {
  FileCacheStore(this._directory, {this.maxEntries = 400})
    : assert(maxEntries > 0, 'maxEntries must be positive');

  final Future<Directory> Function() _directory;
  final int maxEntries;
  Directory? _dir;

  /// Files on disk, counted on the first write after a launch, clear or
  /// invalidation; avoids listing the directory on every write.
  int? _count;
  int _tempSeq = 0;

  Future<Directory> get _root async {
    final dir = _dir ??= await _directory();
    if (!dir.existsSync()) await dir.create(recursive: true);
    return dir;
  }

  static String _name(String key, {required bool keep}) =>
      '${keep ? 'k' : 'v'}_${stableHash(key)}.json';

  Future<List<File>> _files(Directory root) =>
      root.list().where((f) => f is File).cast<File>().toList();

  @override
  Future<CacheEntry?> read(String key) async {
    try {
      final root = await _root;
      for (final keep in const [false, true]) {
        final file = File('${root.path}/${_name(key, keep: keep)}');
        if (!file.existsSync()) continue;
        final json = jsonDecode(await file.readAsString());
        final entry = CacheEntry.fromJson(json as Map<String, dynamic>);
        // Guards against a hash collision.
        if (entry.key == key) return entry;
      }
    } on Object {
      // Corrupt or unreadable entry: a miss.
    }
    return null;
  }

  @override
  Future<void> write(CacheEntry entry) async {
    try {
      final root = await _root;
      final name = _name(entry.key, keep: entry.keepOnWrite);
      final file = File('${root.path}/$name');
      final count =
          _count ??
          (await _files(root)).where((f) => f.path.endsWith('.json')).length;
      final added = !file.existsSync();
      // Write then rename, so a crash never leaves half a file behind.
      final temp = File('${file.path}.${_tempSeq++}.tmp');
      await temp.writeAsString(jsonEncode(entry.toJson()), flush: true);
      await temp.rename(file.path);
      _count = added ? count + 1 : count;
      if (_count! > maxEntries) await _trim(root);
    } on Object {
      // Disk full or the like: the memory tier still has it.
      _count = null;
    }
  }

  /// Oldest first out, down to three quarters of [maxEntries] so the
  /// directory is not listed and stat-ed again on the very next write.
  /// Also sweeps temp files a crash left behind.
  Future<void> _trim(Directory root) async {
    final files = <(File, DateTime)>[];
    for (final f in await _files(root)) {
      if (f.path.endsWith('.tmp')) {
        await f.delete();
      } else if (f.path.endsWith('.json')) {
        files.add((f, f.statSync().modified));
      }
    }
    final keep = maxEntries - maxEntries ~/ 4;
    files.sort((a, b) => a.$2.compareTo(b.$2));
    final excess = math.max(0, files.length - keep);
    for (final (file, _) in files.take(excess)) {
      await file.delete();
    }
    _count = files.length - excess;
  }

  @override
  Future<void> removeVolatile() async {
    _count = null;
    try {
      final root = await _root;
      for (final file in await _files(root)) {
        if (file.uri.pathSegments.last.startsWith('v_')) await file.delete();
      }
    } on Object {
      // Best effort; entries also expire by age.
    }
  }

  @override
  Future<void> clear() async {
    _count = null;
    try {
      final root = await _root;
      if (root.existsSync()) await root.delete(recursive: true);
    } on Object {
      // Nothing to clear.
    }
  }
}

/// 64-bit FNV-1a, computed as two 32-bit halves so it is identical on every
/// platform and across launches (unlike `String.hashCode`).
String stableHash(String input) {
  var a = 0x811c9dc5;
  var b = 0x050c5d1f;
  for (final unit in utf8.encode(input)) {
    a = ((a ^ unit) * 0x01000193) & 0xFFFFFFFF;
    b = ((b ^ unit) * 0x01000193) & 0xFFFFFFFF;
  }
  return a.toRadixString(16).padLeft(8, '0') +
      b.toRadixString(16).padLeft(8, '0');
}
