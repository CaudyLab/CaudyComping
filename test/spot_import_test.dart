import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:caudy_comping/models/imported_spot.dart';
import 'package:caudy_comping/models/spot.dart';
import 'package:caudy_comping/services/spot_import_service.dart';

void main() {
  const service = SpotImportService();

  group('Recherche OSM et nouvelles catégories', () {
    test('devine une station essence depuis le nom', () {
      expect(
        SpotImportService.guessCategory(
          'Aire de carburant Le Dévoluy',
          SpotCategory.autre,
        ),
        SpotCategory.stationEssence,
      );
      expect(
        SpotImportService.guessCategory(
          'Station Essence du Lac Blanc',
          SpotCategory.autre,
        ),
        SpotCategory.stationEssence,
      );
    });

    test('devine un hôtel / auberge depuis le nom', () {
      expect(
        SpotImportService.guessCategory(
          'Hôtel Le Lac Blanc',
          SpotCategory.autre,
        ),
        SpotCategory.hotel,
      );
      expect(
        SpotImportService.guessCategory('Auberge du Mont', SpotCategory.autre),
        SpotCategory.hotel,
      );
    });

    test('catégorise les tags OSM fuel et tourism hotel', () {
      expect(
        SpotImportService.categoryFromOsmTags({'amenity': 'fuel'}),
        SpotCategory.stationEssence,
      );
      expect(
        SpotImportService.categoryFromOsmTags({'tourism': 'hotel'}),
        SpotCategory.hotel,
      );
      expect(
        SpotImportService.categoryFromOsmTags({'tourism': 'hostel'}),
        SpotCategory.hotel,
      );
      expect(
        SpotImportService.categoryFromOsmTags({'amenity': 'fuel'}),
        isNot(SpotCategory.camping),
      );
    });
  });

  group('Fichier GPX', () {
    test('lit les waypoints et devine les catégories', () {
      const gpx = '''
<?xml version="1.0" encoding="UTF-8"?>
<gpx version="1.1" creator="Trace 4x4">
  <wpt lat="44.1234" lon="5.4321">
    <name>Camping du Lac</name>
    <type>Camping</type>
    <desc>Terrasse ombragée</desc>
  </wpt>
  <wpt lat="44.2345" lon="5.5432">
    <name>Source des Aigles</name>
  </wpt>
  <wpt lat="44.3456" lon="5.6543">
    <name>Point de vue</name>
  </wpt>
</gpx>
''';

      final points = service.parseText(gpx, fileName: 'trace.gpx');

      expect(points, hasLength(3));
      expect(points[0].name, 'Camping du Lac');
      expect(points[0].category, SpotCategory.camping);
      expect(points[0].note, 'Terrasse ombragée');
      expect(points[0].latitude, closeTo(44.1234, 1e-6));
      expect(points[0].longitude, closeTo(5.4321, 1e-6));
      expect(points[1].category, SpotCategory.pointEau);
      expect(points[2].category, SpotCategory.vue);
    });

    test('refuse une trace sans point', () {
      const gpx = '''
<gpx version="1.1">
  <trk><trkseg>
    <trkpt lat="44.1" lon="5.1" />
  </trkseg></trk>
</gpx>
''';
      expect(
        () => service.parseText(gpx, fileName: 'trace.gpx'),
        throwsA(isA<SpotImportException>()),
      );
    });

    test('ignore les coordonnées invalides', () {
      const gpx = '''
<gpx version="1.1">
  <wpt lat="999" lon="5.0"><name>Faux</name></wpt>
  <wpt lat="44.0" lon="5.0"><name>Bivouac</name></wpt>
</gpx>
''';
      final points = service.parseText(gpx, fileName: 'trace.gpx');
      expect(points, hasLength(1));
      expect(points.single.category, SpotCategory.bivouac);
    });
  });

  group('Fichier KML', () {
    test('lit les Placemark ponctuels', () {
      const kml = '''
<?xml version="1.0" encoding="UTF-8"?>
<kml xmlns="http://www.opengis.net/kml/2.2">
  <Document>
    <Placemark>
      <name>Bivouac du col</name>
      <description>&lt;b&gt;Abri&lt;/b&gt; sous les sapins</description>
      <Point><coordinates>5.4321,44.1234,1200</coordinates></Point>
    </Placemark>
    <Placemark>
      <name>Trace</name>
      <LineString><coordinates>5.0,44.0 5.1,44.1</coordinates></LineString>
    </Placemark>
  </Document>
</kml>
''';

      final points = service.parseText(kml, fileName: 'points.kml');

      expect(points, hasLength(1));
      expect(points.single.name, 'Bivouac du col');
      expect(points.single.category, SpotCategory.bivouac);
      expect(points.single.note, 'Abri sous les sapins');
      expect(points.single.latitude, closeTo(44.1234, 1e-6));
      expect(points.single.longitude, closeTo(5.4321, 1e-6));
    });
  });

  group('Fichier GeoJSON', () {
    test('lit les Features Point et MultiPoint', () {
      final geojson = jsonEncode({
        'type': 'FeatureCollection',
        'features': [
          {
            'type': 'Feature',
            'properties': {'name': 'Camping municipal', 'category': 'camping'},
            'geometry': {
              'type': 'Point',
              'coordinates': [5.43, 44.12],
            },
          },
          {
            'type': 'Feature',
            'properties': {'nom': 'Deux sources'},
            'geometry': {
              'type': 'MultiPoint',
              'coordinates': [
                [5.5, 44.2],
                [5.6, 44.3],
              ],
            },
          },
        ],
      });

      final points = service.parseText(geojson, fileName: 'points.geojson');

      expect(points, hasLength(3));
      expect(points[0].category, SpotCategory.camping);
      expect(points[1].category, SpotCategory.pointEau);
      expect(points[1].name, 'Deux sources');
      expect(points[2].latitude, closeTo(44.3, 1e-6));
    });
  });

  group('Fichier CSV', () {
    test('détecte le séparateur et les colonnes françaises', () {
      const csv =
          'Nom;Latitude;Longitude;Commentaire\n'
          'Camping du Lac;44,1234;5,4321;Près du lac\n'
          'Aire de pique-nique;44,5;5,5;Tables et BBQ\n';

      final points = service.parseText(csv, fileName: 'liste.csv');

      expect(points, hasLength(2));
      expect(points[0].name, 'Camping du Lac');
      expect(points[0].latitude, closeTo(44.1234, 1e-6));
      expect(points[0].longitude, closeTo(5.4321, 1e-6));
      expect(points[0].note, 'Près du lac');
      expect(points[1].category, SpotCategory.feu);
    });

    test('refuse un CSV sans coordonnées', () {
      const csv = 'Nom;Ville\nCamping;Grenoble\n';
      expect(
        () => service.parseText(csv, fileName: 'liste.csv'),
        throwsA(isA<SpotImportException>()),
      );
    });
  });

  group('Overpass', () {
    test('construit une requête pour les catégories choisies', () {
      final bounds = LatLngBounds(
        const LatLng(44.0, 5.0),
        const LatLng(44.5, 5.5),
      );
      final query = SpotImportService.buildOverpassQuery(
        bounds: bounds,
        categories: {SpotCategory.camping, SpotCategory.pointEau},
      );

      expect(query, contains('[out:json]'));
      expect(query, contains('"tourism"="camp_site"'));
      expect(query, contains('"amenity"="drinking_water"'));
      expect(query, isNot(contains('"tourism"="viewpoint"')));
      expect(query, contains('(44.000000,5.000000,44.500000,5.500000)'));
    });

    test('convertit la réponse en points sans doublon', () {
      final response = jsonEncode({
        'elements': [
          {
            'type': 'node',
            'lat': 44.12,
            'lon': 5.43,
            'tags': {'tourism': 'camp_site', 'name': 'Camping du Lac'},
          },
          {
            'type': 'way',
            'center': {'lat': 44.1201, 'lon': 5.4301},
            'tags': {'tourism': 'camp_site', 'name': 'Camping du Lac'},
          },
          {
            'type': 'node',
            'lat': 44.2,
            'lon': 5.5,
            'tags': {'amenity': 'drinking_water'},
          },
          {
            'type': 'node',
            'lat': 44.3,
            'lon': 5.6,
            'tags': {'tourism': 'viewpoint'},
          },
        ],
      });

      final points = SpotImportService.parseOverpassResponse(
        response,
        allowedCategories: {SpotCategory.camping},
      );

      expect(points, hasLength(1));
      expect(points.single.name, 'Camping du Lac');
      expect(points.single.source, 'OpenStreetMap');

      final all = SpotImportService.parseOverpassResponse(response);
      expect(all, hasLength(3));
      expect(all[1].name, "Point d'eau (OSM)");
    });
  });

  group('Doublons', () {
    Spot existing() => Spot(
      id: 's1',
      name: 'Camping du Lac',
      category: SpotCategory.camping,
      note: '',
      latitude: 44.12,
      longitude: 5.43,
      isFavorite: false,
      createdAt: DateTime(2026, 1, 1),
    );

    test('même endroit et même catégorie', () {
      const candidate = ImportedSpot(
        name: 'Autre nom',
        category: SpotCategory.camping,
        latitude: 44.1201,
        longitude: 5.4301,
      );
      expect(candidate.looksLikeSamePlace(existing()), isTrue);
    });

    test('même nom éloigné ou catégorie différente', () {
      const far = ImportedSpot(
        name: 'Camping du Lac',
        category: SpotCategory.camping,
        latitude: 45.0,
        longitude: 5.43,
      );
      expect(far.looksLikeSamePlace(existing()), isFalse);

      const other = ImportedSpot(
        name: 'Point d\'eau',
        category: SpotCategory.pointEau,
        latitude: 44.1201,
        longitude: 5.4301,
      );
      expect(other.looksLikeSamePlace(existing()), isFalse);
    });
  });

  group('Décodage des fichiers', () {
    test('gère le BOM UTF-8', () {
      final bytes = Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode('é')]);
      expect(SpotImportService.decodeBytes(bytes), 'é');
    });

    test('replie le Latin-1 quand l\'UTF-8 échoue', () {
      final bytes = Uint8List.fromList([0xE9]); // « é » en Latin-1
      expect(SpotImportService.decodeBytes(bytes), 'é');
    });
  });
}
