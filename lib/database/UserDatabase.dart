import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../utils/app_documents.dart';
// getDatabasesPath via sqflite

/// Clase para manejar la base de datos local del usuario
class UserDatabase {
  static Database? _database;
  static const String _databaseName = 'fullvendorData';
  static const int _databaseVersion = 1;

  /// Obtiene la instancia de la base de datos
  static Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  static Future<String> _dbPath([int? userId]) async {
    final name =
        userId == null ? '$_databaseName.db' : '${_databaseName}_$userId.db';
    if (kIsWeb) return name;
    return join(await appDocumentsPath(), name);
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
    // Tabla de productos
    await db.execute('''
      CREATE TABLE products (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        product_id INTEGER UNIQUE,
        name TEXT NOT NULL,
        description TEXT,
        price REAL,
        category_id INTEGER,
        stock INTEGER DEFAULT 0,
        image_url TEXT,
        created_at TEXT,
        updated_at TEXT,
        is_active INTEGER DEFAULT 1
      )
    ''');

    // Tabla de categorías
    await db.execute('''
      CREATE TABLE categories (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        category_id INTEGER UNIQUE,
        name TEXT NOT NULL,
        description TEXT,
        parent_id INTEGER,
        is_active INTEGER DEFAULT 1,
        created_at TEXT,
        updated_at TEXT
      )
    ''');

    // Tabla de clientes
    await db.execute('''
      CREATE TABLE customers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        customer_id INTEGER UNIQUE,
        name TEXT NOT NULL,
        email TEXT,
        phone TEXT,
        address TEXT,
        company_id INTEGER,
        created_at TEXT,
        updated_at TEXT,
        is_active INTEGER DEFAULT 1
      )
    ''');

    // Tabla de órdenes
    await db.execute('''
      CREATE TABLE orders (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        order_id INTEGER UNIQUE,
        customer_id INTEGER,
        total_amount REAL,
        status TEXT DEFAULT 'pending',
        order_date TEXT,
        delivery_date TEXT,
        notes TEXT,
        created_at TEXT,
        updated_at TEXT,
        FOREIGN KEY (customer_id) REFERENCES customers (id)
      )
    ''');

    // Tabla de detalles de órdenes
    await db.execute('''
      CREATE TABLE order_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        order_id INTEGER,
        product_id INTEGER,
        quantity INTEGER,
        unit_price REAL,
        total_price REAL,
        created_at TEXT,
        FOREIGN KEY (order_id) REFERENCES orders (id),
        FOREIGN KEY (product_id) REFERENCES products (id)
      )
    ''');

    // Tabla de ventas
    await db.execute('''
      CREATE TABLE sales (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sale_id INTEGER UNIQUE,
        customer_id INTEGER,
        total_amount REAL,
        sale_date TEXT,
        payment_method TEXT,
        status TEXT DEFAULT 'completed',
        created_at TEXT,
        updated_at TEXT,
        FOREIGN KEY (customer_id) REFERENCES customers (id)
      )
    ''');

    // Tabla de detalles de ventas
    await db.execute('''
      CREATE TABLE sale_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sale_id INTEGER,
        product_id INTEGER,
        quantity INTEGER,
        unit_price REAL,
        total_price REAL,
        created_at TEXT,
        FOREIGN KEY (sale_id) REFERENCES sales (id),
        FOREIGN KEY (product_id) REFERENCES products (id)
      )
    ''');

    // Tabla de configuración
    await db.execute('''
      CREATE TABLE settings (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        key TEXT UNIQUE NOT NULL,
        value TEXT,
        created_at TEXT,
        updated_at TEXT
      )
    ''');

    // Tabla de sincronización
    await db.execute('''
      CREATE TABLE sync_log (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        table_name TEXT NOT NULL,
        record_id INTEGER,
        action TEXT NOT NULL,
        sync_status TEXT DEFAULT 'pending',
        created_at TEXT,
        synced_at TEXT
      )
    ''');

    // Tabla para almacenar LoginDataModel
    await db.execute('''
      CREATE TABLE login_data (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER UNIQUE,
        user_name TEXT,
        user_email TEXT,
        user_token TEXT,
        user_language_id INTEGER,
        user_email_verified_at TEXT,
        user_created_at TEXT,
        user_updated_at TEXT,
        app_access_admin INTEGER,
        app_access_company INTEGER,
        app_access_marketplace INTEGER,
        app_access_warehouse INTEGER,
        app_access_salesman INTEGER,
        company_id INTEGER,
        company_name TEXT,
        company_logo TEXT,
        user_image TEXT,
        company_roles_type TEXT,
        company_roles_abilities TEXT,
        login_timestamp TEXT,
        created_at TEXT,
        updated_at TEXT
      )
    ''');
  }

