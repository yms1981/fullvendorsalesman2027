import 'dart:async';

import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

class DatabaseHelper {
  static final DatabaseHelper _instance = DatabaseHelper._internal();
  static Database? _database;

  factory DatabaseHelper() {
    return _instance;
  }

  DatabaseHelper._internal();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final String path = join(await getDatabasesPath(), 'minegocio.db');
    print(path);
    return await openDatabase(
      path,
      version: 1,
      onCreate: _onCreate,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    // Crear una tabla por defecto si es necesario
    await db.execute('''
      CREATE TABLE IF NOT EXISTS example_table (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT,
        value TEXT
      )
    ''');
  }

  /*Future<List<dynamic>> getParteById(int id) async {
    final db = await database;
    final List<Map<String, dynamic>> result = await db.query(
      'partes',
      where: 'id = ?',
      whereArgs: [id],
    );

    if (result.isNotEmpty) {
      return result.map((map) => ParteModel.fromMap(map)).toList();
    } else {
      return [];
    }
  }*/

  /// Verifica si la base de datos existe
  Future<bool> databaseExists() async {
    final String path = join(await getDatabasesPath(), 'minegocio.db');
    print(path);
    return await databaseFactory.databaseExists(path);
  }

  /// Elimina una tabla específica
  Future<void> deleteTable(String tableName) async {
    final db = await database;
    await db.execute('DROP TABLE IF EXISTS $tableName');
  }

  /// Crea una tabla basada en una lista dinámica
  Future<void> createTable(String tableName, List<dynamic> columns) async {
    final db = await database;

    String columnDefinitions = columns.map((column) {
      // Define las columnas dinámicamente
      if (column is Map<String, String>) {
        return '${column['name']} ${column['type']}';
      }
      throw Exception('Formato inválido para la columna');
    }).join(',');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableName (
        $columnDefinitions
      )
    ''');
  }

  /// Lee datos desde una lista y almacena en tablas dinámicas
  Future<void> readAndInsertData(String tableName, List<dynamic> data) async {
    final db = await database;

    if (data.isEmpty) return;

    // Verifica que la tabla tenga las columnas necesarias
    final columns = data.first.keys.toList();
    final columnDefinitions = columns.map((col) => '$col TEXT').join(',');

    // Crea la tabla si no existe
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableName (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        $columnDefinitions
      )
    ''');

    // Inserta los datos
    final batch = db.batch();
    for (var row in data) {
      batch.insert(tableName, row);
    }
    await batch.commit(noResult: true);
  }

  /// Obtiene datos de una tabla
  Future<List<Map<String, dynamic>>> getData(String tableName) async {
    final db = await database;
    return await db.query(tableName);
  }

  /// Cierra la conexión de la base de datos
  Future<void> closeDatabase() async {
    final db = await database;
    await db.close();
  }

  Future<void> recreateTableWithData(
      String tableName, List<dynamic> data) async {
    if (data.isEmpty) {
      throw Exception('La lista de datos está vacía.');
    }

    final db = await database;

    // Elimina la tabla si existe
    await db.execute('DROP TABLE IF EXISTS $tableName');

    // Crear la nueva tabla basada en las claves del primer elemento
    final firstRow = data.first as Map<String, dynamic>;
    final columns = firstRow.keys.map((key) {
      if (key == 'id') {
        // Define 'id' como clave primaria
        return '$key TEXT PRIMARY KEY';
      } else {
        return '$key TEXT';
      }
    }).join(', ');

    // Crear la tabla
    await db.execute('CREATE TABLE $tableName ($columns)');

    // Inserta los datos en la tabla
    final batch = db.batch();
    for (var item in data) {
      batch.insert(
        tableName,
        item as Map<String, dynamic>,
        conflictAlgorithm:
            ConflictAlgorithm.replace, // Reemplaza si el ID ya existe
      );
    }
    await batch.commit(noResult: true);
  }
}
