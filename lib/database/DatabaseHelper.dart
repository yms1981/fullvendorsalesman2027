import 'UserDatabase.dart';

/// Clase helper para operaciones específicas de la base de datos
class DatabaseHelper {
  /// Inserta un producto
  static Future<int> insertProduct(Map<String, dynamic> product) async {
    final db = await UserDatabase.database;
    return await db.insert('products', product);
  }

  /// Obtiene todos los productos
  static Future<List<Map<String, dynamic>>> getAllProducts() async {
    final db = await UserDatabase.database;
    return await db.query('products', orderBy: 'name ASC');
  }

  /// Obtiene un producto por ID
  static Future<Map<String, dynamic>?> getProductById(int id) async {
    final db = await UserDatabase.database;
    final results =
        await db.query('products', where: 'id = ?', whereArgs: [id]);
    return results.isNotEmpty ? results.first : null;
  }

  /// Actualiza un producto
  static Future<int> updateProduct(int id, Map<String, dynamic> product) async {
    final db = await UserDatabase.database;
    return await db
        .update('products', product, where: 'id = ?', whereArgs: [id]);
  }

  /// Elimina un producto
  static Future<int> deleteProduct(int id) async {
    final db = await UserDatabase.database;
    return await db.delete('products', where: 'id = ?', whereArgs: [id]);
  }

  /// Inserta una categoría
  static Future<int> insertCategory(Map<String, dynamic> category) async {
    final db = await UserDatabase.database;
    return await db.insert('categories', category);
  }

  /// Obtiene todas las categorías
  static Future<List<Map<String, dynamic>>> getAllCategories() async {
    final db = await UserDatabase.database;
    return await db.query('categories', orderBy: 'name ASC');
  }

  /// Inserta un cliente
  static Future<int> insertCustomer(Map<String, dynamic> customer) async {
    final db = await UserDatabase.database;
    return await db.insert('customers', customer);
  }

  /// Obtiene todos los clientes
  static Future<List<Map<String, dynamic>>> getAllCustomers() async {
    final db = await UserDatabase.database;
    return await db.query('customers', orderBy: 'name ASC');
  }

  /// Inserta una orden
  static Future<int> insertOrder(Map<String, dynamic> order) async {
    final db = await UserDatabase.database;
    return await db.insert('orders', order);
  }

  /// Obtiene todas las órdenes
  static Future<List<Map<String, dynamic>>> getAllOrders() async {
    final db = await UserDatabase.database;
    return await db.query('orders', orderBy: 'order_date DESC');
  }

  /// Inserta un item de orden
  static Future<int> insertOrderItem(Map<String, dynamic> orderItem) async {
    final db = await UserDatabase.database;
    return await db.insert('order_items', orderItem);
  }

  /// Inserta una venta
  static Future<int> insertSale(Map<String, dynamic> sale) async {
    final db = await UserDatabase.database;
    return await db.insert('sales', sale);
  }

  /// Obtiene todas las ventas
  static Future<List<Map<String, dynamic>>> getAllSales() async {
    final db = await UserDatabase.database;
    return await db.query('sales', orderBy: 'sale_date DESC');
  }

  /// Inserta un item de venta
  static Future<int> insertSaleItem(Map<String, dynamic> saleItem) async {
    final db = await UserDatabase.database;
    return await db.insert('sale_items', saleItem);
  }

  /// Obtiene estadísticas de ventas
  static Future<Map<String, dynamic>> getSalesStats() async {
    final db = await UserDatabase.database;

    // Total de ventas
    final totalSalesResult =
        await db.rawQuery('SELECT COUNT(*) as count FROM sales');
    final totalSales = totalSalesResult.first['count'] as int;

    // Total de ingresos
    final totalRevenueResult =
        await db.rawQuery('SELECT SUM(total_amount) as total FROM sales');
    final totalRevenue = totalRevenueResult.first['total'] as double? ?? 0.0;

    // Ventas del día
    final todaySalesResult = await db.rawQuery('''
      SELECT COUNT(*) as count FROM sales 
      WHERE date(sale_date) = date('now')
    ''');
    final todaySales = todaySalesResult.first['count'] as int;

    // Ingresos del día
    final todayRevenueResult = await db.rawQuery('''
      SELECT SUM(total_amount) as total FROM sales 
      WHERE date(sale_date) = date('now')
    ''');
    final todayRevenue = todayRevenueResult.first['total'] as double? ?? 0.0;

    return {
      'total_sales': totalSales,
      'total_revenue': totalRevenue,
      'today_sales': todaySales,
      'today_revenue': todayRevenue,
    };
  }

  /// Obtiene estadísticas de productos
  static Future<Map<String, dynamic>> getProductStats() async {
    final db = await UserDatabase.database;

    // Total de productos
    final totalProductsResult =
        await db.rawQuery('SELECT COUNT(*) as count FROM products');
    final totalProducts = totalProductsResult.first['count'] as int;

    // Productos activos
    final activeProductsResult = await db
        .rawQuery('SELECT COUNT(*) as count FROM products WHERE is_active = 1');
    final activeProducts = activeProductsResult.first['count'] as int;

    // Productos con stock bajo (menos de 10)
    final lowStockResult = await db
        .rawQuery('SELECT COUNT(*) as count FROM products WHERE stock < 10');
    final lowStock = lowStockResult.first['count'] as int;

    return {
      'total_products': totalProducts,
      'active_products': activeProducts,
      'low_stock_products': lowStock,
    };
  }

