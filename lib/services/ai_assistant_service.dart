import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

class AiAssistantConfig {
  const AiAssistantConfig({
    required this.baseUrl,
    required this.apiKey,
    required this.model,
  });

  final String baseUrl;
  final String apiKey;
  final String model;

  bool get isConfigured => baseUrl.trim().isNotEmpty && model.trim().isNotEmpty;

  static const _kBaseUrl = 'ai_base_url';
  static const _kApiKey = 'ai_api_key';
  static const _kModel = 'ai_model';

  static Future<AiAssistantConfig> load() async {
    final prefs = await SharedPreferences.getInstance();
    return AiAssistantConfig(
      baseUrl: prefs.getString(_kBaseUrl) ?? '',
      apiKey: prefs.getString(_kApiKey) ?? '',
      model: prefs.getString(_kModel) ?? 'gpt-4o-mini',
    );
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kBaseUrl, baseUrl.trim());
    await prefs.setString(_kApiKey, apiKey.trim());
    await prefs.setString(_kModel, model.trim());
  }
}

class AssistantAction {
  const AssistantAction({
    required this.type,
    required this.message,
    this.query,
    this.recipeTitle,
    this.recipeIngredients,
    this.recipeSteps,
    this.latitude,
    this.longitude,
    this.nearby = false,
  });

  final String type; // chat | search_spots | create_recipe | search_map
  final String message;
  final String? query;
  final String? recipeTitle;
  final List<String>? recipeIngredients;
  final List<String>? recipeSteps;
  final double? latitude;
  final double? longitude;

  /// Vrai si la recherche doit être faite autour de la position GPS.
  final bool nearby;
}

class AiAssistantService {
  const AiAssistantService();

  Future<AssistantAction> handle(String prompt) async {
    final config = await AiAssistantConfig.load();
    if (config.isConfigured) {
      try {
        return await _handleWithAi(config, prompt);
      } catch (_) {
        // fallback local
      }
    }
    return _handleLocally(prompt);
  }

