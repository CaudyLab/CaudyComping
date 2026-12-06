import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:xml/xml.dart';

import '../models/imported_spot.dart';
import '../models/spot.dart';
import '../utils/geo.dart';

/// Erreur lisible à afficher dans l'écran d'import.
class SpotImportException implements Exception {
  const SpotImportException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Résultat d'une recherche de région (Nominatim).
class RegionSearchResult {
  const RegionSearchResult({required this.displayName, required this.bounds});

  final String displayName;
  final LatLngBounds bounds;
}

/// Import de points d'intérêt depuis OpenStreetMap ou depuis un fichier
/// exporté par une autre application (Trace 4x4, appli de camping...).
///
/// Aucune clé n'est nécessaire : OpenStreetMap fournit les données via
/// l'API Overpass, et la recherche de région passe par Nominatim. Les deux
/// services publics demandent un usage raisonnable ; les requêtes restent
/// limitées à la zone choisie et les échecs sont expliqués à l'utilisateur.
class SpotImportService {
  const SpotImportService();

  static const String userAgent =
      'CaudyComping/1.6.0 (import de spots OpenStreetMap)';

  static const Duration _httpTimeout = Duration(seconds: 20);
  static const Duration _overpassTimeout = Duration(seconds: 45);

  static const List<String> _overpassEndpoints = [
    'https://overpass-api.de/api/interpreter',
    'https://overpass.kumi.systems/api/interpreter',
    'https://overpass.private.coffee/api/interpreter',
  ];

  /// Filtres Overpass par catégorie de l'application.
  static const Map<SpotCategory, List<(String, String)>> _osmFilters = {
    SpotCategory.camping: [
      ('tourism', 'camp_site'),
      ('tourism', 'caravan_site'),
      ('tourism', 'camp_pitch'),
    ],
    SpotCategory.bivouac: [
      ('tourism', 'wilderness_hut'),
      ('tourism', 'alpine_hut'),
      ('amenity', 'shelter'),
    ],
    SpotCategory.pointEau: [
      ('amenity', 'drinking_water'),
      ('amenity', 'water_point'),
      ('natural', 'spring'),
    ],
    SpotCategory.vue: [('tourism', 'viewpoint')],
    SpotCategory.feu: [('amenity', 'firepit'), ('amenity', 'bbq')],
    SpotCategory.bonSpot: [('tourism', 'picnic_site')],
    SpotCategory.stationEssence: [('amenity', 'fuel')],
    SpotCategory.hotel: [
      ('tourism', 'hotel'),
      ('tourism', 'hostel'),
      ('tourism', 'apartment'),
      ('tourism', 'guest_house'),
    ],
  };

  /// Catégories proposées pour la recherche en ligne.
  static const List<SpotCategory> onlineCategories = [
    SpotCategory.camping,
    SpotCategory.bivouac,
    SpotCategory.pointEau,
    SpotCategory.vue,
    SpotCategory.feu,
    SpotCategory.bonSpot,
    SpotCategory.stationEssence,
    SpotCategory.hotel,
  ];

  // ------------------------------------------------------------- En ligne

