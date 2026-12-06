import 'package:latlong2/latlong.dart';

import '../utils/geo.dart';
import 'spot.dart';

/// Un point candidat à l'import, avant son enregistrement comme spot.
class ImportedSpot {
  const ImportedSpot({
    required this.name,
    required this.category,
    required this.latitude,
    required this.longitude,
    this.note = '',
    this.source = '',
  });

  final String name;
  final SpotCategory category;
  final double latitude;
  final double longitude;
  final String note;

  /// Origine du point : OpenStreetMap, nom du fichier importé...
  final String source;

  LatLng get location => LatLng(latitude, longitude);

  /// Vrai si ce point correspond déjà à un spot enregistré.
  ///
  /// Deux points sont considérés identiques s'ils sont à moins de 40 mètres
  /// et partagent la même catégorie ou le même nom.
  bool looksLikeSamePlace(Spot spot) {
    final distance = Geo.distanceMeters(
      latitude,
      longitude,
      spot.latitude,
      spot.longitude,
    );
    if (distance > 40) return false;
    if (category == spot.category) return true;
    final a = name.trim().toLowerCase();
    final b = spot.name.trim().toLowerCase();
    return a.isNotEmpty && a == b;
  }
}

/// Bilan d'un import groupé.
class SpotImportSummary {
  const SpotImportSummary({required this.added, required this.duplicates});

  final int added;
  final int duplicates;

  int get total => added + duplicates;
}
