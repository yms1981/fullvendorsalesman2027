import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import '../utils/app_documents.dart';

/// BD independiente para países, estados y ciudades.
/// Se sincroniza una sola vez (no en cada sync de usuario).
class GeoDatabase {
  static Database? _database;
  static const String _databaseName = 'fullvendor_geo.db';
  static const int _databaseVersion = 2; // v2: postal_codes

  static Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  static Future<Database> _initDatabase() async {
    final String path = kIsWeb
        ? _databaseName
        : join(await appDocumentsPath(), _databaseName);
    print('🌍 GeoDatabase path: $path');
    return openDatabase(
      path,
      version: _databaseVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  static Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS countries (
        id INTEGER PRIMARY KEY,
        sortname TEXT,
        name TEXT,
        phonecode TEXT,
        phonemask TEXT,
        time_zone TEXT,
        created_at TEXT,
        updated_at TEXT,
        deleted_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS states (
        id INTEGER PRIMARY KEY,
        name TEXT,
        country_id INTEGER,
        created_on TEXT,
        updated_at TEXT,
        deleted_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS cities (
        id TEXT PRIMARY KEY,
        name TEXT,
        state_id INTEGER,
        created_at TEXT,
        updated_at TEXT,
        deleted_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS geo_meta (
        key TEXT PRIMARY KEY,
        value TEXT,
        updated_at TEXT
      )
    ''');

    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_states_country ON states(country_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_cities_state ON cities(state_id)',
    );

    await _ensurePostalCodesTable(db);

    print('✅ GeoDatabase tablas creadas');
  }

  static Future<void> _ensurePostalCodesTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS postal_codes (
        id INTEGER PRIMARY KEY,
        country_iso2 TEXT,
        postal_code TEXT NOT NULL,
        place_name TEXT,
        admin_name1 TEXT,
        admin_code1 TEXT,
        country_id INTEGER,
        state_id INTEGER,
        city_id INTEGER
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_postal_country ON postal_codes(country_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_postal_state ON postal_codes(state_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_postal_city ON postal_codes(city_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_postal_code ON postal_codes(postal_code)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_postal_iso2 ON postal_codes(country_iso2)',
    );
  }

  static Future<void> _onUpgrade(
      Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await _ensurePostalCodesTable(db);
      print('✅ GeoDatabase v2: postal_codes');
    }
  }

  /// Asegura tabla postal_codes aunque onUpgrade no haya corrido (web/legacy).
  static Future<void> ensurePostalCodesTable() async {
    final db = await database;
    await _ensurePostalCodesTable(db);
  }

  static Future<void> ensureReady() async {
    await database;
  }

  static Future<int> count(String table) async {
    try {
      final db = await database;
      final rows = await db.rawQuery('SELECT COUNT(*) AS c FROM $table');
      return (rows.first['c'] as int?) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<bool> isTableSynced(String table) async {
    try {
      final db = await database;
      final rows = await db.query(
        'geo_meta',
        where: 'key = ?',
        whereArgs: ['synced_$table'],
        limit: 1,
      );
      if (rows.isNotEmpty && rows.first['value'] == '1') {
        final n = await count(table);
        return n > 0;
      }
      // Fallback: si ya hay datos, considerarlo sincronizado
      return await count(table) > 0;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> isGeoFullySynced() async {
    final countries = await isTableSynced('countries');
    final states = await isTableSynced('states');
    final cities = await isTableSynced('cities');
    // postal_codes es por país; no bloquea "geo completo".
    return countries && states && cities;
  }

  /// ¿Ya sincronizamos postal_codes para este país?
  static Future<bool> isPostalSyncedForCountry(int countryId) async {
    if (countryId <= 0) return false;
    try {
      final db = await database;
      await _ensurePostalCodesTable(db);
      final rows = await db.query(
        'geo_meta',
        where: 'key = ?',
        whereArgs: ['synced_postal_codes_$countryId'],
        limit: 1,
      );
      if (rows.isNotEmpty && rows.first['value'] == '1') return true;
      final countRows = await db.rawQuery(
        'SELECT COUNT(*) AS c FROM postal_codes WHERE country_id = ?',
        [countryId],
      );
      return ((countRows.first['c'] as int?) ?? 0) > 0;
    } catch (_) {
      return false;
    }
  }

  static Future<void> markPostalSyncedForCountry(int countryId,
      {int? count}) async {
    if (countryId <= 0) return;
    final db = await database;
    await db.insert(
      'geo_meta',
      {
        'key': 'synced_postal_codes_$countryId',
        'value': '1',
        'updated_at': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    if (count != null) {
      await db.insert(
        'geo_meta',
        {
          'key': 'count_postal_codes_$countryId',
          'value': '$count',
          'updated_at': DateTime.now().toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    print('✅ postal_codes sync country=$countryId count=$count');
  }

  static Future<void> markTableSynced(String table, {int? count}) async {
    final db = await database;
    await db.insert(
      'geo_meta',
      {
        'key': 'synced_$table',
        'value': '1',
        'updated_at': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    if (count != null) {
      await db.insert(
        'geo_meta',
        {
          'key': 'count_$table',
          'value': '$count',
          'updated_at': DateTime.now().toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    print('✅ GeoDatabase marcada sincronizada: $table ($count)');
  }

  /// Fuerza re-sync la próxima vez (uso manual / debug).
  static Future<void> clearSyncFlags() async {
    final db = await database;
    await db.delete(
      'geo_meta',
      where: "key LIKE 'synced_%'",
    );
  }
}
