import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:latlong2/latlong.dart';

import '../models/itinerary.dart';
import '../utils/geo.dart';

/// Résultat d'un calcul d'itinéraire.
class RouteResult {
  const RouteResult({
    required this.points,
    required this.routed,
    this.distanceMeters = 0,
    this.duration = Duration.zero,
    this.instructions = const [],
    this.alternativeCount = 0,
  });

  final List<LatLng> points;

  /// Vrai si le tracé suit réellement le réseau routier.
  final bool routed;

  /// Distance calculée par le moteur de routage (mètres).
  final double distanceMeters;

  /// Durée calculée par le moteur de routage.
  final Duration duration;

  /// Feuille de route en français.
  final List<RouteInstruction> instructions;

  /// Nombre de variantes proposées par le moteur (dont celle retenue).
  final int alternativeCount;
}

/// Calcul d'itinéraire selon le mode de transport.
///
/// Les modes piéton, vélo, routier, transport et 4x4 utilisent les serveurs
/// OSRM publics de FOSSGIS (aucune clé requise). Le 4x4 suit les routes et
/// pistes accessibles aux voitures. En cas d'échec réseau, le tracé direct
/// entre les étapes est renvoyé pour rester utilisable hors-ligne.
///
/// Pour le mode transport, le tracé suit le réseau routier : les horaires de
/// bus et de train ne sont pas fournis (ils demanderaient un service dédié).
class RoutingService {
  const RoutingService();

  static const Duration _timeout = Duration(seconds: 12);

