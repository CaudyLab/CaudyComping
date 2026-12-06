import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../data/database.dart';
import '../models/recipe.dart';
import '../services/photo_service.dart';

/// Produit saisi dans le formulaire, avant enregistrement en base.
class RecipeProductDraft {
  final String name;
  final String quantity;

  const RecipeProductDraft({required this.name, required this.quantity});
}

class RecipesProvider extends ChangeNotifier {
  RecipesProvider(this._db, this._photos);

  final AppDatabase _db;
  final PhotoService _photos;
  final Uuid _uuid = const Uuid();

  List<Recipe> _items = <Recipe>[];
  bool _loading = true;
  String? _error;

  List<Recipe> get items => _items;
  bool get loading => _loading;
  String? get error => _error;

  Future<void> load() async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      // Propose quelques recettes de camping à la première ouverture.
      await _db.ensureBuiltinRecipes();
      _items = await _db.getRecipes();
    } catch (e) {
      _error = 'Impossible de charger les recettes : $e';
    }
    _loading = false;
    notifyListeners();
  }

  Future<Recipe?> getById(String id) => _db.getRecipe(id);

  Future<Recipe> create({
    required String title,
    required String description,
    required int servings,
    required int durationMinutes,
    List<String> photoFiles = const [],
    List<RecipeProductDraft> products = const [],
  }) async {
    final now = DateTime.now();
    final id = _uuid.v4();
    final photos = photoFiles
        .map(
          (file) => RecipePhoto(
            id: _uuid.v4(),
            recipeId: id,
            fileName: file,
            createdAt: now,
          ),
        )
        .toList();
    final recipeProducts = _buildProducts(
      recipeId: id,
      drafts: products,
      previous: const [],
    );

    final recipe = Recipe(
      id: id,
      title: title.trim(),
      description: description.trim(),
      servings: servings,
      durationMinutes: durationMinutes,
      createdAt: now,
      updatedAt: now,
      photos: photos,
      products: recipeProducts,
    );
    await _db.insertRecipe(recipe);
    await load();
    return recipe;
  }

  Future<Recipe?> update({
    required Recipe recipe,
    required String title,
    required String description,
    required int servings,
    required int durationMinutes,
    required List<String> photoFiles,
    required List<RecipeProductDraft> products,
  }) async {
    final now = DateTime.now();
    final previousPhotos = {
      for (final photo in recipe.photos) photo.fileName: photo,
    };
    final photos = photoFiles
        .map(
          (file) =>
              previousPhotos[file] ??
              RecipePhoto(
                id: _uuid.v4(),
                recipeId: recipe.id,
                fileName: file,
                createdAt: now,
              ),
        )
        .toList();

    final updated = Recipe(
      id: recipe.id,
      title: title.trim(),
      description: description.trim(),
      servings: servings,
      durationMinutes: durationMinutes,
      createdAt: recipe.createdAt,
      updatedAt: now,
      photos: photos,
      products: _buildProducts(
        recipeId: recipe.id,
        drafts: products,
        previous: recipe.products,
      ),
    );

    await _db.updateRecipe(updated);
    await _db.replaceRecipePhotos(recipe.id, photos);
    await _db.replaceRecipeProducts(recipe.id, updated.products);

    final keptFiles = photoFiles.toSet();
    final removedFiles = recipe.photos
        .where((photo) => !keptFiles.contains(photo.fileName))
        .map((photo) => photo.fileName)
        .toList();
    await _photos.deleteAll(removedFiles);

    await load();
    return _db.getRecipe(recipe.id);
  }

  List<RecipeProduct> _buildProducts({
    required String recipeId,
    required List<RecipeProductDraft> drafts,
    required List<RecipeProduct> previous,
  }) {
    final result = <RecipeProduct>[];
    for (final draft in drafts) {
      final name = draft.name.trim();
      if (name.isEmpty) continue;
      RecipeProduct? old;
      for (final product in previous) {
        if (product.name.toLowerCase() == name.toLowerCase()) {
          old = product;
          break;
        }
      }
      result.add(
        RecipeProduct(
          id: _uuid.v4(),
          recipeId: recipeId,
          name: name,
          quantity: draft.quantity.trim(),
          isChecked: old?.isChecked ?? false,
          position: result.length,
        ),
      );
    }
    return result;
  }

  Future<void> toggleProduct(RecipeProduct product) async {
    await _db.setRecipeProductChecked(product.id, !product.isChecked);
    await load();
  }

  Future<void> setAllProducts(Recipe recipe, bool checked) async {
    for (final product in recipe.products) {
      if (product.isChecked != checked) {
        await _db.setRecipeProductChecked(product.id, checked);
      }
    }
    await load();
  }

  Future<void> delete(Recipe recipe) async {
    await _db.deleteRecipe(recipe.id);
    await _photos.deleteAll(recipe.photos.map((photo) => photo.fileName));
    await load();
  }
}
