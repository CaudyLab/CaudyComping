import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

class PermissionResult {
  final bool granted;
  final String message;

  const PermissionResult({required this.granted, required this.message});
}

/// Accès au GPS Android / iOS.
class LocationService {
  Future<PermissionResult> ensurePermission() async {
    final enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) {
      return const PermissionResult(
        granted: false,
        message: 'Le GPS est désactivé. Activez-le dans les réglages du téléphone.',
      );
    }

    var status = await Permission.locationWhenInUse.status;
    if (status.isGranted) {
      return const PermissionResult(granted: true, message: '');
    }
    if (status.isPermanentlyDenied) {
      return const PermissionResult(
        granted: false,
        message: 'Autorisation GPS refusée. Ouvrez les réglages de l\'application pour l\'autoriser.',
      );
    }

    status = await Permission.locationWhenInUse.request();
    if (status.isGranted) {
      return const PermissionResult(granted: true, message: '');
    }
    return const PermissionResult(
      granted: false,
      message: 'Autorisation GPS nécessaire pour enregistrer un itinéraire.',
    );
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

  Future<void> openSettings() => openAppSettings();
}
