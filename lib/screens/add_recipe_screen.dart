import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/recipe.dart';
import '../providers/recipes_provider.dart';
import '../services/photo_service.dart';
import '../services/recipe_photo_service.dart';
import '../widgets/local_photo.dart';

class AddRecipeScreen extends StatefulWidget {
  const AddRecipeScreen({
    super.key,
    this.recipe,
    this.autoScanPhoto = false,
  });

  final Recipe? recipe;

  /// Ouvre directement le sélecteur de photo et pré-remplit la recette.
  final bool autoScanPhoto;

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
  bool _autofilling = false;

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
    } else if (widget.autoScanPhoto) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _autofillFromPhoto();
      });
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

  Future<void> _autofillFromPhoto() async {
    if (_autofilling) return;
    final photoService = context.read<PhotoService>();
    final fileName = await photoService.pickScanPhoto();
    if (fileName == null || !mounted) return;

    setState(() {
      _photos.add(fileName);
      _autofilling = true;
    });

    try {
      final extraction = await const RecipePhotoService().extract(
        photos: photoService,
        fileName: fileName,
      );
      if (!mounted) return;
      _applyExtraction(extraction);
      _snack(
        extraction.source == 'ia'
            ? 'Recette remplie automatiquement par l’IA.'
            : 'Recette remplie automatiquement depuis la photo.',
      );
    } on RecipePhotoException catch (error) {
      if (!mounted) return;
      _snack(error.message);
      await _openAiHint();
    } catch (_) {
      if (!mounted) return;
      _snack('Lecture de la photo impossible. Réessaie avec une photo plus nette.');
    } finally {
      if (mounted) setState(() => _autofilling = false);
    }
  }

  void _applyExtraction(RecipeExtraction extraction) {
    setState(() {
      if (extraction.title.trim().isNotEmpty) {
        _titleController.text = extraction.title.trim();
      }
      if (extraction.servings > 0) {
        _servingsController.text = extraction.servings.toString();
      }
      if (extraction.durationMinutes > 0) {
        _durationController.text = extraction.durationMinutes.toString();
      }
      if (extraction.steps.isNotEmpty) {
        _descriptionController.text = extraction.steps
            .asMap()
            .entries
            .map((entry) => '${entry.key + 1}. ${entry.value}')
            .join('\n');
      } else if (extraction.rawText.trim().isNotEmpty &&
          _descriptionController.text.trim().isEmpty) {
        _descriptionController.text = extraction.rawText.trim();
      }

      if (extraction.ingredients.isNotEmpty) {
        for (final product in _products) {
          product.dispose();
        }
        _products
          ..clear()
          ..addAll(
            extraction.ingredients.map(
              (ingredient) => _ProductRow(
                name: ingredient.name,
                quantity: ingredient.quantity,
              ),
            ),
          );
        if (_products.isEmpty) _products.add(_ProductRow());
      }
    });
  }

  Future<void> _openAiHint() async {
    if (!mounted) return;
    final configure = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Améliorer la lecture'),
        content: const Text(
          'La lecture automatique utilise une IA de vision quand elle est configurée. '
          'Tu peux renseigner un endpoint compatible OpenAI (ex: OpenAI, OpenRouter, Ollama) '
          'dans Assistant → réglages IA.\n\n'
          'Sans IA, l’application utilise un service OCR en ligne gratuit : '
          'vérifie la connexion et utilise une photo bien cadrée.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Fermer'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Configurer l’IA'),
          ),
        ],
      ),
    );
    if (configure == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Ouvre l’Assistant (icône baguette) puis les réglages IA pour configurer un modèle de vision.',
          ),
        ),
      );
    }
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
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                onPressed: _autofilling ? null : _autofillFromPhoto,
                icon: _autofilling
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.auto_awesome),
                label: Text(
                  _autofilling
                      ? 'Lecture de la photo...'
                      : 'Remplir depuis une photo (IA)',
                ),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Choisis une capture d’écran ou une photo de recette : '
                'le nom, les ingrédients et les étapes sont remplis automatiquement.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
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
