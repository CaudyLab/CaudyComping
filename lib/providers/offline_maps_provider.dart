import 'package:flutter/foundation.dart';

import '../data/database.dart';
import '../models/offline_region.dart';
import '../services/offline_maps.dart';

/// Zones de carte téléchargées, partagées par l'application.
class OfflineMapsProvider extends ChangeNotifier {
  OfflineMapsProvider(this._db);

  final AppDatabase _db;
  final OfflineMapService _service = const OfflineMapService();

  List<OfflineRegion> _regions = const <OfflineRegion>[];
  bool _loading = true;
  String? _error;

  List<OfflineRegion> get regions => _regions;
  bool get loading => _loading;
  String? get error => _error;

  Future<void> load() async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      _regions = await _db.getOfflineRegions();
    } catch (e) {
      _error = 'Impossible de charger les cartes hors-ligne : $e';
    }
    _loading = false;
    notifyListeners();
  }

  Future<void> add(OfflineRegion region) async {
    await _db.insertOfflineRegion(region);
    await load();
  }

  /// Supprime la zone et ses tuiles du disque.
  Future<void> remove(OfflineRegion region) async {
    await _service.deleteRegion(region);
    await _db.deleteOfflineRegion(region.id);
    await load();
  }
}
