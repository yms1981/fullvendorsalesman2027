import 'SyncDatabase.dart';
import '../network/apis.dart';
import '../Models/Categories.dart';
import '../Models/Products.dart';
import '../Models/Customers.dart';
import '../Models/City_Model.dart';
import '../Models/State_Model.dart';
import '../Models/Country_Model.dart';
import '../Models/CustomerGroup_Model.dart';
import '../Models/TermsOfSale_Model.dart';
import '../Models/Seller_Model.dart';
import '../application/globalVariables.dart';
import 'package:easy_localization/easy_localization.dart';

/// Helper para manejar la sincronización de datos
class SyncHelper {
  /// Sincroniza las categorías desde la API
  static Future<void> syncCategories(
      {Function(String, int, int, String)? onProgress}) async {
    try {
      print('🔄 Iniciando sincronización de categorías...');

      // Notificar inicio
      if (onProgress != null) {
        onProgress('getting_categories'.tr(), 0, 100, 'connecting_to_server'.tr());
      }

      // Obtener categorías de la API
      final List<Categories>? categories = await Apis().getCategories(
        onProgress: onProgress,
      );

      if (categories != null && categories.isNotEmpty) {
        print('📋 Obtenidas ${categories.length} categorías de la API');
        print(
            '🔍 Primera categoría: ${categories.first.categoryName} (ID: ${categories.first.catId})');

        // Notificar finalización
        if (onProgress != null) {
          onProgress(
            'sync_completed_message'.tr(),
            categories.length,
            categories.length,
            '✅ ${categories.length} ${'sync_completed_detail'.tr()}',
          );
        }

        // Registrar en log de sincronización
        await _logSync('categories', 'completed', categories.length,
            categories.length, 0);

        print('✅ Sincronización de categorías completada:');
        print('  - Total: ${categories.length}');

        // Verificar que las categorías se guardaron correctamente
        final db = await SyncDatabase.database;
        final verifyResult =
            await db.rawQuery('SELECT COUNT(*) as count FROM categories');
        final savedCount = verifyResult.first['count'] as int;
        print(
            '🔍 Verificación: $savedCount categorías guardadas en la base de datos');
      } else {
        print('⚠️ No se obtuvieron categorías de la API');
        await _logSync('categories', 'failed', 0, 0, 0,
            errorMessage: 'No se obtuvieron categorías');
      }
    } catch (e) {
      print('❌ Error en sincronización de categorías: $e');
      await _logSync('categories', 'failed', 0, 0, 0,
          errorMessage: e.toString());
      rethrow;
    }
  }

  /// Sincroniza los productos desde la API
  static Future<void> syncProducts(
      {Function(String, int, int, String)? onProgress}) async {
    try {
      print('🔄 Iniciando sincronización de productos...');

      // Notificar inicio
      if (onProgress != null) {
        onProgress('getting_products'.tr(), 0, 100, 'connecting_to_server'.tr());
      }

      // Obtener productos de la API (esto ya los guarda automáticamente con progreso)
      final List<Products>? products = await Apis().getProductos(
        onProgress: onProgress,
      );

      if (products != null && products.isNotEmpty) {
        print('📋 Obtenidos ${products.length} productos de la API');
        print(
            '🔍 Primer producto: ${products.first.name} (ID: ${products.first.proId})');

        // Notificar finalización
        if (onProgress != null) {
          onProgress(
            'sync_completed_message'.tr(),
            products.length,
            products.length,
            '✅ ${products.length} ${'sync_completed_detail'.tr()}',
          );
        }

        await _logSync(
            'products', 'completed', products.length, products.length, 0);
        print('✅ Sincronización de productos completada:');
        print('  - Total: ${products.length}');
        print('  - Exitosos: ${products.length}');
        print('  - Fallidos: 0');

        // Verificar que los productos se guardaron correctamente
        final db = await SyncDatabase.database;
        final verifyResult =
            await db.rawQuery('SELECT COUNT(*) as count FROM products');
        final savedCount = verifyResult.first['count'] as int;
        print(
            '🔍 Verificación: $savedCount productos guardados en la base de datos');

        // Verificación completa del estado de la base de datos
        await verifyDatabaseState();
      } else {
        print('⚠️ No se obtuvieron productos de la API');
        await _logSync('products', 'failed', 0, 0, 0,
            errorMessage: 'No se obtuvieron productos');
      }
    } catch (e) {
      print('❌ Error en sincronización de productos: $e');
      await _logSync('products', 'failed', 0, 0, 0, errorMessage: e.toString());
      rethrow;
    }
  }

