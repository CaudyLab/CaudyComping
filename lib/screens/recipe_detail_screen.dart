import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/recipe.dart';
import '../providers/recipes_provider.dart';
import '../widgets/local_photo.dart';
import 'add_recipe_screen.dart';

class RecipeDetailScreen extends StatefulWidget {
  const RecipeDetailScreen({super.key, required this.recipe});

  final Recipe recipe;

  @override
  State<RecipeDetailScreen> createState() => _RecipeDetailScreenState();
}

class _RecipeDetailScreenState extends State<RecipeDetailScreen> {
  late Recipe _recipe = widget.recipe;

  Future<void> _refresh() async {
    final updated = await context.read<RecipesProvider>().getById(_recipe.id);
    if (updated != null && mounted) {
      setState(() => _recipe = updated);
    }
  }

  Future<void> _toggleProduct(RecipeProduct product) async {
    await context.read<RecipesProvider>().toggleProduct(product);
    await _refresh();
  }

  Future<void> _setAllProducts(bool checked) async {
    await context.read<RecipesProvider>().setAllProducts(_recipe, checked);
    await _refresh();
  }

  Future<void> _edit() async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(builder: (_) => AddRecipeScreen(recipe: _recipe)),
    );
    if (changed == true) {
      await _refresh();
    }
  }

  Future<void> _delete() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Supprimer cette recette ?'),
        content: Text('« ${_recipe.title} » et ses photos seront supprimés.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    await context.read<RecipesProvider>().delete(_recipe);
    if (!mounted) return;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final allChecked =
        _recipe.products.isNotEmpty &&
        _recipe.checkedProducts == _recipe.products.length;

    return Scaffold(
      appBar: AppBar(
        title: Text(_recipe.title),
        actions: [
          IconButton(
            onPressed: _edit,
            tooltip: 'Modifier',
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            onPressed: _delete,
            tooltip: 'Supprimer',
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 250,
                child: _recipe.photos.isEmpty
                    ? Container(
                        color: theme.colorScheme.primaryContainer,
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.restaurant_menu,
                          size: 72,
                          color: theme.colorScheme.onPrimaryContainer,
                        ),
                      )
                    : Stack(
                        fit: StackFit.expand,
                        children: [
                          PageView.builder(
                            itemCount: _recipe.photos.length,
                            itemBuilder: (context, index) => LocalPhoto(
                              fileName: _recipe.photos[index].fileName,
                              assetPath: _recipe.photoAssetPath(
                                _recipe.photos[index],
                              ),
                            ),
                          ),
                          Positioned(
                            right: 12,
                            bottom: 12,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black54,
                                borderRadius: BorderRadius.circular(100),
                              ),
                              child: Text(
                                '${_recipe.photos.length} photo'
                                '${_recipe.photos.length > 1 ? 's' : ''}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _MetaChip(
                          icon: Icons.people_outline,
                          label: _recipe.servingsLabel,
                        ),
                        _MetaChip(
                          icon: Icons.schedule,
                          label: _recipe.durationLabel,
                        ),
                        _MetaChip(
                          icon: Icons.checklist,
                          label:
                              '${_recipe.products.length} produit'
                              '${_recipe.products.length > 1 ? 's' : ''}',
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.checklist,
                                  size: 18,
                                  color: theme.colorScheme.primary,
                                ),
                                const SizedBox(width: 6),
                                const Expanded(
                                  child: Text(
                                    'Produits nécessaires',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15,
                                    ),
                                  ),
                                ),
                                if (_recipe.products.isNotEmpty)
                                  TextButton(
                                    onPressed: () =>
                                        _setAllProducts(!allChecked),
                                    child: Text(
                                      allChecked
                                          ? 'Tout décocher'
                                          : 'Tout cocher',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                              ],
                            ),
                            if (_recipe.products.isNotEmpty) ...[
                              ClipRRect(
                                borderRadius: BorderRadius.circular(100),
                                child: LinearProgressIndicator(
                                  value: _recipe.productsProgress,
                                  minHeight: 6,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '${_recipe.checkedProducts} sur '
                                '${_recipe.products.length} prêts',
                                style: theme.textTheme.labelSmall,
                              ),
                              const SizedBox(height: 4),
                              ..._recipe.products.map(
                                (product) => CheckboxListTile(
                                  value: product.isChecked,
                                  onChanged: (_) => _toggleProduct(product),
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  controlAffinity:
                                      ListTileControlAffinity.leading,
                                  title: Text(
                                    product.name,
                                    style: TextStyle(
                                      decoration: product.isChecked
                                          ? TextDecoration.lineThrough
                                          : null,
                                      color: product.isChecked
                                          ? theme.disabledColor
                                          : null,
                                    ),
                                  ),
                                  subtitle: product.quantity.isEmpty
                                      ? null
                                      : Text(product.quantity),
                                ),
                              ),
                            ] else
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                child: Text(
                                  'Aucun produit listé. Modifiez la recette '
                                  'pour ajouter les ingrédients et le matériel.',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.local_fire_department_outlined,
                                  size: 18,
                                  color: theme.colorScheme.primary,
                                ),
                                const SizedBox(width: 6),
                                const Text(
                                  'Préparation',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              _recipe.description.isEmpty
                                  ? 'Aucune étape notée pour cette recette.'
                                  : _recipe.description,
                              style: TextStyle(
                                height: 1.5,
                                color: _recipe.description.isEmpty
                                    ? theme.textTheme.bodySmall?.color
                                    : null,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Modifiée le '
                              '${DateFormat('dd/MM/yyyy').format(_recipe.updatedAt)}',
                              style: theme.textTheme.labelSmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Chip(
      avatar: Icon(icon, size: 16),
      label: Text(label),
      visualDensity: VisualDensity.compact,
    );
  }
}
