import 'dart:convert';
import 'storage_service.dart';
import 'telemetry_service.dart';

class CacheEntry<T> {
  final DateTime savedAt;
  final DateTime? lastAccessedAt;
  final T data;

  const CacheEntry({
    required this.savedAt,
    this.lastAccessedAt,
    required this.data,
  });

  CacheEntry<T> copyWith({DateTime? lastAccessedAt}) {
    return CacheEntry<T>(
      savedAt: savedAt,
      lastAccessedAt: lastAccessedAt ?? this.lastAccessedAt,
      data: data,
    );
  }
}

class LocalCacheService {
  LocalCacheService(this._storage, {this.telemetry});

  final StorageService _storage;
  final TelemetryService? telemetry;
  
  // Cache configuration
  static const String _prefix = 'cache_';
  static const String _metadataKey = 'cache_metadata';
  static const int _maxSizeBytes = 50 * 1024 * 1024; // 50MB
  static const int _cacheVersion = 1;
  static const Duration _maxAge = Duration(days: 30); // Auto-cleanup after 30 days

  String _key(String key) => '$_prefix$key';
  
  // Calculate checksum for data validation (simple hash without crypto package)
  String _calculateChecksum(String data) {
    var hash = 0;
    for (var i = 0; i < data.length; i++) {
      hash = ((hash << 5) - hash) + data.codeUnitAt(i);
      hash = hash & 0xFFFFFFFF; // Convert to 32-bit integer
    }
    return hash.toString();
  }

