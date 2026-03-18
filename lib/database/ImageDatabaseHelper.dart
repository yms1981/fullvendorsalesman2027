import 'dart:typed_data';
import 'SyncDatabase.dart';
import 'ImageHelper.dart';

/// Helper para manejar consultas de imágenes BLOB en la base de datos
class ImageDatabaseHelper {
  /// Obtiene la imagen BLOB de una categoría por ID
  static Future<Uint8List?> getCategoryImageBlob(int catId) async {
    try {
      final db = await SyncDatabase.database;
      final result = await db.query(
        'categories',
        columns: ['image_blob'],
        where: 'cat_id = ?',
        whereArgs: [catId],
      );

      if (result.isNotEmpty) {
        final imageBlob = result.first['image_blob'] as Uint8List?;
        if (imageBlob != null && ImageHelper.isValidImageBlob(imageBlob)) {
          print(
              '🖼️ Imagen BLOB encontrada para categoría $catId: ${imageBlob.length} bytes');
          return imageBlob;
        }
      }

      print('❌ No se encontró imagen BLOB para categoría $catId');
      return null;
    } catch (e) {
      print('❌ Error obteniendo imagen BLOB de categoría: $e');
      return null;
    }
  }

  /// Obtiene la imagen BLOB de un producto por ID
  static Future<Uint8List?> getProductImageBlob(int proId) async {
    try {
      final db = await SyncDatabase.database;
      final result = await db.query(
        'products',
        columns: ['image_blob'],
        where: 'pro_id = ?',
        whereArgs: [proId],
      );

      if (result.isNotEmpty) {
        final imageBlob = result.first['image_blob'] as Uint8List?;
        if (imageBlob != null && ImageHelper.isValidImageBlob(imageBlob)) {
          print(
              '🖼️ Imagen BLOB encontrada para producto $proId: ${imageBlob.length} bytes');
          return imageBlob;
        }
      }

      print('❌ No se encontró imagen BLOB para producto $proId');
      return null;
    } catch (e) {
      print('❌ Error obteniendo imagen BLOB de producto: $e');
      return null;
    }
  }

  /// Obtiene todas las categorías con sus imágenes BLOB y conteo de productos
  static Future<List<Map<String, dynamic>>> getCategoriesWithImages() async {
    try {
      final db = await SyncDatabase.database;
      
      // Usar una consulta con subconsulta para contar productos por categoría
      final result = await db.rawQuery('''
        SELECT 
          c.cat_id,
          c.category_name,
          c.category_status,
          c.images,
          c.imageurl,
          c.image_blob,
          (SELECT COUNT(*) FROM products p WHERE p.cat_id = c.cat_id) as product_count
        FROM categories c
        ORDER BY c.category_name ASC
      ''');

      print('📋 Categorías obtenidas: ${result.length}');
      return result;
    } catch (e) {
      print('❌ Error obteniendo categorías: $e');
      return [];
    }
  }

  /// Obtiene todos los productos con sus imágenes BLOB
  static Future<List<Map<String, dynamic>>> getProductsWithImages() async {
    try {
      final db = await SyncDatabase.database;
      final result = await db.query(
        'products',
        columns: ['pro_id', 'name', 'image_blob'],
        where: 'image_blob IS NOT NULL',
      );

      print('📦 Productos con imágenes: ${result.length}');
      return result;
    } catch (e) {
      print('❌ Error obteniendo productos con imágenes: $e');
      return [];
    }
  }

  /// Actualiza la imagen BLOB de una categoría
  static Future<bool> updateCategoryImageBlob(
      int catId, Uint8List imageBlob) async {
    try {
      final db = await SyncDatabase.database;
      final result = await db.update(
        'categories',
        {'image_blob': imageBlob},
        where: 'cat_id = ?',
        whereArgs: [catId],
      );

      if (result > 0) {
        print('✅ Imagen BLOB actualizada para categoría $catId');
        return true;
      } else {
        print('❌ No se pudo actualizar imagen BLOB para categoría $catId');
        return false;
      }
    } catch (e) {
      print('❌ Error actualizando imagen BLOB de categoría: $e');
      return false;
    }
  }

  /// Actualiza la imagen BLOB de un producto
  static Future<bool> updateProductImageBlob(
      int proId, Uint8List imageBlob) async {
    try {
      final db = await SyncDatabase.database;
      final result = await db.update(
        'products',
        {'image_blob': imageBlob},
        where: 'pro_id = ?',
        whereArgs: [proId],
      );

      if (result > 0) {
        print('✅ Imagen BLOB actualizada para producto $proId');
        return true;
      } else {
        print('❌ No se pudo actualizar imagen BLOB para producto $proId');
        return false;
      }
    } catch (e) {
      print('❌ Error actualizando imagen BLOB de producto: $e');
      return false;
    }
  }

