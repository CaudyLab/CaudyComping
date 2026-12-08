import 'package:caudy_comping/services/recipe_photo_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Analyse d’une recette issue d’une photo', () {
    test('détecte le titre, les ingrédients et les étapes', () {
      const raw = '''
Crêpes au camping
Pour 4 personnes
Ingrédients
250 g de farine
3 œufs
50 cl de lait
1 pincée de sel
Préparation
1. Mélanger la farine et les œufs.
2. Ajouter le lait petit à petit.
3. Cuire les crêpes à la poêle.
''';

      final result = RecipeTextParser.parse(raw);
      expect(result, isNotNull);
      expect(result!.title, 'Crêpes au camping');
      expect(result.servings, 4);
      expect(result.ingredients.length, 4);
      expect(
        result.ingredients.map((i) => i.name),
        containsAll(<String>['farine', 'œufs', 'lait', 'sel']),
      );
      expect(result.steps.length, 3);
      expect(result.steps.first, contains('Mélanger'));
    });

    test('analyse une ligne ingrédient avec quantité', () {
      final item = RecipeTextParser.parseIngredient('200 g de pâtes');
      expect(item, isNotNull);
      expect(item!.quantity, '200 g');
      expect(item.name, 'pâtes');
    });

    test('garde un ingrédient sans quantité', () {
      final item = RecipeTextParser.parseIngredient('Sel et poivre');
      expect(item, isNotNull);
      expect(item!.quantity, isEmpty);
      expect(item.name, 'Sel et poivre');
    });

    test('refuse un texte vide', () {
      expect(RecipeTextParser.parse('   '), isNull);
    });
  });
}
