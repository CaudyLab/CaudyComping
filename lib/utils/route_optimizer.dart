import 'package:latlong2/latlong.dart';

import 'geo.dart';

/// Optimise l'ordre des étapes d'une boucle ou d'un trajet.
///
/// Le départ reste le premier point choisi. Les autres étapes sont ordonnées
/// par plus proche voisin, puis améliorées par 2-opt (inversion de segments)
/// jusqu'à ce qu'aucun gain ne soit possible. Pour une boucle, le retour au
/// départ est inclus dans le calcul.
class RouteOptimizer {
  const RouteOptimizer._();

  static List<LatLng> optimise(
    List<LatLng> stops, {
    required bool loop,
  }) {
    if (stops.length < 3) return List<LatLng>.of(stops);

    final start = stops.first;
    final remaining = stops.sublist(1).toList();

    // Plus proche voisin depuis le départ.
    final ordered = <LatLng>[start];
    var current = start;
    while (remaining.isNotEmpty) {
      var bestIndex = 0;
      var bestDistance = double.infinity;
      for (var i = 0; i < remaining.length; i++) {
        final distance = _distance(current, remaining[i]);
        if (distance < bestDistance) {
          bestDistance = distance;
          bestIndex = i;
        }
      }
      current = remaining.removeAt(bestIndex);
      ordered.add(current);
    }

    return _twoOpt(ordered, loop: loop);
  }

  /// Longueur du parcours (mètres), retour au départ inclus si [loop].
  static double tourLength(List<LatLng> stops, {required bool loop}) {
    if (stops.length < 2) return 0;
    var total = 0.0;
    for (var i = 1; i < stops.length; i++) {
      total += _distance(stops[i - 1], stops[i]);
    }
    if (loop) total += _distance(stops.last, stops.first);
    return total;
  }

  static List<LatLng> _twoOpt(List<LatLng> path, {required bool loop}) {
    final result = List<LatLng>.of(path);
    var improved = true;
    var guard = 0;
    while (improved && guard < 64) {
      improved = false;
      guard++;
      for (var i = 1; i < result.length - 1; i++) {
        for (var j = i + 1; j < result.length; j++) {
          final before =
              _distance(result[i - 1], result[i]) +
              (j + 1 < result.length
                  ? _distance(result[j], result[j + 1])
                  : loop
                      ? _distance(result[j], result.first)
                      : 0.0);
          final after =
              _distance(result[i - 1], result[j]) +
              (j + 1 < result.length
                  ? _distance(result[i], result[j + 1])
                  : loop
                      ? _distance(result[i], result.first)
                      : 0.0);
          if (after < before - 0.001) {
            final segment = result.sublist(i, j + 1).reversed.toList();
            result.replaceRange(i, j + 1, segment);
            improved = true;
          }
        }
      }
    }
    return result;
  }

  static double _distance(LatLng a, LatLng b) => Geo.distanceMeters(
        a.latitude,
        a.longitude,
        b.latitude,
        b.longitude,
      );
}
