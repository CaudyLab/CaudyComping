import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:latlong2/latlong.dart';

import '../models/itinerary.dart';

/// Résultat d'un calcul d'itinéraire.
class RouteResult {
  const RouteResult({required this.points, required this.routed});

  final List<LatLng> points;

  /// Vrai si le tracé suit réellement le réseau routier.
  final bool routed;
}

/// Calcul d'itinéraire selon le mode de transport.
///
/// Les modes piéton, vélo et routier utilisent les serveurs OSRM publics de
/// FOSSGIS (aucune clé requise). En cas d'échec réseau, le tracé direct entre
/// les étapes est renvoyé pour rester utilisable hors-ligne.
class RoutingService {
  const RoutingService();

  static const Duration _timeout = Duration(seconds: 12);

  String? _profileFor(ItineraryType type) => switch (type) {
    ItineraryType.randonnee => 'routed-foot',
    ItineraryType.velo => 'routed-bike',
    ItineraryType.route => 'routed-car',
    ItineraryType.offroad => null,
    ItineraryType.autre => null,
  };

  bool usesRouting(ItineraryType type) => _profileFor(type) != null;

  Future<RouteResult> route({
    required ItineraryType type,
    required List<LatLng> waypoints,
  }) async {
    final direct = List<LatLng>.of(waypoints);
    if (waypoints.length < 2) {
      return RouteResult(points: direct, routed: false);
    }

    final profile = _profileFor(type);
    if (profile == null) {
      return RouteResult(points: direct, routed: false);
    }

    final coordinates = waypoints
        .map(
          (point) =>
              '${point.longitude.toStringAsFixed(6)},'
              '${point.latitude.toStringAsFixed(6)}',
        )
        .join(';');
    final uri = Uri.parse(
      'https://routing.openstreetmap.de/$profile/route/v1/driving/'
      '$coordinates?overview=full&geometries=geojson',
    );

    final client = HttpClient()..connectionTimeout = _timeout;
    try {
      final request = await client.getUrl(uri).timeout(_timeout);
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close().timeout(_timeout);
      if (response.statusCode != 200) {
        return RouteResult(points: direct, routed: false);
      }
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(_timeout);
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        return RouteResult(points: direct, routed: false);
      }
      final routes = decoded['routes'];
      if (routes is! List || routes.isEmpty) {
        return RouteResult(points: direct, routed: false);
      }
      final first = routes.first;
      if (first is! Map<String, dynamic>) {
        return RouteResult(points: direct, routed: false);
      }
      final geometry = first['geometry'];
      if (geometry is! Map<String, dynamic>) {
        return RouteResult(points: direct, routed: false);
      }
      final rawCoordinates = geometry['coordinates'];
      if (rawCoordinates is! List || rawCoordinates.length < 2) {
        return RouteResult(points: direct, routed: false);
      }

      final routePoints = <LatLng>[];
      for (final item in rawCoordinates) {
        if (item is! List || item.length < 2) continue;
        final longitude = item[0];
        final latitude = item[1];
        if (latitude is! num || longitude is! num) continue;
        routePoints.add(LatLng(latitude.toDouble(), longitude.toDouble()));
      }
      if (routePoints.length < 2) {
        return RouteResult(points: direct, routed: false);
      }
      return RouteResult(points: routePoints, routed: true);
    } catch (_) {
      return RouteResult(points: direct, routed: false);
    } finally {
      client.close(force: true);
    }
  }
}
