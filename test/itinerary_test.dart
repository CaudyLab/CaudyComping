import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:caudy_comping/models/itinerary.dart';
import 'package:caudy_comping/services/offline_maps.dart';
import 'package:caudy_comping/services/routing_service.dart';
import 'package:caudy_comping/utils/geo.dart';
import 'package:caudy_comping/utils/map_tiles.dart';
import 'package:caudy_comping/utils/route_optimizer.dart';

void main() {
  group('ItineraryType', () {
    test("les modes suivent le réseau, seul le mode libre reste direct", () {
      expect(ItineraryType.randonnee.usesRouting, isTrue);
      expect(ItineraryType.velo.usesRouting, isTrue);
      expect(ItineraryType.route.usesRouting, isTrue);
      expect(ItineraryType.transport.usesRouting, isTrue);
      expect(ItineraryType.offroad.usesRouting, isTrue);
      expect(ItineraryType.autre.usesRouting, isFalse);
    });

    test('le 4x4 emprunte les routes et pistes carrossables', () {
      expect(ItineraryType.offroad.routingLabel, contains('4x4'));
      expect(ItineraryType.offroad.routingLabel, contains('pistes'));
      expect(ItineraryType.autre.routingLabel, contains('libre'));
    });

    test('le mode transport prévient que les horaires ne sont pas inclus', () {
      expect(ItineraryType.transport.isTransit, isTrue);
      expect(ItineraryType.transport.routingLabel, contains('horaires'));
      expect(ItineraryType.route.isTransit, isFalse);
    });

    test('les vitesses estimées sont positives et cohérentes', () {
      for (final type in ItineraryType.values) {
        expect(type.estimatedSpeedKmh, greaterThan(0));
      }
      expect(
        ItineraryType.velo.estimatedSpeedKmh,
        greaterThan(ItineraryType.randonnee.estimatedSpeedKmh),
      );
      expect(
        ItineraryType.transport.estimatedSpeedKmh,
        greaterThan(ItineraryType.velo.estimatedSpeedKmh),
      );
      expect(
        ItineraryType.route.estimatedSpeedKmh,
        greaterThan(ItineraryType.transport.estimatedSpeedKmh),
      );
    });
  });

  group('Itinerary', () {
    test('la feuille de route et la boucle sont conservées en base', () {
      final itinerary = Itinerary(
        id: 'test',
        name: 'Boucle de test',
        type: ItineraryType.randonnee,
        startedAt: DateTime(2026, 1, 1),
        isLoop: true,
        instructions: const [
          RouteInstruction(
            instruction: 'Tournez à droite',
            distanceMeters: 120,
            duration: Duration(seconds: 90),
            latitude: 45.0,
            longitude: 1.0,
          ),
        ],
      );

      final restored = Itinerary.fromMap(itinerary.toMap());

      expect(restored.isLoop, isTrue);
      expect(restored.instructions, hasLength(1));
      expect(restored.instructions.first.instruction, 'Tournez à droite');
      expect(restored.instructions.first.distanceMeters, 120);
      expect(restored.instructions.first.location?.latitude, 45.0);
    });

    test('un ancien itinéraire sans feuille de route reste lisible', () {
      final restored = Itinerary.fromMap({
        'id': 'ancien',
        'name': 'Ancien',
        'type': 'route',
        'startedAt': 0,
        'distance': 0,
        'note': '',
      });
      expect(restored.instructions, isEmpty);
      expect(restored.isLoop, isFalse);
    });
  });

  group('RouteOptimizer', () {
    test('une boucle revient au départ et raccourcit le parcours', () {
      const start = LatLng(45.0, 1.0);
      final stops = [
        start,
        const LatLng(45.0, 1.2),
        const LatLng(45.1, 1.1),
        const LatLng(45.1, 1.3),
      ];
      final optimised = RouteOptimizer.optimise(stops, loop: true);
      expect(optimised.first.latitude, start.latitude);
      expect(optimised.first.longitude, start.longitude);
      expect(
        RouteOptimizer.tourLength(optimised, loop: true),
        lessThanOrEqualTo(RouteOptimizer.tourLength(stops, loop: true) + 0.5),
      );
    });

    test('les trajets de moins de trois étapes ne sont pas modifiés', () {
      final stops = [const LatLng(45.0, 1.0), const LatLng(45.1, 1.1)];
      final optimised = RouteOptimizer.optimise(stops, loop: true);
      expect(optimised, stops);
      expect(RouteOptimizer.tourLength(stops, loop: true), greaterThan(0));
    });

    test('le carré est parcouru par son périmètre', () {
      const side = 0.01;
      final stops = [
        const LatLng(45.0, 1.0),
        LatLng(45.0 + side, 1.0 + side),
        const LatLng(45.0, 1.0 + side),
        LatLng(45.0 + side, 1.0),
      ];
      final optimised = RouteOptimizer.optimise(stops, loop: true);
      final expected = 4 * Geo.distanceMeters(45.0, 1.0, 45.0 + side, 1.0);
      expect(
        RouteOptimizer.tourLength(optimised, loop: true),
        closeTo(expected, 2000),
      );
    });
  });

  group('OfflineMapService', () {
    const service = OfflineMapService();
    final bounds = LatLngBounds(
      const LatLng(44.895, 1.495),
      const LatLng(44.905, 1.505),
    );

    test('estime les tuiles et la taille des deux fonds', () {
      final plan = service.estimate(
        bounds: bounds,
        minZoom: 14,
        maxZoom: 16,
        styles: {MapStyle.plan},
      );
      final both = service.estimate(
        bounds: bounds,
        minZoom: 14,
        maxZoom: 16,
        styles: {MapStyle.plan, MapStyle.satellite},
      );
      expect(plan.tileCount, greaterThan(0));
      expect(both.tileCount, plan.tileCount * 2);
      expect(both.estimatedBytes, greaterThan(plan.estimatedBytes));
    });

    test('construit les URL des tuiles plan et satellite', () {
      expect(
        OfflineMapService.urlFor(MapStyle.plan, 14, 8260, 5902),
        'https://tile.openstreetmap.org/14/8260/5902.png',
      );
      expect(
        OfflineMapService.urlFor(MapStyle.satellite, 14, 8260, 5902),
        contains('/tile/14/5902/8260'),
      );
    });
  });

  group('RoutingService', () {
    const service = RoutingService();

    test('le mode libre relie les étapes en direct, sans réseau', () async {
      const waypoints = [LatLng(45.0, 1.0), LatLng(45.1, 1.1)];
      final result = await service.route(
        type: ItineraryType.autre,
        waypoints: waypoints,
      );
      expect(result.routed, isFalse);
      expect(result.points.length, 2);
      expect(result.points.first.latitude, 45.0);
      expect(result.points.last.longitude, 1.1);
    });

    test('le 4x4 passe par le réseau routier et les pistes', () {
      expect(service.usesRouting(ItineraryType.offroad), isTrue);
      expect(service.usesRouting(ItineraryType.autre), isFalse);
    });

    test('moins de deux étapes renvoie le tracé direct', () async {
      final result = await service.route(
        type: ItineraryType.route,
        waypoints: const [LatLng(45.0, 1.0)],
      );
      expect(result.routed, isFalse);
      expect(result.points.length, 1);
    });
  });
}
