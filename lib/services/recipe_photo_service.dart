import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'ai_assistant_service.dart';
import 'photo_service.dart';

/// Ingrédient extrait d'une photo de recette.
class RecipeExtractIngredient {
  const RecipeExtractIngredient({required this.name, required this.quantity});

  final String name;
  final String quantity;
}

/// Résultat de l'analyse d'une photo de recette.
class RecipeExtraction {
  const RecipeExtraction({
    required this.title,
    required this.ingredients,
    required this.steps,
    required this.source,
    this.servings = 2,
    this.durationMinutes = 0,
    this.rawText = '',
  });

  /// Titre de la recette.
  final String title;

  /// Ingrédients avec leur quantité (peut être vide).
  final List<RecipeExtractIngredient> ingredients;

  /// Étapes de préparation (peut être vide).
  final List<String> steps;

  /// `ia` si l'extraction a été faite par un modèle de vision, sinon `ocr`.
  final String source;

  final int servings;
  final int durationMinutes;

  /// Texte brut reconnu, utile si la structure n'a pas pu être détectée.
  final String rawText;
}

/// Erreur lisible à afficher à l'utilisateur.
class RecipePhotoException implements Exception {
  const RecipePhotoException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Extrait une recette (titre, ingrédients, étapes) depuis une photo.
///
/// - Si une IA compatible OpenAI est configurée, on l'utilise en mode vision
///   (meilleure compréhension de la photo).
/// - Sinon, on utilise un service OCR en ligne sans clé (OCR.space, clé de
///   démonstration) puis on analyse le texte localement.
class RecipePhotoService {
  const RecipePhotoService();

  Future<RecipeExtraction> extract({
    required PhotoService photos,
    required String fileName,
  }) async {
    final file = await photos.fileFor(fileName);
    if (!await file.exists()) {
      throw const RecipePhotoException('Photo introuvable.');
    }
    final bytes = await file.readAsBytes();

    final config = await AiAssistantConfig.load();
    if (config.isConfigured) {
      try {
        final result = await _extractWithAi(config, bytes);
        if (result.ingredients.isNotEmpty || result.steps.isNotEmpty) {
          return result;
        }
      } catch (_) {
        // On retombe sur l'OCR local si l'IA ne répond pas (modèle sans vision,
        // endpoint indisponible, quota, etc.).
      }
    }

    final text = await _ocr(bytes);
    final parsed = RecipeTextParser.parse(text);
    if (parsed == null) {
      throw const RecipePhotoException(
        'Aucun texte de recette détecté sur cette photo. '
        'Essaie une photo plus nette et cadrée sur la recette.',
      );
    }
    return parsed;
  }

  Future<RecipeExtraction> _extractWithAi(
    AiAssistantConfig config,
    List<int> bytes,
  ) async {
    final uri = Uri.parse(_normalizeChatUrl(config.baseUrl));
    final dataUrl = 'data:image/jpeg;base64,${base64Encode(bytes)}';

    final client = HttpClient();
    try {
      final req = await client.postUrl(uri);
      req.headers.contentType = ContentType.json;
      if (config.apiKey.trim().isNotEmpty) {
        req.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer ${config.apiKey.trim()}',
        );
      }
      req.write(
        jsonEncode({
          'model': config.model.trim(),
          'temperature': 0.1,
          'messages': [
            {
              'role': 'system',
              'content':
                  'Tu extrais une recette de cuisine depuis une photo. '
                  'Réponds en français et UNIQUEMENT avec un JSON valide de la forme: '
                  '{"title":"...","servings":2,"durationMinutes":30,'
                  '"ingredients":[{"name":"...","quantity":"..."}],'
                  '"steps":["...","..."]}. '
                  'Ne mets pas de markdown. Si une information manque, laisse une valeur vide.',
            },
            {
              'role': 'user',
              'content': [
                {
                  'type': 'text',
                  'text':
                      'Extrais la recette visible sur cette photo (capture d’écran ou photo d’un livre/fiche).',
                },
                {
                  'type': 'image_url',
                  'image_url': {'url': dataUrl},
                },
              ],
            },
          ],
        }),
      );
      final resp = await req.close().timeout(const Duration(seconds: 60));
      final text = await resp.transform(utf8.decoder).join();
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw Exception('HTTP ${resp.statusCode}');
      }
      final data = jsonDecode(text) as Map<String, dynamic>;
      final choices = (data['choices'] as List?) ?? const [];
      if (choices.isEmpty) throw Exception('Réponse vide');
      final content = (((choices.first as Map)['message'] as Map)['content'] ??
              '')
          .toString()
          .trim();
      final map = jsonDecode(_extractJson(content)) as Map<String, dynamic>;

