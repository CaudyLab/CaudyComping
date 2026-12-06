import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';

import '../models/offline_region.dart';
import '../utils/map_tiles.dart';
import 'tile_cache.dart';

/// Une tuile à télécharger.
class OfflineTile {
  const OfflineTile({
    required this.style,
    required this.zoom,
    required this.x,
    required this.y,
    required this.url,
  });

  final MapStyle style;
  final int zoom;
  final int x;
  final int y;
  final String url;
}

/// Estimation d'un téléchargement avant de le lancer.
class TileEstimate {
  const TileEstimate({
    required this.tileCount,
    required this.estimatedBytes,
  });

  final int tileCount;
  final int estimatedBytes;

  bool get isEmpty => tileCount == 0;
}

/// Progression d'un téléchargement de zone.
class OfflineDownloadProgress {
  const OfflineDownloadProgress({
    required this.completed,
    required this.total,
    required this.bytes,
  });

  final int completed;
  final int total;
  final int bytes;

  double get fraction => total <= 0 ? 0 : completed / total;
}

/// Résultat final d'un téléchargement.
class OfflineDownloadResult {
  const OfflineDownloadResult({
    required this.completed,
    required this.total,
    required this.bytes,
    required this.cancelled,
  });

  final int completed;
  final int total;
  final int bytes;
  final bool cancelled;
}

/// Découpe une zone en tuiles et les télécharge dans le cache disque.
///
/// Le nombre de tuiles est volontairement limité et les requêtes sont
/// espacées : les serveurs de tuiles publics (OpenStreetMap, Esri) ne sont
/// pas prévus pour un aspirateur de cartes.
class OfflineMapService {
  const OfflineMapService();

  /// Nombre maximal de tuiles pour une zone (tous fonds confondus).
  static const int maxTiles = 1500;

  static const int _maxZoom = 19;

  TileEstimate estimate({
    required LatLngBounds bounds,
    required int minZoom,
    required int maxZoom,
    required Set<MapStyle> styles,
  }) {
    var count = 0;
    var bytes = 0;
    for (final style in styles) {
      final styleCount = _countTiles(bounds, minZoom, maxZoom);
      count += styleCount;
      bytes += styleCount * style.averageTileBytes;
    }
    return TileEstimate(tileCount: count, estimatedBytes: bytes);
  }

  int _countTiles(LatLngBounds bounds, int minZoom, int maxZoom) {
    var count = 0;
    for (var zoom = minZoom; zoom <= maxZoom; zoom++) {
      final range = _range(bounds, zoom);
      if (range == null) continue;
      count += (range.xMax - range.xMin + 1) * (range.yMax - range.yMin + 1);
    }
    return count;
  }

  _TileRange? _range(LatLngBounds bounds, int zoom) {
    final z = zoom.clamp(0, _maxZoom).toInt();
    final maxIndex = (1 << z) - 1;
    final west = bounds.west.clamp(-180.0, 180.0).toDouble();
    final east = bounds.east.clamp(-180.0, 180.0).toDouble();
    final north =
        bounds.north.clamp(-85.05112878, 85.05112878).toDouble();
    final south =
        bounds.south.clamp(-85.05112878, 85.05112878).toDouble();
    if (east < west || north < south) return null;

    final xMin = _tileX(west, z).clamp(0, maxIndex).toInt();
    final xMax = _tileX(east, z).clamp(0, maxIndex).toInt();
    final yMin = _tileY(north, z).clamp(0, maxIndex).toInt();
    final yMax = _tileY(south, z).clamp(0, maxIndex).toInt();
    if (xMax < xMin || yMax < yMin) return null;
    return _TileRange(
      xMin: xMin,
      xMax: xMax,
      yMin: yMin,
      yMax: yMax,
    );
  }

  static int _tileX(double longitude, int zoom) {
    final n = 1 << zoom;
    return ((longitude + 180.0) / 360.0 * n).floor();
  }

