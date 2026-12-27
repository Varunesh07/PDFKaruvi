import 'dart:collection';
import 'dart:typed_data';

/// Bounded LRU in-memory cache for rendered PDF page thumbnails (PNG bytes).
class ThumbnailCacheService {
  ThumbnailCacheService({
    this.maxEntries = 64,
    this.maxBytes = 24 * 1024 * 1024, // 24 MiB ceiling
  });

  final int maxEntries;
  final int maxBytes;

  final LinkedHashMap<String, Uint8List> _entries = LinkedHashMap();
  int _totalBytes = 0;

  int get entryCount => _entries.length;
  int get totalBytes => _totalBytes;

  static String buildKey({
    required String documentId,
    required int oneBasedPage,
    required int maxDimension,
    int quarterTurnsDelta = 0,
  }) => '$documentId:$oneBasedPage:$maxDimension:$quarterTurnsDelta';

  Uint8List? get(String key) {
    final value = _entries.remove(key);
    if (value != null) {
      // Move to most-recently-used tail.
      _entries[key] = value;
    }
    return value;
  }

  void put(String key, Uint8List bytes) {
    if (bytes.length > maxBytes) return;
    final previous = _entries.remove(key);
    if (previous != null) {
      _totalBytes -= previous.length;
    }
    _entries[key] = bytes;
    _totalBytes += bytes.length;
    _evictIfNeeded();
  }

  void evictDocument(String documentId) {
    final prefix = '$documentId:';
    final keys = _entries.keys.where((k) => k.startsWith(prefix)).toList();
    for (final k in keys) {
      final removed = _entries.remove(k);
      if (removed != null) _totalBytes -= removed.length;
    }
  }

  void clear() {
    _entries.clear();
    _totalBytes = 0;
  }

  void _evictIfNeeded() {
    while (_entries.length > maxEntries || _totalBytes > maxBytes) {
      if (_entries.isEmpty) break;
      final oldestKey = _entries.keys.first;
      final removed = _entries.remove(oldestKey);
      if (removed != null) _totalBytes -= removed.length;
    }
  }
}
