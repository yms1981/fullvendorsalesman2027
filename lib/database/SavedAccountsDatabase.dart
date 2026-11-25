import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../utils/app_documents.dart';

/// BD independiente de cuentas guardadas.
/// No se borra en logout; solo al desinstalar la app.
class SavedAccountsDatabase {
  static Database? _database;
  static const String _databaseName = 'saved_accounts';
  static const int _databaseVersion = 1;

  static Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  static Future<String> _dbPath() async {
    if (kIsWeb) return '$_databaseName.db';
    return join(await appDocumentsPath(), '$_databaseName.db');
  }

  static Future<Database> _initDatabase() async {
    final path = await _dbPath();
    return openDatabase(
      path,
      version: _databaseVersion,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE saved_accounts (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            email TEXT UNIQUE NOT NULL,
            display_name TEXT,
            company_name TEXT,
            user_id INTEGER,
            last_login_at TEXT NOT NULL,
            created_at TEXT NOT NULL
          )
        ''');
        await db.execute(
          'CREATE INDEX idx_saved_accounts_last_login ON saved_accounts(last_login_at DESC)',
        );
      },
    );
  }
}