      final ingredients = <RecipeExtractIngredient>[];
      final rawIngredients = (map['ingredients'] as List?) ?? const [];
      for (final raw in rawIngredients) {
        if (raw is Map) {
          final name = (raw['name'] ?? raw['ingredient'] ?? '').toString().trim();
          final quantity = (raw['quantity'] ?? raw['quantite'] ?? '')
              .toString()
              .trim();
          if (name.isNotEmpty) {
            ingredients.add(
              RecipeExtractIngredient(name: name, quantity: quantity),
            );
          }
        } else {
          final parsed = RecipeTextParser.parseIngredient(raw.toString());
          if (parsed != null) ingredients.add(parsed);
        }
      }

      final steps = ((map['steps'] as List?) ?? const [])
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();

      final servings = int.tryParse(map['servings']?.toString() ?? '');
      final duration = int.tryParse(map['durationMinutes']?.toString() ?? '');

      return RecipeExtraction(
        title: (map['title'] ?? '').toString().trim(),
        ingredients: ingredients,
        steps: steps,
        source: 'ia',
        servings: (servings ?? 2).clamp(1, 60).toInt(),
        durationMinutes: (duration ?? 0).clamp(0, 2880).toInt(),
        rawText: content,
      );
    } finally {
      client.close();
    }
  }

  Future<String> _ocr(List<int> bytes) async {
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('https://api.ocr.space/parse/image'),
      )
        ..fields['apikey'] = 'helloworld'
        ..fields['language'] = 'fre'
        ..fields['isOverlayRequired'] = 'false'
        ..fields['scale'] = 'true'
        ..fields['OCREngine'] = '2'
        ..files.add(
          http.MultipartFile.fromBytes(
            'file',
            bytes,
            filename: 'recette.jpg',
          ),
        );
      final streamed = await request.send().timeout(
            const Duration(seconds: 60),
          );
      final response = await http.Response.fromStream(streamed);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw const RecipePhotoException(
          'Lecture de la photo indisponible pour le moment. '
          'Vérifie ta connexion et réessaie.',
        );
      }
      final map = jsonDecode(response.body) as Map<String, dynamic>;
      if (map['IsErroredOnProcessing'] == true) {
        final message = (map['ErrorMessage'] ?? '').toString();
        throw RecipePhotoException(
          message.isEmpty
              ? 'Lecture de la photo impossible.'
              : 'Lecture de la photo impossible : $message',
        );
      }
      final results = (map['ParsedResults'] as List?) ?? const [];
      final buffer = StringBuffer();
      for (final item in results) {
        buffer.writeln(((item as Map)['ParsedText'] ?? '').toString());
      }
      final text = buffer.toString().trim();
      if (text.isEmpty) {
        throw const RecipePhotoException('Aucun texte détecté sur la photo.');
      }
      return text;
    } on RecipePhotoException {
      rethrow;
    } catch (_) {
      throw const RecipePhotoException(
        'Impossible de lire la photo. Vérifie ta connexion et réessaie.',
      );
    }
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
}

/// Analyse locale d'un texte OCR pour en déduire une recette.
class RecipeTextParser {
  const RecipeTextParser._();

  static final RegExp _ingredientHeader = RegExp(
    r'^ingr[eé]dients?\b',
    caseSensitive: false,
  );
  static final RegExp _stepsHeader = RegExp(
    r'^(pr[eé]paration|instructions|[eé]tapes?|r[eé]alisation|m[eé]thode|cuisson)\b',
    caseSensitive: false,
  );

