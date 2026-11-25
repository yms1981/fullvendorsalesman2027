import 'dart:convert';

import 'package:sqflite/sqflite.dart';

/// table for offline salesman order/credit note order
/// table name: OfflineOrderData
String offlineOrderDataTable = "OfflineOrderData";
String _offlineOrderDataTableQuery =
    "create table if not exists $offlineOrderDataTable(order_id INTEGER PRIMARY KEY AUTOINCREMENT,orderMode text,orderCreateTime integer,orderData text)";

/// table for warehouse offline order edit
/// table name: OfflineEditRecord
String offlineEditRecordTable = "OfflineEditRecord";
String _offlineEditRecordTableQuery =
    "create table if not exists $offlineEditRecordTable (id INTEGER PRIMARY KEY AUTOINCREMENT, order_id TEXT, product_id TEXT, quantity integer, pack integer)";

/// table for warehouse new added products
/// table name: OfflineAddedProducts
String offlineAddedProductsTable = "OfflineAddedProducts";
//  , pack integer, discount TEXT, discount_type TEXT
String _offlineAddedProductsTableQuery =
    "create table if not exists $offlineAddedProductsTable (id INTEGER PRIMARY KEY AUTOINCREMENT, order_id TEXT, product_id TEXT, quantity integer)";

/// table for warehouse inventory order qty
/// table name: OfflineInventoryOrderQty
String offlineInventoryOrderQtyTable = "OfflineInventoryOrderQty";
String _offlineInventoryOrderQtyTableQuery =
    "create table if not exists $offlineInventoryOrderQtyTable (id INTEGER PRIMARY KEY AUTOINCREMENT, order_id TEXT, product_id TEXT, quantity integer,pack integer)";

/// Cola offline de puntos GPS del seller (company-gps/points).
String offlineGpsPointsTable = "OfflineGpsPoints";
String _offlineGpsPointsTableQuery = "create table if not exists $offlineGpsPointsTable ("
    "id INTEGER PRIMARY KEY AUTOINCREMENT, "
    "latitude REAL NOT NULL, "
    "longitude REAL NOT NULL, "
    "address TEXT, "
    "deviceinfo TEXT, "
    "login INTEGER DEFAULT 0, "
    "created TEXT NOT NULL, "
    "synced INTEGER DEFAULT 0"
    ")";

/// Legacy location table (compat).
String offlineLocationDataTable = "OfflineLocationData";
String _offlineLocationDataTableQuery =
    "create table if not exists $offlineLocationDataTable ("
    "id INTEGER PRIMARY KEY AUTOINCREMENT, "
    "isLocationAllowed integer, "
    "isGPSOn integer, "
    "latitude REAL, "
    "longitude REAL, "
    "time integer, "
    "accuracy REAL)";

/// table to store login details of the user.
/// table name: OfflineLoginDetails
String offlineLoginDetailsTable = "OfflineLoginDetails";
String _offlineLoginDetailsTableQuery =
    "create table if not exists $offlineLoginDetailsTable ("
    "id INTEGER PRIMARY KEY AUTOINCREMENT, "
    "email TEXT, "
    "password TEXT, "
    "userType TEXT, "
    "sessionData TEXT,"
    "updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,"
    "UNIQUE(email, userType) ON CONFLICT REPLACE"
    ")";

/// table to store the offline updates of order status
/// table name: OfflineOrderStatusUpdateTrack
String offlineOrderStatusUpdateTrackTable = "OfflineOrderStatusUpdateTrack";
String _offlineOrderStatusUpdateTrackTableQuery =
    "create table if not exists $offlineOrderStatusUpdateTrackTable ("
    "id INTEGER PRIMARY KEY AUTOINCREMENT, "
    "order_id TEXT, "
    "order_type TEXT"
    ")";

/// table for manage the inventory dispatch when user is offline
/// table name: OfflineInventoryDispatch
String offlineInventoryDispatchTable = "OfflineInventoryDispatch";
String _offlineInventoryDispatchTableQuery =
    "create table if not exists $offlineInventoryDispatchTable ("
    "id INTEGER PRIMARY KEY AUTOINCREMENT, "
    "order_id TEXT,"
    "order_number TEXT,"
    "data TEXT,"
    "UNIQUE(order_id) ON CONFLICT REPLACE"
    ")";