  Future<AssistantAction> _handleWithAi(
    AiAssistantConfig config,
    String prompt,
  ) async {
    final uri = Uri.parse(_normalizeChatUrl(config.baseUrl));
    final client = HttpClient();
    final req = await client.postUrl(uri);
    req.headers.contentType = ContentType.json;
    if (config.apiKey.trim().isNotEmpty) {
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${config.apiKey.trim()}');
    }
    final body = jsonEncode({
      'model': config.model.trim(),
      'temperature': 0.2,
      'messages': [
        {
          'role': 'system',
          'content': '''
Tu es l'assistant de l'application Caudy Comping (camping/van/4x4).
Réponds en français. Retourne UNIQUEMENT un JSON valide avec cette forme:
{"type":"chat|search_spots|create_recipe|search_map","message":"...","query":"...","recipeTitle":"...","recipeIngredients":["..."],"recipeSteps":["..."],"latitude":null,"longitude":null,"nearby":false}
- search_spots: pour trouver/ajouter des spots/campings/points depuis internet (query = lieu ou besoin).
- create_recipe: pour créer une recette (remplis recipeTitle, recipeIngredients, recipeSteps).
- search_map: pour rechercher un lieu ou un service sur la carte (query = lieu/service ; mets nearby=true si l'utilisateur demande "autour de moi", "près de moi" ou à proximité de sa position GPS).
- chat: sinon.
Ne mets pas de markdown.
''',
        },
        {'role': 'user', 'content': prompt},
      ],
    });
    req.write(body);
    final resp = await req.close().timeout(const Duration(seconds: 25));
    final text = await resp.transform(utf8.decoder).join();
    client.close();
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception('HTTP ${resp.statusCode}');
    }
    final data = jsonDecode(text) as Map<String, dynamic>;
    final choices = (data['choices'] as List?) ?? const [];
    final content = (((choices.first as Map)['message'] as Map)['content'] ?? '')
        .toString()
        .trim();
    final jsonText = _extractJson(content);
    final map = jsonDecode(jsonText) as Map<String, dynamic>;
    return AssistantAction(
      type: (map['type'] ?? 'chat').toString(),
      message: (map['message'] ?? '').toString(),
      query: map['query']?.toString(),
      recipeTitle: map['recipeTitle']?.toString(),
      recipeIngredients: (map['recipeIngredients'] as List?)
          ?.map((e) => e.toString())
          .where((e) => e.trim().isNotEmpty)
          .toList(),
      recipeSteps: (map['recipeSteps'] as List?)
          ?.map((e) => e.toString())
          .where((e) => e.trim().isNotEmpty)
          .toList(),
      latitude: (map['latitude'] as num?)?.toDouble(),
      longitude: (map['longitude'] as num?)?.toDouble(),
      nearby: map['nearby'] == true || _isNearbyPrompt(prompt),
    );
  }

  String _normalizeChatUrl(String baseUrl) {
    var url = baseUrl.trim();
    if (url.endsWith('/')) url = url.substring(0, url.length - 1);
    if (url.endsWith('/chat/completions')) return url;
    if (url.endsWith('/v1')) return '$url/chat/completions';
    return '$url/v1/chat/completions';
  }

  String _extractJson(String text) {
    final start = text.indexOf('{');
    final end = text.lastIndexOf('}');
    if (start >= 0 && end > start) return text.substring(start, end + 1);
    return text;
  }

  AssistantAction _handleLocally(String prompt) {
    final trimmed = prompt.trim();
    final lowerPrompt = trimmed.toLowerCase();
    if (lowerPrompt.startsWith('carte:') ||
        lowerPrompt.startsWith('nearby:') ||
        lowerPrompt.startsWith('autour:')) {
      final nearby = lowerPrompt.startsWith('nearby:') ||
          lowerPrompt.startsWith('autour:');
      final q = trimmed.substring(trimmed.indexOf(':') + 1).trim();
      if (q.isNotEmpty) {
        return AssistantAction(
          type: 'search_map',
          message: nearby
              ? 'Recherche de « $q » autour de ta position et affichage sur la carte.'
              : 'Recherche de « $q » sur la carte.',
          query: q,
          nearby: nearby,
        );
      }
    }

    final p = prompt.toLowerCase();
    if (p.contains('recette') || p.contains('cuisin') || p.contains('manger')) {
      return _localRecipe(prompt);
    }
    if (p.contains('spot') ||
        p.contains('camping') ||
        p.contains('bivouac') ||
        p.contains('parking') ||
        p.contains('eau') ||
        p.contains('essence')) {
      final query = _extractPlace(prompt);
      return AssistantAction(
        type: 'search_spots',
        message: query == null
            ? 'Je peux chercher des spots sur OpenStreetMap. Indique un lieu (ex: "spots camping autour de Annecy").'
            : 'Recherche de spots autour de "$query".',
        query: query,
      );
    }
    const services = <String>[
      'medecin',
      'médecin',
      'docteur',
      'pharmacie',
      'pharmacien',
      'hopital',
      'hôpital',
      'dentiste',
      'garage',
      'garagiste',
      'restaurant',
      'supermarche',
      'supermarché',
      'station essence',
      'coiffeur',
      'boulangerie',
      'veterinaire',
      'vétérinaire',
      'police',
      'gendarmerie',
      'cafe',
      'café',
      'hotel',
      'hôtel',
      'aire de repos',
      'laverie',
      'tabac',
    ];
    final service = services.firstWhere(
      (word) => p.contains(word),
      orElse: () => '',
    );
    if (service.isNotEmpty) {
      final place = _extractPlace(prompt);
      final nearby = place == null || _isNearbyPrompt(p);
      final query = place == null ? service : '$service $place';
      return AssistantAction(
        type: 'search_map',
        message: nearby
            ? 'Je cherche des « $service » autour de ta position GPS et je les affiche sur la carte.'
            : 'Je cherche « $query » sur la carte.',
        query: query,
        nearby: nearby,
      );
    }

    if (p.contains('carte') ||
        p.contains('cherche') ||
        p.contains('où est') ||
        p.contains('ou est') ||
        p.contains('aller à') ||
        p.contains('aller a')) {
      final query = _extractPlace(prompt) ?? prompt.trim();
      return AssistantAction(
        type: 'search_map',
        message: 'Recherche de "$query" sur la carte.',
        query: query,
        nearby: _isNearbyPrompt(p),
      );
    }
    return const AssistantAction(
      type: 'chat',
      message:
          'Je peux t\'aider à :\n• trouver des spots sur internet (ex: "camping près de Briançon")\n• créer une recette (ex: "recette rapide pâtes thon")\n• rechercher un lieu sur la carte (ex: "Mont Blanc").\n\nAstuce : configure une IA (clé/API) dans les paramètres pour des réponses plus intelligentes.',
    );
  }

  AssistantAction _localRecipe(String prompt) {
    final lower = prompt.toLowerCase();
    final title = _recipeTitle(prompt);
    final ingredients = <String>[];
    void add(String name, String qty) {
      if (!ingredients.contains('$name|$qty')) ingredients.add('$name|$qty');
    }

    if (lower.contains('pâtes') || lower.contains('pates')) add('Pâtes', '200 g');
    if (lower.contains('riz')) add('Riz', '200 g');
    if (lower.contains('thon')) add('Thon en boîte', '1 boîte');
    if (lower.contains('oeuf') || lower.contains('œuf')) add('Œufs', '2');
    if (lower.contains('fromage')) add('Fromage', '50 g');
    if (lower.contains('tomate')) add('Tomates / sauce tomate', '200 g');
    if (lower.contains('pomme')) add('Pomme', '1');
    if (lower.contains('flocon') || lower.contains('avoine')) add('Flocons d\'avoine', '80 g');
    if (ingredients.isEmpty) {
      add('Ingrédient principal', '200 g');
      add('Huile d\'olive', '1 c. à soupe');
      add('Sel / poivre', '');
    }
    add('Eau', 'un peu');

    final steps = <String>[
      'Préparer les ingrédients et le matériel (réchaud, popote).',
      if (lower.contains('pâtes') || lower.contains('pates') || lower.contains('riz'))
        'Faire cuire la base (pâtes/riz) dans de l\'eau bouillante salée.'
      else
        'Chauffer la base à feu doux dans une poêle/casserole.',
      'Ajouter les ingrédients, assaisonner et mélanger 3 à 5 minutes.',
      'Goûter, ajuster, puis servir chaud.',
    ];

    return AssistantAction(
      type: 'create_recipe',
      message: 'J\'ai préparé un brouillon de recette. Tu peux l\'enregistrer et l\'ajuster.',
      recipeTitle: title,
      recipeIngredients: ingredients,
      recipeSteps: steps,
    );
  }

  String _recipeTitle(String prompt) {
    final cleaned = prompt
        .replaceAll(
          RegExp(
            '(cr?e|cree|cr?er|creer|une?|des?|la|le|recette|de|du|pour|moi|stp|svp)',
            caseSensitive: false,
          ),
          ' ',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.isEmpty) return 'Recette camping';
    final t = cleaned[0].toUpperCase() + cleaned.substring(1);
    return t.length > 50 ? t.substring(0, 50).trim() : t;
  }

  bool _isNearbyPrompt(String prompt) {
    return RegExp(
      r'(autour de moi|autour d.moi|près de moi|pres de moi|proche de moi|'
      r'à proximité|a proximite|pas loin|dans le coin|(?:^|\s)ici(?:\s|$))',
      caseSensitive: false,
    ).hasMatch(prompt);
  }

  String? _extractPlace(String prompt) {
    final m = RegExp(
      r'(?:près de|pres de|autour de|a |à |sur |vers )([^,.!?]+)$',
      caseSensitive: false,
    ).firstMatch(prompt);
    final raw = m?.group(1)?.trim();
    if (raw == null || raw.isEmpty) return null;
    final lower = raw.toLowerCase();
    if (lower == 'moi' ||
        lower == 'ici' ||
        lower == 'ma position' ||
        lower == 'moi-même' ||
        lower == 'moi meme' ||
        lower.contains('ma position') ||
        lower.contains('de moi')) {
      return null;
    }
    return raw;
  }
}
