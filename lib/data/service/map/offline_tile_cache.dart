import 'dart:async';
import 'dart:typed_data';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class OfflineTileCache implements MapCachingProvider {
  OfflineTileCache._(this._inner);

  static OfflineTileCache? _instance;
  static bool _offline = false;
  static StreamSubscription<List<ConnectivityResult>>? _netSub;

  /// cache map tiles
  static const _maxCacheBytes = 500 * 1000 * 1000;

  final MapCachingProvider _inner;

  static OfflineTileCache? get instance => _instance;

  static bool get isOffline => _offline;

  static Future<void> initialize() async {
    if (_instance != null) return;
    try {
      final dir = await getApplicationSupportDirectory();
      _instance = OfflineTileCache._(
        BuiltInMapCachingProvider.getOrCreateInstance(
          cacheDirectory: p.join(dir.path, 'map_tiles'),
          maxCacheSize: _maxCacheBytes,
        ),
      );
      final connectivity = Connectivity();
      _offline = _isOffline(await connectivity.checkConnectivity());
      _netSub ??= connectivity.onConnectivityChanged.listen(
        (net) => _offline = _isOffline(net),
      );
    } catch (_) {
      _instance = null;
    }
  }

  static bool _isOffline(List<ConnectivityResult> net) =>
      net.isEmpty || (net.length == 1 && net.first == ConnectivityResult.none);

  @override
  bool get isSupported => _inner.isSupported;

  @override
  Future<CachedMapTile?> getTile(String url) async {
    final tile = await _inner.getTile(url);
    if (tile == null || !_offline || !tile.metadata.isStale) return tile;
    return (
      bytes: tile.bytes,
      metadata: CachedMapTileMetadata(
        staleAt: DateTime.timestamp().add(const Duration(minutes: 5)),
        lastModified: tile.metadata.lastModified,
        etag: tile.metadata.etag,
      ),
    );
  }

  @override
  Future<void> putTile({
    required String url,
    required CachedMapTileMetadata metadata,
    Uint8List? bytes,
  }) => _inner.putTile(url: url, metadata: metadata, bytes: bytes);
}
