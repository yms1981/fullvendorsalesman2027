import 'dart:io';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import '../application/globalVariables.dart';
import '../db/shared_pref.dart';
import '../Models/Categories.dart';
import '../Models/Products.dart';
import '../Models/Customers.dart';
import '../Models/CustomerGroup_Model.dart';
import '../Models/TermsOfSale_Model.dart';
import '../Models/Seller_Model.dart';

/// Clase para manejar la base de datos de sincronización
class SyncDatabase {
  static Database? _database;
  static const String _databaseName = 'fullvendorData';
  static const int _databaseVersion =
      4; // Incrementado para agregar tabla imagenes

  /// Obtiene la instancia de la base de datos
  static Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  /// Inicializa la base de datos
  static Future<Database> _initDatabase() async {
    print('🗄️ Inicializando base de datos de sincronización...');

    final globals = GlobalVariables();
    final userId = globals.profile?.id ?? 0;
    print('👤 Usuario ID: $userId');

    if (userId == 0) {
      print(
          '⚠️ Advertencia: Usuario ID no disponible, intentando obtener desde SharedPreferences...');
      // Intentar obtener el ID desde SharedPreferences como fallback
      try {
        final sharedPref = fullvendorsalesmanSharedPref.instance;
        final loginData = sharedPref.logindatamodel;
        if (loginData != null && loginData.isNotEmpty) {
          // Si hay datos de login, continuar con userId = 0 pero con advertencia
          print('⚠️ Continuando con userId = 0 (modo offline posible)');
        } else {
          print('❌ Error: No hay datos de usuario disponibles');
          throw Exception('user_not_authenticated');
        }
      } catch (e) {
        print('❌ Error: Usuario no autenticado: $e');
        throw Exception('user_not_authenticated');
      }
    }

    // Obtener el directorio de documentos
    Directory documentsDirectory = await getApplicationDocumentsDirectory();
    print('📁 Directorio de documentos: ${documentsDirectory.path}');
    String path = join(documentsDirectory.path, '${_databaseName}_$userId.db');

    return await openDatabase(
      path,
      version: _databaseVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  /// Genera el CREATE TABLE statement desde un modelo usando toJson()
  static String _generateTableFromModel(
    String tableName,
    Map<String, dynamic> modelJson,
    String primaryKey,
    List<String> additionalColumns,
  ) {
    final columns = <String>[];

    // Agregar primary key primero
    columns.add('$primaryKey INTEGER PRIMARY KEY');

    // Agregar columnas del modelo
    for (final entry in modelJson.entries) {
      final key = entry.key;
      final value = entry.value;

      // Saltar primary key ya que ya está agregada
      if (key == primaryKey) continue;

      String columnType = 'TEXT';
      if (value is int) {
        columnType = 'INTEGER';
      } else if (value is double || value is num) {
        columnType = 'REAL';
      } else if (value is bool) {
        columnType = 'INTEGER';
      } else if (value is DateTime) {
        columnType = 'TEXT';
      } else if (value == null) {
        // Si es null, asumir TEXT por defecto
        columnType = 'TEXT';
      }

      columns.add('$key $columnType');
    }

    // Agregar columnas adicionales (como synced_at, created_at, image_blob)
    for (final col in additionalColumns) {
      if (!columns.any((c) => c.startsWith('$col '))) {
        String colType = 'TEXT';
        if (col == 'image_blob') {
          colType = 'BLOB';
        } else if (col.endsWith('_at')) {
          colType = 'TEXT';
        }
        columns.add('$col $colType');
      }
    }

    return 'CREATE TABLE $tableName (${columns.join(', ')})';
  }

  /// Crea la base de datos con las tablas necesarias
  static Future<void> _onCreate(Database db, int version) async {
    print('🏗️ Creando tablas de la base de datos desde modelos...');

    // Tabla de categorías desde modelo
    print('📋 Creando tabla categories desde modelo...');
    final categoryModel = Categories(
      catId: 0,
      categoryId: '',
      languageId: '',
      companyId: 0,
      categoryName: '',
      images: '',
      imageurl: '',
      categoryStatus: '',
      categoryCreatedAt: DateTime.now(),
      idKor: '',
      categoryDefault: '',
      updatedAt: DateTime.now(),
      deletedAt: null,
    );
    final categoryJson = categoryModel.toJson();
    categoryJson['imageurl'] = '';
    final categoryTableSql = _generateTableFromModel(
      'categories',
      categoryJson,
      'cat_id',
      ['imageurl', 'image_blob'],
    );
    await db.execute(categoryTableSql);
    print('✅ Tabla categories creada desde modelo');

    // Tabla de productos desde modelo
    print('📋 Creando tabla products desde modelo...');
    final productModel = Products(
      proId: 0,
      productId: 0,
      languageId: 0,
      companyId: 0,
      warehouseUserId: 0,
      sku: '',
      name: '',
      salePrice: '',
      purchasePrice: 0.0,
      categoryId: '',
      barcode: '',
      barcodeImages: '',
      tags: '',
      descriptions: '',
      unitType: '',
      stock: 0.0,
      minimumStock: 0,
      notifyMinimumStock: 0,
      currencyType: '',
      fobPrice: 0.0,
      locations: '',
      createdBy: '',
      createdOn: DateTime.now(),
      modifiedOn: DateTime.now(),
      status: 0,
      img: '',
      imgURL: '',
      simgURL: '',
      idKor: '',
      catId: 0,
      catsId: '',
      sellWithInventory: '',
      imageUpdated: '',
      priceReduced: 0.0,
      semRedHasta: '',
      semAmarilloDesde: '',
      semAmarilloHasta: '',
      semVerdeDesde: '',
      semVerdeHasta: '',
      updatedAt: DateTime.now(),
      deletedAt: null,
    );
    final productJson = productModel.toJson();
    final productTableSql = _generateTableFromModel(
      'products',
      productJson,
      'pro_id',
      ['image_blob'],
    );
    await db.execute(productTableSql);
    print('✅ Tabla products creada desde modelo');

    // Tabla de clientes desde modelo
    print('📋 Creando tabla customers desde modelo...');
    final customerModel = Customers(
      customerId: 0,
      languageId: 0,
      companyId: 0,
      userId: '',
      name: '',
      businessName: '',
      taxId: '',
      termId: 0,
      groupId: 0,
      email: '',
      phone: '',
      cellPhone: '',
      notes: '',
      commercialAddress: '',
      commercialDeliveryAddress: '',
      commercialCountry: '',
      commercialState: '',
      commercialCity: '',
      commercialZone: '',
      commercialZipCode: '',
      dispatchAddress: '',
      dispatchDeliveryAddress: '',
      dispatchCountry: '',
      dispatchState: '',
      dispatchCity: '',
      dispatchZone: '',
      dispatchZipCode: '',
      dispatchShippingNotes: '',
      catalogEmails: 0,
      customerCreatedAt: DateTime.now(),
      customerStatus: 0,
      custIdKor: '',
      idKor: 0,
      assignCatalog: 0,
      discount: 0,
      modifiedAt: DateTime.now(),
      password: '',
      balance: 0,
      sales: 0,
      deletedAt: null,
    );
    final customerJson = customerModel.toJson();
    final customerTableSql = _generateTableFromModel(
      'customers',
      customerJson,
      'customer_id',
      [],
    );
    await db.execute(customerTableSql);
    print('✅ Tabla customers creada desde modelo');

    // Tabla de sellers desde modelo
    print('📋 Creando tabla sellers desde modelo...');
    final sellerModel = Seller_Model(
      id: 0,
      userId: 0,
      companyId: 0,
      phoneNumber: '',
      cellNumber: '',
      fax: '',
      created: DateTime.now(),
      updatedAt: DateTime.now(),
      status: 0,
      allCustomers: 0,
      proforma: 0,
      emailOnSalesmanOrder: 0,
      deletedAt: null,
      isDefault: false,
      userName: '',
      userEmail: '',
      userPhone: '',
      userCellphone: '',
    );
    final sellerJson = sellerModel.toJson();
    final sellerTableSql = _generateTableFromModel(
      'sellers',
      sellerJson,
      'id',
      [],
    );
    await db.execute(sellerTableSql);
    print('✅ Tabla sellers creada desde modelo');

    // Tabla de grupos de clientes desde modelo
    print('📋 Creando tabla customer_groups desde modelo...');
    final customerGroupModel = CustomerGroup(
      groupId: 0,
      languageId: 0,
      companyId: 0,
      userId: 0,
      name: '',
      percentageOnPrice: '',
      percentPriceAmount: '',
      createdAt: DateTime.now(),
      groupStatus: '',
      idKor: 0,
      defaultGroup: '',
      updatedAt: DateTime.now(),
      deletedAt: null,
    );
    final customerGroupJson = customerGroupModel.toJson();
    customerGroupJson['default_group'] = customerGroupJson['default'];
    customerGroupJson.remove('default');
    final customerGroupTableSql = _generateTableFromModel(
      'customer_groups',
      customerGroupJson,
      'group_id',
      [],
    );
    await db.execute(customerGroupTableSql);
    print('✅ Tabla customer_groups creada desde modelo');

    // Tabla de términos de venta desde modelo
    print('📋 Creando tabla terms_of_sale desde modelo...');
    final termsOfSaleModel = TermsOfSale(
      termId: 0,
      languageId: 0,
      companyId: 0,
      userId: 0,
      name: '',
      termStatus: '',
      defaultTerm: '',
      deletedAt: null,
    );
    final termsOfSaleJson = termsOfSaleModel.toJson();
    termsOfSaleJson['default_term'] = termsOfSaleJson['default'];
    termsOfSaleJson.remove('default');
    final termsOfSaleTableSql = _generateTableFromModel(
      'terms_of_sale',
      termsOfSaleJson,
      'term_id',
      [],
    );
    await db.execute(termsOfSaleTableSql);
    print('✅ Tabla terms_of_sale creada desde modelo');

    // Tablas auxiliares (no tienen modelos)
    // Tabla de log de sincronización
    print('📋 Creando tabla sync_log...');
    await db.execute('''
      CREATE TABLE sync_log (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sync_type TEXT NOT NULL,
        sync_status TEXT NOT NULL,
        records_processed INTEGER DEFAULT 0,
        records_success INTEGER DEFAULT 0,
        records_failed INTEGER DEFAULT 0,
        sync_started_at TEXT NOT NULL,
        sync_completed_at TEXT,
        error_message TEXT,
        created_at TEXT NOT NULL
      )
    ''');
    print('✅ Tabla sync_log creada');

    // Tabla de tracking de login
    print('📋 Creando tabla login_tracking...');
    await db.execute('''
      CREATE TABLE login_tracking (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL,
        login_timestamp TEXT NOT NULL,
        token TEXT,
        is_active INTEGER DEFAULT 1,
        created_at TEXT NOT NULL
      )
    ''');
    print('✅ Tabla login_tracking creada');

    // Tabla de imágenes
    print('📋 Creando tabla imagenes...');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS imagenes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        tipo INTEGER NOT NULL,
        idobj INTEGER NOT NULL,
        imagen BLOB,
        UNIQUE(tipo, idobj)
      )
    ''');
    print('✅ Tabla imagenes creada');

    // Tabla de carrito
    print('📋 Creando tabla cart...');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS cart (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        pro_id INTEGER NOT NULL,
        quantity INTEGER DEFAULT 1,
        notes TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT,
        UNIQUE(pro_id)
      )
    ''');
    print('✅ Tabla cart creada');

    print('🎉 Todas las tablas creadas exitosamente desde modelos');
  }

