import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../application/globalVariables.dart';
import '../db/shared_pref.dart';
import '../Models/Categories.dart';
import '../Models/Products.dart';
import '../Models/Customers.dart';
import '../Models/CustomerGroup_Model.dart';
import '../Models/TermsOfSale_Model.dart';
import '../Models/Seller_Model.dart';
import '../utils/app_documents.dart';

/// Clase para manejar la base de datos de sincronización
class SyncDatabase {
  static Database? _database;
  static const String _databaseName = 'fullvendorData';
  static const int _databaseVersion =
      11; // v11: purchase_history acumulativa (unique order+product)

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
    final prefs = fullvendorsalesmanSharedPref.instance;
    // Siempre aislar BD por userId (prefs + profile) para no cruzar datos.
    final userId = globals.profile?.id ?? prefs.userId ?? 0;
    print('👤 Usuario ID: $userId');

    if (userId == 0) {
      print(
          '⚠️ Advertencia: Usuario ID no disponible, intentando obtener desde SharedPreferences...');
      try {
        final loginData = prefs.logindatamodel;
        if (loginData.isNotEmpty) {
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

    // Obtener el directorio de documentos (móvil/desktop). Web: memoria.
    String path;
    if (kIsWeb) {
      path = 'fullvendor_web_$userId.db';
      print('📁 BD web (navegador): $path');
    } else {
      final docs = await appDocumentsPath();
      print('📁 Directorio de documentos: $docs');
      path = join(docs, '${_databaseName}_$userId.db');
    }

    final db = await openDatabase(
      path,
      version: _databaseVersion,
      onConfigure: (db) async {
        // WAL / busy_timeout no aplican bien en sqlite.wasm (web).
        if (kIsWeb) return;
        // En Android sqflite, PRAGMA con resultado = rawQuery (nunca execute).
        try {
          await db.rawQuery('PRAGMA journal_mode=WAL');
        } catch (e) {
          print('⚠️ PRAGMA journal_mode=WAL: $e');
        }
        try {
          await db.rawQuery('PRAGMA busy_timeout=8000');
        } catch (e) {
          print('⚠️ PRAGMA busy_timeout: $e');
        }
      },
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
      onOpen: (opened) async {
        // iOS: asegurar tablas auxiliares aunque la migración haya fallado a medias.
        try {
          await ensureCoreTablesOn(opened);
        } catch (e) {
          print('⚠️ ensureCoreTablesOn(onOpen): $e');
        }
      },
    );
    return db;
  }

  /// Tablas/columnas críticas (cart, órdenes, sync_log, etc.) con IF NOT EXISTS.
  static Future<void> ensureCoreTablesOn(Database db) async {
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
    await db.execute('''
      CREATE TABLE IF NOT EXISTS cart_session (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        customer_json TEXT,
        group_json TEXT,
        order_notes TEXT,
        updated_at TEXT
      )
    ''');
    try {
      await db.execute('ALTER TABLE cart_session ADD COLUMN order_notes TEXT');
    } catch (_) {}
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
    await _ensureImagenesTableOn(db);
    await _createCompanyOrdersTable(db);
    await _createRequestedTable(db);
    await _createStatusOrderTable(db);
    await _createCustomerPurchaseHistoryTable(db);
    await ensureSyncLogSchema(db);
    await ensureCategoriesSortOrderColumnOn(db);
    await ensureProductsStatusColumnOn(db);
    await ensureSellersTableOn(db);
    await ensureCustomerGroupsTableOn(db);
    await ensureTermsOfSaleTableOn(db);
  }

  static Future<bool> _tableExists(Database db, String name) async {
    final exists = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name=?",
      [name],
    );
    return exists.isNotEmpty;
  }

  /// Crea `sellers` si falta (BD antiguas / upgrade sin migración).
  static Future<void> ensureSellersTableOn(Database db) async {
    try {
      if (await _tableExists(db, 'sellers')) return;

      print('📋 Creando tabla sellers (faltaba en BD existente)...');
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
      final sellerTableSql = _generateTableFromModel(
        'sellers',
        sellerModel.toJson(),
        'id',
        [],
      );
      await db.execute(sellerTableSql);
      print('✅ Tabla sellers creada');
    } catch (e) {
      print('⚠️ ensureSellersTableOn: $e');
    }
  }

  /// Crea `customer_groups` si falta.
  static Future<void> ensureCustomerGroupsTableOn(Database db) async {
    try {
      if (await _tableExists(db, 'customer_groups')) return;

      print('📋 Creando tabla customer_groups (faltaba en BD existente)...');
      final model = CustomerGroup(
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
      final json = model.toJson();
      json['default_group'] = json['default'];
      json.remove('default');
      await db.execute(
        _generateTableFromModel('customer_groups', json, 'group_id', []),
      );
      print('✅ Tabla customer_groups creada');
    } catch (e) {
      print('⚠️ ensureCustomerGroupsTableOn: $e');
    }
  }

  /// Crea `terms_of_sale` si falta.
  static Future<void> ensureTermsOfSaleTableOn(Database db) async {
    try {
      if (await _tableExists(db, 'terms_of_sale')) return;

      print('📋 Creando tabla terms_of_sale (faltaba en BD existente)...');
      final model = TermsOfSale(
        termId: 0,
        languageId: 0,
        companyId: 0,
        userId: 0,
        name: '',
        termStatus: '',
        defaultTerm: '',
        deletedAt: null,
      );
      final json = model.toJson();
      json['default_term'] = json['default'];
      json.remove('default');
      await db.execute(
        _generateTableFromModel('terms_of_sale', json, 'term_id', []),
      );
      print('✅ Tabla terms_of_sale creada');
    } catch (e) {
      print('⚠️ ensureTermsOfSaleTableOn: $e');
    }
  }

  /// Columnas de una tabla sin `image_blob` (evitar OOM en queries masivas).
  static Future<List<String>> columnsExcludingBlob(
    Database db,
    String table, {
    List<String>? fallback,
  }) async {
    try {
      final info = await db.rawQuery('PRAGMA table_info($table)');
      final cols = info
          .map((r) => r['name']?.toString() ?? '')
          .where((n) => n.isNotEmpty && n != 'image_blob')
          .toList();
      if (cols.isNotEmpty) return cols;
    } catch (_) {}
    return fallback ?? const [];
  }

  /// Columnas de `products` sin `image_blob`.
  static Future<List<String>> productColumnsExcludingBlob(Database db) {
    return columnsExcludingBlob(
      db,
      'products',
      fallback: const [
        'pro_id',
        'product_id',
        'sku',
        'name',
        'sale_price',
        'purchase_price',
        'stock',
        'unit_type',
        'minimum_stock',
        'barcode',
        'cat_id',
        'cats_id',
        'status',
        'imgURL',
        'Img',
        'simgURL',
        'img',
        'descriptions',
      ],
    );
  }

  /// Reintenta si SQLite está locked/busy (p.ej. sync imágenes en background).
  static Future<T> withBusyRetry<T>(
    Future<T> Function() run, {
    int retries = 5,
  }) async {
    Object? last;
    for (var attempt = 0; attempt < retries; attempt++) {
      try {
        return await run();
      } catch (e) {
        last = e;
        final msg = e.toString().toLowerCase();
        final busy = msg.contains('locked') ||
            msg.contains('busy') ||
            msg.contains('database is locked');
        if (!busy || attempt == retries - 1) rethrow;
        final waitMs = 60 * (attempt + 1) * (attempt + 1);
        print('⏳ SQLite busy — reintento ${attempt + 1}/$retries (${waitMs}ms)');
        await Future<void>.delayed(Duration(milliseconds: waitMs));
      }
    }
    // ignore: only_throw_errors
    throw last!;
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

    // IF NOT EXISTS: en iOS una creación parcial no debe tumbar el open.
    return 'CREATE TABLE IF NOT EXISTS $tableName (${columns.join(', ')})';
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
    categoryJson['sort_order'] = 0;
    final categoryTableSql = _generateTableFromModel(
      'categories',
      categoryJson,
      'cat_id',
      ['imageurl', 'image_blob', 'sort_order'],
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

    // Tabla de tracking de login
    print('📋 Creando tabla login_tracking...');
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

    await db.execute('''
      CREATE TABLE IF NOT EXISTS cart_session (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        customer_json TEXT,
        group_json TEXT,
        order_notes TEXT,
        updated_at TEXT
      )
    ''');

    await _createCompanyOrdersTable(db);
    await _createRequestedTable(db);
    await _createStatusOrderTable(db);
    await _createCustomerPurchaseHistoryTable(db);

    print('🎉 Todas las tablas creadas exitosamente desde modelos');
  }

  /// Historial de compras del cliente (acumulativo; no se limpia al sync).
  static Future<void> _createCustomerPurchaseHistoryTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS customer_purchase_history (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        customer_id INTEGER NOT NULL,
        product_id INTEGER NOT NULL,
        order_id INTEGER NOT NULL,
        order_number TEXT,
        qty REAL NOT NULL DEFAULT 0,
        unit_price REAL NOT NULL DEFAULT 0,
        order_date TEXT,
        sku TEXT,
        product_name TEXT,
        synced_at TEXT
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_cph_customer ON customer_purchase_history(customer_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_cph_customer_product '
      'ON customer_purchase_history(customer_id, product_id)',
    );
    await _ensureCustomerPurchaseHistoryUnique(db);
  }

  /// Unique para upsert sin borrar historial previo.
  static Future<void> _ensureCustomerPurchaseHistoryUnique(Database db) async {
    try {
      // Quitar duplicados previos (queda la fila con id mayor).
      await db.execute('''
        DELETE FROM customer_purchase_history
        WHERE id NOT IN (
          SELECT MAX(id) FROM customer_purchase_history
          GROUP BY customer_id, order_id, product_id
        )
      ''');
      await db.execute(
        'CREATE UNIQUE INDEX IF NOT EXISTS idx_cph_unique '
        'ON customer_purchase_history(customer_id, order_id, product_id)',
      );
    } catch (e) {
      print('⚠️ ensureCustomerPurchaseHistoryUnique: $e');
    }
  }

  static Future<void> ensureCustomerPurchaseHistoryTable() async {
    final db = await database;
    await _createCustomerPurchaseHistoryTable(db);
  }

  /// Catálogo local de estados de orden (pending / completed por cod_status).
  static Future<void> _createStatusOrderTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS status_order (
        cod_status INTEGER PRIMARY KEY,
        bucket TEXT NOT NULL,
        name_es TEXT,
        name_en TEXT,
        color TEXT,
        sort_order INTEGER DEFAULT 0
      )
    ''');
  }

  static Future<void> ensureStatusOrderTable() async {
    final db = await database;
    await _createStatusOrderTable(db);
  }

  static const String _syncLogCreateSql = '''
      CREATE TABLE IF NOT EXISTS sync_log (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sync_type TEXT NOT NULL DEFAULT '',
        sync_status TEXT NOT NULL DEFAULT '',
        records_processed INTEGER DEFAULT 0,
        records_success INTEGER DEFAULT 0,
        records_failed INTEGER DEFAULT 0,
        sync_started_at TEXT,
        sync_completed_at TEXT,
        error_message TEXT,
        created_at TEXT
      )
    ''';

  /// Asegura esquema de `sync_log`. Si es el legado (`table_name` NOT NULL),
  /// recrea la tabla (solo es log; no afecta catálogo).
  static Future<void> ensureSyncLogSchema([Database? database]) async {
    final db = database ?? await SyncDatabase.database;
    final cols = await db.rawQuery('PRAGMA table_info(sync_log)');
    final names = cols.map((c) => '${c['name']}').toSet();

    final isLegacy = names.contains('table_name') ||
        (names.isNotEmpty && !names.contains('records_processed')) ||
        (names.isNotEmpty && !names.contains('sync_type'));

    if (cols.isEmpty) {
      await db.execute(_syncLogCreateSql.replaceFirst(
        'CREATE TABLE sync_log',
        'CREATE TABLE IF NOT EXISTS sync_log',
      ));
      print('✅ sync_log creada');
      return;
    }

    if (isLegacy) {
      print(
          '🔄 sync_log esquema legado detectado (table_name/sin records_*) — recreando...');
      await db.execute('DROP TABLE IF EXISTS sync_log');
      await db.execute(_syncLogCreateSql);
      print('✅ sync_log recreada con esquema actual');
      return;
    }

    const needed = <String, String>{
      'sync_type': "TEXT NOT NULL DEFAULT ''",
      'sync_status': "TEXT NOT NULL DEFAULT ''",
      'records_processed': 'INTEGER DEFAULT 0',
      'records_success': 'INTEGER DEFAULT 0',
      'records_failed': 'INTEGER DEFAULT 0',
      'sync_started_at': 'TEXT',
      'sync_completed_at': 'TEXT',
      'error_message': 'TEXT',
      'created_at': 'TEXT',
    };

    for (final entry in needed.entries) {
      if (!names.contains(entry.key)) {
        print('🔄 sync_log: agregando columna ${entry.key}...');
        await db.execute(
          'ALTER TABLE sync_log ADD COLUMN ${entry.key} ${entry.value}',
        );
      }
    }
  }

  /// Tabla para cache local de orderListCompany (payload JSON completo).
  static Future<void> _createCompanyOrdersTable(Database db) async {
    print('📋 Creando tabla company_orders...');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS company_orders (
        order_id INTEGER PRIMARY KEY,
        order_number TEXT,
        customer_id INTEGER,
        seller_id INTEGER,
        total REAL,
        status_id INTEGER,
        created TEXT,
        updated TEXT,
        json TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_company_orders_created ON company_orders(created DESC)',
    );
    print('✅ Tabla company_orders creada');
  }

  /// Cantidades solicitadas por producto/cliente (POST app-salesman/requested).
  static Future<void> _createRequestedTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS requested (
        company_id INTEGER NOT NULL,
        customer_id INTEGER NOT NULL,
        product_id INTEGER NOT NULL,
        sku TEXT,
        qty REAL NOT NULL DEFAULT 0,
        synced_at TEXT,
        PRIMARY KEY (company_id, customer_id, product_id)
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_requested_product ON requested(product_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_requested_customer ON requested(customer_id)',
    );
  }

  /// Asegura que exista la tabla company_orders (para DBs ya creadas).
  /// [backfillSellerIds]: false en sync/login (el backfill completo atrasa la UI).
  static Future<void> ensureCompanyOrdersTable({
    bool backfillSellerIds = false,
  }) async {
    final db = await database;
    await _createCompanyOrdersTable(db);
    try {
      final info = await db.rawQuery('PRAGMA table_info(company_orders)');
      final cols = info.map((e) => '${e['name']}').toSet();
      if (!cols.contains('seller_id')) {
        await db.execute(
          'ALTER TABLE company_orders ADD COLUMN seller_id INTEGER',
        );
      }
    } catch (e) {
      print('⚠️ No se pudo migrar seller_id en company_orders: $e');
    }
    if (backfillSellerIds) {
      // Solo bajo demanda; nunca en el paso "Verifying data integrity".
      await backfillCompanyOrdersSellerIds(maxRows: 500);
    }
  }

  /// Extrae seller_id de un recorte alrededor de la clave (no carga el JSON entero).
  static Future<void> backfillCompanyOrdersSellerIds({
    int maxRows = 100000,
  }) async {
    try {
      final db = await database;
      var filled = 0;
      while (filled < maxRows) {
        final batchSize = (maxRows - filled).clamp(1, 25);
        // instr+substr: encuentra seller_id aunque no esté al inicio del JSON.
        // También repara filas mal marcadas como -1 por un backfill anterior incompleto.
        final rows = await db.rawQuery(
          '''
          SELECT order_id,
            CASE
              WHEN instr(json, '"seller_id"') > 0
              THEN substr(json, instr(json, '"seller_id"'), 48)
              ELSE ''
            END AS seller_snip
          FROM company_orders
          WHERE seller_id IS NULL
             OR (seller_id = -1 AND instr(json, '"seller_id"') > 0)
          LIMIT ?
          ''',
          [batchSize],
        );
        if (rows.isEmpty) break;
        final batch = db.batch();
        for (final row in rows) {
          final id = row['order_id'];
          final raw = row['seller_snip']?.toString() ?? '';
          int? sid;
          final match = RegExp(r'"seller_id"\s*:\s*(-?\d+)').firstMatch(raw);
          if (match != null) {
            sid = int.tryParse(match.group(1)!);
          }
          batch.update(
            'company_orders',
            {'seller_id': sid ?? -1},
            where: 'order_id = ?',
            whereArgs: [id],
          );
          filled++;
        }
        await batch.commit(noResult: true);
      }
      if (filled > 0) {
        print('✅ company_orders: seller_id rellenado/reparado en $filled filas');
      }
    } catch (e) {
      print('⚠️ backfillCompanyOrdersSellerIds: $e');
    }
  }

  static bool _requestedTableReady = false;

  /// Asegura que exista la tabla requested (creación silenciosa, 1 vez).
  static Future<void> ensureRequestedTable() async {
    if (_requestedTableReady) return;
    final db = await database;
    await _createRequestedTable(db);
    _requestedTableReady = true;
  }

  /// Columna sort_order = orden del catálogo FullVendor (API).
  static Future<void> ensureCategoriesSortOrderColumn() async {
    try {
      final db = await database;
      final columns = await db.rawQuery('PRAGMA table_info(categories)');
      final hasSortOrder =
          columns.any((col) => col['name'] == 'sort_order');
      if (!hasSortOrder) {
        print('📝 Agregando columna sort_order a categories...');
        await db.execute(
          'ALTER TABLE categories ADD COLUMN sort_order INTEGER',
        );
        print('✅ Columna sort_order agregada');
      }
    } catch (e) {
      print('⚠️ Error asegurando sort_order en categories: $e');
    }
  }

  /// BDs antiguas tienen `name TEXT NOT NULL` (esquema UserDatabase) mezclado
  /// con `category_name` del sync. INSERT OR REPLACE sin `name` falla con
  /// "NOT NULL constraint failed: categories.name".
  static Future<void> ensureCategoriesCompatibleSchema() async {
    try {
      final db = await database;
      final columns = await db.rawQuery('PRAGMA table_info(categories)');
      if (columns.isEmpty) return;

      final byName = <String, Map<String, dynamic>>{
        for (final c in columns) (c['name'] as String): c,
      };

      final legacyName = byName['name'];
      final legacyNameNotNull =
          legacyName != null && (legacyName['notnull'] as int? ?? 0) == 1;
      final hasCategoryName = byName.containsKey('category_name');
      final hasCatId = byName.containsKey('cat_id');

      // Caso sano: esquema sync moderno (sin name NOT NULL legacy).
      if (hasCatId && hasCategoryName && !legacyNameNotNull) {
        await ensureCategoriesSortOrderColumn();
        return;
      }

      print(
          '🔧 Migrando categories (legacy name NOT NULL / esquema incompleto)...');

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
        sortOrder: 0,
      );
      final categoryJson = categoryModel.toJson();
      categoryJson['imageurl'] = '';
      categoryJson['sort_order'] = 0;
      final createSql = _generateTableFromModel(
        'categories_mig',
        categoryJson,
        'cat_id',
        ['imageurl', 'image_blob', 'sort_order'],
      );

      await db.execute('DROP TABLE IF EXISTS categories_mig');
      await db.execute(createSql);

      String textOrEmpty(String col) => byName.containsKey(col)
          ? "COALESCE(CAST($col AS TEXT), '')"
          : "''";
      String intOrZero(String col) =>
          byName.containsKey(col) ? "COALESCE($col, 0)" : '0';

      final nameExpr = byName.containsKey('category_name') &&
              byName.containsKey('name')
          ? "COALESCE(NULLIF(TRIM(CAST(category_name AS TEXT)), ''), NULLIF(TRIM(CAST(name AS TEXT)), ''), '')"
          : byName.containsKey('category_name')
              ? "COALESCE(NULLIF(TRIM(CAST(category_name AS TEXT)), ''), '')"
              : byName.containsKey('name')
                  ? "COALESCE(NULLIF(TRIM(CAST(name AS TEXT)), ''), '')"
                  : "''";

      final catIdExpr = byName.containsKey('cat_id')
          ? 'cat_id'
          : byName.containsKey('id')
              ? 'id'
              : 'rowid';

      final imageurlExpr = byName.containsKey('imageurl')
          ? "COALESCE(imageurl, ${byName.containsKey('images') ? 'images' : "''"}, '')"
          : byName.containsKey('images')
              ? "COALESCE(images, '')"
              : "''";

      await db.execute('''
        INSERT OR REPLACE INTO categories_mig (
          cat_id, category_id, language_id, company_id, category_name,
          images, imageurl, category_status, category_created_at, id_kor,
          category_default, updated_at, deleted_at, sort_order, image_blob
        )
        SELECT
          $catIdExpr,
          ${textOrEmpty('category_id')},
          ${textOrEmpty('language_id')},
          ${intOrZero('company_id')},
          $nameExpr,
          ${textOrEmpty('images')},
          $imageurlExpr,
          ${textOrEmpty('category_status')},
          ${textOrEmpty('category_created_at')},
          ${textOrEmpty('id_kor')},
          ${textOrEmpty('category_default')},
          ${textOrEmpty('updated_at')},
          ${textOrEmpty('deleted_at')},
          ${intOrZero('sort_order')},
          NULL
        FROM categories
      ''');

      await db.execute('DROP TABLE categories');
      await db.execute('ALTER TABLE categories_mig RENAME TO categories');
      print('✅ categories migrada a esquema sync (sin name NOT NULL)');
    } catch (e) {
      print('⚠️ ensureCategoriesCompatibleSchema: $e');
      // Fallback: al menos sort_order.
      await ensureCategoriesSortOrderColumn();
    }
  }

  /// Columna status en products (BDs antiguas no la tenían).
  static Future<void> ensureProductsStatusColumn() async {
    try {
      final db = await database;
      final columns = await db.rawQuery('PRAGMA table_info(products)');
      final hasStatus = columns.any((col) => col['name'] == 'status');
      if (!hasStatus) {
        print('📝 Agregando columna status a products...');
        await db.execute(
          'ALTER TABLE products ADD COLUMN status INTEGER DEFAULT 1',
        );
        print('✅ Columna status agregada a products');
      }
    } catch (e) {
      print('⚠️ Error asegurando status en products: $e');
    }
  }

  /// Tabla local de imágenes (BLOBs). BDs antiguas / primer arranque pueden no tenerla.
  static Future<void> ensureImagenesTable() async {
    try {
      final db = await database;
      await db.execute('''
        CREATE TABLE IF NOT EXISTS imagenes (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          tipo INTEGER NOT NULL,
          idobj INTEGER NOT NULL,
          imagen BLOB,
          UNIQUE(tipo, idobj)
        )
      ''');
    } catch (e) {
      print('⚠️ Error asegurando tabla imagenes: $e');
    }
  }

  /// true si la tabla requested existe en sqlite_master.
  static Future<bool> requestedTableExists() async {
    try {
      final db = await database;
      final rows = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name=?",
        ['requested'],
      );
      return rows.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Actualiza la base de datos (migraciones aditivas; NO borra catálogo).
  static Future<void> _onUpgrade(
      Database db, int oldVersion, int newVersion) async {
    print(
        '🔄 Actualizando base de datos de versión $oldVersion a $newVersion...');

    try {
      if (oldVersion < 4) {
        await _ensureImagenesTableOn(db);
      }
      if (oldVersion < 5) {
        await _createCompanyOrdersTable(db);
      }
      if (oldVersion < 6) {
        await _createRequestedTable(db);
      }
      if (oldVersion < 8) {
        await ensureSyncLogSchema(db);
      }
      if (oldVersion < 9) {
        await _createStatusOrderTable(db);
      }
      if (oldVersion < 10) {
        await _createCustomerPurchaseHistoryTable(db);
      }
      if (oldVersion < 11) {
        await _ensureCustomerPurchaseHistoryUnique(db);
      }

      await ensureSyncLogSchema(db);
      await ensureCategoriesSortOrderColumnOn(db);
      await ensureProductsStatusColumnOn(db);
      await ensureSellersTableOn(db);
      await ensureCustomerGroupsTableOn(db);
      await ensureTermsOfSaleTableOn(db);

      print('✅ Migración aditiva completada (catálogo conservado)');
    } catch (e) {
      print('⚠️ Error en migración: $e');
    }
  }

  static Future<void> _ensureImagenesTableOn(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS imagenes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        tipo INTEGER NOT NULL,
        idobj INTEGER NOT NULL,
        imagen BLOB,
        UNIQUE(tipo, idobj)
      )
    ''');
  }

  static Future<void> ensureCategoriesSortOrderColumnOn(Database db) async {
    try {
      final columns = await db.rawQuery('PRAGMA table_info(categories)');
      if (columns.isEmpty) return;
      final names = columns.map((c) => '${c['name']}').toSet();
      if (!names.contains('imageurl')) {
        await db.execute('ALTER TABLE categories ADD COLUMN imageurl TEXT');
      }
      if (!names.contains('sort_order')) {
        await db
            .execute('ALTER TABLE categories ADD COLUMN sort_order INTEGER');
      }
    } catch (e) {
      print('⚠️ ensureCategoriesSortOrderColumnOn: $e');
    }
  }

  static Future<void> ensureProductsStatusColumnOn(Database db) async {
    try {
      final columns = await db.rawQuery('PRAGMA table_info(products)');
      if (columns.isEmpty) return;
      final hasStatus = columns.any((col) => col['name'] == 'status');
      if (!hasStatus) {
        await db.execute(
          'ALTER TABLE products ADD COLUMN status INTEGER DEFAULT 1',
        );
      }
    } catch (e) {
      print('⚠️ ensureProductsStatusColumnOn: $e');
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
        categoryJson['sort_order'] = 0;
        final expectedColumns = _getExpectedColumns(
            categoryJson, 'cat_id', ['imageurl', 'image_blob', 'sort_order']);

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

      // Obtener las columnas actuales de la tabla.
      // PRAGMA table_info no lanza error si la tabla no existe: devuelve [].
      List<Map<String, dynamic>> actualColumns;
      try {
        actualColumns = await db.rawQuery('PRAGMA table_info($tableName)');
      } catch (e) {
        print('🔄 Tabla $tableName no existe, creándola desde el modelo...');
        await _recreateTableFromModel(
            db, tableName, modelInstance, primaryKey, additionalColumns);
        return;
      }

      if (actualColumns.isEmpty) {
        print('🔄 Tabla $tableName no existe, creándola desde el modelo...');
        await _recreateTableFromModel(
            db, tableName, modelInstance, primaryKey, additionalColumns);
        return;
      }

      final actualColumnNames =
          actualColumns.map((col) => col['name'] as String).toSet();

      // Solo agregar columnas faltantes — NUNCA DROP (borra el catálogo).
      final missing = expectedColumns.difference(actualColumnNames);
      if (missing.isNotEmpty) {
        print(
            '⚠️ Tabla $tableName columnas nuevas desde API: ${missing.toList()..sort()}');
        for (final col in missing) {
          try {
            await db.execute('ALTER TABLE $tableName ADD COLUMN $col TEXT');
            print('✅ $tableName: agregada columna $col');
          } catch (e) {
            print('⚠️ No se pudo agregar $col a $tableName: $e');
          }
        }
      } else {
        print('✅ Tabla $tableName tiene la estructura correcta');
      }
    } catch (e) {
      print('❌ Error verificando tabla $tableName: $e');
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
      } else if (modelInstance is Seller_Model) {
        modelJson = modelInstance.toJson();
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
      'sellers',
      'customer_groups',
      'terms_of_sale',
      'imagenes',
      'sync_log',
      'login_tracking',
      'company_orders',
      'requested',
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
        // Estas tablas se crean desde modelos en _onCreate
        // Si alguna no existe, recrear todas las tablas desde modelos
        print('🔄 Recreando tablas desde modelos...');
        await _onCreate(db, _databaseVersion);
        break;

      case 'sellers':
        await ensureSellersTableOn(db);
        break;

      case 'customer_groups':
        await ensureCustomerGroupsTableOn(db);
        break;

      case 'terms_of_sale':
        await ensureTermsOfSaleTableOn(db);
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

      case 'company_orders':
        await _createCompanyOrdersTable(db);
        break;

      case 'requested':
        await _createRequestedTable(db);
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

  /// ¿Archivo de BD de usuario/sync que debe borrarse en logout?
  static bool _isWipeableUserDbName(String name) {
    final lower = name.toLowerCase();
    final isDb = lower.endsWith('.db') ||
        lower.endsWith('.db-wal') ||
        lower.endsWith('.db-shm') ||
        lower.endsWith('.db-journal');
    if (!isDb) return false;
    // Conservar cuentas guardadas y geo de referencia.
    if (lower.startsWith('saved_accounts')) return false;
    if (lower.startsWith('fullvendor_geo')) return false;
    if (lower.startsWith('users_logged')) return false;
    return lower.startsWith('fullvendordata') ||
        lower.startsWith('fullvendor_web') ||
        lower.startsWith('fullvendor data') ||
        lower == 'fullvendordata.db' ||
        lower.startsWith('fullvendordata.');
  }

  /// Borra TODAS las BD de usuario/sync en documents + databasesPath.
  static Future<void> deleteAllUserSyncDatabases() async {
    await closeDatabase();
    if (kIsWeb) {
      print('🧹 SyncDatabase web: se recreará vacía en el próximo login');
      return;
    }
    var deleted = 0;
    Future<void> wipeDir(String dirPath) async {
      try {
        final names = await listFilesInDirectory(dirPath);
        for (final name in names) {
          if (!_isWipeableUserDbName(name)) continue;
          await deleteFileIfExists(join(dirPath, name));
          deleted++;
        }
      } catch (e) {
        print('⚠️ wipeDir($dirPath): $e');
      }
    }

    try {
      await wipeDir(await appDocumentsPath());
    } catch (e) {
      print('⚠️ wipe documents: $e');
    }

    try {
      await wipeDir(await getDatabasesPath());
    } catch (e) {
      print('⚠️ wipe databasesPath: $e');
    }

    print('🧹 SyncDatabase: $deleted archivos de usuario borrados');
  }
}
