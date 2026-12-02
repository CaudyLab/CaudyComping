import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/itinerary.dart';
import '../models/spot.dart';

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
      version: 1,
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
            note TEXT NOT NULL DEFAULT ''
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
      },
    );
    _database = db;
    return db;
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
          (row) => Spot.fromMap(row, photosBySpot[row['id'] as String] ?? const []),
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
    final rows = await db.query('itineraries', where: 'id = ?', whereArgs: [id]);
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
      {
        'endedAt': endedAt.millisecondsSinceEpoch,
        'distance': distanceMeters,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteItinerary(String id) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('track_points', where: 'itineraryId = ?', whereArgs: [id]);
      await txn.delete('itineraries', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<void> insertTrackPoint(TrackPoint point) async {
    final db = await _db;
    await db.insert('track_points', point.toMap());
  }
}
