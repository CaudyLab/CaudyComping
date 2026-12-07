import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:uuid/uuid.dart';

import '../data/database.dart';
import '../models/imported_spot.dart';
import '../models/itinerary.dart';
import '../models/spot.dart';
import '../services/location_service.dart';
import '../services/photo_service.dart';
import '../utils/geo.dart';

/// Demande à la carte de se centrer sur un lieu.
class MapFocus extends ChangeNotifier {
  LatLng? _target;
  int _revision = 0;

  LatLng? get target => _target;
  int get revision => _revision;

  void focus(LatLng point) {
    _target = point;
    _revision++;
    notifyListeners();
  }
}

class SpotsProvider extends ChangeNotifier {
  SpotsProvider(this._db, this._photos);

  final AppDatabase _db;
  final PhotoService _photos;
  final Uuid _uuid = const Uuid();

  List<Spot> _spots = <Spot>[];
  bool _loading = true;
  String? _error;

  List<Spot> get spots => _spots;
  bool get loading => _loading;
  String? get error => _error;

  Future<void> load() async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      _spots = await _db.getSpots();
    } catch (e) {
      _error = 'Impossible de charger les spots : $e';
    }
    _loading = false;
    notifyListeners();
  }

  Future<Spot> addSpot({
    required String name,
    required SpotCategory category,
    required String note,
    required LatLng location,
    List<String> photoFiles = const [],
  }) async {
    final now = DateTime.now();
    final id = _uuid.v4();
    final photos = photoFiles
        .map(
          (file) => SpotPhoto(
            id: _uuid.v4(),
            spotId: id,
            fileName: file,
            createdAt: now,
          ),
        )
        .toList();

    final spot = Spot(
      id: id,
      name: name,
      category: category,
      note: note,
      latitude: location.latitude,
      longitude: location.longitude,
      isFavorite: false,
      createdAt: now,
      visitedAt: now,
      photos: photos,
    );
    await _db.insertSpot(spot);
    await _db.insertPhotos(photos);
    await load();
    return spot;
  }

  Future<void> toggleFavorite(Spot spot) async {
    await _db.updateSpot(spot.copyWith(isFavorite: !spot.isFavorite));
    await load();
  }

  /// Enregistre une sélection de points importés.
  ///
  /// Les doublons (même endroit et même catégorie, ou même nom) sont ignorés.
  Future<SpotImportSummary> importSpots(
    List<ImportedSpot> candidates,
  ) async {
    if (candidates.isEmpty) {
      return const SpotImportSummary(added: 0, duplicates: 0);
    }
    final now = DateTime.now();
    final known = List<Spot>.of(_spots);
    final accepted = <Spot>[];
    var duplicates = 0;
    for (final candidate in candidates) {
      if (known.any(candidate.looksLikeSamePlace)) {
        duplicates++;
        continue;
      }
      final spot = Spot(
        id: _uuid.v4(),
        name: candidate.name,
        category: candidate.category,
        note: candidate.note,
        latitude: candidate.latitude,
        longitude: candidate.longitude,
        isFavorite: false,
        createdAt: now,
        visitedAt: null,
      );
      known.add(spot);
      accepted.add(spot);
    }
    if (accepted.isNotEmpty) {
      await _db.insertSpots(accepted);
      await load();
    }
    return SpotImportSummary(
      added: accepted.length,
      duplicates: duplicates,
    );
  }

  Future<void> addPhotos(Spot spot, List<String> files) async {
    if (files.isEmpty) return;
    final now = DateTime.now();
    final photos = files
        .map(
          (file) => SpotPhoto(
            id: _uuid.v4(),
            spotId: spot.id,
            fileName: file,
            createdAt: now,
          ),
        )
        .toList();
    await _db.insertPhotos(photos);
    await load();
  }

  Future<void> deleteSpot(Spot spot) async {
    await _db.deleteSpot(spot.id);
    await _photos.deleteAll(spot.photos.map((photo) => photo.fileName));
    await load();
  }
}

class ItinerariesProvider extends ChangeNotifier {
  ItinerariesProvider(this._db);

  final AppDatabase _db;
  final Uuid _uuid = const Uuid();

  List<Itinerary> _items = <Itinerary>[];
  bool _loading = true;
  String? _error;

  List<Itinerary> get items => _items;
  bool get loading => _loading;
  String? get error => _error;

  Future<void> load() async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      _items = await _db.getItineraries();
    } catch (e) {
      _error = 'Impossible de charger les itinéraires : $e';
    }
    _loading = false;
    notifyListeners();
  }

  Future<Itinerary?> getById(String id) => _db.getItinerary(id);

  /// Enregistre un itinéraire planifié sur la carte (étapes + tracé calculé).
  Future<Itinerary> createPlanned({
    required String name,
    required ItineraryType type,
    required List<LatLng> points,
    String note = '',
    List<RouteInstruction> instructions = const [],
    bool isLoop = false,
  }) async {
    final now = DateTime.now();
    final id = _uuid.v4();
    var distance = 0.0;
    for (var i = 1; i < points.length; i++) {
      distance += Geo.distanceMeters(
        points[i - 1].latitude,
        points[i - 1].longitude,
        points[i].latitude,
        points[i].longitude,
      );
    }

    final trackPoints = <TrackPoint>[];
    for (var i = 0; i < points.length; i++) {
      final point = points[i];
      trackPoints.add(
        TrackPoint(
          itineraryId: id,
          latitude: point.latitude,
          longitude: point.longitude,
          accuracy: 0,
          altitude: 0,
          speed: 0,
          // Horodatage croissant pour conserver l'ordre des étapes en base.
          recordedAt: now.add(Duration(milliseconds: i)),
        ),
      );
    }

    final speedMetersPerSecond = type.estimatedSpeedKmh * 1000 / 3600;
    final estimatedDuration = speedMetersPerSecond <= 0
        ? Duration.zero
        : Duration(seconds: (distance / speedMetersPerSecond).round());

    final itinerary = Itinerary(
      id: id,
      name: name.trim().isEmpty
          ? '${type.label} ${now.day}/${now.month}'
          : name.trim(),
      type: type,
      startedAt: now,
      endedAt: now.add(estimatedDuration),
      distanceMeters: distance,
      note: note,
      points: trackPoints,
      instructions: instructions,
      isLoop: isLoop,
    );

    await _db.insertItinerary(itinerary);
    await _db.insertTrackPoints(trackPoints);
    await load();
    return itinerary;
  }

  Future<void> delete(Itinerary itinerary) async {
    await _db.deleteItinerary(itinerary.id);
    await load();
  }

  Future<void> updateNote(Itinerary itinerary, String note) async {
    final updated = Itinerary(
      id: itinerary.id,
      name: itinerary.name,
      type: itinerary.type,
      startedAt: itinerary.startedAt,
      endedAt: itinerary.endedAt,
      distanceMeters: itinerary.distanceMeters,
      note: note,
      points: itinerary.points,
      instructions: itinerary.instructions,
      isLoop: itinerary.isLoop,
    );
    await _db.updateItinerary(updated);
    await load();
  }
}