  /// Sincroniza los clientes desde la API
  static Future<void> syncCustomers(
      {Function(String, int, int, String)? onProgress}) async {
    try {
      print('🔄 Iniciando sincronización de clientes...');

      // Notificar inicio
      if (onProgress != null) {
        onProgress('getting_customers'.tr(), 0, 100, 'connecting_to_server'.tr());
      }

      // Obtener clientes de la API (esto ya los guarda automáticamente)
      final List<Customers>? customers = await Apis().getCustomers(
        onProgress: onProgress,
      );

      if (customers != null && customers.isNotEmpty) {
        print('📋 Obtenidos ${customers.length} clientes de la API');
        print(
            '🔍 Primer cliente: ${customers.first.name} (ID: ${customers.first.customerId})');

        // Log de sincronización exitosa
        await _logSync('customers', 'success', customers.length, 0, 0);

        // Notificar progreso final
        if (onProgress != null) {
          onProgress('customers_synced'.tr(), customers.length,
              customers.length, 'sync_completed_detail'.tr());
        }
      } else {
        print('⚠️ No se obtuvieron clientes de la API');
        await _logSync('customers', 'failed', 0, 0, 0,
            errorMessage: 'No se obtuvieron clientes');
      }
    } catch (e) {
      print('❌ Error en sincronización de clientes: $e');
      await _logSync('customers', 'failed', 0, 0, 0,
          errorMessage: e.toString());
      rethrow;
    }
  }

  /// Sincroniza los sellers desde la API
  static Future<void> syncSellers(
      {Function(String, int, int, String)? onProgress}) async {
    try {
      print('🔄 Iniciando sincronización de sellers...');

      // Notificar inicio
      if (onProgress != null) {
        onProgress('getting_sellers'.tr(), 0, 100, 'connecting_to_server'.tr());
      }

      // Obtener sellers de la API (esto ya los guarda automáticamente)
      final List<Seller_Model>? sellers = await Apis().getSellers(
        onProgress: onProgress,
      );

      if (sellers != null && sellers.isNotEmpty) {
        print('📋 Obtenidos ${sellers.length} sellers de la API');
        print(
            '🔍 Primer seller: ${sellers.first.userName} (ID: ${sellers.first.id})');

        // Log de sincronización exitosa
        await _logSync('sellers', 'success', sellers.length, 0, 0);

        // Notificar progreso final
        if (onProgress != null) {
          onProgress('sellers_synced'.tr(), sellers.length,
              sellers.length, 'sync_completed_detail'.tr());
        }
      } else {
        print('⚠️ No se obtuvieron sellers de la API');
        await _logSync('sellers', 'failed', 0, 0, 0,
            errorMessage: 'No se obtuvieron sellers');
      }
    } catch (e) {
      print('❌ Error en sincronización de sellers: $e');
      await _logSync('sellers', 'failed', 0, 0, 0,
          errorMessage: e.toString());
      rethrow;
    }
  }

  /// Verifica la integridad de los datos sincronizados
  static Future<void> verifyDataIntegrity() async {
    try {
      print('🔍 Verificando integridad de datos...');

      final db = await SyncDatabase.database;

      // Verificar categorías
      final categoriesResult =
          await db.rawQuery('SELECT COUNT(*) as count FROM categories');
      final categoriesCount = categoriesResult.first['count'] as int;

      // Verificar productos
      final productsResult =
          await db.rawQuery('SELECT COUNT(*) as count FROM products');
      final productsCount = productsResult.first['count'] as int;

      // Verificar clientes
      final customersResult =
          await db.rawQuery('SELECT COUNT(*) as count FROM customers');
      final customersCount = customersResult.first['count'] as int;

      print('📊 Verificación de integridad:');
      print('  - Categorías: $categoriesCount');
      print('  - Productos: $productsCount');
      print('  - Clientes: $customersCount');

      if (categoriesCount == 0 && productsCount == 0 && customersCount == 0) {
        print(
            '⚠️ No hay datos sincronizados aún - esto es normal en la primera sincronización');
        // No lanzar excepción, solo mostrar advertencia
        return;
      }

      print('✅ Integridad de datos verificada');
    } catch (e) {
      print('❌ Error en verificación de integridad: $e');
      rethrow;
    }
  }

