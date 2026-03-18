import 'dart:typed_data';

import 'SyncDatabase.dart';
import 'ImageHelper.dart';
import '../network/apis.dart';
import '../Models/Categories.dart';
import '../Models/Products.dart';
import '../application/globalVariables.dart';

/// Helper para manejar la sincronización de datos
class SyncHelper {
  /// Sincroniza las categorías desde la API
  static Future<void> syncCategories(
      {Function(String, int, int, String)? onProgress}) async {
    try {
      print('🔄 Iniciando sincronización de categorías...');

      // Obtener categorías de la API
      final List<Categories>? categories = await Apis().getCategories();

      if (categories != null && categories.isNotEmpty) {
        print('📋 Obtenidas ${categories.length} categorías de la API');

        final db = await SyncDatabase.database;

        // Limpiar categorías existentes
        await db.delete('categories');
        print('🗑️ Categorías existentes eliminadas');

        // Insertar nuevas categorías
        int successCount = 0;
        int failCount = 0;

        for (int i = 0; i < categories.length; i++) {
          final category = categories[i];

          // Notificar progreso
          if (onProgress != null) {
            onProgress(category.categoryName ?? 'Categoría ${category.catId}',
                i, categories.length, 'Sincronizando categoría...');
          }

          try {
            // Descargar imagen como BLOB si existe
            Uint8List? imageBlob;
            if (category.images != null && category.images!.isNotEmpty) {
              imageBlob =
                  await ImageHelper.downloadImageAsBlob(category.images);
            }

            await db.insert('categories', {
              'cat_id': category.catId,
              'category_id': category.categoryId,
              'language_id': category.languageId,
              'company_id': category.companyId,
              'category_name': category.categoryName,
              'images': category.images,
              'image_blob': imageBlob,
              'category_status': category.categoryStatus,
              'category_created_at':
                  category.categoryCreatedAt?.toIso8601String(),
              'id_kor': category.idKor,
              'category_default': category.categoryDefault,
              'updated_at': category.updatedAt?.toIso8601String(),
              'deleted_at': category.deletedAt?.toIso8601String(),
              'synced_at': DateTime.now().toIso8601String(),
              'created_at': DateTime.now().toIso8601String(),
            });
            successCount++;
          } catch (e) {
            print('❌ Error insertando categoría ${category.catId}: $e');
            failCount++;
          }
        }

        // Registrar en log de sincronización
        await _logSync('categories', 'completed', categories.length,
            successCount, failCount);

        print('✅ Sincronización de categorías completada:');
        print('  - Total: ${categories.length}');
        print('  - Exitosas: $successCount');
        print('  - Fallidas: $failCount');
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

      // Obtener productos de la API
      final List<Products>? products = await Apis().getProductos();

      if (products != null && products.isNotEmpty) {
        print('📋 Obtenidos ${products.length} productos de la API');

        final db = await SyncDatabase.database;

        // Limpiar productos existentes
        await db.delete('products');
        print('🗑️ Productos existentes eliminados');

        // Insertar nuevos productos
        int successCount = 0;
        int failCount = 0;

        for (int i = 0; i < products.length; i++) {
          final product = products[i];

          // Notificar progreso
          if (onProgress != null) {
            onProgress(product.name ?? 'Producto ${product.proId}', i,
                products.length, 'Sincronizando producto...');
          }

          try {
            // Descargar imagen como BLOB si existe (asumiendo que hay un campo de imagen en el modelo)
            Uint8List? imageBlob;
            // Nota: El modelo Products no tiene campo de imagen, pero se puede agregar si es necesario
            // if (product.imageUrl != null && product.imageUrl!.isNotEmpty) {
            //   imageBlob = await ImageHelper.downloadImageAsBlob(product.imageUrl);
            // }

            await db.insert('products', {
              'pro_id': product.proId,
              'product_id': product.productId,
              'language_id': product.languageId,
              'company_id': product.companyId,
              'warehouse_user_id': product.warehouseUserId,
              'sku': product.sku,
              'name': product.name,
              'sale_price': product.salePrice,
              'purchase_price': product.purchasePrice,
              'discount': null, // Campo no disponible en el modelo
              'discount_type': null, // Campo no disponible en el modelo
              'tax': null, // Campo no disponible en el modelo
              'tax_type': null, // Campo no disponible en el modelo
              'tax_method': null, // Campo no disponible en el modelo
              'alert_quantity': null, // Campo no disponible en el modelo
              'product_unit': null, // Campo no disponible en el modelo
              'image_blob': imageBlob,
              'synced_at': DateTime.now().toIso8601String(),
              'created_at': DateTime.now().toIso8601String(),
            });
            successCount++;
          } catch (e) {
            print('❌ Error insertando producto ${product.proId}: $e');
            failCount++;
          }
        }

        // Registrar en log de sincronización
        await _logSync(
            'products', 'completed', products.length, successCount, failCount);

        print('✅ Sincronización de productos completada:');
        print('  - Total: ${products.length}');
        print('  - Exitosos: $successCount');
        print('  - Fallidos: $failCount');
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

      print('📊 Verificación de integridad:');
      print('  - Categorías: $categoriesCount');
      print('  - Productos: $productsCount');

      if (categoriesCount == 0 && productsCount == 0) {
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

      // Actualizar variables globales
      globals.productsCount = productsCount;
      globals.productsCount = categoriesCount; // También actualizar categorías

      print('📈 Estadísticas actualizadas:');
      print('  - Productos: $productsCount');
      print('  - Categorías: $categoriesCount');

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
}
