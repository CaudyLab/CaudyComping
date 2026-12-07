import 'dart:async';
import 'dart:convert' show utf8;
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Cache disque des tuiles de carte.
///
/// Les tuiles déjà vues ou téléchargées sont conservées sur l'appareil, ce qui
/// permet d'utiliser la carte en plan ou en satellite sans connexion. Le cache
/// est partagé par tous les écrans de l'application.
class TileCacheService {
  TileCacheService._();

  static final TileCacheService instance = TileCacheService._();

  static const String userAgent =
      'CaudyComping/1.6.1 (application camping hors-ligne)';

  final Map<String, Future<Uint8List?>> _inFlight =
      <String, Future<Uint8List?>>{};
  HttpClient? _client;
  Directory? _directory;

  bool get isReady => _directory != null;

  /// Prépare le dossier de cache. À appeler une fois au démarrage.
  Future<void> initialize() async {
    if (_directory != null) return;
    final base = await getApplicationSupportDirectory();
    final directory = Directory(p.join(base.path, 'map_tiles'));
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    _directory = directory;
  }

  HttpClient get _httpClient => _client ??= HttpClient()
    ..connectionTimeout = const Duration(seconds: 15)
    ..idleTimeout = const Duration(seconds: 20);

  File _fileFor(String url) {
    final directory = _directory;
    if (directory == null) {
      throw StateError('Le cache de tuiles n\'est pas initialisé.');
    }
    final name = sha1.convert(utf8.encode(url)).toString();
    return File(p.join(directory.path, '$name.tile'));
  }

  /// Retourne la tuile depuis le disque, sinon la télécharge et la conserve.
  Future<Uint8List?> fetchTile(String url) async {
    if (!isReady) return _download(url);
    final file = _fileFor(url);
    if (await file.exists()) {
      final bytes = await file.readAsBytes();
      if (bytes.isNotEmpty) return bytes;
    }
    return _inFlight.putIfAbsent(url, () async {
      try {
        final bytes = await _download(url);
        if (bytes == null || bytes.isEmpty) return null;
        await _write(file, bytes);
        return bytes;
      } finally {
        _inFlight.remove(url);
      }
    });
  }

  Future<bool> hasTile(String url) async {
    if (!isReady) return false;
    return _fileFor(url).exists();
  }

  Future<Uint8List?> _download(String url) async {
    try {
      final request = await _httpClient
          .getUrl(Uri.parse(url))
          .timeout(const Duration(seconds: 15));
      request.headers
        ..set(HttpHeaders.userAgentHeader, userAgent)
        ..set(HttpHeaders.acceptHeader, 'image/*');
      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        return null;
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(const Duration(seconds: 20))) {
        builder.add(chunk);
      }
      final bytes = builder.takeBytes();
      return bytes.isEmpty ? null : bytes;
    } catch (_) {
      return null;
    }
  }

  Future<void> _write(File file, Uint8List bytes) async {
    final temporary = File('${file.path}.part');
    await temporary.writeAsBytes(bytes, flush: true);
    if (await file.exists()) await file.delete();
    await temporary.rename(file.path);
  }

  /// Supprime un ensemble de tuiles (utilisé lors de la suppression d'une zone).
  Future<void> deleteTiles(Iterable<String> urls) async {
    if (!isReady) return;
    for (final url in urls) {
      final file = _fileFor(url);
      if (await file.exists()) await file.delete();
    }
  }

  /// Taille totale occupée par les tuiles sur le disque.
  Future<int> totalBytes() async {
    final directory = _directory;
    if (directory == null) return 0;
    var total = 0;
    await for (final entity in directory.list()) {
      if (entity is File) {
        try {
          total += await entity.length();
        } catch (_) {
          // Fichier supprimé pendant le parcours : on l'ignore.
        }
      }
    }
    return total;
  }

  /// Vide complètement le cache des tuiles.
  Future<void> clear() async {
    final directory = _directory;
    if (directory == null) return;
    _inFlight.clear();
    await for (final entity in directory.list()) {
      if (entity is File) {
        try {
          await entity.delete();
        } catch (_) {
          // Rien à faire : la tuile sera simplement retéléchargée.
        }
      }
    }
  }
}

/// Fournisseur de tuiles qui lit d'abord le cache disque puis le réseau.
class OfflineTileProvider extends TileProvider {
  OfflineTileProvider({required this.cache, super.headers});

  final TileCacheService cache;

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    return _OfflineTileImage(
      url: getTileUrl(coordinates, options),
      cache: cache,
      headers: headers,
    );
  }
}

class _OfflineTileImage extends ImageProvider<_OfflineTileImage> {
  const _OfflineTileImage({
    required this.url,
    required this.cache,
    required this.headers,
  });

  final String url;
  final TileCacheService cache;
  final Map<String, String> headers;

  @override
  Future<_OfflineTileImage> obtainKey(ImageConfiguration configuration) {
    return SynchronousFuture<_OfflineTileImage>(this);
  }

  @override
  ImageStreamCompleter loadImage(
    _OfflineTileImage key,
    ImageDecoderCallback decode,
  ) {
    return MultiFrameImageStreamCompleter(
      codec: _load(decode),
      scale: 1,
      debugLabel: url,
    );
  }

  Future<Codec> _load(ImageDecoderCallback decode) async {
    final bytes = await cache.fetchTile(url);
    if (bytes == null || bytes.isEmpty) {
      // Laisser l'erreur remonter permet à flutter_map de réessayer la tuile
      // dès que la connexion revient, au lieu de garder un carré vide.
      throw StateError('Tuile indisponible : $url');
    }
    return await decode(await ImmutableBuffer.fromUint8List(bytes));
  }

  @override
  bool operator ==(Object other) =>
      other is _OfflineTileImage && other.url == url;

  @override
  int get hashCode => url.hashCode;
}