  /// Obtiene estadísticas de clientes
  static Future<Map<String, dynamic>> getCustomerStats() async {
    final db = await UserDatabase.database;

    // Total de clientes
    final totalCustomersResult =
        await db.rawQuery('SELECT COUNT(*) as count FROM customers');
    final totalCustomers = totalCustomersResult.first['count'] as int;

    // Clientes activos
    final activeCustomersResult = await db.rawQuery(
        'SELECT COUNT(*) as count FROM customers WHERE is_active = 1');
    final activeCustomers = activeCustomersResult.first['count'] as int;

    return {
      'total_customers': totalCustomers,
      'active_customers': activeCustomers,
    };
  }

  /// Inserta una configuración
  static Future<int> insertSetting(String key, String value) async {
    final db = await UserDatabase.database;
    return await db.insert('settings', {
      'key': key,
      'value': value,
      'created_at': DateTime.now().toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
    });
  }

  /// Obtiene una configuración
  static Future<String?> getSetting(String key) async {
    final db = await UserDatabase.database;
    final results =
        await db.query('settings', where: 'key = ?', whereArgs: [key]);
    return results.isNotEmpty ? results.first['value'] as String? : null;
  }

  /// Actualiza una configuración
  static Future<int> updateSetting(String key, String value) async {
    final db = await UserDatabase.database;
    return await db.update(
        'settings',
        {
          'value': value,
          'updated_at': DateTime.now().toIso8601String(),
        },
        where: 'key = ?',
        whereArgs: [key]);
  }

  /// Registra una operación de sincronización
  static Future<int> logSyncOperation(
      String tableName, int recordId, String action) async {
    final db = await UserDatabase.database;
    return await db.insert('sync_log', {
      'table_name': tableName,
      'record_id': recordId,
      'action': action,
      'sync_status': 'pending',
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  /// Obtiene operaciones pendientes de sincronización
  static Future<List<Map<String, dynamic>>> getPendingSyncOperations() async {
    final db = await UserDatabase.database;
    return await db
        .query('sync_log', where: 'sync_status = ?', whereArgs: ['pending']);
  }

  /// Marca una operación como sincronizada
  static Future<int> markSyncOperationCompleted(int id) async {
    final db = await UserDatabase.database;
    return await db.update(
        'sync_log',
        {
          'sync_status': 'completed',
          'synced_at': DateTime.now().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [id]);
  }

  /// Asegura columnas de foto de usuario / logo de compañía en login_data.
  static Future<void> ensureLoginDataImageColumns() async {
    final db = await UserDatabase.database;
    try {
      final cols = await db.rawQuery('PRAGMA table_info(login_data)');
      final names = cols.map((c) => c['name']?.toString()).toSet();
      if (!names.contains('user_image')) {
        await db.execute('ALTER TABLE login_data ADD COLUMN user_image TEXT');
      }
      if (!names.contains('company_logo')) {
        await db
            .execute('ALTER TABLE login_data ADD COLUMN company_logo TEXT');
      }
    } catch (e) {
      print('⚠️ ensureLoginDataImageColumns: $e');
    }
  }

  /// Inserta o actualiza los datos de login
  static Future<int> saveLoginData(Map<String, dynamic> loginData) async {
    final db = await UserDatabase.database;
    await ensureLoginDataImageColumns();

    // Verificar si ya existe un registro para este usuario
    final existing = await db.query('login_data',
        where: 'user_id = ?', whereArgs: [loginData['user_id']]);

    if (existing.isNotEmpty) {
      // Actualizar registro existente
      return await db.update(
          'login_data',
          {
            ...loginData,
            'updated_at': DateTime.now().toIso8601String(),
          },
          where: 'user_id = ?',
          whereArgs: [loginData['user_id']]);
    } else {
      // Insertar nuevo registro
      return await db.insert('login_data', {
        ...loginData,
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      });
    }
  }

  /// Obtiene los datos de login del usuario
  static Future<Map<String, dynamic>?> getLoginData(int userId) async {
    final db = await UserDatabase.database;
    final results =
        await db.query('login_data', where: 'user_id = ?', whereArgs: [userId]);
    return results.isNotEmpty ? results.first : null;
  }

  /// Obtiene todos los datos de login
  static Future<List<Map<String, dynamic>>> getAllLoginData() async {
    final db = await UserDatabase.database;
    return await db.query('login_data', orderBy: 'login_timestamp DESC');
  }

  /// Elimina los datos de login de un usuario
  static Future<int> deleteLoginData(int userId) async {
    final db = await UserDatabase.database;
    return await db
        .delete('login_data', where: 'user_id = ?', whereArgs: [userId]);
  }

  /// Actualiza el timestamp de login
  static Future<int> updateLoginTimestamp(int userId) async {
    final db = await UserDatabase.database;
    return await db.update(
        'login_data',
        {
          'login_timestamp': DateTime.now().toIso8601String(),
          'updated_at': DateTime.now().toIso8601String(),
        },
        where: 'user_id = ?',
        whereArgs: [userId]);
  }
}