  /// Elimina la imagen BLOB de una categoría
  static Future<bool> deleteCategoryImageBlob(int catId) async {
    try {
      final db = await SyncDatabase.database;
      final result = await db.update(
        'categories',
        {'image_blob': null},
        where: 'cat_id = ?',
        whereArgs: [catId],
      );

      if (result > 0) {
        print('🗑️ Imagen BLOB eliminada para categoría $catId');
        return true;
      } else {
        print('❌ No se pudo eliminar imagen BLOB para categoría $catId');
        return false;
      }
    } catch (e) {
      print('❌ Error eliminando imagen BLOB de categoría: $e');
      return false;
    }
  }

  /// Elimina la imagen BLOB de un producto
  static Future<bool> deleteProductImageBlob(int proId) async {
    try {
      final db = await SyncDatabase.database;
      final result = await db.update(
        'products',
        {'image_blob': null},
        where: 'pro_id = ?',
        whereArgs: [proId],
      );

      if (result > 0) {
        print('🗑️ Imagen BLOB eliminada para producto $proId');
        return true;
      } else {
        print('❌ No se pudo eliminar imagen BLOB para producto $proId');
        return false;
      }
    } catch (e) {
      print('❌ Error eliminando imagen BLOB de producto: $e');
      return false;
    }
  }

  /// Obtiene estadísticas de imágenes BLOB
  static Future<Map<String, int>> getImageBlobStats() async {
    try {
      final db = await SyncDatabase.database;

      // Contar categorías con imágenes
      final categoriesResult = await db.rawQuery(
          'SELECT COUNT(*) as count FROM categories WHERE image_blob IS NOT NULL');
      final categoriesWithImages = categoriesResult.first['count'] as int;

      // Contar productos con imágenes
      final productsResult = await db.rawQuery(
          'SELECT COUNT(*) as count FROM products WHERE image_blob IS NOT NULL');
      final productsWithImages = productsResult.first['count'] as int;

      // Contar total de categorías
      final totalCategoriesResult =
          await db.rawQuery('SELECT COUNT(*) as count FROM categories');
      final totalCategories = totalCategoriesResult.first['count'] as int;

      // Contar total de productos
      final totalProductsResult =
          await db.rawQuery('SELECT COUNT(*) as count FROM products');
      final totalProducts = totalProductsResult.first['count'] as int;

      return {
        'categories_with_images': categoriesWithImages,
        'products_with_images': productsWithImages,
        'total_categories': totalCategories,
        'total_products': totalProducts,
        'categories_without_images': totalCategories - categoriesWithImages,
        'products_without_images': totalProducts - productsWithImages,
      };
    } catch (e) {
      print('❌ Error obteniendo estadísticas de imágenes: $e');
      return {};
    }
  }

  /// Limpia imágenes BLOB nulas o inválidas
  static Future<int> cleanupInvalidImageBlobs() async {
    try {
      final db = await SyncDatabase.database;

      // Limpiar categorías con imágenes BLOB nulas o vacías
      final categoriesResult = await db.update(
        'categories',
        {'image_blob': null},
        where: 'image_blob IS NULL OR LENGTH(image_blob) = 0',
      );

      // Limpiar productos con imágenes BLOB nulas o vacías
      final productsResult = await db.update(
        'products',
        {'image_blob': null},
        where: 'image_blob IS NULL OR LENGTH(image_blob) = 0',
      );

      final totalCleaned = categoriesResult + productsResult;
      print('🧹 Imágenes BLOB inválidas limpiadas: $totalCleaned registros');

      return totalCleaned;
    } catch (e) {
      print('❌ Error limpiando imágenes BLOB inválidas: $e');
      return 0;
    }
  }

  /// Método de debug para verificar el estado de la base de datos
  static Future<void> debugDatabaseState() async {
    try {
      final db = await SyncDatabase.database;

      print('🔍 === DEBUG: Estado de la Base de Datos ===');

      // Verificar si la tabla categories existe
      final tablesResult = await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE type='table' AND name='categories'");
      print('📋 Tabla categories existe: ${tablesResult.isNotEmpty}');

      if (tablesResult.isNotEmpty) {
        // Contar categorías
        final countResult =
            await db.rawQuery('SELECT COUNT(*) as count FROM categories');
        final count = countResult.first['count'] as int;
        print('📊 Total de categorías en la base de datos: $count');

        if (count > 0) {
          // Obtener algunas categorías de ejemplo
          final sampleResult = await db.query(
            'categories',
            columns: ['cat_id', 'category_name', 'category_status'],
            limit: 5,
          );
          print('📝 Primeras 5 categorías:');
          for (var category in sampleResult) {
            print(
                '  - ${category['category_name']} (ID: ${category['cat_id']}, Status: ${category['category_status']})');
          }
        }
      }

      print('🔍 === FIN DEBUG ===');
    } catch (e) {
      print('❌ Error en debug de base de datos: $e');
    }
  }
}