  /// Actualiza la base de datos
  static Future<void> _onUpgrade(
      Database db, int oldVersion, int newVersion) async {
    print(
        '🔄 Actualizando base de datos de versión $oldVersion a $newVersion...');

    // Si la versión cambió, recrear las tablas desde los modelos
    // Esto asegura que las tablas tengan el esquema correcto
    try {
      print(
          '🔄 Recreando tablas desde modelos para asegurar esquema correcto...');

      // Eliminar tablas existentes
      await db.execute('DROP TABLE IF EXISTS products');
      await db.execute('DROP TABLE IF EXISTS categories');
      await db.execute('DROP TABLE IF EXISTS customers');
      await db.execute('DROP TABLE IF EXISTS sellers');
      await db.execute('DROP TABLE IF EXISTS customer_groups');
      await db.execute('DROP TABLE IF EXISTS terms_of_sale');
      // No eliminar imagenes para preservar las imágenes descargadas

      // Si la versión es 4 o superior, asegurar que la tabla imagenes existe
      if (newVersion >= 4) {
        await db.execute('''
          CREATE TABLE IF NOT EXISTS imagenes (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            tipo INTEGER NOT NULL,
            idobj INTEGER NOT NULL,
            imagen BLOB,
            UNIQUE(tipo, idobj)
          )
        ''');
        print('✅ Tabla imagenes creada/verificada en upgrade');
      }

      print('✅ Tablas antiguas eliminadas');

      // Recrear las tablas desde los modelos
      await _onCreate(db, newVersion);

      print('✅ Tablas recreadas desde modelos');
    } catch (e) {
      print('⚠️ Error en migración: $e');
      // Si falla, intentar agregar columnas faltantes
      try {
        // Verificar y agregar columnas faltantes en sync_log
        try {
          final syncLogColumns =
              await db.rawQuery('PRAGMA table_info(sync_log)');
          final syncLogColumnNames =
              syncLogColumns.map((col) => col['name'] as String).toList();
          if (!syncLogColumnNames.contains('sync_type')) {
            print('🔄 Agregando columna sync_type a la tabla sync_log...');
            await db.execute('ALTER TABLE sync_log ADD COLUMN sync_type TEXT');
            print('✅ Columna sync_type agregada');
          }
        } catch (e) {
          print('⚠️ Error verificando sync_log: $e');
        }

        // Agregar imageurl a categories si no existe
        final categoriesColumns =
            await db.rawQuery('PRAGMA table_info(categories)');
        final hasImageurl =
            categoriesColumns.any((col) => col['name'] == 'imageurl');

        if (!hasImageurl) {
          print('📝 Agregando columna imageurl a tabla categories...');
          await db.execute('ALTER TABLE categories ADD COLUMN imageurl TEXT');
          print('✅ Columna imageurl agregada exitosamente');
        }
      } catch (e2) {
        print('⚠️ Error agregando columnas: $e2');
      }
    }
  }

