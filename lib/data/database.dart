import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/accessory.dart';
import '../models/daily_steps.dart';
import '../models/itinerary.dart';
import '../models/offline_region.dart';
import '../models/recipe.dart';
import '../models/spot.dart';
import 'builtin_recipes.dart';

/// Base locale SQLite : tout reste sur l'appareil, aucun compte requis.
class AppDatabase {
  AppDatabase._();

  static final AppDatabase instance = AppDatabase._();

  Database? _database;

  Future<Database> get _db async {
    final existing = _database;
    if (existing != null) return existing;

    final directory = await getDatabasesPath();
    final path = p.join(directory, 'caudy_comping.db');
    final db = await openDatabase(
      path,
      version: 5,
      onCreate: (database, version) async {
        await database.execute('''
          CREATE TABLE spots (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            category TEXT NOT NULL,
            note TEXT NOT NULL DEFAULT '',
            latitude REAL NOT NULL,
            longitude REAL NOT NULL,
            isFavorite INTEGER NOT NULL DEFAULT 0,
            createdAt INTEGER NOT NULL,
            visitedAt INTEGER
          )
        ''');
        await database.execute('''
          CREATE TABLE spot_photos (
            id TEXT PRIMARY KEY,
            spotId TEXT NOT NULL,
            fileName TEXT NOT NULL,
            createdAt INTEGER NOT NULL,
            FOREIGN KEY (spotId) REFERENCES spots(id) ON DELETE CASCADE
          )
        ''');
        await database.execute('''
          CREATE TABLE itineraries (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            type TEXT NOT NULL,
            startedAt INTEGER NOT NULL,
            endedAt INTEGER,
            distance REAL NOT NULL DEFAULT 0,
            note TEXT NOT NULL DEFAULT '',
            steps TEXT NOT NULL DEFAULT '',
            isLoop INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await database.execute('''
          CREATE TABLE track_points (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            itineraryId TEXT NOT NULL,
            latitude REAL NOT NULL,
            longitude REAL NOT NULL,
            accuracy REAL NOT NULL DEFAULT 0,
            altitude REAL NOT NULL DEFAULT 0,
            speed REAL NOT NULL DEFAULT 0,
            recordedAt INTEGER NOT NULL,
            FOREIGN KEY (itineraryId) REFERENCES itineraries(id) ON DELETE CASCADE
          )
        ''');
        await database.execute(
          'CREATE INDEX idx_spot_photos_spot ON spot_photos(spotId)',
        );
        await database.execute(
          'CREATE INDEX idx_track_points_itinerary ON track_points(itineraryId, recordedAt)',
        );
        await _createSecondaryTables(database);
        await _createOfflineRegionsTable(database);
        await _createSettingsTable(database);
        await _createDailyStepsTable(database);
      },
      onUpgrade: (database, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _createSecondaryTables(database);
        }
        if (oldVersion < 3) {
          await _addItineraryRouteColumns(database);
          await _createOfflineRegionsTable(database);
        }
        if (oldVersion < 4) {
          await _createSettingsTable(database);
        }
        if (oldVersion < 5) {
          await _createDailyStepsTable(database);
        }
      },
    );
    _database = db;
    return db;
  }

  /// Tables ajoutées en v2 : recettes, accessoires et profil local.
  static Future<void> _createSecondaryTables(Database database) async {
    await database.execute('''
      CREATE TABLE IF NOT EXISTS recipes (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        servings INTEGER NOT NULL DEFAULT 2,
        durationMinutes INTEGER NOT NULL DEFAULT 0,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL
      )
    ''');
    await database.execute('''
      CREATE TABLE IF NOT EXISTS recipe_photos (
        id TEXT PRIMARY KEY,
        recipeId TEXT NOT NULL,
        fileName TEXT NOT NULL,
        createdAt INTEGER NOT NULL,
        FOREIGN KEY (recipeId) REFERENCES recipes(id) ON DELETE CASCADE
      )
    ''');
    await database.execute('''
      CREATE TABLE IF NOT EXISTS recipe_products (
        id TEXT PRIMARY KEY,
        recipeId TEXT NOT NULL,
        name TEXT NOT NULL,
        quantity TEXT NOT NULL DEFAULT '',
        isChecked INTEGER NOT NULL DEFAULT 0,
        position INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (recipeId) REFERENCES recipes(id) ON DELETE CASCADE
      )
    ''');
    await database.execute('''
      CREATE TABLE IF NOT EXISTS accessories (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        category TEXT NOT NULL DEFAULT 'autre',
        url TEXT NOT NULL DEFAULT '',
        price REAL,
        note TEXT NOT NULL DEFAULT '',
        isPurchased INTEGER NOT NULL DEFAULT 0,
        createdAt INTEGER NOT NULL
      )
    ''');
    await database.execute('''
      CREATE TABLE IF NOT EXISTS profile (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        name TEXT NOT NULL,
        email TEXT NOT NULL,
        salt TEXT NOT NULL,
        passwordHash TEXT NOT NULL,
        createdAt INTEGER NOT NULL
      )
    ''');
    await database.execute(
      'CREATE INDEX IF NOT EXISTS idx_recipe_photos_recipe ON recipe_photos(recipeId)',
    );
    await database.execute(
      'CREATE INDEX IF NOT EXISTS idx_recipe_products_recipe ON recipe_products(recipeId, position)',
    );
  }

  /// Colonnes ajoutées en v3 : feuille de route et boucle.
  static Future<void> _addItineraryRouteColumns(Database database) async {
    final columns = await database.rawQuery('PRAGMA table_info(itineraries)');
    final names = columns.map((row) => row['name']).whereType<String>().toSet();
    if (!names.contains('steps')) {
      await database.execute(
        "ALTER TABLE itineraries ADD COLUMN steps TEXT NOT NULL DEFAULT ''",
      );
    }
    if (!names.contains('isLoop')) {
      await database.execute(
        'ALTER TABLE itineraries ADD COLUMN isLoop INTEGER NOT NULL DEFAULT 0',
      );
    }
  }

  /// Zones de carte disponibles hors-ligne.
  static Future<void> _createOfflineRegionsTable(Database database) async {
    await database.execute('''
      CREATE TABLE IF NOT EXISTS offline_regions (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        south REAL NOT NULL,
        west REAL NOT NULL,
        north REAL NOT NULL,
        east REAL NOT NULL,
        minZoom INTEGER NOT NULL,
        maxZoom INTEGER NOT NULL,
        includesPlan INTEGER NOT NULL DEFAULT 1,
        includesSatellite INTEGER NOT NULL DEFAULT 1,
        tileCount INTEGER NOT NULL DEFAULT 0,
        bytes INTEGER NOT NULL DEFAULT 0,
        createdAt INTEGER NOT NULL
      )
    ''');
  }

  /// Petits drapeaux persistants (recettes déjà proposées, etc.).
  static Future<void> _createSettingsTable(Database database) async {
    await database.execute('''
      CREATE TABLE IF NOT EXISTS settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL DEFAULT ''
      )
    ''');
  }

  /// Historique quotidien du nombre de pas.
  static Future<void> _createDailyStepsTable(Database database) async {
    await database.execute('''
      CREATE TABLE IF NOT EXISTS daily_steps (
        day TEXT PRIMARY KEY,
        steps INTEGER NOT NULL DEFAULT 0,
        goal INTEGER NOT NULL DEFAULT 0,
        updatedAt INTEGER NOT NULL
      )
    ''');
  }

  Future<void> close() async {
    await _database?.close();
    _database = null;
  }

  // ---------------------------------------------------------------- Spots

  Future<List<Spot>> getSpots() async {
    final db = await _db;
    final spotRows = await db.query('spots', orderBy: 'createdAt DESC');
    final photoRows = await db.query('spot_photos');
    final photosBySpot = <String, List<SpotPhoto>>{};
    for (final row in photoRows) {
      final photo = SpotPhoto.fromMap(row);
      photosBySpot.putIfAbsent(photo.spotId, () => <SpotPhoto>[]).add(photo);
    }
    return spotRows
        .map(
          (row) =>
              Spot.fromMap(row, photosBySpot[row['id'] as String] ?? const []),
        )
        .toList();
  }

  Future<void> insertSpot(Spot spot) async {
    final db = await _db;
    await db.insert(
      'spots',
      spot.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Enregistre plusieurs spots en une seule transaction.
  Future<void> insertSpots(List<Spot> spots) async {
    if (spots.isEmpty) return;
    final db = await _db;
    final batch = db.batch();
    for (final spot in spots) {
      batch.insert(
        'spots',
        spot.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> updateSpot(Spot spot) async {
    final db = await _db;
    await db.update(
      'spots',
      spot.toMap(),
      where: 'id = ?',
      whereArgs: [spot.id],
    );
  }

  Future<void> deleteSpot(String id) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('spot_photos', where: 'spotId = ?', whereArgs: [id]);
      await txn.delete('spots', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<void> insertPhotos(List<SpotPhoto> photos) async {
    if (photos.isEmpty) return;
    final db = await _db;
    final batch = db.batch();
    for (final photo in photos) {
      batch.insert(
        'spot_photos',
        photo.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  // ---------------------------------------------------------- Itineraires

  Future<List<Itinerary>> getItineraries() async {
    final db = await _db;
    final rows = await db.query('itineraries', orderBy: 'startedAt DESC');
    final pointRows = await db.query(
      'track_points',
      orderBy: 'itineraryId ASC, recordedAt ASC',
    );
    final pointsByItinerary = <String, List<TrackPoint>>{};
    for (final row in pointRows) {
      final point = TrackPoint.fromMap(row);
      pointsByItinerary
          .putIfAbsent(point.itineraryId, () => <TrackPoint>[])
          .add(point);
    }
    return rows
        .map(
          (row) => Itinerary.fromMap(
            row,
            pointsByItinerary[row['id'] as String] ?? const [],
          ),
        )
        .toList();
  }

  Future<Itinerary?> getItinerary(String id) async {
    final db = await _db;
    final rows = await db.query(
      'itineraries',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (rows.isEmpty) return null;
    final pointRows = await db.query(
      'track_points',
      where: 'itineraryId = ?',
      whereArgs: [id],
      orderBy: 'recordedAt ASC',
    );
    final points = pointRows.map(TrackPoint.fromMap).toList();
    return Itinerary.fromMap(rows.first, points);
  }

  Future<void> insertItinerary(Itinerary itinerary) async {
    final db = await _db;
    await db.insert('itineraries', itinerary.toMap());
  }

  Future<void> updateItinerary(Itinerary itinerary) async {
    final db = await _db;
    await db.update(
      'itineraries',
      itinerary.toMap(),
      where: 'id = ?',
      whereArgs: [itinerary.id],
    );
  }

  Future<void> updateDistance(String id, double distanceMeters) async {
    final db = await _db;
    await db.update(
      'itineraries',
      {'distance': distanceMeters},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> finishItinerary(
    String id,
    DateTime endedAt,
    double distanceMeters,
  ) async {
    final db = await _db;
    await db.update(
      'itineraries',
      {'endedAt': endedAt.millisecondsSinceEpoch, 'distance': distanceMeters},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteItinerary(String id) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete(
        'track_points',
        where: 'itineraryId = ?',
        whereArgs: [id],
      );
      await txn.delete('itineraries', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<void> insertTrackPoint(TrackPoint point) async {
    final db = await _db;
    await db.insert('track_points', point.toMap());
  }

  Future<void> insertTrackPoints(List<TrackPoint> points) async {
    if (points.isEmpty) return;
    final db = await _db;
    final batch = db.batch();
    for (final point in points) {
      batch.insert('track_points', point.toMap());
    }
    await batch.commit(noResult: true);
  }

  // ------------------------------------------------------------- Recettes

  static const String _builtinRecipesKey = 'builtin_recipes_v1';
  static const String _builtinRecipesVersion = '3';

  /// Insère les recettes de camping fournies avec l'application.
  ///
  /// Un drapeau dans la table `settings` évite de les recréer après que
  /// l'utilisateur les a modifiées ou supprimées.
  Future<void> ensureBuiltinRecipes() async {
    final db = await _db;
    final existing = await db.query(
      'settings',
      columns: ['key'],
      where: 'key = ?',
      whereArgs: [_builtinRecipesKey],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      final storedVersion = existing.first['value'];
      if (storedVersion == _builtinRecipesVersion) return;
    }

    final now = DateTime.now();
    final recipes = builtinCampingRecipes(now);
    await db.transaction((txn) async {
      for (final recipe in recipes) {
        await txn.insert(
          'recipes',
          recipe.toMap(),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
        for (final photo in recipe.photos) {
          await txn.insert(
            'recipe_photos',
            photo.toMap(),
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
        for (final product in recipe.products) {
          await txn.insert(
            'recipe_products',
            product.toMap(),
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
      }
      await txn.insert('settings', {
        'key': _builtinRecipesKey,
        'value': _builtinRecipesVersion,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<List<Recipe>> getRecipes() async {
    final db = await _db;
    final recipeRows = await db.query('recipes', orderBy: 'createdAt DESC');
    final photoRows = await db.query('recipe_photos', orderBy: 'createdAt ASC');
    final productRows = await db.query(
      'recipe_products',
      orderBy: 'position ASC',
    );

    final photosByRecipe = <String, List<RecipePhoto>>{};
    for (final row in photoRows) {
      final photo = RecipePhoto.fromMap(row);
      photosByRecipe.putIfAbsent(photo.recipeId, () => []).add(photo);
    }
    final productsByRecipe = <String, List<RecipeProduct>>{};
    for (final row in productRows) {
      final product = RecipeProduct.fromMap(row);
      productsByRecipe.putIfAbsent(product.recipeId, () => []).add(product);
    }

    return recipeRows
        .map(
          (row) => Recipe.fromMap(
            row,
            photos: photosByRecipe[row['id'] as String] ?? const [],
            products: productsByRecipe[row['id'] as String] ?? const [],
          ),
        )
        .toList();
  }

  Future<Recipe?> getRecipe(String id) async {
    final db = await _db;
    final rows = await db.query('recipes', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    final photoRows = await db.query(
      'recipe_photos',
      where: 'recipeId = ?',
      whereArgs: [id],
      orderBy: 'createdAt ASC',
    );
    final productRows = await db.query(
      'recipe_products',
      where: 'recipeId = ?',
      whereArgs: [id],
      orderBy: 'position ASC',
    );
    return Recipe.fromMap(
      rows.first,
      photos: photoRows.map(RecipePhoto.fromMap).toList(),
      products: productRows.map(RecipeProduct.fromMap).toList(),
    );
  }

  Future<void> insertRecipe(Recipe recipe) async {
    final db = await _db;
    await db.insert(
      'recipes',
      recipe.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await insertRecipePhotos(recipe.photos);
    await replaceRecipeProducts(recipe.id, recipe.products);
  }

  Future<void> updateRecipe(Recipe recipe) async {
    final db = await _db;
    final data = recipe.toMap()..remove('id');
    await db.update('recipes', data, where: 'id = ?', whereArgs: [recipe.id]);
  }

  Future<void> insertRecipePhotos(List<RecipePhoto> photos) async {
    if (photos.isEmpty) return;
    final db = await _db;
    final batch = db.batch();
    for (final photo in photos) {
      batch.insert(
        'recipe_photos',
        photo.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> replaceRecipePhotos(
    String recipeId,
    List<RecipePhoto> photos,
  ) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete(
        'recipe_photos',
        where: 'recipeId = ?',
        whereArgs: [recipeId],
      );
      for (final photo in photos) {
        await txn.insert(
          'recipe_photos',
          photo.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<void> replaceRecipeProducts(
    String recipeId,
    List<RecipeProduct> products,
  ) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete(
        'recipe_products',
        where: 'recipeId = ?',
        whereArgs: [recipeId],
      );
      for (final product in products) {
        await txn.insert(
          'recipe_products',
          product.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<void> setRecipeProductChecked(String id, bool checked) async {
    final db = await _db;
    await db.update(
      'recipe_products',
      {'isChecked': checked ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteRecipe(String id) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('recipe_photos', where: 'recipeId = ?', whereArgs: [id]);
      await txn.delete(
        'recipe_products',
        where: 'recipeId = ?',
        whereArgs: [id],
      );
      await txn.delete('recipes', where: 'id = ?', whereArgs: [id]);
    });
  }

  // ---------------------------------------------------------- Accessoires

  Future<List<Accessory>> getAccessories() async {
    final db = await _db;
    final rows = await db.query('accessories', orderBy: 'createdAt DESC');
    return rows.map(Accessory.fromMap).toList();
  }

  Future<void> insertAccessory(Accessory accessory) async {
    final db = await _db;
    await db.insert(
      'accessories',
      accessory.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> updateAccessory(Accessory accessory) async {
    final db = await _db;
    await db.update(
      'accessories',
      accessory.toMap(),
      where: 'id = ?',
      whereArgs: [accessory.id],
    );
  }

  Future<void> deleteAccessory(String id) async {
    final db = await _db;
    await db.delete('accessories', where: 'id = ?', whereArgs: [id]);
  }

  // ------------------------------------------------- Cartes hors-ligne

  Future<List<OfflineRegion>> getOfflineRegions() async {
    final db = await _db;
    final rows = await db.query('offline_regions', orderBy: 'createdAt DESC');
    return rows.map(OfflineRegion.fromMap).toList();
  }

  Future<void> insertOfflineRegion(OfflineRegion region) async {
    final db = await _db;
    await db.insert(
      'offline_regions',
      region.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteOfflineRegion(String id) async {
    final db = await _db;
    await db.delete('offline_regions', where: 'id = ?', whereArgs: [id]);
  }

  // --------------------------------------------------------------- Profil

  Future<Map<String, Object?>?> getProfileRow() async {
    final db = await _db;
    final rows = await db.query('profile', limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> saveProfileRow(Map<String, Object?> values) async {
    final db = await _db;
    await db.insert(
      'profile',
      values,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteProfileRow() async {
    final db = await _db;
    await db.delete('profile');
  }

  // ----------------------------------------------------------- Pas / marche

  Future<DailySteps?> getDailySteps(String day) async {
    final db = await _db;
    final rows = await db.query(
      'daily_steps',
      where: 'day = ?',
      whereArgs: [day],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return DailySteps.fromMap(rows.first);
  }

  Future<void> upsertDailySteps(DailySteps record) async {
    final db = await _db;
    await db.insert(
      'daily_steps',
      record.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<DailySteps>> getRecentDailySteps({int limit = 7}) async {
    final db = await _db;
    final rows = await db.query(
      'daily_steps',
      orderBy: 'day DESC',
      limit: limit,
    );
    return rows.map(DailySteps.fromMap).toList();
  }
}
