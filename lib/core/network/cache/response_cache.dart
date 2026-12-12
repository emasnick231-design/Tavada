import 'dart:async';

import 'package:tavada_eats/core/network/cache/cache_store.dart';

/// Two-tier response cache: a memory LRU in front of an optional disk
/// store. Reads check memory first and promote disk hits; writes go to
/// memory, and to disk too when the entry is persistent.
///
/// Disk operations run one at a time, in call order, so a clear can never
/// be overtaken by a write that started before it (which would put the
/// previous user's response back on disk).
class ResponseCache {
  ResponseCache({MemoryCacheStore? memory, this._disk})
    : _memory = memory ?? MemoryCacheStore();

  final MemoryCacheStore _memory;
  final CacheStore? _disk;

  /// Bumped by [clear] and [invalidateVolatile]: a response that was in
  /// flight meanwhile (the previous user's, or one from before a write
  /// changed it) must not be written back after it.
  int _generation = 0;

  /// [generation] as of the last [clear]. Reference data from a request
  /// that started after it survives later invalidations.
  int _clearedAt = 0;

  /// Tail of the disk queue.
  Future<void> _diskQueue = Future<void>.value();

  int get generation => _generation;

  /// Whether [entry], from a request that started at [generation], may
  /// still be stored.
  bool _accepts(CacheEntry entry, int generation) =>
      generation == _generation ||
      (entry.keepOnWrite && generation >= _clearedAt);

  /// Queues [op] behind every disk operation already requested.
  Future<T?> _onDisk<T>(Future<T> Function(CacheStore disk) op) {
    final disk = _disk;
    if (disk == null) return Future<T?>.value();
    final run = _diskQueue.then((_) => op(disk));
    _diskQueue = run.then<void>((_) {}, onError: (Object _) {});
    return run;
  }

  Future<CacheEntry?> read(String key) async {
    final hot = await _memory.read(key);
    if (hot != null) return hot;
    return _onDisk<CacheEntry?>((disk) async {
      final generation = _generation;
      final cold = await disk.read(key);
      // Cleared or invalidated while reading: the copy may be gone already.
      if (cold == null || !_accepts(cold, generation)) return null;
      await _memory.write(cold);
      return cold;
    });
  }

  /// Stores [entry] unless the cache was cleared, or a write invalidated
  /// it, since [generation] was read (when the request started).
  Future<void> write(
    CacheEntry entry, {
    required bool persist,
    required int generation,
  }) async {
    if (!_accepts(entry, generation)) return;
    await _memory.write(entry);
    if (!persist) return;
    await _onDisk((disk) async {
      if (_accepts(entry, generation)) await disk.write(entry);
    });
  }

  /// Forgets everything a write could have changed: all but the
  /// reference data.
  Future<void> invalidateVolatile() async {
    _generation++;
    await _memory.removeVolatile();
    await _onDisk((disk) => disk.removeVolatile());
  }

  /// Forgets everything (sign-out, account switch).
  Future<void> clear() async {
    _clearedAt = ++_generation;
    await _memory.clear();
    await _onDisk((disk) => disk.clear());
  }
}