  /// Verifica que las tablas tengan la misma estructura que los modelos
  /// Si no coinciden, las elimina y las recrea
  static Future<void> verifyAndRecreateTablesIfNeeded() async {
    try {
      print('🔍 Verificando estructura de tablas...');
      final db = await database;

      bool needsRecreation = false;

      // Verificar tabla categories
      try {
        final categoryModel = Categories(
          catId: 0,
          categoryId: '',
          languageId: '',
          companyId: 0,
          categoryName: '',
          images: '',
          imageurl: '',
          categoryStatus: '',
          categoryCreatedAt: DateTime.now(),
          idKor: '',
          categoryDefault: '',
          updatedAt: DateTime.now(),
          deletedAt: null,
        );
        final categoryJson = categoryModel.toJson();
        categoryJson['imageurl'] = '';
        final expectedColumns = _getExpectedColumns(
            categoryJson, 'cat_id', ['imageurl', 'image_blob']);

        final actualColumns =
            await db.rawQuery('PRAGMA table_info(categories)');
        final actualColumnNames =
            actualColumns.map((col) => col['name'] as String).toSet();

        if (!_columnsMatch(expectedColumns, actualColumnNames)) {
          print('⚠️ Tabla categories no coincide con el modelo');
          needsRecreation = true;
        }
      } catch (e) {
        print('⚠️ Error verificando tabla categories: $e');
        needsRecreation = true;
      }

      // Verificar tabla products
      try {
        final productModel = Products(
          proId: 0,
          productId: 0,
          languageId: 0,
          companyId: 0,
          warehouseUserId: 0,
          sku: '',
          name: '',
          salePrice: '',
          purchasePrice: 0.0,
          categoryId: '',
          barcode: '',
          barcodeImages: '',
          tags: '',
          descriptions: '',
          unitType: '',
          stock: 0.0,
          minimumStock: 1,
          notifyMinimumStock: 0,
          currencyType: '',
          fobPrice: 0.0,
          locations: '',
          createdBy: '',
          createdOn: DateTime.now(),
          modifiedOn: DateTime.now(),
          status: 0,
          img: '',
          imgURL: '',
          simgURL: '',
          idKor: '',
          catId: 0,
          catsId: '',
          sellWithInventory: '',
          imageUpdated: '',
          priceReduced: 0.0,
          semRedHasta: '',
          semAmarilloDesde: '',
          semAmarilloHasta: '',
          semVerdeDesde: '',
          semVerdeHasta: '',
          updatedAt: DateTime.now(),
          deletedAt: null,
        );
        final productJson = productModel.toJson();
        final expectedColumns =
            _getExpectedColumns(productJson, 'pro_id', ['image_blob']);

        final actualColumns = await db.rawQuery('PRAGMA table_info(products)');
        final actualColumnNames =
            actualColumns.map((col) => col['name'] as String).toSet();

        if (!_columnsMatch(expectedColumns, actualColumnNames)) {
          print('⚠️ Tabla products no coincide con el modelo');
          needsRecreation = true;
        }
      } catch (e) {
        print('⚠️ Error verificando tabla products: $e');
        needsRecreation = true;
      }

      // Verificar tabla customers
      try {
        final customerModel = Customers(
          customerId: 0,
          languageId: 0,
          companyId: 0,
          userId: '',
          name: '',
          businessName: '',
          taxId: '',
          termId: 0,
          groupId: 0,
          email: '',
          phone: '',
          cellPhone: '',
          notes: '',
          commercialAddress: '',
          commercialDeliveryAddress: '',
          commercialCountry: '',
          commercialState: '',
          commercialCity: '',
          commercialZone: '',
          commercialZipCode: '',
          dispatchAddress: '',
          dispatchDeliveryAddress: '',
          dispatchCountry: '',
          dispatchState: '',
          dispatchCity: '',
          dispatchZone: '',
          dispatchZipCode: '',
          dispatchShippingNotes: '',
          catalogEmails: 0,
          customerCreatedAt: DateTime.now(),
          customerStatus: 0,
          custIdKor: '',
          idKor: 0,
          assignCatalog: 0,
          discount: 0,
          modifiedAt: DateTime.now(),
          password: '',
          balance: 0,
          sales: 0,
          deletedAt: null,
        );
        final customerJson = customerModel.toJson();
        final expectedColumns =
            _getExpectedColumns(customerJson, 'customer_id', []);

        final actualColumns = await db.rawQuery('PRAGMA table_info(customers)');
        final actualColumnNames =
            actualColumns.map((col) => col['name'] as String).toSet();

        if (!_columnsMatch(expectedColumns, actualColumnNames)) {
          print('⚠️ Tabla customers no coincide con el modelo');
          needsRecreation = true;
        }
      } catch (e) {
        print('⚠️ Error verificando tabla customers: $e');
        needsRecreation = true;
      }

      // Si alguna tabla no coincide, recrear todas
      if (needsRecreation) {
        print('🔄 Recreando tablas desde modelos...');

        // Eliminar tablas existentes
        await db.execute('DROP TABLE IF EXISTS products');
        await db.execute('DROP TABLE IF EXISTS categories');
        await db.execute('DROP TABLE IF EXISTS customers');
        await db.execute('DROP TABLE IF EXISTS customer_groups');
        await db.execute('DROP TABLE IF EXISTS terms_of_sale');
        // No eliminar imagenes para preservar las imágenes descargadas

        print('✅ Tablas antiguas eliminadas');

        // Recrear las tablas desde los modelos
        await _onCreate(db, _databaseVersion);

        // Asegurar que la tabla imagenes existe
        await db.execute('''
          CREATE TABLE IF NOT EXISTS imagenes (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            tipo INTEGER NOT NULL,
            idobj INTEGER NOT NULL,
            imagen BLOB,
            UNIQUE(tipo, idobj)
          )
        ''');
        print('✅ Tabla imagenes verificada después de recrear tablas');

        print('✅ Tablas recreadas desde modelos');
      } else {
        print('✅ Todas las tablas tienen la estructura correcta');
      }
    } catch (e) {
      print('❌ Error verificando estructura de tablas: $e');
      // Si falla la verificación, intentar recrear las tablas
      try {
        final db = await database;
        await db.execute('DROP TABLE IF EXISTS products');
        await db.execute('DROP TABLE IF EXISTS categories');
        await db.execute('DROP TABLE IF EXISTS customers');
        await db.execute('DROP TABLE IF EXISTS customer_groups');
        await db.execute('DROP TABLE IF EXISTS terms_of_sale');
        // No eliminar imagenes para preservar las imágenes descargadas
        await _onCreate(db, _databaseVersion);

        // Asegurar que la tabla imagenes existe
        await db.execute('''
          CREATE TABLE IF NOT EXISTS imagenes (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            tipo INTEGER NOT NULL,
            idobj INTEGER NOT NULL,
            imagen BLOB,
            UNIQUE(tipo, idobj)
          )
        ''');
        print('✅ Tabla imagenes verificada después de recrear tablas');
        print('✅ Tablas recreadas después de error en verificación');
      } catch (e2) {
        print('❌ Error crítico recreando tablas: $e2');
        rethrow;
      }
    }
  }