  static const Set<String> _units = {
    'g',
    'gr',
    'gramme',
    'grammes',
    'kg',
    'mg',
    'ml',
    'cl',
    'dl',
    'l',
    'litre',
    'litres',
    'cc',
    'cuillère',
    'cuillères',
    'cuillere',
    'cuilleres',
    'càs',
    'cas',
    'càc',
    'cac',
    'c.',
    'c',
    's.',
    'à',
    'a',
    'soupe',
    'café',
    'pincée',
    'pincées',
    'pincee',
    'pincees',
    'cafe',
    'tranche',
    'tranches',
    'gousse',
    'gousses',
    'boîte',
    'boîtes',
    'boite',
    'boites',
    'sachet',
    'sachets',
    'verre',
    'verres',
    'tasse',
    'tasses',
    'unité',
    'unités',
    'unite',
    'unites',
    'branche',
    'branches',
    'botte',
    'bottes',
    'paquet',
    'paquets',
    'portion',
    'portions',
    'feuille',
    'feuilles',
  };

  static RecipeExtraction? parse(String raw) {
    final lines = raw
        .split(RegExp(r'\r?\n'))
        .map(_cleanLine)
        .where((line) => line.isNotEmpty)
        .toList();
    if (lines.isEmpty) return null;

    var ingredientStart = -1;
    var stepsStart = -1;
    for (var i = 0; i < lines.length; i++) {
      final line = _normalize(lines[i]);
      if (ingredientStart == -1 && _ingredientHeader.hasMatch(line)) {
        ingredientStart = i;
      }
      if (stepsStart == -1 && _stepsHeader.hasMatch(line)) {
        stepsStart = i;
      }
    }

    // Le titre est la première ligne « parlante » avant les ingrédients.
    String? title;
    final titleLimit = ingredientStart >= 0
        ? ingredientStart
        : (stepsStart >= 0 ? stepsStart : lines.length);
    for (var i = 0; i < titleLimit; i++) {
      final line = lines[i];
      if (line.length < 3 || line.length > 90) continue;
      if (_isHeader(line)) continue;
      if (_looksLikeIngredient(line) && line.length < 20) continue;
      title = line;
      break;
    }
    title ??= 'Recette importée';

    // Ingrédients.
    final ingredients = <RecipeExtractIngredient>[];
    if (ingredientStart >= 0) {
      final end = stepsStart > ingredientStart ? stepsStart : lines.length;
      for (var i = ingredientStart + 1; i < end; i++) {
        final item = parseIngredient(lines[i]);
        if (item != null) ingredients.add(item);
      }
    }
    if (ingredients.isEmpty) {
      final end = stepsStart >= 0 ? stepsStart : lines.length;
      for (var i = 0; i < end; i++) {
        final item = parseIngredient(lines[i]);
        if (item != null && item.quantity.isNotEmpty) ingredients.add(item);
      }
    }

    // Étapes.
    final steps = <String>[];
    if (stepsStart >= 0) {
      final buffer = <String>[];
      for (var i = stepsStart + 1; i < lines.length; i++) {
        final line = lines[i];
        final numbered = RegExp(r'^\s*\d+\s*[\.\)\-:]\s*(.+)$').firstMatch(line);
        if (numbered != null) {
          if (buffer.isNotEmpty) {
            steps.add(buffer.join(' ').trim());
            buffer.clear();
          }
          buffer.add(numbered.group(1)!.trim());
        } else if (!_isHeader(line)) {
          buffer.add(line);
        }
      }
      if (buffer.isNotEmpty) steps.add(buffer.join(' ').trim());
      steps.removeWhere((step) => step.isEmpty);
    }

    final servings = _extractServings(raw);
    final duration = _extractDuration(raw);

    if (ingredients.isEmpty && steps.isEmpty) {
      // Rien de structuré : on renvoie au moins le texte pour pré-remplir.
      if (raw.trim().length < 12) return null;
      return RecipeExtraction(
        title: title,
        ingredients: const [],
        steps: const [],
        source: 'ocr',
        servings: servings,
        durationMinutes: duration,
        rawText: raw.trim(),
      );
    }

    return RecipeExtraction(
      title: title,
      ingredients: ingredients,
      steps: steps,
      source: 'ocr',
      servings: servings,
      durationMinutes: duration,
      rawText: raw.trim(),
    );
  }

