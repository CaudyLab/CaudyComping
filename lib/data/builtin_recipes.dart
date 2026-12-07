import '../models/recipe.dart';

/// Recettes de camping proposées à la première ouverture de l'application.
///
/// Elles sont insérées une seule fois dans la base locale (voir
/// AppDatabase.ensureBuiltinRecipes). L'utilisateur peut ensuite les modifier
/// ou les supprimer : elles ne réapparaissent pas au lancement suivant.
List<Recipe> builtinCampingRecipes(DateTime now) {
  const photosBySlug = <String, String>{
    'pates-thon': 'pates-thon.jpg',
    'chili-sin-carne': 'chili.jpg',
    'riz-coco-curry': 'riz-coco-curry.jpg',
    'omelette-herbes': 'omelette.jpg',
    'porridge-pomme': 'porridge.jpg',
    'poelee-montagnarde': 'poelee-saucisses.jpg',
  };
  final recipes = <Recipe>[
    _recipe(
      slug: 'pates-thon',
      title: 'Pâtes tomate-thon du bivouac',
      servings: 2,
      durationMinutes: 15,
      description: _steps([
        "1. Portez une casserole d'eau à ébullition et cuisez les pâtes selon le paquet.",
        "2. Dans une poêle, faites revenir l'oignon émincé et l'ail haché dans l'huile 3 min.",
        "3. Ajoutez les tomates concassées, salez, poivrez et laissez mijoter 5 min.",
        "4. Égouttez les pâtes et le thon, puis mélangez le tout dans la poêle 2 min.",
        "5. Servez directement dans la poêle : une seule casserole à laver.",
      ]),
      products: const [
        ("Pâtes", "200 g"),
        ("Tomates concassées", "400 g (1 boîte)"),
        ("Thon au naturel", "1 boîte (140 g)"),
        ("Oignon", "1"),
        ("Ail", "1 gousse"),
        ("Huile d'olive", "2 c. à soupe"),
        ("Sel et poivre", ""),
      ],
      now: now,
    ),
    _recipe(
      slug: 'chili-sin-carne',
      title: 'Chili sin carne express',
      servings: 2,
      durationMinutes: 25,
      description: _steps([
        "1. Faites revenir l'oignon et le poivron coupés en dés dans un peu d'huile 5 min.",
        "2. Ajoutez le cumin, le paprika, les tomates, les haricots égouttés et le maïs. Mélangez.",
        "3. Versez 10 cl d'eau et laissez mijoter 15 min à feu doux.",
        "4. Pendant ce temps, cuisez le riz.",
        "5. Servez le chili sur le riz, avec un filet d'huile d'olive.",
      ]),
      products: const [
        ("Haricots rouges", "400 g (1 boîte)"),
        ("Maïs", "200 g"),
        ("Tomates concassées", "400 g (1 boîte)"),
        ("Oignon", "1"),
        ("Poivron", "1"),
        ("Riz", "150 g"),
        ("Cumin moulu", "1 c. à café"),
        ("Paprika", "1 c. à café"),
        ("Huile d'olive", "2 c. à soupe"),
        ("Sel", ""),
      ],
      now: now,
    ),
    _recipe(
      slug: 'riz-coco-curry',
      title: 'Riz coco-curry aux légumes',
      servings: 2,
      durationMinutes: 20,
      description: _steps([
        "1. Émincez le poivron et coupez la carotte en petits dés.",
        "2. Faites-les revenir 3 min dans un peu d'huile au fond de la casserole.",
        "3. Ajoutez le riz, le curry, le lait de coco et l'eau. Salez et portez à frémissement.",
        "4. Couvrez et laissez cuire 12 min à feu doux.",
        "5. Ajoutez les petits pois 3 min avant la fin, puis laissez reposer 2 min avant de servir.",
      ]),
      products: const [
        ("Riz basmati", "180 g"),
        ("Lait de coco", "250 ml"),
        ("Eau", "150 ml"),
        ("Curry en poudre", "1 c. à café"),
        ("Poivron", "1"),
        ("Carotte", "1"),
        ("Petits pois", "100 g"),
        ("Huile", "1 c. à soupe"),
        ("Sel", ""),
      ],
      now: now,
    ),
    _recipe(
      slug: 'omelette-herbes',
      title: 'Omelette aux herbes et au fromage',
      servings: 2,
      durationMinutes: 10,
      description: _steps([
        "1. Battez les œufs avec les herbes, du sel et du poivre.",
        "2. Faites chauffer l'huile dans la poêle et versez les œufs.",
        "3. Laissez prendre 2 min, puis ajoutez le fromage râpé sur une moitié.",
        "4. Repliez l'omelette et servez dès que le fromage fond, avec du pain.",
        "Astuce : transportez les œufs dans une boîte rigide pour éviter de les casser.",
      ]),
      products: const [
        ("Œufs", "4"),
        ("Fromage râpé", "60 g"),
        ("Herbes de Provence", "1 c. à café"),
        ("Huile ou beurre", "1 c. à soupe"),
        ("Sel et poivre", ""),
        ("Pain", "4 tranches"),
      ],
      now: now,
    ),
    _recipe(
      slug: 'porridge-pomme',
      title: 'Porridge pomme-cannelle',
      servings: 2,
      durationMinutes: 10,
      description: _steps([
        "1. Coupez la pomme en petits dés.",
        "2. Portez le lait à frémissement dans une casserole.",
        "3. Ajoutez les flocons d'avoine, la pomme et la cannelle. Mélangez.",
        "4. Laissez cuire 5 min à feu doux en remuant régulièrement.",
        "5. Servez avec un filet de miel et quelques noix.",
      ]),
      products: const [
        ("Flocons d'avoine", "100 g"),
        ("Lait", "300 ml (ou lait en poudre + eau)"),
        ("Pomme", "1"),
        ("Cannelle", "1/2 c. à café"),
        ("Miel", "1 c. à soupe"),
        ("Noix", "20 g"),
      ],
      now: now,
    ),
    _recipe(
      slug: 'poelee-montagnarde',
      title: 'Poêlée montagnarde saucisse-pommes de terre',
      servings: 2,
      durationMinutes: 30,
      description: _steps([
        "1. Coupez les pommes de terre en dés et faites-les précuire 10 min à l'eau si possible.",
        "2. Faites dorer les saucisses coupées en rondelles dans la poêle 5 min, puis réservez.",
        "3. Faites revenir l'oignon et les pommes de terre 10 min dans le gras des saucisses.",
        "4. Remettez les saucisses, ajoutez le fromage et couvrez 3 min.",
        "5. Parsemez de persil et servez bien chaud.",
      ]),
      products: const [
        ("Pommes de terre", "600 g"),
        ("Saucisses", "2"),
        ("Oignon", "1"),
        ("Fromage à raclette ou comté", "80 g"),
        ("Huile", "1 c. à soupe"),
        ("Persil", "1 c. à soupe"),
        ("Sel et poivre", ""),
      ],
      now: now,
    ),
  ];

  return [
    for (final recipe in recipes)
      _withCover(recipe, photosBySlug[recipe.id.replaceFirst('builtin-', '')]),
  ];
}

Recipe _withCover(Recipe recipe, String? fileName) {
  if (fileName == null) return recipe;
  return recipe.copyWith(
    photos: [
      RecipePhoto(
        id: '${recipe.id}-photo',
        recipeId: recipe.id,
        fileName: fileName,
        createdAt: recipe.updatedAt,
      ),
    ],
  );
}

Recipe _recipe({
  required String slug,
  required String title,
  required String description,
  required int servings,
  required int durationMinutes,
  required List<(String, String)> products,
  required DateTime now,
}) {
  final id = 'builtin-$slug';
  return Recipe(
    id: id,
    title: title,
    description: description,
    servings: servings,
    durationMinutes: durationMinutes,
    createdAt: now,
    updatedAt: now,
    products: [
      for (var i = 0; i < products.length; i++)
        RecipeProduct(
          id: '$id-p$i',
          recipeId: id,
          name: products[i].$1,
          quantity: products[i].$2,
          position: i,
        ),
    ],
  );
}

String _steps(List<String> lines) => lines.join('\n');
