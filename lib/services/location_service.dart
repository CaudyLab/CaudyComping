import 'package:geolocator/geolocator.dart';

class PermissionResult {
  final bool granted;
  final String message;

  const PermissionResult({required this.granted, required this.message});
}

/// Accès au GPS Android / iOS (permissions gérées par geolocator).
class LocationService {
  Future<PermissionResult> ensurePermission() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return const PermissionResult(
        granted: false,
        message: 'Le GPS est désactivé. Activez-le dans les réglages du téléphone.',
      );
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.deniedForever) {
      return const PermissionResult(
        granted: false,
        message:
            'Autorisation GPS refusée définitivement. Ouvrez les réglages de l\'application pour l\'autoriser.',
      );
    }
    if (permission == LocationPermission.denied) {
      return const PermissionResult(
        granted: false,
        message: 'Autorisation GPS nécessaire pour enregistrer un itinéraire.',
      );
    }
    return const PermissionResult(granted: true, message: '');
  }

  Future<Position?> currentPosition() async {
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
    } catch (_) {
      return null;
    }
  }

  /// Flux de positions avec un filtre de 5 m pour éviter les points dupliqués.
  Stream<Position> positionStream() {
    return Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.best,
        distanceFilter: 5,
      ),
    );
  }

  Future<void> openSettings() => Geolocator.openAppSettings();
}
