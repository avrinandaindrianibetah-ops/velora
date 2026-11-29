import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class LocalQueueService {
  static Database? _database;

  static bool get isSupportedPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static Future<Database?> get database async {
    if (!isSupportedPlatform) return null;
    if (_database != null) return _database!;
    try {
      _database = await _initDB('velora_offline.db');
      return _database;
    } catch (_) {
      return null;
    }
  }

  static Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE attendance (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            session_id TEXT NOT NULL,
            latitude REAL NOT NULL,
            longitude REAL NOT NULL,
            timestamp TEXT NOT NULL,
            image_path TEXT NOT NULL
          )
        ''');
      },
    );
  }

  static Future<void> saveOfflineAttendance(Map<String, dynamic> data) async {
    final Database? db = await database;
    if (db == null) return;
    await db.insert(
      'attendance',
      data,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  static Future<List<Map<String, dynamic>>> getPendingData() async {
    final Database? db = await database;
    if (db == null) return const <Map<String, dynamic>>[];
    return await db.query('attendance');
  }
}