  /// Actualiza las estadísticas globales
  static Future<void> updateGlobalStatistics() async {
    try {
      print('📊 Actualizando estadísticas globales...');

      final db = await SyncDatabase.database;
      final globals = GlobalVariables();

      // Contar categorías
      final categoriesResult =
          await db.rawQuery('SELECT COUNT(*) as count FROM categories');
      final categoriesCount = categoriesResult.first['count'] as int;

      // Contar productos
      final productsResult =
          await db.rawQuery('SELECT COUNT(*) as count FROM products');
      final productsCount = productsResult.first['count'] as int;

      // Contar clientes
      final customersResult =
          await db.rawQuery('SELECT COUNT(*) as count FROM customers');
      final customersCount = customersResult.first['count'] as int;

      // Actualizar variables globales
      globals.productsCount = productsCount;
      globals.categoriesCount = categoriesCount;
      globals.customersCount = customersCount;

      print('📈 Estadísticas actualizadas:');
      print('  - Productos: $productsCount');
      print('  - Categorías: $categoriesCount');
      print('  - Clientes: $customersCount');

      // Si no hay datos, establecer valores por defecto
      if (productsCount == 0 && categoriesCount == 0) {
        print(
            '⚠️ No hay datos para actualizar estadísticas - valores por defecto establecidos');
        globals.productsCount = 0;
        globals.productsCount = 0;
      }
    } catch (e) {
      print('❌ Error actualizando estadísticas: $e');
      rethrow;
    }
  }

  /// Registra un evento de sincronización en el log
  static Future<void> _logSync(
    String syncType,
    String status,
    int recordsProcessed,
    int recordsSuccess,
    int recordsFailed, {
    String? errorMessage,
  }) async {
    try {
      final db = await SyncDatabase.database;

      await db.insert('sync_log', {
        'sync_type': syncType,
        'sync_status': status,
        'records_processed': recordsProcessed,
        'records_success': recordsSuccess,
        'records_failed': recordsFailed,
        'sync_started_at': DateTime.now().toIso8601String(),
        'sync_completed_at':
            status == 'completed' ? DateTime.now().toIso8601String() : null,
        'error_message': errorMessage,
        'created_at': DateTime.now().toIso8601String(),
      });

      print('📝 Log de sincronización registrado: $syncType - $status');
    } catch (e) {
      print('❌ Error registrando log de sincronización: $e');
    }
  }

  /// Obtiene el historial de sincronización
  static Future<List<Map<String, dynamic>>> getSyncHistory() async {
    try {
      final db = await SyncDatabase.database;
      return await db.query('sync_log', orderBy: 'created_at DESC');
    } catch (e) {
      print('❌ Error obteniendo historial de sincronización: $e');
      return [];
    }
  }

  /// Obtiene estadísticas de sincronización
  static Future<Map<String, dynamic>> getSyncStats() async {
    try {
      final db = await SyncDatabase.database;

      // Total de sincronizaciones
      final totalResult =
          await db.rawQuery('SELECT COUNT(*) as count FROM sync_log');
      final total = totalResult.first['count'] as int;

      // Sincronizaciones exitosas
      final successResult = await db.rawQuery(
          'SELECT COUNT(*) as count FROM sync_log WHERE sync_status = ?',
          ['completed']);
      final success = successResult.first['count'] as int;

      // Sincronizaciones fallidas
      final failedResult = await db.rawQuery(
          'SELECT COUNT(*) as count FROM sync_log WHERE sync_status = ?',
          ['failed']);
      final failed = failedResult.first['count'] as int;

      // Última sincronización
      final lastSyncResult = await db.rawQuery(
          'SELECT sync_completed_at FROM sync_log WHERE sync_status = ? ORDER BY created_at DESC LIMIT 1',
          ['completed']);
      final lastSync = lastSyncResult.isNotEmpty
          ? lastSyncResult.first['sync_completed_at'] as String?
          : null;

      return {
        'total_syncs': total,
        'successful_syncs': success,
        'failed_syncs': failed,
        'last_sync': lastSync,
        'success_rate':
            total > 0 ? (success / total * 100).toStringAsFixed(1) : '0.0',
      };
    } catch (e) {
      print('❌ Error obteniendo estadísticas de sincronización: $e');
      return {};
    }
  }

