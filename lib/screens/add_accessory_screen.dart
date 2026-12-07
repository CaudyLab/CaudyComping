import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/accessory.dart';
import '../providers/accessories_provider.dart';
import '../utils/links.dart';

class AddAccessoryScreen extends StatefulWidget {
  const AddAccessoryScreen({super.key, this.accessory});

  final Accessory? accessory;

  @override
  State<AddAccessoryScreen> createState() => _AddAccessoryScreenState();
}

class _AddAccessoryScreenState extends State<AddAccessoryScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _priceController = TextEditingController();
  final TextEditingController _urlController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();

  AccessoryCategory _category = AccessoryCategory.autre;
  bool _purchased = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final accessory = widget.accessory;
    if (accessory != null) {
      _nameController.text = accessory.name;
      _priceController.text = accessory.price == null
          ? ''
          : Accessory.formatPrice(accessory.price)
              .replaceAll(' €', '')
              .replaceAll(',', '.');
      _urlController.text = accessory.url;
      _noteController.text = accessory.note;
      _category = accessory.category;
      _purchased = accessory.isPurchased;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    _urlController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  double? _parsePrice() {
    final raw = _priceController.text.trim().replaceAll(',', '.');
    if (raw.isEmpty) return null;
    return double.tryParse(raw);
  }

  Future<void> _openUrl() async {
    if (!isLikelyWebUrl(_urlController.text)) {
      _snack('Saisissez d\'abord un lien valide.');
      return;
    }
    final opened = await openExternalLink(_urlController.text);
    if (!opened && mounted) {
      _snack('Impossible d\'ouvrir ce lien.');
    }
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      _snack('Donnez un nom à cet accessoire.');
      return;
    }
    final url = normalizeHttpUrl(_urlController.text);
    if (url.isNotEmpty && !isLikelyWebUrl(url)) {
      _snack('Le lien d\'achat ne semble pas valide.');
      return;
    }
    final price = _parsePrice();
    if (_priceController.text.trim().isNotEmpty && price == null) {
      _snack('Prix invalide. Exemple : 24,90');
      return;
    }

    setState(() => _saving = true);
    final provider = context.read<AccessoriesProvider>();
    final existing = widget.accessory;
    if (existing == null) {
      await provider.add(
        name: name,
        category: _category,
        url: url,
        price: price,
        note: _noteController.text,
        isPurchased: _purchased,
      );
    } else {
      await provider.update(
        existing.copyWith(
          name: name,
          category: _category,
          url: url,
          price: price,
          clearPrice: price == null,
          note: _noteController.text,
          isPurchased: _purchased,
        ),
      );
    }
    if (!mounted) return;
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final accessory = widget.accessory;
    if (accessory == null) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Supprimer cet accessoire ?'),
        content: Text('« ${accessory.name} » sera retiré de la liste.'),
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
    await context.read<AccessoriesProvider>().delete(accessory);
    if (!mounted) return;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.accessory != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(editing ? 'Modifier l\'accessoire' : 'Nouvel accessoire'),
        actions: [
          if (editing)
            IconButton(
              onPressed: _delete,
              tooltip: 'Supprimer',
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _nameController,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Nom de l\'accessoire',
                  hintText: 'Ex. Réchaud à gaz, lampe frontale...',
                  prefixIcon: Icon(Icons.backpack_outlined),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Catégorie',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: AccessoryCategory.values.map((category) {
                  return ChoiceChip(
                    label: Text('${category.emoji} ${category.label}'),
                    selected: _category == category,
                    onSelected: (_) => setState(() => _category = category),
                  );
                }).toList(),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _priceController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                          RegExp(r'[0-9.,]'),
                        ),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Prix estimé',
                        hintText: '24,90',
                        prefixIcon: Icon(Icons.euro),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _urlController,
                keyboardType: TextInputType.url,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: 'Lien d\'achat (facultatif)',
                  hintText: 'https://www.decathlon.fr/...',
                  prefixIcon: const Icon(Icons.link),
                  suffixIcon: IconButton(
                    onPressed: _openUrl,
                    tooltip: 'Tester le lien',
                    icon: const Icon(Icons.open_in_new),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _noteController,
                minLines: 2,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Note (taille, modèle, boutique...)',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _purchased,
                onChanged: (value) => setState(() => _purchased = value),
                title: const Text('Déjà acheté'),
                subtitle: const Text('Cochez pour le ranger dans les achats terminés.'),
                secondary: const Icon(Icons.shopping_bag_outlined),
              ),
              const SizedBox(height: 12),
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
                          : 'Ajouter à ma liste',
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
