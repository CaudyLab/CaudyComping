import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:caudy_comping/models/itinerary.dart';
import 'package:caudy_comping/services/routing_service.dart';

void main() {
  group('ItineraryType', () {
    test('les modes actifs suivent le réseau, off-road et libre non', () {
      expect(ItineraryType.randonnee.usesRouting, isTrue);
      expect(ItineraryType.velo.usesRouting, isTrue);
      expect(ItineraryType.route.usesRouting, isTrue);
      expect(ItineraryType.offroad.usesRouting, isFalse);
      expect(ItineraryType.autre.usesRouting, isFalse);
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
        ItineraryType.route.estimatedSpeedKmh,
        greaterThan(ItineraryType.velo.estimatedSpeedKmh),
      );
    });
  });

  group('RoutingService', () {
    const service = RoutingService();

    test('off-road relie les étapes en direct, sans réseau', () async {
      const waypoints = [LatLng(45.0, 1.0), LatLng(45.1, 1.1)];
      final result = await service.route(
        type: ItineraryType.offroad,
        waypoints: waypoints,
      );
      expect(result.routed, isFalse);
      expect(result.points.length, 2);
      expect(result.points.first.latitude, 45.0);
      expect(result.points.last.longitude, 1.1);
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