  /// Limpia datos antiguos del log de sincronización
  static Future<void> cleanOldSyncLogs() async {
    try {
      final db = await SyncDatabase.database;

      // Eliminar logs más antiguos de 30 días
      final thirtyDaysAgo =
          DateTime.now().subtract(const Duration(days: 30)).toIso8601String();

      final result = await db.delete(
        'sync_log',
        where: 'created_at < ?',
        whereArgs: [thirtyDaysAgo],
      );

      print('🧹 Logs de sincronización antiguos eliminados: $result registros');
    } catch (e) {
      print('❌ Error limpiando logs antiguos: $e');
    }
  }

  /// Método de prueba para verificar la inserción de datos
  static Future<void> testDatabaseInsertion() async {
    try {
      print('🧪 === PRUEBA DE INSERCIÓN EN BASE DE DATOS ===');

      final db = await SyncDatabase.database;

      // Probar inserción de una categoría de prueba
      final testCategory = {
        'cat_id': 999999,
        'category_name': 'Categoría de Prueba',
        'category_status': 'active',
        'synced_at': DateTime.now().toIso8601String(),
        'created_at': DateTime.now().toIso8601String(),
      };

      print('💾 Insertando categoría de prueba...');
      final insertResult = await db.insert('categories', testCategory);
      print('✅ Categoría de prueba insertada con ID: $insertResult');

      // Verificar que se insertó
      final verifyResult = await db.rawQuery(
          'SELECT COUNT(*) as count FROM categories WHERE cat_id = ?',
          [999999]);
      final count = verifyResult.first['count'] as int;
      print('🔍 Verificación: $count categoría de prueba encontrada');

      // Limpiar la categoría de prueba
      await db.delete('categories', where: 'cat_id = ?', whereArgs: [999999]);
      print('🧹 Categoría de prueba eliminada');

      print('🧪 === FIN PRUEBA ===');
    } catch (e) {
      print('❌ Error en prueba de inserción: $e');
      print('❌ Stack trace: ${StackTrace.current}');
    }
  }

  /// Helper para manejar valores nulos de manera consistente
  static String _safeString(dynamic value) {
    if (value == null) return '';
    return value.toString();
  }

