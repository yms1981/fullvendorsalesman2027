import 'UserDatabase.dart';
import 'DatabaseHelper.dart';
import '../application/globalVariables.dart';

/// Ejemplo de cómo usar la base de datos del usuario
class DatabaseExample {
  /// Ejemplo de cómo insertar un producto
  static Future<void> insertProductExample() async {
    try {
      final product = {
        'product_id': 1,
        'name': 'Producto Ejemplo',
        'description': 'Descripción del producto',
        'price': 29.99,
        'category_id': 1,
        'stock': 100,
        'image_url': 'https://example.com/image.jpg',
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
        'is_active': 1,
      };

      final id = await DatabaseHelper.insertProduct(product);
      print('Producto insertado con ID: $id');
    } catch (e) {
      print('Error insertando producto: $e');
    }
  }

  /// Ejemplo de cómo obtener todos los productos
  static Future<void> getAllProductsExample() async {
    try {
      final products = await DatabaseHelper.getAllProducts();
      print('Total de productos: ${products.length}');

      for (var product in products) {
        print('Producto: ${product['name']} - Precio: \$${product['price']}');
      }
    } catch (e) {
      print('Error obteniendo productos: $e');
    }
  }

  /// Ejemplo de cómo insertar un cliente
  static Future<void> insertCustomerExample() async {
    try {
      final customer = {
        'customer_id': 1,
        'name': 'Cliente Ejemplo',
        'email': 'cliente@example.com',
        'phone': '+1234567890',
        'address': 'Dirección del cliente',
        'company_id': GlobalVariables().companyId,
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
        'is_active': 1,
      };

      final id = await DatabaseHelper.insertCustomer(customer);
      print('Cliente insertado con ID: $id');
    } catch (e) {
      print('Error insertando cliente: $e');
    }
  }

  /// Ejemplo de cómo insertar una venta
  static Future<void> insertSaleExample() async {
    try {
      final sale = {
        'sale_id': 1,
        'customer_id': 1,
        'total_amount': 59.98,
        'sale_date': DateTime.now().toIso8601String(),
        'payment_method': 'cash',
        'status': 'completed',
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      };

      final id = await DatabaseHelper.insertSale(sale);
      print('Venta insertada con ID: $id');

      // Insertar items de la venta
      final saleItem = {
        'sale_id': id,
        'product_id': 1,
        'quantity': 2,
        'unit_price': 29.99,
        'total_price': 59.98,
        'created_at': DateTime.now().toIso8601String(),
      };

      await DatabaseHelper.insertSaleItem(saleItem);
      print('Item de venta insertado');
    } catch (e) {
      print('Error insertando venta: $e');
    }
  }

  /// Ejemplo de cómo obtener estadísticas
  static Future<void> getStatsExample() async {
    try {
      final salesStats = await DatabaseHelper.getSalesStats();
      final productStats = await DatabaseHelper.getProductStats();
      final customerStats = await DatabaseHelper.getCustomerStats();

      print('=== ESTADÍSTICAS DE VENTAS ===');
      print('Total de ventas: ${salesStats['total_sales']}');
      print('Total de ingresos: \$${salesStats['total_revenue']}');
      print('Ventas de hoy: ${salesStats['today_sales']}');
      print('Ingresos de hoy: \$${salesStats['today_revenue']}');

      print('\n=== ESTADÍSTICAS DE PRODUCTOS ===');
      print('Total de productos: ${productStats['total_products']}');
      print('Productos activos: ${productStats['active_products']}');
      print('Productos con stock bajo: ${productStats['low_stock_products']}');

      print('\n=== ESTADÍSTICAS DE CLIENTES ===');
      print('Total de clientes: ${customerStats['total_customers']}');
      print('Clientes activos: ${customerStats['active_customers']}');
    } catch (e) {
      print('Error obteniendo estadísticas: $e');
    }
  }

  /// Ejemplo de cómo usar configuraciones
  static Future<void> settingsExample() async {
    try {
      // Insertar configuración
      await DatabaseHelper.insertSetting('theme', 'dark');
      await DatabaseHelper.insertSetting('language', 'es');
      await DatabaseHelper.insertSetting('notifications', 'enabled');

      // Obtener configuración
      final theme = await DatabaseHelper.getSetting('theme');
      final language = await DatabaseHelper.getSetting('language');
      final notifications = await DatabaseHelper.getSetting('notifications');

      print('Tema: $theme');
      print('Idioma: $language');
      print('Notificaciones: $notifications');

      // Actualizar configuración
      await DatabaseHelper.updateSetting('theme', 'light');
      print('Tema actualizado a light');
    } catch (e) {
      print('Error con configuraciones: $e');
    }
  }

  /// Ejemplo de cómo usar el log de sincronización
  static Future<void> syncLogExample() async {
    try {
      // Registrar operación de sincronización
      await DatabaseHelper.logSyncOperation('products', 1, 'insert');
      await DatabaseHelper.logSyncOperation('customers', 1, 'update');

      // Obtener operaciones pendientes
      final pendingOps = await DatabaseHelper.getPendingSyncOperations();
      print('Operaciones pendientes: ${pendingOps.length}');

      for (var op in pendingOps) {
        print('Tabla: ${op['table_name']}, Acción: ${op['action']}');
      }

      // Marcar como completada
      if (pendingOps.isNotEmpty) {
        await DatabaseHelper.markSyncOperationCompleted(pendingOps.first['id']);
        print('Operación marcada como completada');
      }
    } catch (e) {
      print('Error con log de sincronización: $e');
    }
  }

  /// Ejemplo de cómo obtener información de la base de datos
  static Future<void> getDatabaseInfoExample() async {
    try {
      final info = await UserDatabase.getDatabaseInfo();
      print('=== INFORMACIÓN DE LA BASE DE DATOS ===');
      print('Nombre: ${info['database_name']}');
      print('Versión: ${info['version']}');
      print('Número de tablas: ${info['tables_count']}');
      print('Tablas: ${info['tables']}');
    } catch (e) {
      print('Error obteniendo información: $e');
    }
  }

  /// Ejemplo completo de uso
  static Future<void> runCompleteExample() async {
    print('=== INICIANDO EJEMPLO COMPLETO DE BASE DE DATOS ===');

    await insertProductExample();
    await insertCustomerExample();
    await insertSaleExample();
    await getStatsExample();
    await settingsExample();
    await syncLogExample();
    await getDatabaseInfoExample();

    print('\n=== EJEMPLO COMPLETADO ===');
  }
}
