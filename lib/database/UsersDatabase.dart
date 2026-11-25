import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../utils/app_documents.dart';

/// Clase para manejar la base de datos de usuarios logueados
class UsersDatabase {
  static Database? _database;
  static const String _databaseName = 'users_logged';
  static const int _databaseVersion = 1;

  /// Obtiene la instancia de la base de datos
  static Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  static Future<String> _dbPath() async {
    if (kIsWeb) return '$_databaseName.db';
    return join(await appDocumentsPath(), '$_databaseName.db');
  }

  /// Inicializa la base de datos
  static Future<Database> _initDatabase() async {
    final path = await _dbPath();

    return await openDatabase(
      path,
      version: _databaseVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  /// Crea la base de datos con las tablas necesarias
  static Future<void> _onCreate(Database db, int version) async {
    // Tabla de usuarios logueados
    await db.execute('''
      CREATE TABLE logged_users (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER UNIQUE NOT NULL,
        user_name TEXT NOT NULL,
        user_email TEXT NOT NULL,
        user_token TEXT,
        company_id INTEGER,
        company_name TEXT,
        language_id INTEGER,
        last_login_date TEXT NOT NULL,
        login_count INTEGER DEFAULT 1,
        is_active INTEGER DEFAULT 1,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    // Tabla de historial de logins
    await db.execute('''
      CREATE TABLE login_history (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        login_date TEXT NOT NULL,
        login_ip TEXT,
        device_info TEXT,
        success INTEGER DEFAULT 1,
        failure_reason TEXT,
        created_at TEXT NOT NULL,
        FOREIGN KEY (user_id) REFERENCES logged_users (user_id)
      )
    ''');

    // Tabla de sesiones activas
    await db.execute('''
      CREATE TABLE active_sessions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        session_token TEXT UNIQUE NOT NULL,
        login_date TEXT NOT NULL,
        last_activity TEXT NOT NULL,
        device_info TEXT,
        is_active INTEGER DEFAULT 1,
        created_at TEXT NOT NULL,
        FOREIGN KEY (user_id) REFERENCES logged_users (user_id)
      )
    ''');

    // Tabla de configuraciones de usuario
    await db.execute('''
      CREATE TABLE user_settings (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER UNIQUE NOT NULL,
        remember_login INTEGER DEFAULT 0,
        auto_login INTEGER DEFAULT 0,
        language_preference TEXT,
        theme_preference TEXT,
        notifications_enabled INTEGER DEFAULT 1,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (user_id) REFERENCES logged_users (user_id)
      )
    ''');
  }

  /// Actualiza la base de datos
  static Future<void> _onUpgrade(
      Database db, int oldVersion, int newVersion) async {
    // Aquí se pueden agregar migraciones futuras
    if (oldVersion < 2) {
      // Ejemplo de migración para futuras versiones
      // await db.execute('ALTER TABLE logged_users ADD COLUMN new_field TEXT');
    }
  }

  /// Cierra la base de datos
  static Future<void> closeDatabase() async {
    if (_database != null) {
      await _database!.close();
      _database = null;
    }
  }

  /// Obtiene información de la base de datos
  static Future<Map<String, dynamic>> getDatabaseInfo() async {
    final db = await database;
    final tables =
        await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table'");

    return {
      'database_name': _databaseName,
      'version': _databaseVersion,
      'tables_count': tables.length,
      'tables': tables.map((table) => table['name']).toList(),
    };
  }
}