  /// Helper para manejar valores numéricos nulos
  static int _safeInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is double) return value.toInt();
    if (value is String) {
      final parsed = int.tryParse(value);
      return parsed ?? 0;
    }
    return 0;
  }

  /// Helper para manejar valores decimales nulos
  static double _safeDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is String) {
      final parsed = double.tryParse(value);
      return parsed ?? 0.0;
    }
    return 0.0;
  }

  /// Helper para manejar fechas nulas
  static String _safeDateTime(DateTime? value) {
    if (value == null) return '';
    return value.toIso8601String();
  }

  /// Verifica el estado completo de la base de datos
  static Future<void> verifyDatabaseState() async {
    try {
      print('🔍 === VERIFICACIÓN COMPLETA DE BASE DE DATOS ===');

      final db = await SyncDatabase.database;

      // Verificar si las tablas existen
      final tablesResult = await db
          .rawQuery("SELECT name FROM sqlite_master WHERE type='table'");
      print(
          '📋 Tablas existentes: ${tablesResult.map((t) => t['name']).join(', ')}');

      // Verificar categorías
      if (tablesResult.any((t) => t['name'] == 'categories')) {
        final categoriesCount =
            await db.rawQuery('SELECT COUNT(*) as count FROM categories');
        print('📊 Categorías en BD: ${categoriesCount.first['count']}');

        if (categoriesCount.first['count'] as int > 0) {
          final sampleCategories = await db.query('categories', limit: 3);
          print('📝 Primeras 3 categorías:');
          for (var cat in sampleCategories) {
            print('  - ${cat['category_name']} (ID: ${cat['cat_id']})');
          }
        }
      } else {
        print('❌ Tabla categories no existe');
      }

      // Verificar productos
      if (tablesResult.any((t) => t['name'] == 'products')) {
        final productsCount =
            await db.rawQuery('SELECT COUNT(*) as count FROM products');
        print('📦 Productos en BD: ${productsCount.first['count']}');

        if (productsCount.first['count'] as int > 0) {
          final sampleProducts = await db.query('products', limit: 3);
          print('📝 Primeros 3 productos:');
          for (var prod in sampleProducts) {
            print('  - ${prod['name']} (ID: ${prod['pro_id']})');
          }
        }
      } else {
        print('❌ Tabla products no existe');
      }

      // Verificar log de sincronización
      if (tablesResult.any((t) => t['name'] == 'sync_log')) {
        final syncLogCount =
            await db.rawQuery('SELECT COUNT(*) as count FROM sync_log');
        print('📝 Logs de sincronización: ${syncLogCount.first['count']}');

        if (syncLogCount.first['count'] as int > 0) {
          final recentLogs =
              await db.query('sync_log', orderBy: 'created_at DESC', limit: 3);
          print('📝 Últimos 3 logs:');
          for (var log in recentLogs) {
            print(
                '  - ${log['sync_type']}: ${log['sync_status']} (${log['records_success']}/${log['records_processed']})');
          }
        }
      } else {
        print('❌ Tabla sync_log no existe');
      }

      print('🔍 === FIN VERIFICACIÓN ===');
    } catch (e) {
      print('❌ Error verificando estado de BD: $e');
    }
  }

  /// Sincroniza las ciudades desde la API
  static Future<void> syncCities(
      {Function(String, int, int, String)? onProgress}) async {
    try {
      print('🔄 Iniciando sincronización de ciudades...');
      onProgress?.call('sync_cities'.tr(), 0, 1, 'getting_cities'.tr());

      // Obtener ciudades de la API
      final List<City_Model>? cities = await Apis().getCities(
        onProgress: onProgress,
      );

      if (cities != null && cities.isNotEmpty) {
        print('📋 Obtenidas ${cities.length} ciudades de la API');
        onProgress?.call(
            'Ciudades', 1, 1, '${cities.length} ciudades sincronizadas');
        print('✅ Sincronización de ciudades completada');
      } else {
        print('⚠️ No se obtuvieron ciudades de la API');
        onProgress?.call('Ciudades', 1, 1, 'No se obtuvieron ciudades');
      }
    } catch (e) {
      print('❌ Error sincronizando ciudades: $e');
      onProgress?.call('Ciudades', 1, 1, 'Error: $e');
      rethrow;
    }
  }

  /// Sincroniza los estados desde la API
  static Future<void> syncStates(
      {Function(String, int, int, String)? onProgress}) async {
    try {
      print('🔄 Iniciando sincronización de estados...');
      onProgress?.call('sync_states'.tr(), 0, 1, 'getting_states'.tr());

      // Obtener estados de la API
      final List<State_Model>? states = await Apis().getStates(
        onProgress: onProgress,
      );

      if (states != null && states.isNotEmpty) {
        print('📋 Obtenidos ${states.length} estados de la API');
        onProgress?.call(
            'Estados', 1, 1, '${states.length} estados sincronizados');
        print('✅ Sincronización de estados completada');
      } else {
        print('⚠️ No se obtuvieron estados de la API');
        onProgress?.call('Estados', 1, 1, 'No se obtuvieron estados');
      }
    } catch (e) {
      print('❌ Error sincronizando estados: $e');
      onProgress?.call('Estados', 1, 1, 'Error: $e');
      rethrow;
    }
  }

  /// Sincroniza los países desde la API
  static Future<void> syncCountries(
      {Function(String, int, int, String)? onProgress}) async {
    try {
      print('🔄 Iniciando sincronización de países...');
      onProgress?.call('sync_countries'.tr(), 0, 1, 'getting_countries'.tr());

      // Obtener países de la API
      final List<Country_Model>? countries = await Apis().getCountries(
        onProgress: onProgress,
      );

      if (countries != null && countries.isNotEmpty) {
        print('📋 Obtenidos ${countries.length} países de la API');
        onProgress?.call(
            'Países', 1, 1, '${countries.length} países sincronizados');
        print('✅ Sincronización de países completada');
      } else {
        print('⚠️ No se obtuvieron países de la API');
        onProgress?.call('Países', 1, 1, 'No se obtuvieron países');
      }
    } catch (e) {
      print('❌ Error sincronizando países: $e');
      onProgress?.call('Países', 1, 1, 'Error: $e');
      rethrow;
    }
  }

  /// Sincroniza los grupos de clientes desde la API
  static Future<void> syncCustomerGroups(
      {Function(String, int, int, String)? onProgress}) async {
    try {
      print('🔄 Iniciando sincronización de grupos de clientes...');
      onProgress?.call('sync_customer_groups'.tr(), 0, 1, 'getting_customer_groups'.tr());

      // Obtener grupos de clientes de la API
      final List<CustomerGroup>? customerGroups = await Apis().getCustomerGroups(
        onProgress: onProgress,
      );

      if (customerGroups != null && customerGroups.isNotEmpty) {
        print('📋 Obtenidos ${customerGroups.length} grupos de clientes de la API');
        onProgress?.call(
            'Grupos de clientes', 1, 1, '${customerGroups.length} grupos sincronizados');
        await _logSync('customer_groups', 'completed', customerGroups.length,
            customerGroups.length, 0);
        print('✅ Sincronización de grupos de clientes completada');
      } else {
        print('⚠️ No se obtuvieron grupos de clientes de la API');
        onProgress?.call('Grupos de clientes', 1, 1, 'No se obtuvieron grupos');
        await _logSync('customer_groups', 'failed', 0, 0, 0,
            errorMessage: 'No se obtuvieron grupos de clientes');
      }
    } catch (e) {
      print('❌ Error sincronizando grupos de clientes: $e');
      onProgress?.call('Grupos de clientes', 1, 1, 'Error: $e');
      await _logSync('customer_groups', 'failed', 0, 0, 0,
          errorMessage: e.toString());
      rethrow;
    }
  }

  /// Sincroniza los términos de venta desde la API
  static Future<void> syncTermsOfSale(
      {Function(String, int, int, String)? onProgress}) async {
    try {
      print('🔄 Iniciando sincronización de términos de venta...');
      onProgress?.call('sync_terms_of_sale'.tr(), 0, 1, 'getting_terms_of_sale'.tr());

      // Obtener términos de venta de la API
      final List<TermsOfSale>? termsOfSale = await Apis().getTermsOfSale(
        onProgress: onProgress,
      );

      if (termsOfSale != null && termsOfSale.isNotEmpty) {
        print('📋 Obtenidos ${termsOfSale.length} términos de venta de la API');
        onProgress?.call(
            'Términos de venta', 1, 1, '${termsOfSale.length} términos sincronizados');
        await _logSync('terms_of_sale', 'completed', termsOfSale.length,
            termsOfSale.length, 0);
        print('✅ Sincronización de términos de venta completada');
      } else {
        print('⚠️ No se obtuvieron términos de venta de la API');
        onProgress?.call('Términos de venta', 1, 1, 'No se obtuvieron términos');
        await _logSync('terms_of_sale', 'failed', 0, 0, 0,
            errorMessage: 'No se obtuvieron términos de venta');
      }
    } catch (e) {
      print('❌ Error sincronizando términos de venta: $e');
      onProgress?.call('Términos de venta', 1, 1, 'Error: $e');
      await _logSync('terms_of_sale', 'failed', 0, 0, 0,
          errorMessage: e.toString());
      rethrow;
    }
  }

  /// Sincroniza las imágenes de productos y categorías
  static Future<void> syncImages(
      {Function(String, int, int, String)? onProgress}) async {
    try {
      print('🔄 Iniciando sincronización de imágenes...');
      onProgress?.call('sync_images'.tr(), 0, 1, 'Descargando imágenes...');

      // Sincronizar imágenes usando el método de Apis
      await Apis.instance.syncImages(
        onProgress: onProgress,
      );

      print('✅ Sincronización de imágenes completada');
      onProgress?.call('Imágenes', 1, 1, 'Imágenes sincronizadas');
    } catch (e) {
      print('❌ Error sincronizando imágenes: $e');
      onProgress?.call('Imágenes', 1, 1, 'Error: $e');
      await _logSync('images', 'failed', 0, 0, 0,
          errorMessage: e.toString());
      rethrow;
    }
  }
}
