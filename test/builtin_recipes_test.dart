import 'package:flutter_test/flutter_test.dart';

import 'package:caudy_comping/data/builtin_recipes.dart';

void main() {
  group('Recettes de camping intégrées', () {
    final recipes = builtinCampingRecipes(DateTime(2026, 1, 1));

    test('propose plusieurs recettes aux identifiants uniques', () {
      expect(recipes.length, greaterThanOrEqualTo(5));
      expect(recipes.map((recipe) => recipe.id).toSet().length, recipes.length);
      expect(
        recipes.map((recipe) => recipe.title).toSet().length,
        recipes.length,
      );
    });

    test('chaque recette a des photos, des produits et des étapes', () {
      for (final recipe in recipes) {
        expect(recipe.photos, isNotEmpty, reason: recipe.title);
        expect(recipe.coverAssetPath, isNotNull, reason: recipe.title);
        expect(recipe.description.trim(), isNotEmpty, reason: recipe.title);
        expect(recipe.products, isNotEmpty, reason: recipe.title);
        expect(recipe.servings, greaterThan(0), reason: recipe.title);
        expect(recipe.durationMinutes, greaterThan(0), reason: recipe.title);
        expect(
          recipe.products.map((product) => product.id).toSet().length,
          recipe.products.length,
          reason: recipe.title,
        );
        for (final product in recipe.products) {
          expect(product.recipeId, recipe.id, reason: recipe.title);
          expect(product.name.trim(), isNotEmpty, reason: recipe.title);
        }
      }
    });
  });
}