/// table for manage the inventory dispatch when user is offline
/// table name: OfflineInventoryDispatch
String offlineInventoryCount = "OfflineInventoryCount";
String _offlineInventoryCountTableQuery =
    "create table if not exists $offlineInventoryCount ("
    "id INTEGER PRIMARY KEY AUTOINCREMENT, "
    "product_id TEXT,"
    "order_number TEXT,"
    "data TEXT,"
    "qty TEXT"
    ")";

class OfflineSavedDB {
  static final OfflineSavedDB _instance = OfflineSavedDB._internal();
  static const String _dbName = 'OfflineSavedDB.db';
  static const int _dbVersion = 11;

  factory OfflineSavedDB() => _instance;

  Database? _db;

  OfflineSavedDB._internal();

  static OfflineSavedDB get instance => _instance;

  Future<void> open() async {
    if (_db != null && _db!.isOpen) {
      return;
    }
    _db = await openDatabase(
      _dbName,
      version: _dbVersion,
      onCreate: _onDatabaseCreate,
      onOpen: _onDatabaseOpen,
      onUpgrade: onUpgrade,
    );
  }

  Future<void> close() async {
    if (_db != null && _db!.isOpen) {
      await _db!.close();
    }
  }

  Future<void> onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 10) {
      await db.execute(_offlineGpsPointsTableQuery);
      await db.execute(_offlineLocationDataTableQuery);
    }
    if (oldVersion < 11) {
      await db.execute(_offlineOrderDataTableQuery);
    }
  }

  Future<void> _onDatabaseCreate(Database db, int version) async {
    await db.execute(_offlineLoginDetailsTableQuery);
    await db.execute(_offlineGpsPointsTableQuery);
    await db.execute(_offlineLocationDataTableQuery);
    await db.execute(_offlineOrderDataTableQuery);
  }

  Future<void> _onDatabaseOpen(Database db) async {
    // iOS: recrear tablas si faltan (CREATE IF NOT EXISTS).
    await db.execute(_offlineLoginDetailsTableQuery);
    await db.execute(_offlineGpsPointsTableQuery);
    await db.execute(_offlineLocationDataTableQuery);
    await db.execute(_offlineOrderDataTableQuery);
    await db.execute(_offlineEditRecordTableQuery);
    await db.execute(_offlineAddedProductsTableQuery);
    await db.execute(_offlineInventoryOrderQtyTableQuery);
    await db.execute(_offlineOrderStatusUpdateTrackTableQuery);
    await db.execute(_offlineInventoryDispatchTableQuery);
    await db.execute(_offlineInventoryCountTableQuery);
  }

  Future<dynamic> offlineLogin({
    required String username,
    required String password,
    required String loginType,
  }) async {
    int time = DateTime.now().millisecondsSinceEpoch;
    // must in in last 7 days
    int offlineLoginTime = time - 604800000;
    List<Map<String, dynamic>> data = await _db!.query(
      offlineLoginDetailsTable,
      where: 'email = ? AND password = ? AND userType = ? AND updated_at > ?',
      whereArgs: [username, password, loginType, offlineLoginTime],
    );
    if (data.isEmpty) {
      return null;
    }
    String sessionDataString = data[0]['sessionData'];
    dynamic sessionData = jsonDecode(sessionDataString);
    return sessionData;
  }

  Future<void> saveOfflineLoginData({
    required String email,
    required String password,
    required String userType,
    //required LoginDataModel sessionData,
  }) async {
    //String sessionDataString = jsonEncode(sessionData.toJson());
    int time = DateTime.now().millisecondsSinceEpoch;
    await open();
    await _db!.insert(
      offlineLoginDetailsTable,
      {
        'email': email,
        'password': password,
        'userType': userType,
        //'sessionData': sessionDataString,
        'updated_at': time,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await close();
  }

  Future<void> deleteOfflineLoginData(String email, String password) async {
    await _db!.delete(
      offlineLoginDetailsTable,
      where: 'email = ? AND password = ?',
      whereArgs: [email, password],
    );
  }

  // ---------------------------------------------------------------------------
  // GPS offline queue
  // ---------------------------------------------------------------------------

  Future<int> enqueueGpsPoint({
    required double latitude,
    required double longitude,
    String address = '',
    String deviceinfo = '',
    int login = 0,
    required String created,
  }) async {
    await open();
    return _db!.insert(offlineGpsPointsTable, {
      'latitude': latitude,
      'longitude': longitude,
      'address': address,
      'deviceinfo': deviceinfo,
      'login': login,
      'created': created,
      'synced': 0,
    });
  }

  Future<List<Map<String, dynamic>>> getPendingGpsPoints({int limit = 200}) async {
    await open();
    return _db!.query(
      offlineGpsPointsTable,
      where: 'synced = 0',
      orderBy: 'id ASC',
      limit: limit,
    );
  }

  Future<int> pendingGpsCount() async {
    await open();
    final rows = await _db!.rawQuery(
      'SELECT COUNT(*) as c FROM $offlineGpsPointsTable WHERE synced = 0',
    );
    return (rows.first['c'] as int?) ?? 0;
  }

  Future<void> markGpsPointsSynced(List<int> ids) async {
    if (ids.isEmpty) return;
    await open();
    final placeholders = List.filled(ids.length, '?').join(',');
    await _db!.rawDelete(
      'DELETE FROM $offlineGpsPointsTable WHERE id IN ($placeholders)',
      ids,
    );
  }

  Future<void> clearSyncedGpsPoints() async {
    await open();
    await _db!.delete(offlineGpsPointsTable, where: 'synced = 1');
  }

  // ---------------------------------------------------------------------------
  // Offline order queue
  // ---------------------------------------------------------------------------

  Future<int> enqueueOrder({
    required Map<String, dynamic> orderData,
    String orderMode = 'salesman',
  }) async {
    await open();
    return _db!.insert(offlineOrderDataTable, {
      'orderMode': orderMode,
      'orderCreateTime': DateTime.now().millisecondsSinceEpoch,
      'orderData': jsonEncode(orderData),
    });
  }

  Future<List<Map<String, dynamic>>> getPendingOrders({int limit = 50}) async {
    await open();
    return _db!.query(
      offlineOrderDataTable,
      orderBy: 'order_id ASC',
      limit: limit,
    );
  }

  Future<int> pendingOrderCount() async {
    await open();
    final rows = await _db!.rawQuery(
      'SELECT COUNT(*) as c FROM $offlineOrderDataTable',
    );
    return (rows.first['c'] as int?) ?? 0;
  }

  Future<void> deleteOfflineOrder(int orderId) async {
    await open();
    await _db!.delete(
      offlineOrderDataTable,
      where: 'order_id = ?',
      whereArgs: [orderId],
    );
  }

  /// Vacía cola de órdenes offline (logout: no deben volver con otro usuario).
  Future<void> clearPendingOrders() async {
    await open();
    try {
      await _db!.delete(offlineOrderDataTable);
      print('🧹 OfflineSavedDB: órdenes pendientes eliminadas');
    } catch (e) {
      print('⚠️ clearPendingOrders: $e');
    }
  }

  /// Datos de sesión offline que no deben sobrevivir al logout.
  Future<void> clearLogoutSessionData() async {
    await open();
    try {
      await _db!.delete(offlineOrderDataTable);
    } catch (_) {}
    try {
      await _db!.delete(offlineGpsPointsTable);
    } catch (_) {}
    try {
      await _db!.delete(offlineOrderStatusUpdateTrackTable);
    } catch (_) {}
    try {
      await _db!.delete(offlineEditRecordTable);
    } catch (_) {}
    try {
      await _db!.delete(offlineAddedProductsTable);
    } catch (_) {}
    try {
      await _db!.delete(offlineInventoryOrderQtyTable);
    } catch (_) {}
    try {
      await _db!.delete(offlineInventoryDispatchTable);
    } catch (_) {}
    try {
      await _db!.delete(offlineInventoryCount);
    } catch (_) {}
    print('🧹 OfflineSavedDB: datos de sesión offline limpiados');
  }

  /// Quita campos solo de UI antes de POST /order/
  static Map<String, dynamic> orderPayloadForApi(Map<String, dynamic> order) {
    final copy = Map<String, dynamic>.from(order);
    copy.remove('customer_name');
    copy.remove('business_name');
    copy.remove('order_total');
    return copy;
  }

  /// Envía pedidos encolados cuando hay red. Retorna cuántos se sincronizaron.
  Future<int> flushPendingOrders(
    Future<dynamic> Function(Map<String, dynamic> order) sendOrder,
  ) async {
    final pending = await getPendingOrders();
    var synced = 0;
    for (final row in pending) {
      final id = row['order_id'] as int;
      final raw = row['orderData'] as String? ?? '{}';
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        await sendOrder(orderPayloadForApi(map));
        await deleteOfflineOrder(id);
        synced++;
      } catch (_) {
        // Detener en el primer fallo para preservar orden FIFO
        break;
      }
    }
    return synced;
  }
}
