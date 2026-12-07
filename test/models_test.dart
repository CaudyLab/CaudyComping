import 'package:flutter_test/flutter_test.dart';

import 'package:caudy_comping/models/accessory.dart';
import 'package:caudy_comping/models/recipe.dart';
import 'package:caudy_comping/utils/links.dart';

void main() {
  group('Recipe', () {
    Recipe buildRecipe({List<RecipeProduct> products = const []}) {
      final now = DateTime(2026, 5, 1);
      return Recipe(
        id: 'r1',
        title: 'Chili au feu de bois',
        description: 'Préparer le feu puis mijoter.',
        servings: 4,
        durationMinutes: 75,
        createdAt: now,
        updatedAt: now,
        products: products,
      );
    }

    test('libellés de durée et de portions', () {
      final recipe = buildRecipe();
      expect(recipe.servingsLabel, '4 personnes');
      expect(recipe.durationLabel, '1 h 15');

      final short = recipe.copyWith(servings: 1, durationMinutes: 30);
      expect(short.servingsLabel, '1 personne');
      expect(short.durationLabel, '30 min');

      final free = recipe.copyWith(durationMinutes: 0);
      expect(free.durationLabel, 'Durée libre');
    });

    test('progression des produits cochés', () {
      final recipe = buildRecipe(
        products: const [
          RecipeProduct(
            id: 'p1',
            recipeId: 'r1',
            name: 'Riz',
            quantity: '500 g',
            isChecked: true,
          ),
          RecipeProduct(
            id: 'p2',
            recipeId: 'r1',
            name: 'Tomates',
            quantity: '4',
            position: 1,
          ),
        ],
      );
      expect(recipe.checkedProducts, 1);
      expect(recipe.productsProgress, closeTo(0.5, 0.001));
    });

    test('sérialisation SQLite', () {
      final recipe = buildRecipe();
      final restored = Recipe.fromMap(recipe.toMap());
      expect(restored.title, recipe.title);
      expect(restored.servings, 4);
      expect(restored.durationMinutes, 75);
    });
  });

  group('Accessory', () {
    test('catégorie inconnue repliée sur « autre »', () {
      expect(
        AccessoryCategory.fromName('inconnue'),
        AccessoryCategory.autre,
      );
      expect(
        AccessoryCategory.fromName('cuisine'),
        AccessoryCategory.cuisine,
      );
    });

    test('prix formaté en euros', () {
      expect(Accessory.formatPrice(24.9), '24,90 €');
      expect(Accessory.formatPrice(30), '30 €');
      expect(Accessory.formatPrice(null), '');
      expect(Accessory.formatPrice(0), '');
    });
  });

  group('Liens', () {
    test('ajoute https quand le schéma manque', () {
      expect(
        normalizeHttpUrl('www.decathlon.fr/tente'),
        'https://www.decathlon.fr/tente',
      );
      expect(
        normalizeHttpUrl('http://exemple.fr'),
        'http://exemple.fr',
      );
    });

    test('reconnaît les adresses web plausibles', () {
      expect(isLikelyWebUrl('decathlon.fr'), isTrue);
      expect(isLikelyWebUrl('https://www.amazon.fr/dp/123'), isTrue);
      expect(isLikelyWebUrl('pas un lien'), isFalse);
      expect(isLikelyWebUrl(''), isFalse);
    });
  });
}
