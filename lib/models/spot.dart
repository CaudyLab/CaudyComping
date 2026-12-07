/// Catégories de lieux que l'on peut sauvegarder.
enum SpotCategory {
  camping('Camping', '⛺', 0xFF2E7D32),
  bivouac('Bivouac', '🌲', 0xFF00695C),
  bonSpot('Bon spot', '⭐', 0xFFF9A825),
  pointEau("Point d'eau", '💧', 0xFF0288D1),
  vue('Vue / panorama', '🏔️', 0xFF6A1B9A),
  feu('Feu / repas', '🔥', 0xFFD84315),
  stationEssence('Station essence', '⛽', 0xFF6D4C41),
  hotel('Hôtel / auberge', '🏨', 0xFF7B1FA2),
  autre('Autre', '📍', 0xFF455A64);

  const SpotCategory(this.label, this.emoji, this.colorValue);

  final String label;
  final String emoji;
  final int colorValue;

  static SpotCategory fromName(String? name) {
    for (final category in SpotCategory.values) {
      if (category.name == name) return category;
    }
    return SpotCategory.autre;
  }
}

class SpotPhoto {
  final String id;
  final String spotId;
  final String fileName;
  final DateTime createdAt;

  const SpotPhoto({
    required this.id,
    required this.spotId,
    required this.fileName,
    required this.createdAt,
  });

  Map<String, Object?> toMap() => {
    'id': id,
    'spotId': spotId,
    'fileName': fileName,
    'createdAt': createdAt.millisecondsSinceEpoch,
  };

  factory SpotPhoto.fromMap(Map<String, Object?> map) => SpotPhoto(
    id: map['id'] as String,
    spotId: map['spotId'] as String,
    fileName: map['fileName'] as String,
    createdAt: DateTime.fromMillisecondsSinceEpoch(map['createdAt'] as int),
  );
}

/// Un lieu visité et sauvegardé (spot de camping, bon spot, point d'eau...).
class Spot {
  final String id;
  final String name;
  final SpotCategory category;
  final String note;
  final double latitude;
  final double longitude;
  final bool isFavorite;
  final DateTime createdAt;
  final DateTime? visitedAt;
  final List<SpotPhoto> photos;

  const Spot({
    required this.id,
    required this.name,
    required this.category,
    required this.note,
    required this.latitude,
    required this.longitude,
    required this.isFavorite,
    required this.createdAt,
    this.visitedAt,
    this.photos = const [],
  });

  Spot copyWith({
    String? id,
    String? name,
    SpotCategory? category,
    String? note,
    double? latitude,
    double? longitude,
    bool? isFavorite,
    DateTime? createdAt,
    DateTime? visitedAt,
    List<SpotPhoto>? photos,
  }) {
    return Spot(
      id: id ?? this.id,
      name: name ?? this.name,
      category: category ?? this.category,
      note: note ?? this.note,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      isFavorite: isFavorite ?? this.isFavorite,
      createdAt: createdAt ?? this.createdAt,
      visitedAt: visitedAt ?? this.visitedAt,
      photos: photos ?? this.photos,
    );
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'category': category.name,
    'note': note,
    'latitude': latitude,
    'longitude': longitude,
    'isFavorite': isFavorite ? 1 : 0,
    'createdAt': createdAt.millisecondsSinceEpoch,
    'visitedAt': visitedAt?.millisecondsSinceEpoch,
  };

  factory Spot.fromMap(
    Map<String, Object?> map, [
    List<SpotPhoto> photos = const [],
  ]) {
    final visited = map['visitedAt'] as int?;
    return Spot(
      id: map['id'] as String,
      name: map['name'] as String,
      category: SpotCategory.fromName(map['category'] as String?),
      note: (map['note'] as String?) ?? '',
      latitude: (map['latitude'] as num).toDouble(),
      longitude: (map['longitude'] as num).toDouble(),
      isFavorite: (map['isFavorite'] as int?) == 1,
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['createdAt'] as int),
      visitedAt: visited == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(visited),
      photos: photos,
    );
  }
}