  /// Cherche une région (ville, département, parc...) et renvoie sa zone.
  Future<RegionSearchResult?> findRegion(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
      'q': trimmed,
      'format': 'jsonv2',
      'limit': '1',
      'addressdetails': '0',
      'accept-language': 'fr',
    });
    final body = await _httpGet(uri, timeout: _httpTimeout);
    if (body == null) {
      throw const SpotImportException(
        'Recherche de région indisponible. Vérifiez votre connexion.',
      );
    }
    try {
      final decoded = jsonDecode(body);
      if (decoded is! List || decoded.isEmpty) return null;
      final first = decoded.first;
      if (first is! Map) return null;
      final bbox = first['boundingbox'];
      if (bbox is! List || bbox.length < 4) return null;
      final south = double.tryParse('${bbox[0]}');
      final north = double.tryParse('${bbox[1]}');
      final west = double.tryParse('${bbox[2]}');
      final east = double.tryParse('${bbox[3]}');
      if (south == null || north == null || west == null || east == null) {
        return null;
      }
      return RegionSearchResult(
        displayName:
            (first['display_name'] as String?)?.trim().isNotEmpty == true
            ? (first['display_name'] as String).trim()
            : trimmed,
        bounds: LatLngBounds(LatLng(south, west), LatLng(north, east)),
      );
    } catch (_) {
      throw const SpotImportException(
        'La réponse du service de recherche est illisible.',
      );
    }
  }

  /// Interroge OpenStreetMap pour la zone et les catégories demandées.
  Future<List<ImportedSpot>> fetchOpenStreetMap({
    required LatLngBounds bounds,
    required Set<SpotCategory> categories,
  }) async {
    if (categories.isEmpty) {
      throw const SpotImportException(
        'Choisissez au moins une catégorie à importer.',
      );
    }
    final query = buildOverpassQuery(bounds: bounds, categories: categories);
    SpotImportException? lastError;
    var busy = false;
    for (final endpoint in _overpassEndpoints) {
      final response = await _httpPost(
        endpoint,
        Uri(queryParameters: {'data': query}).query,
        timeout: _overpassTimeout,
      );
      if (response == null) continue;
      final (status, body) = response;
      if (status != HttpStatus.ok) {
        if (status == HttpStatus.tooManyRequests ||
            status == HttpStatus.badGateway ||
            status == HttpStatus.serviceUnavailable) {
          busy = true;
        }
        continue;
      }
      try {
        return parseOverpassResponse(body, allowedCategories: categories);
      } on SpotImportException catch (error) {
        lastError = error;
        if (_looksBusy(body)) busy = true;
      }
    }
    if (busy) {
      throw const SpotImportException(
        'Les serveurs OpenStreetMap sont momentanément saturés. '
        'Réessayez dans une minute ou réduisez la zone.',
      );
    }
    throw lastError ??
        const SpotImportException(
          'Serveur OpenStreetMap injoignable. Réessayez dans un instant.',
        );
  }

  /// Reconnaît une page d'erreur de capacité renvoyée par Overpass.
  static bool _looksBusy(String body) {
    final text = body.toLowerCase();
    return text.contains('runtime error') ||
        text.contains('capacity') ||
        text.contains('too many requests') ||
        text.contains('gateway timeout') ||
        text.trimLeft().startsWith('<');
  }

  /// Construit la requête Overpass QL pour une zone rectangulaire.
  static String buildOverpassQuery({
    required LatLngBounds bounds,
    required Set<SpotCategory> categories,
  }) {
    final area =
        '(${bounds.south.toStringAsFixed(6)},'
        '${bounds.west.toStringAsFixed(6)},'
        '${bounds.north.toStringAsFixed(6)},'
        '${bounds.east.toStringAsFixed(6)})';
    final clauses = <String>[];
    for (final category in categories) {
      final filters = _osmFilters[category];
      if (filters == null) continue;
      for (final (key, value) in filters) {
        clauses.add('nwr["$key"="$value"]$area');
      }
    }
    return '[out:json][timeout:40];\n(\n  ${clauses.join(';\n  ')};\n);\n'
        'out center 600;';
  }

  /// Convertit une réponse Overpass en points importables.
  static List<ImportedSpot> parseOverpassResponse(
    String body, {
    Set<SpotCategory>? allowedCategories,
  }) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(body);
    } catch (_) {
      throw const SpotImportException(
        'La réponse d\'OpenStreetMap est illisible.',
      );
    }
    if (decoded is! Map) return const [];
    final remark = decoded['remark'];
    if (remark is String && remark.trim().isNotEmpty) {
      throw const SpotImportException(
        'La recherche a pris trop de temps sur OpenStreetMap. '
        'Réduisez la zone ou le rayon, puis réessayez.',
      );
    }
    final elements = decoded['elements'];
    if (elements is! List) return const [];

    final result = <ImportedSpot>[];
    for (final element in elements) {
      if (element is! Map) continue;
      final tags = <String, String>{};
      final rawTags = element['tags'];
      if (rawTags is Map) {
        for (final entry in rawTags.entries) {
          if (entry.key is String && entry.value is String) {
            tags[entry.key as String] = entry.value as String;
          }
        }
      }

      double? latitude = (element['lat'] as num?)?.toDouble();
      double? longitude = (element['lon'] as num?)?.toDouble();
      if (latitude == null || longitude == null) {
        final center = element['center'];
        if (center is Map) {
          latitude = (center['lat'] as num?)?.toDouble();
          longitude = (center['lon'] as num?)?.toDouble();
        }
      }
      if (latitude == null || longitude == null) continue;

      final category = categoryFromOsmTags(tags);
      if (allowedCategories != null && !allowedCategories.contains(category)) {
        continue;
      }

      final rawName =
          (tags['name'] ??
                  tags['operator'] ??
                  tags['brand'] ??
                  tags['ref'] ??
                  '')
              .trim();
      final name = rawName.isEmpty ? '${category.label} (OSM)' : rawName;
      final note = _osmNote(tags);

      // Évite les doublons entre un nœud et le centre de son chemin.
      final duplicate = result.any(
        (existing) =>
            existing.category == category &&
            Geo.distanceMeters(
                  existing.latitude,
                  existing.longitude,
                  latitude!,
                  longitude!,
                ) <
                40,
      );
      if (duplicate) continue;

      result.add(
        ImportedSpot(
          name: name,
          category: category,
          latitude: latitude,
          longitude: longitude,
          note: note,
          source: 'OpenStreetMap',
        ),
      );
    }
    return result;
  }

  static SpotCategory categoryFromOsmTags(Map<String, String> tags) {
    final tourism = tags['tourism'];
    final amenity = tags['amenity'];
    final natural = tags['natural'];
    if (tourism == 'camp_site' ||
        tourism == 'caravan_site' ||
        tourism == 'camp_pitch') {
      return SpotCategory.camping;
    }
    if (tourism == 'wilderness_hut' ||
        tourism == 'alpine_hut' ||
        amenity == 'shelter') {
      return SpotCategory.bivouac;
    }
    if (amenity == 'drinking_water' ||
        amenity == 'water_point' ||
        natural == 'spring') {
      return SpotCategory.pointEau;
    }
    if (tourism == 'viewpoint') return SpotCategory.vue;
    if (amenity == 'firepit' || amenity == 'bbq') return SpotCategory.feu;
    if (tourism == 'picnic_site') return SpotCategory.bonSpot;
    if (amenity == 'fuel') return SpotCategory.stationEssence;
    if (tourism == 'hotel' ||
        tourism == 'hostel' ||
        tourism == 'apartment' ||
        tourism == 'guest_house') {
      return SpotCategory.hotel;
    }
    return SpotCategory.autre;
  }

  static String _osmNote(Map<String, String> tags) {
    final parts = <String>[];
    final description = tags['description']?.trim();
    if (description != null && description.isNotEmpty) {
      parts.add(
        description.length > 400
            ? '${description.substring(0, 400)}…'
            : description,
      );
    }
    final opening = (tags['opening_hours'] ?? '').trim();
    if (opening.isNotEmpty) parts.add('Horaires : $opening');
    final website =
        (tags['website'] ?? tags['contact:website'] ?? tags['url'] ?? '')
            .trim();
    if (website.isNotEmpty) parts.add('Site : $website');
    final phone = (tags['phone'] ?? tags['contact:phone'] ?? '').trim();
    if (phone.isNotEmpty) parts.add('Téléphone : $phone');
    parts.add('Source : OpenStreetMap (ODbL)');
    return parts.join('\n');
  }

  // -------------------------------------------------------------- Fichiers

  /// Décode un fichier texte en UTF-8, avec repli Latin-1.
  static String decodeBytes(Uint8List bytes) {
    final data =
        bytes.length >= 3 &&
            bytes[0] == 0xEF &&
            bytes[1] == 0xBB &&
            bytes[2] == 0xBF
        ? bytes.sublist(3)
        : bytes;
    try {
      return utf8.decode(data);
    } catch (_) {
      return latin1.decode(data, allowInvalid: true);
    }
  }

  /// Parse un fichier exporté par une autre application.
  ///
  /// Formats acceptés : GPX, KML, GeoJSON et CSV.
  List<ImportedSpot> parseText(
    String content, {
    required String fileName,
    SpotCategory defaultCategory = SpotCategory.camping,
  }) {
    final extension = fileName.contains('.')
        ? fileName.split('.').last.toLowerCase().trim()
        : '';
    final text = content.startsWith('\uFEFF') ? content.substring(1) : content;
    switch (extension) {
      case 'gpx':
        return _parseGpx(text, defaultCategory);
      case 'kml':
        return _parseKml(text, defaultCategory);
      case 'geojson':
      case 'json':
        return _parseGeoJson(text, defaultCategory);
      case 'csv':
      case 'txt':
        return _parseCsv(text, defaultCategory);
      default:
        throw const SpotImportException(
          'Format non reconnu. Utilisez un fichier GPX, KML, GeoJSON ou CSV.',
        );
    }
  }

  static List<ImportedSpot> _parseGpx(
    String content,
    SpotCategory defaultCategory,
  ) {
    final XmlDocument document;
    try {
      document = XmlDocument.parse(content);
    } catch (_) {
      throw const SpotImportException(
        'Le fichier GPX est illisible. Vérifiez qu\'il n\'est pas abîmé.',
      );
    }
    var elements = document.findAllElements('wpt').toList();
    if (elements.isEmpty) {
      elements = document.findAllElements('rtept').toList();
    }
    if (elements.isEmpty) {
      throw const SpotImportException(
        'Ce fichier GPX ne contient aucun point (waypoint). Exportez les '
        'points d\'intérêt depuis l\'autre application plutôt qu\'une trace.',
      );
    }
    final result = <ImportedSpot>[];
    for (final element in elements) {
      final latitude = double.tryParse(element.getAttribute('lat') ?? '');
      final longitude = double.tryParse(element.getAttribute('lon') ?? '');
      if (!_isValidCoordinate(latitude, longitude)) continue;
      final name = _childText(element, const ['name']).trim();
      final description = _childText(element, const [
        'desc',
        'cmt',
        'notes',
      ]).trim();
      final type = [
        _childText(element, const ['type']).trim(),
        _childText(element, const ['sym']).trim(),
      ].where((value) => value.isNotEmpty).join(' ');
      final category = guessCategory(
        '$type $name $description',
        defaultCategory,
      );
      result.add(
        ImportedSpot(
          name: name.isEmpty ? '${category.label} importé' : name,
          category: category,
          latitude: latitude!,
          longitude: longitude!,
          note: description,
          source: 'Fichier GPX',
        ),
      );
    }
    if (result.isEmpty) {
      throw const SpotImportException(
        'Aucun point valide trouvé dans ce fichier GPX.',
      );
    }
    return result;
  }

  static List<ImportedSpot> _parseKml(
    String content,
    SpotCategory defaultCategory,
  ) {
    final XmlDocument document;
    try {
      document = XmlDocument.parse(content);
    } catch (_) {
      throw const SpotImportException(
        'Le fichier KML est illisible. Vérifiez qu\'il n\'est pas abîmé.',
      );
    }
    final placemarks = document.findAllElements('Placemark').toList();
    final result = <ImportedSpot>[];
    for (final placemark in placemarks) {
      final name = _childText(placemark, const ['name']).trim();
      final description = _stripHtml(
        _childText(placemark, const ['description']).trim(),
      );
      final pairs = <(double, double)>[];
      for (final point in placemark.findAllElements('Point')) {
        final coordinates = _childText(point, const ['coordinates']).trim();
        final pair = _parseKmlCoordinate(coordinates);
        if (pair != null) pairs.add(pair);
      }
      if (pairs.isEmpty) {
        // Trace KML (gx:Track) : on garde les points de passage.
        for (final coordinate in placemark.findAllElements('coord')) {
          final parts = coordinate.innerText.trim().split(RegExp(r'\s+'));
          if (parts.length >= 2) {
            final longitude = double.tryParse(parts[0]);
            final latitude = double.tryParse(parts[1]);
            if (_isValidCoordinate(latitude, longitude)) {
              pairs.add((latitude!, longitude!));
            }
          }
        }
      }
      for (final (latitude, longitude) in pairs) {
        final category = guessCategory('$name $description', defaultCategory);
        result.add(
          ImportedSpot(
            name: name.isEmpty ? '${category.label} importé' : name,
            category: category,
            latitude: latitude,
            longitude: longitude,
            note: description,
            source: 'Fichier KML',
          ),
        );
      }
    }
    if (result.isEmpty) {
      throw const SpotImportException(
        'Aucun point trouvé dans ce fichier KML.',
      );
    }
    return result;
  }

  static (double, double)? _parseKmlCoordinate(String value) {
    if (value.isEmpty) return null;
    final first = value.split(RegExp(r'\s+')).first;
    final parts = first.split(',');
    if (parts.length < 2) return null;
    final longitude = double.tryParse(parts[0]);
    final latitude = double.tryParse(parts[1]);
    if (!_isValidCoordinate(latitude, longitude)) return null;
    return (latitude!, longitude!);
  }

  static List<ImportedSpot> _parseGeoJson(
    String content,
    SpotCategory defaultCategory,
  ) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(content);
    } catch (_) {
      throw const SpotImportException(
        'Le fichier GeoJSON est illisible. Vérifiez qu\'il est valide.',
      );
    }
    final features = <Map>[];
    if (decoded is Map) {
      final type = decoded['type'];
      if (type == 'FeatureCollection' && decoded['features'] is List) {
        features.addAll((decoded['features'] as List).whereType<Map>());
      } else if (type == 'Feature') {
        features.add(decoded);
      } else if (type == 'Point' || type == 'MultiPoint') {
        features.add({'type': 'Feature', 'geometry': decoded});
      }
    } else if (decoded is List) {
      features.addAll(decoded.whereType<Map>());
    }
    if (features.isEmpty) {
      throw const SpotImportException(
        'Ce fichier ne contient aucun point GeoJSON.',
      );
    }

    final result = <ImportedSpot>[];
    for (final feature in features) {
      final properties = feature['properties'] is Map
          ? feature['properties'] as Map
          : const <String, Object?>{};
      final name = _firstProperty(properties, const [
        'name',
        'nom',
        'title',
        'titre',
        'label',
        'libelle',
        'lieu',
      ]);
      final description = _stripHtml(
        _firstProperty(properties, const [
          'description',
          'desc',
          'note',
          'notes',
          'comment',
          'commentaire',
          'details',
        ]),
      );
      final type = _firstProperty(properties, const [
        'category',
        'categorie',
        'type',
        'amenity',
        'tourism',
        'kind',
      ]);
      final collection = <dynamic>[feature['geometry']];
      while (collection.isNotEmpty) {
        final geometry = collection.removeLast();
        if (geometry is! Map) continue;
        final geometryType = geometry['type'];
        final coordinates = geometry['coordinates'];
        if (geometryType == 'GeometryCollection') {
          final geometries = geometry['geometries'];
          if (geometries is List) collection.addAll(geometries);
          continue;
        }
        final points = _extractGeoJsonPoints(geometryType, coordinates);
        for (final (latitude, longitude) in points) {
          final category = guessCategory(
            '$type $name $description',
            defaultCategory,
          );
          result.add(
            ImportedSpot(
              name: name.isEmpty ? '${category.label} importé' : name,
              category: category,
              latitude: latitude,
              longitude: longitude,
              note: description,
              source: 'Fichier GeoJSON',
            ),
          );
        }
      }
    }
    if (result.isEmpty) {
      throw const SpotImportException(
        'Aucun point valide trouvé dans ce fichier GeoJSON.',
      );
    }
    return result;
  }

  static List<(double, double)> _extractGeoJsonPoints(
    Object? type,
    Object? coordinates,
  ) {
    final points = <(double, double)>[];
    void addPair(Object? pair) {
      if (pair is! List || pair.length < 2) return;
      final longitude = (pair[0] as num?)?.toDouble();
      final latitude = (pair[1] as num?)?.toDouble();
      if (_isValidCoordinate(latitude, longitude)) {
        points.add((latitude!, longitude!));
      }
    }

    if (type == 'Point') {
      addPair(coordinates);
    } else if (type == 'MultiPoint' && coordinates is List) {
      for (final pair in coordinates) {
        addPair(pair);
      }
    }
    return points;
  }

  static List<ImportedSpot> _parseCsv(
    String content,
    SpotCategory defaultCategory,
  ) {
    final lines = content
        .split(RegExp(r'\r?\n'))
        .where((line) => line.trim().isNotEmpty)
        .toList();
    if (lines.length < 2) {
      throw const SpotImportException(
        'Le fichier CSV doit contenir une ligne d\'en-tête et au moins un '
        'point.',
      );
    }
    final delimiter = _detectDelimiter(lines.first);
    final header = _splitCsvLine(
      lines.first,
      delimiter,
    ).map(_normalize).toList();
    final latIndex = _headerIndex(header, const ['lat', 'latitude', 'y']);
    final lonIndex = _headerIndex(header, const [
      'lon',
      'lng',
      'long',
      'longitude',
      'x',
    ]);
    if (latIndex == null || lonIndex == null) {
      throw const SpotImportException(
        'Colonnes latitude/longitude introuvables. L\'en-tête du CSV doit '
        'contenir « lat » et « lon » (ou latitude/longitude).',
      );
    }
    final nameIndex = _headerIndex(header, const [
      'name',
      'nom',
      'title',
      'titre',
      'libelle',
      'label',
      'lieu',
    ]);
    final noteIndex = _headerIndex(header, const [
      'description',
      'desc',
      'note',
      'notes',
      'comment',
      'commentaire',
      'details',
    ]);
    final typeIndex = _headerIndex(header, const [
      'category',
      'categorie',
      'type',
      'amenity',
      'tourism',
      'kind',
    ]);

    final result = <ImportedSpot>[];
    for (var i = 1; i < lines.length; i++) {
      final cells = _splitCsvLine(lines[i], delimiter);
      if (cells.length <= math.max(latIndex, lonIndex)) continue;
      final latitude = _parseCoordinate(cells[latIndex]);
      final longitude = _parseCoordinate(cells[lonIndex]);
      if (!_isValidCoordinate(latitude, longitude)) continue;
      final name = nameIndex != null && nameIndex < cells.length
          ? cells[nameIndex].trim()
          : '';
      final description = noteIndex != null && noteIndex < cells.length
          ? cells[noteIndex].trim()
          : '';
      final type = typeIndex != null && typeIndex < cells.length
          ? cells[typeIndex].trim()
          : '';
      final category = guessCategory(
        '$type $name $description',
        defaultCategory,
      );
      result.add(
        ImportedSpot(
          name: name.isEmpty ? '${category.label} importé' : name,
          category: category,
          latitude: latitude!,
          longitude: longitude!,
          note: description,
          source: 'Fichier CSV',
        ),
      );
    }
    if (result.isEmpty) {
      throw const SpotImportException(
        'Aucune ligne valide trouvée dans ce fichier CSV.',
      );
    }
    return result;
  }

  static String _detectDelimiter(String header) {
    final counts = {
      ';': ';'.allMatches(header).length,
      ',': ','.allMatches(header).length,
      '\t': '\t'.allMatches(header).length,
    };
    var best = ';';
    var bestCount = -1;
    for (final entry in counts.entries) {
      if (entry.value > bestCount) {
        best = entry.key;
        bestCount = entry.value;
      }
    }
    return best;
  }

  static List<String> _splitCsvLine(String line, String delimiter) {
    final cells = <String>[];
    final buffer = StringBuffer();
    var inQuotes = false;
    for (var i = 0; i < line.length; i++) {
      final character = line[i];
      if (inQuotes) {
        if (character == '"') {
          if (i + 1 < line.length && line[i + 1] == '"') {
            buffer.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          buffer.write(character);
        }
      } else if (character == '"') {
        inQuotes = true;
      } else if (character == delimiter) {
        cells.add(buffer.toString().trim());
        buffer.clear();
      } else {
        buffer.write(character);
      }
    }
    cells.add(buffer.toString().trim());
    return cells;
  }

  static int? _headerIndex(List<String> header, List<String> candidates) {
    for (var i = 0; i < header.length; i++) {
      if (candidates.contains(header[i])) return i;
    }
    return null;
  }

  static double? _parseCoordinate(String value) {
    final match = RegExp(r'-?\d+(?:[.,]\d+)?').firstMatch(value.trim());
    if (match == null) return null;
    final number = double.tryParse(match.group(0)!.replaceAll(',', '.'));
    if (number == null) return null;
    final upper = value.trim().toUpperCase();
    if (upper.endsWith('S') || upper.endsWith('W') || upper.endsWith('O')) {
      return number.abs() * -1;
    }
    return number;
  }

  static bool _isValidCoordinate(double? latitude, double? longitude) {
    if (latitude == null || longitude == null) return false;
    if (latitude.isNaN || longitude.isNaN) return false;
    if (latitude < -90 || latitude > 90) return false;
    if (longitude < -180 || longitude > 180) return false;
    return true;
  }

  static String _childText(XmlElement parent, List<String> names) {
    for (final name in names) {
      for (final child in parent.findElements(name)) {
        final text = child.innerText.trim();
        if (text.isNotEmpty) return text;
      }
    }
    return '';
  }

  static String _firstProperty(Map properties, List<String> keys) {
    for (final key in keys) {
      final value = properties[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
      if (value != null && value is! Map && value is! List) {
        final text = value.toString().trim();
        if (text.isNotEmpty) return text;
      }
    }
    return '';
  }

  static String _stripHtml(String value) {
    if (value.isEmpty) return '';
    var text = value.replaceAll(
      RegExp(r'<br\s*/?>', caseSensitive: false),
      '\n',
    );
    text = text.replaceAll(RegExp(r'<[^>]*>'), ' ');
    text = text
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&#039;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>');
    return text
        .replaceAll(RegExp(r'[ \t]+'), ' ')
        .replaceAll(RegExp(r'\n\s*\n+'), '\n')
        .trim();
  }

  /// Devine une catégorie à partir d'un texte libre (nom, type, description).
  static SpotCategory guessCategory(String text, SpotCategory fallback) {
    final normalized = _normalize(text);
    bool matches(String pattern) =>
        RegExp(pattern, caseSensitive: false).hasMatch(normalized);
    if (matches(
      r'\b(eau|eaux|water|source|sources|fontaine|fontaines|spring|springs|drinking)\b',
    )) {
      return SpotCategory.pointEau;
    }
    if (matches(
      r'\b(bivouac|refuge|hut|cabane|abri|shelter|wilderness|alpine)\b',
    )) {
      return SpotCategory.bivouac;
    }
    if (matches(
      r'\b(camping|campground|camp|caravan|municipal|municipale)\b',
    )) {
      return SpotCategory.camping;
    }
    if (matches(r'\b(feu|fire|bbq|barbecue|grill|firepit)\b')) {
      return SpotCategory.feu;
    }
    if (matches(r'\b(vue|viewpoint|panorama|belvedere|view|mirador)\b')) {
      return SpotCategory.vue;
    }
    if (matches(r'\b(pique.?nique|picnic|aire de repos|rest area)\b')) {
      return SpotCategory.bonSpot;
    }
    if (matches(r'\b(essence|fuel|carburant|gasoil|diesel|super)\b')) {
      return SpotCategory.stationEssence;
    }
    if (matches(
      r'\b(h[oô]tel|hote|hotel|hotel\w*|auberge|auberges|hostel|guesthouse|guesthouses|chambre|chambredhote)\b',
    )) {
      return SpotCategory.hotel;
    }
    return fallback;
  }

  static String _normalize(String value) {
    return value
        .toLowerCase()
        .replaceAll('é', 'e')
        .replaceAll('è', 'e')
        .replaceAll('ê', 'e')
        .replaceAll('à', 'a')
        .replaceAll('â', 'a')
        .replaceAll('ù', 'u')
        .replaceAll('ô', 'o')
        .replaceAll('î', 'i')
        .replaceAll('ï', 'i')
        .replaceAll('ç', 'c')
        .replaceAll('œ', 'oe')
        .replaceAll('"', '')
        .trim();
  }

  // ------------------------------------------------------------------ HTTP

  static Future<String?> _httpGet(Uri uri, {required Duration timeout}) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.getUrl(uri).timeout(timeout);
      request.headers
        ..set(HttpHeaders.userAgentHeader, userAgent)
        ..set(HttpHeaders.acceptHeader, 'application/json')
        ..set(HttpHeaders.acceptLanguageHeader, 'fr');
      final response = await request.close().timeout(timeout);
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        return null;
      }
      return await response.transform(utf8.decoder).join().timeout(timeout);
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// Réponse brute (code HTTP, corps) ou `null` si la connexion a échoué.
  static Future<(int, String)?> _httpPost(
    String endpoint,
    String body, {
    required Duration timeout,
  }) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client
          .postUrl(Uri.parse(endpoint))
          .timeout(timeout);
      request.headers
        ..set(HttpHeaders.userAgentHeader, userAgent)
        ..set(
          HttpHeaders.contentTypeHeader,
          'application/x-www-form-urlencoded; charset=utf-8',
        )
        ..set(HttpHeaders.acceptHeader, 'application/json');
      request.write(body);
      final response = await request.close().timeout(timeout);
      final text = await response
          .transform(utf8.decoder)
          .join()
          .timeout(timeout);
      return (response.statusCode, text);
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}
