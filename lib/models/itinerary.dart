import 'package:latlong2/latlong.dart';

/// Type d'itinéraire suivi.
enum ItineraryType {
  randonnee('Randonnée', '🥾', 0xFF2E7D32, 4.5),
  offroad('Off-road / 4x4', '🚙', 0xFFE65100, 25),
  route('Route / moto', '🏍️', 0xFF1565C0, 70),
  velo('Vélo', '🚵', 0xFF6A1B9A, 15),
  autre('Autre', '🧭', 0xFF455A64, 5);

  const ItineraryType(
    this.label,
    this.emoji,
    this.colorValue,
    this.estimatedSpeedKmh,
  );

  final String label;
  final String emoji;
  final int colorValue;

  /// Vitesse moyenne indicative, utilisée pour estimer la durée d'un trajet.
  final double estimatedSpeedKmh;

  bool get isOffRoad => this == ItineraryType.offroad;

  /// Les modes actifs suivent le réseau via un moteur de routage.
  /// L'off-road et le mode libre relient les étapes en ligne directe.
  bool get usesRouting =>
      this == ItineraryType.randonnee ||
      this == ItineraryType.velo ||
      this == ItineraryType.route;

  String get routingLabel => switch (this) {
        ItineraryType.randonnee => 'Routage piéton',
        ItineraryType.velo => 'Routage cyclable',
        ItineraryType.route => 'Routage routier',
        ItineraryType.offroad => 'Tracé libre hors route',
        ItineraryType.autre => 'Tracé libre',
      };

  static ItineraryType fromName(String? name) {
    for (final type in ItineraryType.values) {
      if (type.name == name) return type;
    }
    return ItineraryType.autre;
  }
}

/// Un point GPS enregistré pendant un itinéraire.
class TrackPoint {
  final int? id;
  final String itineraryId;
  final double latitude;
  final double longitude;
  final double accuracy;
  final double altitude;
  final double speed;
  final DateTime recordedAt;

  const TrackPoint({
    this.id,
    required this.itineraryId,
    required this.latitude,
    required this.longitude,
    required this.accuracy,
    required this.altitude,
    required this.speed,
    required this.recordedAt,
  });

  LatLng get latLng => LatLng(latitude, longitude);

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'itineraryId': itineraryId,
        'latitude': latitude,
        'longitude': longitude,
        'accuracy': accuracy,
        'altitude': altitude,
        'speed': speed,
        'recordedAt': recordedAt.millisecondsSinceEpoch,
      };

  factory TrackPoint.fromMap(Map<String, Object?> map) => TrackPoint(
        id: map['id'] as int?,
        itineraryId: map['itineraryId'] as String,
        latitude: (map['latitude'] as num).toDouble(),
        longitude: (map['longitude'] as num).toDouble(),
        accuracy: (map['accuracy'] as num?)?.toDouble() ?? 0,
        altitude: (map['altitude'] as num?)?.toDouble() ?? 0,
        speed: (map['speed'] as num?)?.toDouble() ?? 0,
        recordedAt: DateTime.fromMillisecondsSinceEpoch(map['recordedAt'] as int),
      );
}

/// Un itinéraire complet (en-tête + ses points GPS).
class Itinerary {
  final String id;
  final String name;
  final ItineraryType type;
  final DateTime startedAt;
  final DateTime? endedAt;
  final double distanceMeters;
  final String note;
  final List<TrackPoint> points;

  const Itinerary({
    required this.id,
    required this.name,
    required this.type,
    required this.startedAt,
    this.endedAt,
    this.distanceMeters = 0,
    this.note = '',
    this.points = const [],
  });

  bool get isCompleted => endedAt != null;

  Duration get duration {
    final end = endedAt ?? DateTime.now();
    return end.difference(startedAt);
  }

  LatLng? get center {
    if (points.isEmpty) return null;
    var minLat = points.first.latitude;
    var maxLat = points.first.latitude;
    var minLon = points.first.longitude;
    var maxLon = points.first.longitude;
    for (final point in points) {
      if (point.latitude < minLat) minLat = point.latitude;
      if (point.latitude > maxLat) maxLat = point.latitude;
      if (point.longitude < minLon) minLon = point.longitude;
      if (point.longitude > maxLon) maxLon = point.longitude;
    }
    return LatLng((minLat + maxLat) / 2, (minLon + maxLon) / 2);
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'type': type.name,
        'startedAt': startedAt.millisecondsSinceEpoch,
        'endedAt': endedAt?.millisecondsSinceEpoch,
        'distance': distanceMeters,
        'note': note,
      };

  factory Itinerary.fromMap(
    Map<String, Object?> map, [
    List<TrackPoint> points = const [],
  ]) {
    final end = map['endedAt'] as int?;
    return Itinerary(
      id: map['id'] as String,
      name: map['name'] as String,
      type: ItineraryType.fromName(map['type'] as String?),
      startedAt: DateTime.fromMillisecondsSinceEpoch(map['startedAt'] as int),
      endedAt: end == null ? null : DateTime.fromMillisecondsSinceEpoch(end),
      distanceMeters: (map['distance'] as num?)?.toDouble() ?? 0,
      note: (map['note'] as String?) ?? '',
      points: points,
    );
  }
}