  /// Obtiene las columnas esperadas desde un modelo
  /// Verifica y recrea una tabla si su estructura no coincide con el JSON recibido
  /// tableName: nombre de la tabla
  /// jsonFromApi: JSON del primer elemento recibido de la API
  /// modelInstance: instancia del modelo para recrear la tabla
  /// primaryKey: nombre de la clave primaria
  /// additionalColumns: columnas adicionales que no están en el modelo
  static Future<void> verifyAndRecreateTableIfNeeded<T>(
    String tableName,
    Map<String, dynamic>? jsonFromApi,
    T modelInstance,
    String primaryKey,
    List<String> additionalColumns,
  ) async {
    try {
      final db = await database;

      // Si no hay JSON de la API, no podemos verificar
      if (jsonFromApi == null || jsonFromApi.isEmpty) {
        print('⚠️ No hay JSON de la API para verificar tabla $tableName');
        return;
      }

      // Obtener las columnas esperadas del JSON de la API
      final expectedColumns = jsonFromApi.keys.toSet();
      expectedColumns.add(primaryKey); // Asegurar que la primary key esté
      for (final col in additionalColumns) {
        expectedColumns.add(col);
      }

      // Obtener las columnas actuales de la tabla
      List<Map<String, dynamic>> actualColumns;
      try {
        actualColumns = await db.rawQuery('PRAGMA table_info($tableName)');
      } catch (e) {
        // Si la tabla no existe, crearla
        print('🔄 Tabla $tableName no existe, creándola desde el modelo...');
        await _recreateTableFromModel(
            db, tableName, modelInstance, primaryKey, additionalColumns);
        return;
      }

      final actualColumnNames =
          actualColumns.map((col) => col['name'] as String).toSet();

      // Comparar columnas
      if (!_columnsMatch(expectedColumns, actualColumnNames)) {
        print('⚠️ Tabla $tableName no coincide con el JSON de la API');
        print('   Esperadas: ${expectedColumns.toList()..sort()}');
        print('   Actuales: ${actualColumnNames.toList()..sort()}');
        print('🔄 Recreando tabla $tableName desde el modelo...');
        await _recreateTableFromModel(
            db, tableName, modelInstance, primaryKey, additionalColumns);
        print('✅ Tabla $tableName recreada');
      } else {
        print('✅ Tabla $tableName tiene la estructura correcta');
      }
    } catch (e) {
      print('❌ Error verificando tabla $tableName: $e');
      // Si falla, intentar recrear la tabla
      try {
        final db = await database;
        await _recreateTableFromModel(
            db, tableName, modelInstance, primaryKey, additionalColumns);
      } catch (e2) {
        print('❌ Error recreando tabla $tableName: $e2');
      }
    }
  }

