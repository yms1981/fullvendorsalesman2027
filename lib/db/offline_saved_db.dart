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

/// table to store the location data of salesman for offline
/// table name: OfflineLocationData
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
  static const int _dbVersion = 9;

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
    // calling this same because no change in the table
    // drop all table, done during development process
    await db.execute("DROP TABLE IF EXISTS $offlineOrderDataTable");
    await db.execute("DROP TABLE IF EXISTS $offlineEditRecordTable");
    await db.execute("DROP TABLE IF EXISTS $offlineAddedProductsTable");
    await db.execute("DROP TABLE IF EXISTS $offlineInventoryOrderQtyTable");
    await db.execute("DROP TABLE IF EXISTS $offlineLocationDataTable");
    await db.execute("DROP TABLE IF EXISTS $offlineLoginDetailsTable");
    await db
        .execute("DROP TABLE IF EXISTS $offlineOrderStatusUpdateTrackTable");
    await db.execute("DROP TABLE IF EXISTS $offlineInventoryDispatchTable");
    await db.execute("DROP TABLE IF EXISTS $offlineInventoryCount");
    // create all table again
    await _onDatabaseCreate(db, newVersion);
  }

  Future<void> _onDatabaseCreate(Database db, int version) async {
    await db.execute(_offlineLoginDetailsTableQuery);
  }

  Future<void> _onDatabaseOpen(Database db) async {}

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
}