  String? _profileFor(ItineraryType type) => switch (type) {
    ItineraryType.randonnee => 'routed-foot',
    ItineraryType.velo => 'routed-bike',
    ItineraryType.route => 'routed-car',
    ItineraryType.transport => 'routed-car',
    ItineraryType.offroad => 'routed-car',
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
      '$coordinates?overview=full&geometries=geojson&steps=true'
      '&alternatives=true',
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

      // Plusieurs tracés possibles : on garde le plus court en distance.
      Map<String, dynamic>? best;
      var bestDistance = double.infinity;
      for (final item in routes) {
        if (item is! Map<String, dynamic>) continue;
        final distance = (item['distance'] as num?)?.toDouble();
        if (distance != null && distance < bestDistance) {
          bestDistance = distance;
          best = item;
        }
      }
      if (best == null) {
        for (final item in routes) {
          if (item is Map<String, dynamic>) {
            best = item;
            break;
          }
        }
      }
      if (best == null) {
        return RouteResult(points: direct, routed: false);
      }

      final geometry = best['geometry'];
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

      final durationSeconds = (best['duration'] as num?)?.toDouble() ?? 0;
      final distance =
          (best['distance'] as num?)?.toDouble() ??
          _geometryDistance(routePoints);
      return RouteResult(
        points: routePoints,
        routed: true,
        distanceMeters: distance,
        duration: Duration(milliseconds: (durationSeconds * 1000).round()),
        instructions: _buildInstructions(best),
        alternativeCount: routes.length,
      );
    } catch (_) {
      return RouteResult(points: direct, routed: false);
    } finally {
      client.close(force: true);
    }
  }

  static double _geometryDistance(List<LatLng> points) {
    var total = 0.0;
    for (var i = 1; i < points.length; i++) {
      total += Geo.distanceMeters(
        points[i - 1].latitude,
        points[i - 1].longitude,
        points[i].latitude,
        points[i].longitude,
      );
    }
    return total;
  }

  static List<RouteInstruction> _buildInstructions(Map<String, dynamic> route) {
    final legs = route['legs'];
    if (legs is! List) return const [];
    final instructions = <RouteInstruction>[];
    for (final leg in legs) {
      if (leg is! Map<String, dynamic>) continue;
      final steps = leg['steps'];
      if (steps is! List) continue;
      for (final step in steps) {
        if (step is! Map<String, dynamic>) continue;
        final text = _instructionFor(step);
        if (text.isEmpty) continue;
        final maneuver = step['maneuver'];
        double? latitude;
        double? longitude;
        if (maneuver is Map<String, dynamic>) {
          final location = maneuver['location'];
          if (location is List && location.length >= 2) {
            final lon = location[0];
            final lat = location[1];
            if (lat is num && lon is num) {
              latitude = lat.toDouble();
              longitude = lon.toDouble();
            }
          }
        }
        instructions.add(
          RouteInstruction(
            instruction: text,
            distanceMeters: (step['distance'] as num?)?.toDouble() ?? 0,
            duration: Duration(
              seconds: ((step['duration'] as num?)?.toDouble() ?? 0).round(),
            ),
            latitude: latitude,
            longitude: longitude,
          ),
        );
      }
    }
    return List<RouteInstruction>.unmodifiable(instructions);
  }

  static String _instructionFor(Map<String, dynamic> step) {
    final maneuver = step['maneuver'];
    final type = maneuver is Map<String, dynamic>
        ? (maneuver['type'] as String? ?? '')
        : '';
    final modifier = maneuver is Map<String, dynamic>
        ? (maneuver['modifier'] as String?)
        : null;
    final rawName = (step['name'] as String?)?.trim() ?? '';
    final rawRef = (step['ref'] as String?)?.trim() ?? '';
    final name = rawName.isNotEmpty ? rawName : rawRef;

    String base;
    switch (type) {
      case 'depart':
        final compass = _compass(modifier);
        base = compass == null ? 'Partez' : 'Partez vers le $compass';
      case 'arrive':
        return 'Vous êtes arrivé à destination';
      case 'turn':
        base = _capitalize(_direction(modifier));
      case 'new name':
      case 'continue':
      case 'notification':
        base = 'Continuez';
      case 'merge':
        base = 'Rejoignez la voie';
      case 'fork':
        base = 'À la bifurcation, ${_direction(modifier)}';
      case 'end of road':
        base = 'Au bout de la route, ${_direction(modifier)}';
      case 'roundabout':
      case 'rotary':
        final exit = maneuver is Map<String, dynamic>
            ? (maneuver['exit'] as num?)?.toInt() ?? 1
            : 1;
        base = 'Au rond-point, prenez la ${_exitLabel(exit)} sortie';
      case 'exit roundabout':
      case 'exit rotary':
        base = 'Sortez du rond-point';
      case 'on ramp':
        base = 'Prenez la bretelle d\'accès';
      case 'off ramp':
        base = 'Prenez la sortie';
      case 'use lane':
        base = 'Suivez la voie indiquée';
      case 'ferry':
        base = 'Prenez le ferry';
      default:
        base = _capitalize(_direction(modifier));
    }

    if (name.isNotEmpty && !base.toLowerCase().contains(name.toLowerCase())) {
      base = '$base sur $name';
    }
    return base;
  }

  static String _direction(String? modifier) => switch (modifier) {
    'uturn' => 'faites demi-tour',
    'sharp right' => 'tournez fortement à droite',
    'right' => 'tournez à droite',
    'slight right' => 'tournez légèrement à droite',
    'straight' => 'continuez tout droit',
    'slight left' => 'tournez légèrement à gauche',
    'left' => 'tournez à gauche',
    'sharp left' => 'tournez fortement à gauche',
    _ => 'continuez',
  };

  static String? _compass(String? modifier) {
    final value = modifier?.toLowerCase().replaceAll('-', '');
    return switch (value) {
      'north' => 'nord',
      'northeast' => 'nord-est',
      'east' => 'est',
      'southeast' => 'sud-est',
      'south' => 'sud',
      'southwest' => 'sud-ouest',
      'west' => 'ouest',
      'northwest' => 'nord-ouest',
      _ => null,
    };
  }

  static String _exitLabel(int exit) {
    if (exit <= 1) return '1re';
    return '${exit}e';
  }

  static String _capitalize(String value) {
    if (value.isEmpty) return value;
    return '${value[0].toUpperCase()}${value.substring(1)}';
  }
}