  /// Recrea una tabla desde el modelo
  static Future<void> _recreateTableFromModel<T>(
    Database db,
    String tableName,
    T modelInstance,
    String primaryKey,
    List<String> additionalColumns,
  ) async {
    try {
      // Eliminar tabla existente
      await db.execute('DROP TABLE IF EXISTS $tableName');

      // Crear tabla desde el modelo
      Map<String, dynamic> modelJson;
      if (modelInstance is Products) {
        modelJson = modelInstance.toJson();
      } else if (modelInstance is Categories) {
        modelJson = modelInstance.toJson();
        modelJson['imageurl'] = '';
      } else if (modelInstance is Customers) {
        modelJson = modelInstance.toJson();
      } else if (modelInstance is CustomerGroup) {
        modelJson = modelInstance.toJson();
        modelJson['default_group'] = modelJson['default'];
        modelJson.remove('default');
      } else if (modelInstance is TermsOfSale) {
        modelJson = modelInstance.toJson();
        modelJson['default_term'] = modelJson['default'];
        modelJson.remove('default');
      } else {
        // Intentar usar toJson() genérico
        modelJson = (modelInstance as dynamic).toJson();
      }

      final tableSql = _generateTableFromModel(
        tableName,
        modelJson,
        primaryKey,
        additionalColumns,
      );

      await db.execute(tableSql);
      print('✅ Tabla $tableName recreada desde el modelo');
    } catch (e) {
      print('❌ Error recreando tabla $tableName: $e');
      rethrow;
    }
  }

