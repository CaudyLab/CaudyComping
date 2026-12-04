import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

/// Deux fonds de carte disponibles dans l'application.
enum MapStyle {
  plan,
  satellite;

  String get label => switch (this) {
    MapStyle.plan => 'Plan',
    MapStyle.satellite => 'Satellite',
  };

  String get attribution => switch (this) {
    MapStyle.plan => 'OpenStreetMap contributors',
    MapStyle.satellite => 'Esri, Maxar, Earthstar Geographics',
  };

  MapStyle get toggled =>
      this == MapStyle.plan ? MapStyle.satellite : MapStyle.plan;
}

/// Calque de tuiles OSM (plan) ou Esri World Imagery (satellite).
class BaseTileLayer extends StatelessWidget {
  const BaseTileLayer({super.key, required this.style});

  final MapStyle style;

  @override
  Widget build(BuildContext context) {
    if (style == MapStyle.satellite) {
      return TileLayer(
        urlTemplate:
            'https://server.arcgisonline.com/ArcGIS/rest/services/'
            'World_Imagery/MapServer/tile/{z}/{y}/{x}',
        userAgentPackageName: 'com.caudy.caudycomping',
        maxZoom: 19,
      );
    }
    return TileLayer(
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: 'com.caudy.caudycomping',
      maxZoom: 19,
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

/// Bouton flottant Plan / Satellite, utilisable au-dessus d'une carte.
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
      child: Icon(
        style == MapStyle.plan
            ? Icons.satellite_alt_outlined
            : Icons.map_outlined,
      ),
    );
  }
}