  // Get cache metadata
  Map<String, dynamic> _getMetadata() {
    final raw = _storage.getString(_metadataKey);
    if (raw == null || raw.isEmpty) {
      return {
        'version': _cacheVersion,
        'size': 0,
        'entries': <String, int>{},
        'lastCleanup': DateTime.now().toIso8601String(),
      };
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return {
      'version': _cacheVersion,
      'size': 0,
      'entries': <String, int>{},
      'lastCleanup': DateTime.now().toIso8601String(),
    };
  }

  // Update cache metadata
  Future<void> _updateMetadata(Map<String, dynamic> metadata) async {
    metadata['lastCleanup'] = DateTime.now().toIso8601String();
    await _storage.setString(_metadataKey, jsonEncode(metadata));
  }

  // Calculate entry size
  int _calculateEntrySize(String payload) {
    return payload.length; // UTF-8 bytes approximation
  }

  // Perform LRU eviction if needed
  Future<void> _evictIfNeeded() async {
    final metadata = _getMetadata();
    final currentSize = metadata['size'] as int? ?? 0;
    
    if (currentSize <= _maxSizeBytes) return;

    // Get all cache keys with their access times
    final entries = metadata['entries'] as Map<String, dynamic>? ?? {};
    final entriesWithAccess = <String, DateTime>{};
    
    for (final key in entries.keys) {
      final raw = _storage.getString(_key(key));
      if (raw != null) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic>) {
            final lastAccessed = decoded['lastAccessedAt'] as String?;
            final savedAt = decoded['savedAt'] as String?;
            entriesWithAccess[key] = DateTime.tryParse(lastAccessed ?? savedAt ?? '') ?? DateTime.now();
          }
        } catch (_) {}
      }
    }

    // Sort by last accessed (oldest first) and evict until under limit
    final sortedKeys = entriesWithAccess.entries.toList()
      ..sort((a, b) => a.value.compareTo(b.value));

    var newSize = currentSize;
    for (final entry in sortedKeys) {
      if (newSize <= _maxSizeBytes * 0.8) break; // Evict to 80% of limit
      
      final key = entry.key;
      final size = entries[key] as int? ?? 0;
      await _storage.remove(_key(key));
      entries.remove(key);
      newSize -= size;
    }

    metadata['size'] = newSize;
    metadata['entries'] = entries;
    await _updateMetadata(metadata);
  }

  // Periodic cleanup of old entries
  Future<void> cleanupOldEntries() async {
    final metadata = _getMetadata();
    final entries = metadata['entries'] as Map<String, dynamic>? ?? {};
    final cutoff = DateTime.now().subtract(_maxAge);
    var removedCount = 0;

    for (final key in List<String>.from(entries.keys)) {
      final raw = _storage.getString(_key(key));
      if (raw != null) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic>) {
            final savedAt = DateTime.tryParse(decoded['savedAt'] as String? ?? '');
            if (savedAt != null && savedAt.isBefore(cutoff)) {
              await _storage.remove(_key(key));
              final size = entries[key] as int? ?? 0;
              entries.remove(key);
              metadata['size'] = (metadata['size'] as int? ?? 0) - size;
              removedCount++;
            }
          }
        } catch (_) {}
      }
    }

    if (removedCount > 0) {
      await _updateMetadata(metadata);
    }
  }

  Future<void> write(String key, dynamic data) async {
    final payload = jsonEncode({
      'version': _cacheVersion,
      'savedAt': DateTime.now().toIso8601String(),
      'lastAccessedAt': DateTime.now().toIso8601String(),
      'checksum': _calculateChecksum(jsonEncode(data)),
      'data': data,
    });

    final entrySize = _calculateEntrySize(payload);
    final metadata = _getMetadata();
    final entries = metadata['entries'] as Map<String, dynamic>? ?? {};
    final currentSize = metadata['size'] as int? ?? 0;

    // Remove old entry if exists
    if (entries.containsKey(key)) {
      final oldSize = entries[key] as int? ?? 0;
      entries.remove(key);
      metadata['size'] = currentSize - oldSize;
    }

    // Write new entry
    await _storage.setString(_key(key), payload);
    entries[key] = entrySize;
    metadata['size'] = (metadata['size'] as int? ?? 0) + entrySize;
    metadata['entries'] = entries;

    await _updateMetadata(metadata);
    await _evictIfNeeded();
  }

  CacheEntry<dynamic>? read(String key) {
    final raw = _storage.getString(_key(key));
    if (raw == null || raw.isEmpty) return null;

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;

      // Validate version
      final version = decoded['version'] as int?;
      if (version != null && version != _cacheVersion) {
        // Version mismatch - invalidate cache
        remove(key);
        return null;
      }

      // Validate checksum
      final checksum = decoded['checksum'] as String?;
      final data = decoded['data'];
      if (checksum != null) {
        final calculatedChecksum = _calculateChecksum(jsonEncode(data));
        if (checksum != calculatedChecksum) {
          // Checksum mismatch - corrupted cache
          remove(key);
          return null;
        }
      }

      final savedAtRaw = decoded['savedAt'];
      if (savedAtRaw is! String) return null;
      final savedAt = DateTime.tryParse(savedAtRaw);
      if (savedAt == null) return null;

      // Update last accessed time (fire and forget)
      _updateLastAccessed(key, decoded);

      // Record cache hit
      telemetry?.recordCacheHit(key);

      return CacheEntry<dynamic>(
        savedAt: savedAt,
        lastAccessedAt: DateTime.now(),
        data: decoded['data'],
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _updateLastAccessed(String key, Map<String, dynamic> decoded) async {
    try {
      decoded['lastAccessedAt'] = DateTime.now().toIso8601String();
      await _storage.setString(_key(key), jsonEncode(decoded));
    } catch (_) {}
  }

  Future<void> remove(String key) async {
    await _storage.remove(_key(key));
    
    // Update metadata
    final metadata = _getMetadata();
    final entries = metadata['entries'] as Map<String, dynamic>? ?? {};
    if (entries.containsKey(key)) {
      final size = entries[key] as int? ?? 0;
      entries.remove(key);
      metadata['size'] = (metadata['size'] as int? ?? 0) - size;
      metadata['entries'] = entries;
      await _updateMetadata(metadata);
    }
  }

  // Clear all cache
  Future<void> clear() async {
    final metadata = _getMetadata();
    final entries = metadata['entries'] as Map<String, dynamic>? ?? {};
    
    for (final key in entries.keys) {
      await _storage.remove(_key(key));
    }
    
    await _storage.remove(_metadataKey);
  }

  // Get current cache size in bytes
  int getCurrentSize() {
    final metadata = _getMetadata();
    return metadata['size'] as int? ?? 0;
  }

  // Get cache size in human-readable format
  String getCacheSizeFormatted() {
    final bytes = getCurrentSize();
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(2)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }
}