  static int _tileY(double latitude, int zoom) {
    final n = 1 << zoom;
    final rad = latitude * math.pi / 180.0;
    final value =
        (1 - math.log(math.tan(rad) + 1 / math.cos(rad)) / math.pi) / 2;
    return (value * n).floor();
  }

  static String urlFor(MapStyle style, int zoom, int x, int y) {
    return style.urlTemplate
        .replaceAll('{z}', '$zoom')
        .replaceAll('{x}', '$x')
        .replaceAll('{y}', '$y');
  }

  /// Télécharge la zone dans le cache disque.
  ///
  /// [isCancelled] est consulté entre chaque tuile. Un téléchargement
  /// interrompu laisse simplement les tuiles déjà reçues dans le cache.
  Future<OfflineDownloadResult> download({
    required LatLngBounds bounds,
    required int minZoom,
    required int maxZoom,
    required Set<MapStyle> styles,
    required void Function(OfflineDownloadProgress progress) onProgress,
    bool Function()? isCancelled,
  }) async {
    final estimateInfo = estimate(
      bounds: bounds,
      minZoom: minZoom,
      maxZoom: maxZoom,
      styles: styles,
    );
    if (estimateInfo.tileCount > maxTiles) {
      throw StateError(
        'Zone trop grande : ${estimateInfo.tileCount} tuiles pour un maximum '
        'de $maxTiles. Réduisez la zone ou la plage de zooms.',
      );
    }
    if (estimateInfo.tileCount == 0 || styles.isEmpty) {
      throw StateError('Aucune tuile à télécharger pour cette zone.');
    }

    final tiles = <OfflineTile>[];
    final cache = TileCacheService.instance;
    for (final style in styles) {
      for (var zoom = minZoom; zoom <= maxZoom; zoom++) {
        final range = _range(bounds, zoom);
        if (range == null) continue;
        for (var x = range.xMin; x <= range.xMax; x++) {
          for (var y = range.yMin; y <= range.yMax; y++) {
            tiles.add(
              OfflineTile(
                style: style,
                zoom: zoom,
                x: x,
                y: y,
                url: urlFor(style, zoom, x, y),
              ),
            );
          }
        }
      }
    }

    final total = tiles.length;
    var next = 0;
    var completed = 0;
    var bytes = 0;
    var cancelled = false;

    Future<void> worker() async {
      while (true) {
        if (isCancelled?.call() ?? false) {
          cancelled = true;
          return;
        }
        final index = next;
        next++;
        if (index >= tiles.length) return;

        final data = await cache.fetchTile(tiles[index].url);
        if (data != null) bytes += data.length;
        completed++;
        onProgress(
          OfflineDownloadProgress(
            completed: completed,
            total: total,
            bytes: bytes,
          ),
        );

        // Ménage les serveurs publics : deux requêtes à la fois, espacées.
        await Future<void>.delayed(const Duration(milliseconds: 120));
      }
    }

    await Future.wait([worker(), worker()]);
    return OfflineDownloadResult(
      completed: completed,
      total: total,
      bytes: bytes,
      cancelled: cancelled,
    );
  }

  /// Supprime les tuiles d'une zone du cache disque.
  Future<int> deleteRegion(OfflineRegion region) async {
    final tiles = <String>[];
    for (final style in region.styles) {
      for (var zoom = region.minZoom; zoom <= region.maxZoom; zoom++) {
        final range = _range(region.bounds, zoom);
        if (range == null) continue;
        for (var x = range.xMin; x <= range.xMax; x++) {
          for (var y = range.yMin; y <= range.yMax; y++) {
            tiles.add(urlFor(style, zoom, x, y));
          }
        }
      }
    }
    await TileCacheService.instance.deleteTiles(tiles);
    return tiles.length;
  }
}

class _TileRange {
  const _TileRange({
    required this.xMin,
    required this.xMax,
    required this.yMin,
    required this.yMax,
  });

  final int xMin;
  final int xMax;
  final int yMin;
  final int yMax;
}