  static Set<String> _getExpectedColumns(
    Map<String, dynamic> modelJson,
    String primaryKey,
    List<String> additionalColumns,
  ) {
    final columns = <String>{primaryKey};

    // Agregar columnas del modelo
    for (final key in modelJson.keys) {
      if (key != primaryKey) {
        columns.add(key);
      }
    }

    // Agregar columnas adicionales
    for (final col in additionalColumns) {
      columns.add(col);
    }

    return columns;
  }

  /// Verifica si las columnas coinciden
  static bool _columnsMatch(Set<String> expected, Set<String> actual) {
    // Verificar que todas las columnas esperadas estén presentes
    for (final col in expected) {
      if (!actual.contains(col)) {
        print('❌ Columna faltante: $col');
        return false;
      }
    }

    // Verificar que no haya columnas extra no permitidas
    final extraColumns = actual.difference(expected);
    if (extraColumns.isNotEmpty) {
      // Columnas que no deberían estar en ninguna tabla
      final forbiddenColumns = {'synced_at', 'created_at', 'created_at_db'};
      final hasForbiddenColumns =
          extraColumns.any((col) => forbiddenColumns.contains(col));

      if (hasForbiddenColumns) {
        print(
            '❌ Columnas prohibidas encontradas: ${extraColumns.intersection(forbiddenColumns)}');
        return false; // Fallar si hay columnas prohibidas
      }

      print('⚠️ Columnas extra encontradas: $extraColumns');
    }

    return true;
  }

