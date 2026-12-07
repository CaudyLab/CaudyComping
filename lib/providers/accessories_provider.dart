import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../data/database.dart';
import '../models/accessory.dart';

class AccessoriesProvider extends ChangeNotifier {
  AccessoriesProvider(this._db);

  final AppDatabase _db;
  final Uuid _uuid = const Uuid();

  List<Accessory> _items = <Accessory>[];
  bool _loading = true;
  String? _error;

  List<Accessory> get items => _items;
  bool get loading => _loading;
  String? get error => _error;

  List<Accessory> get toBuy =>
      _items.where((item) => !item.isPurchased).toList();

  List<Accessory> get purchased =>
      _items.where((item) => item.isPurchased).toList();

  double get toBuyBudget => toBuy.fold(
        0,
        (total, item) => total + (item.price ?? 0),
      );

  Future<void> load() async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      _items = await _db.getAccessories();
    } catch (e) {
      _error = 'Impossible de charger les accessoires : $e';
    }
    _loading = false;
    notifyListeners();
  }

  Future<void> add({
    required String name,
    required AccessoryCategory category,
    required String url,
    double? price,
    required String note,
    bool isPurchased = false,
  }) async {
    final accessory = Accessory(
      id: _uuid.v4(),
      name: name.trim(),
      category: category,
      url: url.trim(),
      price: price,
      note: note.trim(),
      isPurchased: isPurchased,
      createdAt: DateTime.now(),
    );
    await _db.insertAccessory(accessory);
    await load();
  }

  Future<void> update(Accessory accessory) async {
    await _db.updateAccessory(accessory);
    await load();
  }

  Future<void> togglePurchased(Accessory accessory) async {
    await _db.updateAccessory(
      accessory.copyWith(isPurchased: !accessory.isPurchased),
    );
    await load();
  }

  Future<void> delete(Accessory accessory) async {
    await _db.deleteAccessory(accessory.id);
    await load();
  }
}
