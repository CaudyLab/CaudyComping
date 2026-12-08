import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/recipe.dart';
import '../providers/recipes_provider.dart';
import '../widgets/local_photo.dart';
import '../widgets/profile_action.dart';
import 'add_recipe_screen.dart';
import 'recipe_detail_screen.dart';
import '../services/ai_assistant_service.dart';
import '../services/photo_service.dart';

/// Recettes à cuisiner au camping, avec photos et produits nécessaires.
class RecipesScreen extends StatefulWidget {
  const RecipesScreen({super.key});

  @override
  State<RecipesScreen> createState() => _RecipesScreenState();
}

class _RecipesScreenState extends State<RecipesScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openRecipe([Recipe? recipe]) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(builder: (_) => AddRecipeScreen(recipe: recipe)),
    );
  }

  Future<void> _importRecipeFromPhoto() async {
    final photoService = context.read<PhotoService>();
    final recipesProvider = context.read<RecipesProvider>();
    final fileNames = await photoService.pickPhotos(fromCamera: false);
    if (fileNames.isEmpty || !mounted) return;

    final recipe = await recipesProvider.create(
      title: 'Recette importée (photo)',
      description:
          'Recette importée depuis une photo. Complète les ingrédients et les étapes.',
      servings: 2,
      durationMinutes: 20,
      photoFiles: fileNames,
      products: const [RecipeProductDraft(name: 'Ingrédient', quantity: '')],
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Photo importée. Complète la recette.')),
    );
    Navigator.push<void>(
      context,
      MaterialPageRoute<void>(builder: (_) => RecipeDetailScreen(recipe: recipe)),
    );
  }

  Future<void> _generateRecipeWithAi() async {
    final controller = TextEditingController();
    final prompt = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Générer une recette (IA)'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          decoration: const InputDecoration(
            hintText: 'Ex: recette camping rapide pour 2 avec pâtes, thon, tomate',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(context, controller.text), child: const Text('Générer')),
        ],
      ),
    );
    controller.dispose();
    if (prompt == null || prompt.trim().isEmpty || !mounted) return;

    final recipesProvider = context.read<RecipesProvider>();
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    try {
      final action = await const AiAssistantService().handle('Crée une recette: ${prompt.trim()}');
      final ingredients = (action.recipeIngredients ?? const <String>[]);
      final steps = (action.recipeSteps ?? const <String>[]);
      final drafts = <RecipeProductDraft>[];
      for (final raw in ingredients) {
        final parts = raw.split('|');
        final name = parts.first.trim();
        final qty = parts.length > 1 ? parts.sublist(1).join('|').trim() : '';
        if (name.isEmpty) continue;
        drafts.add(RecipeProductDraft(name: name, quantity: qty));
      }
      final description = steps.isEmpty
          ? "Recette créée avec l’assistant."
          : steps.asMap().entries.map((e) => '${e.key + 1}. ${e.value}').join('\n');
      final title = (action.recipeTitle == null || action.recipeTitle!.trim().isEmpty)
          ? 'Recette camping'
          : action.recipeTitle!.trim();
      final recipe = await recipesProvider.create(
            title: title,
            description: description,
            servings: 2,
            durationMinutes: 20,
            products: drafts,
          );
      if (!mounted) return;
      Navigator.pop(context); // loading
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Recette créée : ${recipe.title}')));
      Navigator.push<void>(context, MaterialPageRoute<void>(builder: (_) => RecipeDetailScreen(recipe: recipe)));
    } catch (_) {
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Impossible de générer la recette.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<RecipesProvider>();
    final query = _searchController.text.toLowerCase().trim();
    final recipes = provider.items.where((recipe) {
      if (query.isEmpty) return true;
      return recipe.title.toLowerCase().contains(query) ||
          recipe.description.toLowerCase().contains(query) ||
          recipe.products.any(
            (product) => product.name.toLowerCase().contains(query),
          );
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Recette camping'),
        actions: const [ProfileAction()],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Chercher une recette ou un produit...',
                prefixIcon: Icon(Icons.search),
                isDense: true,
              ),
            ),
          ),
          Expanded(
            child: provider.loading
                ? const Center(child: CircularProgressIndicator())
                : provider.error != null
                ? Center(child: Text(provider.error!))
                : recipes.isEmpty
                ? _EmptyRecipes(hasQuery: query.isNotEmpty, onAdd: _openRecipe)
                : RefreshIndicator(
                    onRefresh: provider.load,
                    child: GridView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 260,
                            mainAxisExtent: 268,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                          ),
                      itemCount: recipes.length,
                      itemBuilder: (context, index) => _RecipeCard(
                        recipe: recipes[index],
                        onTap: () => Navigator.push<void>(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                RecipeDetailScreen(recipe: recipes[index]),
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FloatingActionButton.small(
            heroTag: 'photo_recipe',
            tooltip: 'Importer depuis une photo',
            onPressed: _importRecipeFromPhoto,
            child: const Icon(Icons.photo_camera_outlined),
          ),
          const SizedBox(height: 10),
          FloatingActionButton.small(
            heroTag: 'ai_recipe',
            tooltip: 'G?n?rer avec IA',
            onPressed: _generateRecipeWithAi,
            child: const Icon(Icons.auto_awesome),
          ),
          const SizedBox(height: 10),
          FloatingActionButton.extended(
            heroTag: 'add_recipe',
            onPressed: () => _openRecipe(),
            icon: const Icon(Icons.restaurant_menu),
            label: const Text('Recette'),
          ),
        ],
      ),
    );
  }
}

class _RecipeCard extends StatelessWidget {
  const _RecipeCard({required this.recipe, required this.onTap});

  final Recipe recipe;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 122,
              child: recipe.photos.isEmpty
                  ? Container(
                      color: theme.colorScheme.primaryContainer,
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.restaurant_menu,
                        size: 40,
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                    )
                  : LocalPhoto(
                      fileName: recipe.photos.first.fileName,
                      assetPath: recipe.coverAssetPath,
                    ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      recipe.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          Icons.people_outline,
                          size: 14,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '${recipe.servings}',
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(width: 10),
                        Icon(
                          Icons.schedule,
                          size: 14,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Text(
                            recipe.durationLabel,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    if (recipe.products.isNotEmpty) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(100),
                        child: LinearProgressIndicator(
                          value: recipe.productsProgress,
                          minHeight: 5,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '${recipe.checkedProducts}/${recipe.products.length} produits prêts',
                        style: theme.textTheme.labelSmall,
                      ),
                    ] else
                      Text(
                        'Aucun produit listé',
                        style: theme.textTheme.labelSmall,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyRecipes extends StatelessWidget {
  const _EmptyRecipes({required this.hasQuery, required this.onAdd});

  final bool hasQuery;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.restaurant_menu,
              size: 64,
              color: Theme.of(context).colorScheme.primary
                  .withValues(alpha: 0.6),
            ),
            const SizedBox(height: 16),
            Text(
              hasQuery
                  ? 'Aucune recette trouvée'
                  : 'Aucune recette pour le moment',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              hasQuery
                  ? 'Essayez un autre mot-clé.'
                  : 'Ajoutez vos recettes de camping : photos, étapes et '
                        'liste des produits nécessaires.',
              textAlign: TextAlign.center,
            ),
            if (!hasQuery) ...[
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add),
                label: const Text('Créer une recette'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
