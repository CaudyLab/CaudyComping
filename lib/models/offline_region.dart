import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../utils/map_tiles.dart';

/// Zone de carte téléchargée sur l'appareil pour un usage hors-ligne.
class OfflineRegion {
  const OfflineRegion({
    required this.id,
    required this.name,
    required this.south,
    required this.west,
    required this.north,
    required this.east,
    required this.minZoom,
    required this.maxZoom,
    required this.includesPlan,
    required this.includesSatellite,
    required this.tileCount,
    required this.bytes,
    required this.createdAt,
  });

  final String id;
  final String name;
  final double south;
  final double west;
  final double north;
  final double east;
  final int minZoom;
  final int maxZoom;
  final bool includesPlan;
  final bool includesSatellite;
  final int tileCount;
  final int bytes;
  final DateTime createdAt;

  LatLngBounds get bounds => LatLngBounds(
        LatLng(south, west),
        LatLng(north, east),
      );

  Set<MapStyle> get styles => {
        if (includesPlan) MapStyle.plan,
        if (includesSatellite) MapStyle.satellite,
      };

  String get stylesLabel => [
        if (includesPlan) 'Plan',
        if (includesSatellite) 'Satellite',
      ].join(' + ');

  String get zoomsLabel =>
      minZoom == maxZoom ? 'z$minZoom' : 'z$minZoom–$maxZoom';

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'south': south,
        'west': west,
        'north': north,
        'east': east,
        'minZoom': minZoom,
        'maxZoom': maxZoom,
        'includesPlan': includesPlan ? 1 : 0,
        'includesSatellite': includesSatellite ? 1 : 0,
        'tileCount': tileCount,
        'bytes': bytes,
        'createdAt': createdAt.millisecondsSinceEpoch,
      };

  factory OfflineRegion.fromMap(Map<String, Object?> map) {
    return OfflineRegion(
      id: map['id'] as String,
      name: map['name'] as String,
      south: (map['south'] as num).toDouble(),
      west: (map['west'] as num).toDouble(),
      north: (map['north'] as num).toDouble(),
      east: (map['east'] as num).toDouble(),
      minZoom: (map['minZoom'] as num).toInt(),
      maxZoom: (map['maxZoom'] as num).toInt(),
      includesPlan: (map['includesPlan'] as num?)?.toInt() != 0,
      includesSatellite: (map['includesSatellite'] as num?)?.toInt() != 0,
      tileCount: (map['tileCount'] as num?)?.toInt() ?? 0,
      bytes: (map['bytes'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (map['createdAt'] as num).toInt(),
      ),
    );
  }
}