  /// Actualiza la base de datos
  static Future<void> _onUpgrade(
      Database db, int oldVersion, int newVersion) async {
    // Aquí se pueden agregar migraciones futuras
    if (oldVersion < 2) {
      // Ejemplo de migración para futuras versiones
      // await db.execute('ALTER TABLE products ADD COLUMN new_field TEXT');
    }
  }

  /// Crea una nueva base de datos para un usuario específico
  static Future<Database> createUserDatabase(int userId) async {
    final path = await _dbPath(userId);

    return await openDatabase(
      path,
      version: _databaseVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  /// Obtiene la base de datos del usuario actual
  static Future<Database> getUserDatabase(int userId) async {
    final path = await _dbPath(userId);

    if (kIsWeb || await fileExists(path)) {
      return await openDatabase(path);
    }
    return await createUserDatabase(userId);
  }

  /// Cierra la base de datos actual
  static Future<void> closeDatabase() async {
    if (_database != null) {
      await _database!.close();
      _database = null;
    }
  }

  /// Elimina la base de datos del usuario
  static Future<void> deleteUserDatabase(int userId) async {
    final path = await _dbPath(userId);
    await deleteFileIfExists(path);
    await deleteFileIfExists('$path-wal');
    await deleteFileIfExists('$path-shm');
  }

  /// Borra todas las BD por usuario (`fullvendorData_<id>.db`) en docs + db path.
  static Future<void> deleteAllUserDatabases() async {
    await closeDatabase();
    if (kIsWeb) return;
    Future<void> wipe(String dirPath) async {
      final names = await listFilesInDirectory(dirPath);
      for (final name in names) {
        final lower = name.toLowerCase();
        if (!lower.startsWith('fullvendordata')) continue;
        if (!(lower.endsWith('.db') ||
            lower.endsWith('.db-wal') ||
            lower.endsWith('.db-shm') ||
            lower.endsWith('.db-journal'))) {
          continue;
        }
        await deleteFileIfExists(join(dirPath, name));
      }
    }

    try {
      await wipe(await appDocumentsPath());
    } catch (e) {
      print('⚠️ UserDatabase wipe documents: $e');
    }
    try {
      await wipe(await getDatabasesPath());
    } catch (e) {
      print('⚠️ UserDatabase wipe databasesPath: $e');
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

  /// Ejecuta una consulta personalizada
  static Future<List<Map<String, dynamic>>> rawQuery(String sql,
      [List<dynamic>? arguments]) async {
    final db = await database;
    return await db.rawQuery(sql, arguments);
  }

  /// Ejecuta una operación de escritura
  static Future<int> rawInsert(String sql, [List<dynamic>? arguments]) async {
    final db = await database;
    return await db.rawInsert(sql, arguments);
  }

  /// Ejecuta una operación de actualización
  static Future<int> rawUpdate(String sql, [List<dynamic>? arguments]) async {
    final db = await database;
    return await db.rawUpdate(sql, arguments);
  }

  /// Ejecuta una operación de eliminación
  static Future<int> rawDelete(String sql, [List<dynamic>? arguments]) async {
    final db = await database;
    return await db.rawDelete(sql, arguments);
  }
}