  /// Analyse une ligne du type « 200 g de pâtes » ou « Sel et poivre ».
  static RecipeExtractIngredient? parseIngredient(String line) {
    var value = _cleanLine(line);
    value = value
        .replaceFirst(RegExp(r'^[\-\u2022\*\u25CF\u25AA\u25E6\s]+'), '')
        .trim();
    if (value.isEmpty || value.length < 2) return null;
    if (_isHeader(value)) return null;

    final tokens = value.split(RegExp(r'\s+'));
    final quantity = <String>[];
    var index = 0;
    while (index < tokens.length && quantity.length < 5) {
      final token = tokens[index];
      final normalized = _normalize(token).replaceAll(',', '.');
      final isNumber = RegExp(r'^[\d\u00BC-\u00BE.,/]+$').hasMatch(normalized) ||
          RegExp(r'^\d+(?:[.,/]\d+)?(?:g|kg|mg|ml|cl|dl|l|cc)$')
              .hasMatch(normalized);
      final isUnit = _units.contains(normalized);
      if (quantity.isEmpty) {
        if (!isNumber) break;
        quantity.add(token);
      } else if (isNumber || isUnit) {
        quantity.add(token);
      } else {
        break;
      }
      index++;
    }

    var name = tokens.sublist(index).join(' ').trim();
    name = name
        .replaceFirst(
          RegExp(
            r"^(?:de|du|des|d'|d’|la|le|les|l'|l’)\s*",
            caseSensitive: false,
          ),
          '',
        )
        .trim();
    if (name.isEmpty) return null;
    if (name.length < 2) return null;
    if (RegExp(r'^\d+$').hasMatch(name)) return null;

    return RecipeExtractIngredient(
      name: name,
      quantity: quantity.join(' ').trim(),
    );
  }

  static bool _looksLikeIngredient(String line) {
    final item = parseIngredient(line);
    return item != null && item.quantity.isNotEmpty;
  }

  static bool _isHeader(String line) {
    final normalized = _normalize(line).replaceAll(':', '').trim();
    if (normalized.isEmpty) return true;
    final words = normalized.split(RegExp(r'\s+'));
    if (words.length > 4) return false;
    return RegExp(
      r'^(ingr[eé]dients?|pr[eé]paration|instructions|[eé]tapes?|r[eé]alisation|m[eé]thode|cuisson|recette|pour \d+ personnes?|temps de pr[eé]paration|temps de cuisson)$',
    ).hasMatch(normalized);
  }

  static String _cleanLine(String line) {
    return line
        .replaceAll('\u00A0', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String _normalize(String value) {
    return value
        .toLowerCase()
        .replaceAll('é', 'e')
        .replaceAll('è', 'e')
        .replaceAll('ê', 'e')
        .replaceAll('à', 'a')
        .replaceAll('â', 'a')
        .replaceAll('î', 'i')
        .replaceAll('ï', 'i')
        .replaceAll('ô', 'o')
        .replaceAll('û', 'u')
        .replaceAll('ù', 'u')
        .replaceAll('ç', 'c')
        .replaceAll('œ', 'oe')
        .trim();
  }

  static int _extractServings(String raw) {
    final match = RegExp(
      r'(\d+)\s*(?:personnes?|parts?|portions?)',
      caseSensitive: false,
    ).firstMatch(raw);
    final value = int.tryParse(match?.group(1) ?? '');
    if (value == null) return 2;
    return value.clamp(1, 60).toInt();
  }

  static int _extractDuration(String raw) {
    final hours = RegExp(r'(\d+)\s*(?:h|heures?)', caseSensitive: false)
        .firstMatch(raw);
    final minutes = RegExp(r'(\d+)\s*(?:min|minutes?)', caseSensitive: false)
        .firstMatch(raw);
    var total = 0;
    if (hours != null) {
      total += (int.tryParse(hours.group(1) ?? '') ?? 0) * 60;
    }
    if (minutes != null) {
      total += int.tryParse(minutes.group(1) ?? '') ?? 0;
    }
    return total.clamp(0, 2880).toInt();
  }
}