  /// Prepara la base de datos para sincronización
  static Future<void> prepareDatabase() async {
    final db =
        await database; // Asegurar que la base de datos esté inicializada

    print(
        '🔍 Verificando que todas las tablas existan antes de sincronizar...');

    // Lista de todas las tablas necesarias
    final requiredTables = [
      'categories',
      'products',
      'customers',
      'customer_groups',
      'terms_of_sale',
      'imagenes',
      'sync_log',
      'login_tracking',
    ];

    // Verificar cada tabla
    for (final tableName in requiredTables) {
      try {
        final tableExists = await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE type='table' AND name=?",
          [tableName],
        );

        if (tableExists.isEmpty) {
          print('⚠️ Tabla $tableName no existe, creándola...');
          await _createTableIfNeeded(db, tableName);
        } else {
          print('✅ Tabla $tableName existe');
        }
      } catch (e) {
        print('❌ Error verificando tabla $tableName: $e');
        // Intentar crear la tabla de todas formas
        try {
          await _createTableIfNeeded(db, tableName);
        } catch (e2) {
          print('❌ Error crítico creando tabla $tableName: $e2');
        }
      }
    }

    // Verificar y recrear tablas si es necesario antes de sincronizar
    await verifyAndRecreateTablesIfNeeded();

    print('✅ Todas las tablas verificadas y listas para sincronizar');
  }

  /// Crea una tabla específica si no existe
  static Future<void> _createTableIfNeeded(
      Database db, String tableName) async {
    switch (tableName) {
      case 'categories':
      case 'products':
      case 'customers':
      case 'customer_groups':
      case 'terms_of_sale':
        // Estas tablas se crean desde modelos en _onCreate
        // Si alguna no existe, recrear todas las tablas desde modelos
        print('🔄 Recreando tablas desde modelos...');
        await _onCreate(db, _databaseVersion);
        break;

      case 'imagenes':
        await db.execute('''
          CREATE TABLE IF NOT EXISTS imagenes (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            tipo INTEGER NOT NULL,
            idobj INTEGER NOT NULL,
            imagen BLOB,
            UNIQUE(tipo, idobj)
          )
        ''');
        print('✅ Tabla imagenes creada');
        break;

      case 'sync_log':
        await db.execute('''
          CREATE TABLE IF NOT EXISTS sync_log (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            sync_type TEXT NOT NULL,
            sync_status TEXT NOT NULL,
            records_processed INTEGER DEFAULT 0,
            records_success INTEGER DEFAULT 0,
            records_failed INTEGER DEFAULT 0,
            sync_started_at TEXT NOT NULL,
            sync_completed_at TEXT,
            error_message TEXT,
            created_at TEXT NOT NULL
          )
        ''');
        print('✅ Tabla sync_log creada');
        break;

      case 'login_tracking':
        await db.execute('''
          CREATE TABLE IF NOT EXISTS login_tracking (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            user_id INTEGER NOT NULL,
            login_timestamp TEXT NOT NULL,
            token TEXT,
            is_active INTEGER DEFAULT 1,
            created_at TEXT NOT NULL
          )
        ''');
        print('✅ Tabla login_tracking creada');
        break;

      default:
        print('⚠️ Tabla $tableName no tiene definición de creación');
    }
  }

  /// Cierra la base de datos
  static Future<void> closeDatabase() async {
    if (_database != null) {
      await _database!.close();
      _database = null;
    }
  }
}
