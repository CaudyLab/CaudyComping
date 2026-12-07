// Recettes de camping : photos, préparation et produits nécessaires.

/// Une photo illustrant une recette (stockée dans le dossier privé de l'app).
class RecipePhoto {
  final String id;
  final String recipeId;
  final String fileName;
  final DateTime createdAt;

  const RecipePhoto({
    required this.id,
    required this.recipeId,
    required this.fileName,
    required this.createdAt,
  });

  Map<String, Object?> toMap() => {
    'id': id,
    'recipeId': recipeId,
    'fileName': fileName,
    'createdAt': createdAt.millisecondsSinceEpoch,
  };

  factory RecipePhoto.fromMap(Map<String, Object?> map) => RecipePhoto(
    id: map['id'] as String,
    recipeId: map['recipeId'] as String,
    fileName: map['fileName'] as String,
    createdAt: DateTime.fromMillisecondsSinceEpoch(map['createdAt'] as int),
  );
}

/// Un produit ou ingrédient nécessaire à la recette.
class RecipeProduct {
  final String id;
  final String recipeId;
  final String name;
  final String quantity;
  final bool isChecked;
  final int position;

  const RecipeProduct({
    required this.id,
    required this.recipeId,
    required this.name,
    required this.quantity,
    this.isChecked = false,
    this.position = 0,
  });

  RecipeProduct copyWith({
    String? name,
    String? quantity,
    bool? isChecked,
    int? position,
  }) {
    return RecipeProduct(
      id: id,
      recipeId: recipeId,
      name: name ?? this.name,
      quantity: quantity ?? this.quantity,
      isChecked: isChecked ?? this.isChecked,
      position: position ?? this.position,
    );
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'recipeId': recipeId,
    'name': name,
    'quantity': quantity,
    'isChecked': isChecked ? 1 : 0,
    'position': position,
  };

  factory RecipeProduct.fromMap(Map<String, Object?> map) => RecipeProduct(
    id: map['id'] as String,
    recipeId: map['recipeId'] as String,
    name: map['name'] as String,
    quantity: (map['quantity'] as String?) ?? '',
    isChecked: (map['isChecked'] as int?) == 1,
    position: (map['position'] as int?) ?? 0,
  );
}

/// Une recette complète, prête à cuisiner au camping.
class Recipe {
  final String id;
  final String title;
  final String description;
  final int servings;
  final int durationMinutes;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<RecipePhoto> photos;
  final List<RecipeProduct> products;

  const Recipe({
    required this.id,
    required this.title,
    required this.description,
    required this.servings,
    required this.durationMinutes,
    required this.createdAt,
    required this.updatedAt,
    this.photos = const [],
    this.products = const [],
  });

  String? get coverFileName => photos.isEmpty ? null : photos.first.fileName;

  /// Chemin de l'asset embarqué pour une recette intégrée (photo sans fichier).
  String? photoAssetPath(RecipePhoto photo) =>
      photo.recipeId.startsWith('builtin-')
      ? 'assets/images/${photo.fileName}'
      : null;

  String? get coverAssetPath =>
      photos.isEmpty ? null : photoAssetPath(photos.first);

  int get checkedProducts => products.where((p) => p.isChecked).length;

  double get productsProgress =>
      products.isEmpty ? 0 : checkedProducts / products.length;

  String get servingsLabel => '$servings personne${servings > 1 ? 's' : ''}';

  String get durationLabel {
    if (durationMinutes <= 0) return 'Durée libre';
    final hours = durationMinutes ~/ 60;
    final minutes = durationMinutes % 60;
    if (hours == 0) return '$minutes min';
    if (minutes == 0) return '$hours h';
    return '$hours h ${minutes.toString().padLeft(2, '0')}';
  }

  Recipe copyWith({
    String? title,
    String? description,
    int? servings,
    int? durationMinutes,
    DateTime? updatedAt,
    List<RecipePhoto>? photos,
    List<RecipeProduct>? products,
  }) {
    return Recipe(
      id: id,
      title: title ?? this.title,
      description: description ?? this.description,
      servings: servings ?? this.servings,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      photos: photos ?? this.photos,
      products: products ?? this.products,
    );
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'title': title,
    'description': description,
    'servings': servings,
    'durationMinutes': durationMinutes,
    'createdAt': createdAt.millisecondsSinceEpoch,
    'updatedAt': updatedAt.millisecondsSinceEpoch,
  };

  factory Recipe.fromMap(
    Map<String, Object?> map, {
    List<RecipePhoto> photos = const [],
    List<RecipeProduct> products = const [],
  }) {
    return Recipe(
      id: map['id'] as String,
      title: map['title'] as String,
      description: (map['description'] as String?) ?? '',
      servings: (map['servings'] as int?) ?? 2,
      durationMinutes: (map['durationMinutes'] as int?) ?? 0,
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['createdAt'] as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(map['updatedAt'] as int),
      photos: photos,
      products: products,
    );
  }
}
