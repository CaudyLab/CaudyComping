import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../services/tile_cache.dart';

/// Deux fonds de carte disponibles dans l'application.
/// Fonds de carte disponibles dans l'application.
enum MapStyle {
  plan,
  satellite,
  nuit;

  String get label => switch (this) {
    MapStyle.plan => 'Plan',
    MapStyle.satellite => 'Satellite',
    MapStyle.nuit => 'Nuit',
  };

  String get attribution => switch (this) {
    MapStyle.plan => 'OpenStreetMap contributors',
    MapStyle.satellite => 'Esri, Maxar, Earthstar Geographics',
    MapStyle.nuit => 'OpenStreetMap contributors ? CARTO',
  };

  String get urlTemplate => switch (this) {
    MapStyle.plan => 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
    MapStyle.satellite =>
      'https://server.arcgisonline.com/ArcGIS/rest/services/'
          'World_Imagery/MapServer/tile/{z}/{y}/{x}',
    MapStyle.nuit =>
      'https://basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png',
  };

  List<String> get subdomains => switch (this) {
    MapStyle.nuit => const <String>[],
    _ => const <String>['a', 'b', 'c'],
  };

  /// Taille moyenne observ?e d'une tuile, pour estimer un t?l?chargement.
  int get averageTileBytes => switch (this) {
    MapStyle.plan => 28 * 1024,
    MapStyle.satellite => 55 * 1024,
    MapStyle.nuit => 24 * 1024,
  };

  MapStyle get toggled => switch (this) {
    MapStyle.plan => MapStyle.satellite,
    MapStyle.satellite => MapStyle.nuit,
    MapStyle.nuit => MapStyle.plan,
  };
}

/// Calque de tuiles OSM (plan) ou Esri World Imagery (satellite).
///
/// Les tuiles passent par le cache disque : une zone préalablement vue ou
/// téléchargée reste disponible sans connexion.
class BaseTileLayer extends StatelessWidget {
  const BaseTileLayer({super.key, required this.style});

  final MapStyle style;

  @override
  Widget build(BuildContext context) {
    return TileLayer(
      urlTemplate: style.urlTemplate,
      userAgentPackageName: 'com.caudy.caudycomping',
      maxZoom: 19,
      tileProvider: OfflineTileProvider(cache: TileCacheService.instance),
    );
  }
}

/// Attribution correspondant au fond de carte affiché.
class MapAttribution extends StatelessWidget {
  const MapAttribution({super.key, required this.style});

  final MapStyle style;

  @override
  Widget build(BuildContext context) {
    return RichAttributionWidget(
      attributions: [TextSourceAttribution(style.attribution)],
    );
  }
}

/// Bouton flottant Plan / Satellite / Nuit.
class MapStyleButton extends StatelessWidget {
  const MapStyleButton({
    super.key,
    required this.style,
    required this.onChanged,
  });

  final MapStyle style;
  final ValueChanged<MapStyle> onChanged;

  @override
  Widget build(BuildContext context) {
    final target = style.toggled;
    return FloatingActionButton.small(
      heroTag: null,
      tooltip: 'Vue ${target.label.toLowerCase()}',
      onPressed: () => onChanged(target),
      child: Icon(switch (style) {
        MapStyle.plan => Icons.satellite_alt_outlined,
        MapStyle.satellite => Icons.dark_mode_outlined,
        MapStyle.nuit => Icons.map_outlined,
      }),
    );
  }
}