/// Suivi GPS en cours. Chaque démarrage crée un NOUVEL itinéraire en base.
class TrackingProvider extends ChangeNotifier {
  TrackingProvider(this._db, this._location, this._itineraries);

  final AppDatabase _db;
  final LocationService _location;
  final ItinerariesProvider _itineraries;
  final Uuid _uuid = const Uuid();

  StreamSubscription<Position>? _subscription;
  int _pointsSinceSave = 0;

  bool isTracking = false;
  String? currentId;
  String currentName = '';
  ItineraryType currentType = ItineraryType.randonnee;
  DateTime? startedAt;
  Position? lastPosition;
  final List<TrackPoint> points = <TrackPoint>[];
  double distanceMeters = 0;
  String? error;

  int get pointCount => points.length;

  Duration get elapsed {
    final start = startedAt;
    if (start == null) return Duration.zero;
    return DateTime.now().difference(start);
  }

  LatLng? get currentLatLng {
    final position = lastPosition;
    if (position == null) return null;
    return LatLng(position.latitude, position.longitude);
  }

  Future<bool> start({
    required String name,
    required ItineraryType type,
  }) async {
    error = null;
    notifyListeners();

    final permission = await _location.ensurePermission();
    if (!permission.granted) {
      error = permission.message;
      notifyListeners();
      return false;
    }

    final position = await _location.currentPosition();
    if (position == null) {
      error = 'Position GPS indisponible. Réessayez dehors ou vérifiez le GPS.';
      notifyListeners();
      return false;
    }

    final now = DateTime.now();
    final id = _uuid.v4();
    final itinerary = Itinerary(
      id: id,
      name: name.trim().isEmpty ? 'Itinéraire ${now.day}/${now.month}' : name.trim(),
      type: type,
      startedAt: now,
    );
    await _db.insertItinerary(itinerary);

    currentId = id;
    currentName = itinerary.name;
    currentType = type;
    startedAt = now;
    lastPosition = null;
    points.clear();
    distanceMeters = 0;
    _pointsSinceSave = 0;
    isTracking = true;

    _addPosition(position);
    _subscription = _location.positionStream().listen(
          _addPosition,
          onError: (Object error) {
            this.error = 'Erreur GPS : $error';
            notifyListeners();
          },
        );
    notifyListeners();
    return true;
  }

  void _addPosition(Position position) {
    if (!isTracking) return;
    final itineraryId = currentId;
    if (itineraryId == null) return;

    final previous = lastPosition;
    if (previous != null) {
      final delta = Geo.distanceMeters(
        previous.latitude,
        previous.longitude,
        position.latitude,
        position.longitude,
      );
      if (delta < 3) return;
      distanceMeters += delta;
    }

    lastPosition = position;
    final point = TrackPoint(
      itineraryId: itineraryId,
      latitude: position.latitude,
      longitude: position.longitude,
      accuracy: position.accuracy,
      altitude: position.altitude,
      speed: position.speed,
      recordedAt: DateTime.now(),
    );
    points.add(point);
    unawaited(_db.insertTrackPoint(point));

    _pointsSinceSave++;
    if (_pointsSinceSave >= 10) {
      _pointsSinceSave = 0;
      unawaited(_db.updateDistance(itineraryId, distanceMeters));
    }
    notifyListeners();
  }

  /// Arrête le suivi et enregistre définitivement le nouvel itinéraire.
  Future<Itinerary?> stop() async {
    await _subscription?.cancel();
    _subscription = null;
    if (!isTracking) return null;

    isTracking = false;
    final id = currentId;
    if (id != null) {
      await _db.finishItinerary(id, DateTime.now(), distanceMeters);
    }
    final itinerary = id == null ? null : await _db.getItinerary(id);
    await _itineraries.load();

    currentId = null;
    currentName = '';
    currentType = ItineraryType.randonnee;
    startedAt = null;
    lastPosition = null;
    points.clear();
    distanceMeters = 0;
    notifyListeners();
    return itinerary;
  }

  /// Supprime la session en cours (bouton « Annuler »).
  Future<void> discard() async {
    await _subscription?.cancel();
    _subscription = null;
    final id = currentId;
    if (id != null) await _db.deleteItinerary(id);

    isTracking = false;
    currentId = null;
    currentName = '';
    currentType = ItineraryType.randonnee;
    startedAt = null;
    lastPosition = null;
    points.clear();
    distanceMeters = 0;
    error = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
