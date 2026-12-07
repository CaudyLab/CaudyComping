import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/recipe.dart';
import '../providers/recipes_provider.dart';
import '../services/photo_service.dart';
import '../widgets/local_photo.dart';

class AddRecipeScreen extends StatefulWidget {
  const AddRecipeScreen({super.key, this.recipe});

  final Recipe? recipe;

  @override
  State<AddRecipeScreen> createState() => _AddRecipeScreenState();
}

class _AddRecipeScreenState extends State<AddRecipeScreen> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();
  final TextEditingController _servingsController =
      TextEditingController(text: '2');
  final TextEditingController _durationController = TextEditingController();

  late final List<String> _photos = widget.recipe == null
      ? <String>[]
      : widget.recipe!.photos.map((photo) => photo.fileName).toList();

  late final List<_ProductRow> _products = widget.recipe == null
      ? <_ProductRow>[_ProductRow()]
      : widget.recipe!.products
          .map(
            (product) => _ProductRow(
              name: product.name,
              quantity: product.quantity,
            ),
          )
          .toList();

  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final recipe = widget.recipe;
    if (recipe != null) {
      _titleController.text = recipe.title;
      _descriptionController.text = recipe.description;
      _servingsController.text = recipe.servings.toString();
      if (recipe.durationMinutes > 0) {
        _durationController.text = recipe.durationMinutes.toString();
      }
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _servingsController.dispose();
    _durationController.dispose();
    for (final product in _products) {
      product.dispose();
    }
    super.dispose();
  }

  Future<void> _pickPhotos({required bool fromCamera}) async {
    final files = await context
        .read<PhotoService>()
        .pickPhotos(fromCamera: fromCamera);
    if (files.isEmpty || !mounted) return;
    setState(() => _photos.addAll(files));
  }

  void _addProductRow() {
    setState(() => _products.add(_ProductRow()));
  }

  void _removeProductRow(int index) {
    setState(() {
      final removed = _products.removeAt(index);
      removed.dispose();
      if (_products.isEmpty) _products.add(_ProductRow());
    });
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _save() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      _snack('Donnez un nom à votre recette.');
      return;
    }

    final servings =
        int.tryParse(_servingsController.text.trim())?.clamp(1, 60).toInt() ?? 2;
    final duration =
        int.tryParse(_durationController.text.trim())?.clamp(0, 2880).toInt() ??
            0;
    final drafts = _products
        .map(
          (row) => RecipeProductDraft(
            name: row.name.text,
            quantity: row.quantity.text,
          ),
        )
        .toList();

    setState(() => _saving = true);
    final provider = context.read<RecipesProvider>();
    final recipe = widget.recipe;
    if (recipe == null) {
      await provider.create(
        title: title,
        description: _descriptionController.text,
        servings: servings,
        durationMinutes: duration,
        photoFiles: _photos,
        products: drafts,
      );
    } else {
      await provider.update(
        recipe: recipe,
        title: title,
        description: _descriptionController.text,
        servings: servings,
        durationMinutes: duration,
        photoFiles: _photos,
        products: drafts,
      );
    }
    if (!mounted) return;
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.recipe != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(editing ? 'Modifier la recette' : 'Nouvelle recette'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _SectionTitle(
                icon: Icons.photo_library_outlined,
                label: 'Photos de la recette',
              ),
              const SizedBox(height: 8),
              if (_photos.isNotEmpty) ...[
                SizedBox(
                  height: 108,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _photos.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) => Stack(
                      alignment: Alignment.topRight,
                      children: [
                        LocalPhoto(
                          fileName: _photos[index],
                          width: 108,
                          height: 108,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        IconButton(
                          onPressed: () =>
                              setState(() => _photos.removeAt(index)),
                          icon: const CircleAvatar(
                            radius: 13,
                            backgroundColor: Colors.black54,
                            child: Icon(Icons.close, size: 15, color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickPhotos(fromCamera: true),
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text('Prendre photo'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickPhotos(fromCamera: false),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('Galerie'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              const _SectionTitle(
                icon: Icons.restaurant_menu,
                label: 'La recette',
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _titleController,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Nom de la recette',
                  hintText: 'Ex. Chili sin carne au feu de bois',
                  prefixIcon: Icon(Icons.edit_outlined),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _servingsController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Personnes',
                        prefixIcon: Icon(Icons.people_outline),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _durationController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Durée (min)',
                        prefixIcon: Icon(Icons.schedule),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _descriptionController,
                minLines: 4,
                maxLines: 12,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Préparation / étapes',
                  hintText:
                      '1. Préparer le feu...\n2. Faire revenir...\n3. Laisser mijoter...',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  const Expanded(
                    child: _SectionTitle(
                      icon: Icons.checklist,
                      label: 'Produits nécessaires',
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _addProductRow,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Ajouter'),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              ..._products.asMap().entries.map(
                    (entry) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 3,
                            child: TextField(
                              controller: entry.value.name,
                              textCapitalization: TextCapitalization.sentences,
                              decoration: InputDecoration(
                                labelText: 'Produit ${entry.key + 1}',
                                hintText: 'Riz, tomates, gaz...',
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: TextField(
                              controller: entry.value.quantity,
                              decoration: const InputDecoration(
                                labelText: 'Quantité',
                                hintText: '500 g',
                                isDense: true,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => _removeProductRow(entry.key),
                            tooltip: 'Retirer',
                            icon: const Icon(Icons.remove_circle_outline),
                          ),
                        ],
                      ),
                    ),
                  ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined),
                label: Text(
                  _saving
                      ? 'Enregistrement...'
                      : editing
                          ? 'Enregistrer les modifications'
                          : 'Enregistrer la recette',
                ),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProductRow {
  _ProductRow({String name = '', String quantity = ''})
      : name = TextEditingController(text: name),
        quantity = TextEditingController(text: quantity);

  final TextEditingController name;
  final TextEditingController quantity;

  void dispose() {
    name.dispose();
    quantity.dispose();
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 6),
        Text(
          label,
          style: Theme.of(context)
              .textTheme
              .titleSmall
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}
