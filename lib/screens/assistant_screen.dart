import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../providers/recipes_provider.dart';
import '../services/ai_assistant_service.dart';
import '../widgets/profile_action.dart';
import 'import_spots_screen.dart';
import 'map_screen.dart';
import 'recipe_detail_screen.dart';

class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key});

  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> {
  final TextEditingController _controller = TextEditingController();
  final List<_Msg> _messages = [
    const _Msg(
      fromUser: false,
      text:
          'Salut ! Je suis l’assistant Caudy. Je peux chercher des spots sur internet, créer une recette, ou rechercher un lieu sur la carte.',
    ),
  ];
  bool _busy = false;
  final AiAssistantService _service = const AiAssistantService();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send(String text) async {
    final prompt = text.trim();
    if (prompt.isEmpty || _busy) return;
    _controller.clear();
    setState(() {
      _messages.add(_Msg(fromUser: true, text: prompt));
      _busy = true;
    });

    final action = await _service.handle(prompt);
    if (!mounted) return;
    setState(() {
      _messages.add(_Msg(fromUser: false, text: action.message));
      _busy = false;
    });

    await _runAction(action);
  }

  Future<void> _runAction(AssistantAction action) async {
    switch (action.type) {
      case 'search_spots':
        if (!mounted) return;
        Navigator.push<void>(
          context,
          MaterialPageRoute<void>(builder: (_) => const ImportSpotsScreen()),
        );
        return;
      case 'create_recipe':
        await _createRecipe(action);
        return;
      case 'search_map':
        await _searchMap(action.query ?? '');
        return;
      default:
        return;
    }
  }

  Future<void> _createRecipe(AssistantAction action) async {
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

    final recipe = await context.read<RecipesProvider>().create(
          title: title,
          description: description,
          servings: 2,
          durationMinutes: 20,
          products: drafts,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Recette créée : ${recipe.title}')),
    );
    Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => RecipeDetailScreen(recipe: recipe),
      ),
    );
  }

  Future<void> _searchMap(String query) async {
    final q = query.trim();
    if (q.isEmpty) return;
    try {
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/search?format=jsonv2&limit=1&q=${Uri.encodeQueryComponent(q)}',
      );
      final client = HttpClient();
      final req = await client.getUrl(uri);
      req.headers.set(HttpHeaders.userAgentHeader, 'CaudyComping/1.0 (contact: app)');
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final resp = await req.close().timeout(const Duration(seconds: 10));
      final body = await resp.transform(utf8.decoder).join();
      client.close();
      final list = (jsonDecode(body) as List).cast<dynamic>();
      if (list.isEmpty) {
        if (!mounted) return;
        setState(() {
          _messages.add(const _Msg(fromUser: false, text: 'Aucun lieu trouvé sur la carte.'));
        });
        return;
      }
      final first = list.first as Map<String, dynamic>;
      final lat = double.parse(first['lat'].toString());
      final lon = double.parse(first['lon'].toString());
      final name = (first['display_name'] ?? q).toString();
      if (!mounted) return;
      setState(() {
        _messages.add(_Msg(fromUser: false, text: 'Lieu trouvé : $name'));
      });
      Navigator.push<void>(
        context,
        MaterialPageRoute<void>(
          builder: (_) => MapScreen(initialCenter: LatLng(lat, lon), initialZoom: 13),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _messages.add(const _Msg(fromUser: false, text: 'Recherche carte indisponible pour le moment.'));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Assistant'),
        actions: [
          const ProfileAction(),
          IconButton(
            tooltip: "Configurer l'IA (optionnel)",
            icon: const Icon(Icons.settings_outlined),
            onPressed: _openAiSettings,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  avatar: const Icon(Icons.add_location_alt_outlined, size: 18),
                  label: const Text('Spots internet'),
                  onPressed: () => _send('Trouve des spots camping autour de moi'),
                ),
                ActionChip(
                  avatar: const Icon(Icons.restaurant_menu, size: 18),
                  label: const Text('Créer recette'),
                  onPressed: () => _send('Crée une recette camping rapide avec pâtes et thon'),
                ),
                ActionChip(
                  avatar: const Icon(Icons.map_outlined, size: 18),
                  label: const Text('Recherche carte'),
                  onPressed: _askMapSearch,
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              itemCount: _messages.length,
              itemBuilder: (context, i) {
                final m = _messages[i];
                final align = m.fromUser ? Alignment.centerRight : Alignment.centerLeft;
                final bg = m.fromUser
                    ? theme.colorScheme.primaryContainer
                    : theme.colorScheme.surfaceContainerHighest;
                return Align(
                  alignment: align,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    padding: const EdgeInsets.all(12),
                    constraints: const BoxConstraints(maxWidth: 520),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(m.text),
                  ),
                );
              },
            ),
          ),
          if (_busy)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: LinearProgressIndicator(minHeight: 2),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      minLines: 1,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        hintText: 'Ex: spots bivouac près de Gap, recette rapide...',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onSubmitted: _send,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _busy ? null : () => _send(_controller.text),
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _askMapSearch() async {
    final c = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rechercher un lieu'),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Ex: Chamonix, lac de Sainte-Croix...'),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(context, c.text), child: const Text('Rechercher')),
        ],
      ),
    );
    c.dispose();
    if (value == null || value.trim().isEmpty) return;
    await _send('Recherche sur la carte: ${value.trim()}');
  }

  Future<void> _openAiSettings() async {
    final config = await AiAssistantConfig.load();
    if (!mounted) return;
    final baseUrl = TextEditingController(text: config.baseUrl);
    final apiKey = TextEditingController(text: config.apiKey);
    final model = TextEditingController(text: config.model);
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Configuration IA (optionnel)'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                "Sans configuration, l’assistant utilise des actions locales (recherche OSM/carte, brouillon recette). "
                "Pour une IA plus intelligente, indique un endpoint OpenAI-compatible.",
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: baseUrl,
                decoration: const InputDecoration(
                  labelText: 'Base URL (ex: https://api.openai.com/v1)',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: apiKey,
                decoration: const InputDecoration(labelText: 'Clé API (optionnel selon fournisseur)'),
                obscureText: true,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: model,
                decoration: const InputDecoration(labelText: 'Modèle (ex: gpt-4o-mini)'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Enregistrer')),
        ],
      ),
    );
    if (saved == true) {
      await AiAssistantConfig(
        baseUrl: baseUrl.text,
        apiKey: apiKey.text,
        model: model.text,
      ).save();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Configuration IA enregistrée')),
        );
      }
    }
    baseUrl.dispose();
    apiKey.dispose();
    model.dispose();
  }
}

class _Msg {
  const _Msg({required this.fromUser, required this.text});
  final bool fromUser;
  final String text;
}
