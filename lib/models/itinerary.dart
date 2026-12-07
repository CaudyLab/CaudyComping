import 'dart:convert';

import 'package:latlong2/latlong.dart';

/// Type d'itinéraire suivi.
enum ItineraryType {
  randonnee('Randonnée', '🥾', 0xFF2E7D32, 4.5),
  offroad('Off-road / 4x4', '🚙', 0xFFE65100, 25),
  route('Route / moto', '🏍️', 0xFF1565C0, 70),
  velo('Vélo', '🚵', 0xFF6A1B9A, 15),
  transport('Transport', '🚌', 0xFF00838F, 35),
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

  /// Tous les modes suivent le réseau, y compris le 4x4 qui emprunte les
  /// routes et pistes carrossables. Seul le mode libre relie les étapes en
  /// ligne directe.
  bool get usesRouting =>
      this == ItineraryType.randonnee ||
      this == ItineraryType.velo ||
      this == ItineraryType.route ||
      this == ItineraryType.transport ||
      this == ItineraryType.offroad;

  /// Le tracé est routier, mais les horaires bus/train ne sont pas fournis.
  bool get isTransit => this == ItineraryType.transport;

  String get routingLabel => switch (this) {
    ItineraryType.randonnee => 'Routage piéton',
    ItineraryType.velo => 'Routage cyclable',
    ItineraryType.route => 'Routage routier',
    ItineraryType.transport => 'Tracé routier — horaires bus/train non inclus',
    ItineraryType.offroad => 'Routage 4x4 — routes et pistes carrossables',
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

/// Une instruction de navigation issue du calcul d'itinéraire.
class RouteInstruction {
  const RouteInstruction({
    required this.instruction,
    this.distanceMeters = 0,
    this.duration = Duration.zero,
    this.latitude,
    this.longitude,
  });

  final String instruction;
  final double distanceMeters;
  final Duration duration;
  final double? latitude;
  final double? longitude;

  LatLng? get location {
    final lat = latitude;
    final lon = longitude;
    if (lat == null || lon == null) return null;
    return LatLng(lat, lon);
  }

  Map<String, Object?> toMap() => {
    'instruction': instruction,
    'distance': distanceMeters,
    'duration': duration.inSeconds,
    if (latitude != null) 'lat': latitude,
    if (longitude != null) 'lon': longitude,
  };

  factory RouteInstruction.fromMap(Map<String, Object?> map) {
    return RouteInstruction(
      instruction: (map['instruction'] as String?) ?? '',
      distanceMeters: (map['distance'] as num?)?.toDouble() ?? 0,
      duration: Duration(seconds: (map['duration'] as num?)?.round() ?? 0),
      latitude: (map['lat'] as num?)?.toDouble(),
      longitude: (map['lon'] as num?)?.toDouble(),
    );
  }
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

  /// Feuille de route calculée (vide pour un tracé libre).
  final List<RouteInstruction> instructions;

  /// Vrai si le trajet revient à son point de départ.
  final bool isLoop;

  const Itinerary({
    required this.id,
    required this.name,
    required this.type,
    required this.startedAt,
    this.endedAt,
    this.distanceMeters = 0,
    this.note = '',
    this.points = const [],
    this.instructions = const [],
    this.isLoop = false,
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
    'steps': jsonEncode(instructions.map((item) => item.toMap()).toList()),
    'isLoop': isLoop ? 1 : 0,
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
      instructions: _decodeInstructions(map['steps']),
      isLoop: (map['isLoop'] as num?)?.toInt() == 1,
    );
  }

  static List<RouteInstruction> _decodeInstructions(Object? raw) {
    if (raw is! String || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return [
        for (final item in decoded)
          if (item is Map)
            RouteInstruction.fromMap(Map<String, Object?>.from(item)),
      ];
    } catch (_) {
      return const [];
    }
  }
}
