import 'dart:typed_data';
import 'SyncDatabase.dart';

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
        final blob = result.first['image_blob'];
        if (blob is Uint8List) return blob;
        if (blob is List<int>) return Uint8List.fromList(blob);
      }
      return null;
    } catch (e) {
      print('❌ Error obteniendo imagen de categoría: $e');
      return null;
    }
  }

  /// true si la categoría debe listarse: activa + con productos activos.
  static bool isListableCategory(Map<String, dynamic> category) {
    final name = (category['category_name']?.toString() ?? '')
        .trim()
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u');
    if (name.isEmpty) return false;
    if (name == 'without category' ||
        name == 'sin categoria' ||
        name == 'sin category' ||
        name == 'timeoutcat' ||
        name == 'timeout cat' ||
        name.contains('timeoutcat')) {
      return false;
    }
    final deletedAt = category['deleted_at']?.toString().trim() ?? '';
    if (deletedAt.isNotEmpty &&
        deletedAt.toLowerCase() != 'null' &&
        deletedAt != '0000-00-00' &&
        deletedAt != '0000-00-00 00:00:00') {
      return false;
    }
    final status = (category['category_status'] ?? category['status'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
    if (status.isNotEmpty) {
      const active = {'active', 'enabled', 'enable', '1', 'true', 'on', 'yes'};
      if (!active.contains(status)) return false;
    }
    // Si viene product_count, exigir al menos 1 producto activo.
    if (category.containsKey('product_count')) {
      final raw = category['product_count'];
      final count = raw is int
          ? raw
          : int.tryParse(raw?.toString() ?? '0') ?? 0;
      if (count <= 0) return false;
    }
    return true;
  }

  /// Mismo criterio que la lista de CategoriesTab (activas + con productos).
  static Future<int> countListableCategories() async {
    final list = await getCategoriesWithImages();
    return list.length;
  }

  /// Categorías activas con ≥1 producto activo (catálogo FullVendor).
  static Future<List<Map<String, dynamic>>> getCategoriesWithImages() async {
    try {
      return await SyncDatabase.withBusyRetry(_getCategoriesWithImagesUnlocked);
    } catch (e) {
      print('❌ getCategoriesWithImages: $e');
      return [];
    }
  }

  static Future<List<Map<String, dynamic>>> _getCategoriesWithImagesUnlocked() async {
    try {
      final db = await SyncDatabase.database;
      await SyncDatabase.ensureCategoriesSortOrderColumn();

      List<Map<String, dynamic>> result;
      try {
        // Solo productos activos; cat_id principal o cats_id multi.
        // Sin image_blob (OOM). Fotos vía tabla imagenes on-demand.
        result = await db.rawQuery('''
          SELECT 
            c.cat_id,
            c.category_name,
            c.category_status,
            c.images,
            c.imageurl,
            c.sort_order,
            (
              SELECT COUNT(*) FROM products p
              WHERE (
                p.cat_id = c.cat_id
                OR (',' || REPLACE(IFNULL(p.cats_id, ''), ' ', '') || ',')
                    LIKE '%,' || CAST(c.cat_id AS TEXT) || ',%'
              )
              AND LOWER(TRIM(CAST(IFNULL(p.status, '1') AS TEXT))) NOT IN
                ('0', 'false', 'disabled', 'disable', 'inactive', 'no', 'off')
            ) AS product_count
          FROM categories c
          WHERE (
            TRIM(IFNULL(c.category_status, '')) = ''
            OR LOWER(TRIM(c.category_status))
                IN ('active', 'enabled', 'enable', '1', 'true', 'on', 'yes')
          )
          AND (
            SELECT COUNT(*) FROM products p
            WHERE (
              p.cat_id = c.cat_id
              OR (',' || REPLACE(IFNULL(p.cats_id, ''), ' ', '') || ',')
                  LIKE '%,' || CAST(c.cat_id AS TEXT) || ',%'
            )
            AND LOWER(TRIM(CAST(IFNULL(p.status, '1') AS TEXT))) NOT IN
              ('0', 'false', 'disabled', 'disable', 'inactive', 'no', 'off')
          ) > 0
          ORDER BY
            CAST(IFNULL(c.sort_order, 999999) AS INTEGER) ASC,
            c.cat_id ASC
        ''');
      } catch (e) {
        print('⚠️ Query categorías con productos falló: $e — fallback');
        try {
          result = await db.rawQuery('''
            SELECT 
              c.cat_id,
              c.category_name,
              c.category_status,
              c.images,
              c.imageurl,
              c.sort_order,
              (SELECT COUNT(*) FROM products p WHERE p.cat_id = c.cat_id) AS product_count
            FROM categories c
            WHERE (
              TRIM(IFNULL(c.category_status, '')) = ''
              OR LOWER(TRIM(c.category_status))
                  IN ('active', 'enabled', 'enable', '1', 'true', 'on', 'yes')
            )
            AND (SELECT COUNT(*) FROM products p WHERE p.cat_id = c.cat_id) > 0
            ORDER BY
              CAST(IFNULL(c.sort_order, 999999) AS INTEGER) ASC,
              c.cat_id ASC
          ''');
        } catch (e2) {
          print('⚠️ Fallback categorías simple: $e2');
          result = await db.query(
            'categories',
            columns: [
              'cat_id',
              'category_name',
              'category_status',
              'images',
              'imageurl',
              'sort_order',
            ],
          );
        }
      }

      final filtered = result.where(isListableCategory).toList();
      print(
          '📋 Categorías en BD: ${result.length} | activas con productos: ${filtered.length}');
      return filtered;
    } catch (e) {
      print('❌ Error obteniendo categorías: $e');
      return [];
    }
  }

  /// IDs de productos que aún tienen blob legado (no cargar el BLOB).
  static Future<List<Map<String, dynamic>>> getProductsWithImages() async {
    try {
      final db = await SyncDatabase.database;
      final result = await db.query(
        'products',
        columns: ['pro_id', 'name'],
        where: 'image_blob IS NOT NULL',
      );

      print('📦 Productos con image_blob legado: ${result.length}');
      return result;
    } catch (e) {
      print('❌ Error listando productos con imágenes: $e');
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
      return result > 0;
    } catch (e) {
      print('❌ Error actualizando imagen de categoría: $e');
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
      return result > 0;
    } catch (e) {
      print('❌ Error actualizando imagen de producto: $e');
      return false;
    }
  }

  /// Obtiene productos de una categoría con imágenes
  static Future<List<Map<String, dynamic>>> getProductsByCategoryWithImages(
      int catId) async {
    try {
      final db = await SyncDatabase.database;
      final result = await db.query(
        'products',
        where: 'cat_id = ?',
        whereArgs: [catId],
      );
      return result;
    } catch (e) {
      print('❌ Error obteniendo productos por categoría: $e');
      return [];
    }
  }

  /// Estadísticas de imágenes
  static Future<Map<String, int>> getImageStats() async {
    try {
      final db = await SyncDatabase.database;
      final categoriesResult = await db.rawQuery(
          'SELECT COUNT(*) as count FROM categories WHERE image_blob IS NOT NULL');
      final categoriesWithImages = categoriesResult.first['count'] as int;

      final productsResult = await db.rawQuery(
          'SELECT COUNT(*) as count FROM products WHERE image_blob IS NOT NULL');
      final productsWithImages = productsResult.first['count'] as int;

      final totalCategories =
          (await db.rawQuery('SELECT COUNT(*) as count FROM categories'))
              .first['count'] as int;
      final totalProducts =
          (await db.rawQuery('SELECT COUNT(*) as count FROM products'))
              .first['count'] as int;

      return {
        'categories_with_images': categoriesWithImages,
        'products_with_images': productsWithImages,
        'total_categories': totalCategories,
        'total_products': totalProducts,
        'categories_without_images': totalCategories - categoriesWithImages,
        'products_without_images': totalProducts - productsWithImages,
      };
    } catch (e) {
      print('❌ Error obteniendo stats de imágenes: $e');
      return {};
    }
  }

  /// Limpia blobs de imágenes
  static Future<int> clearAllImageBlobs() async {
    try {
      final db = await SyncDatabase.database;
      final categoriesResult = await db.update(
        'categories',
        {'image_blob': null},
      );
      final productsResult = await db.update(
        'products',
        {'image_blob': null},
      );
      final totalCleaned = categoriesResult + productsResult;
      print('🧹 Blobs limpiados: $totalCleaned');
      return totalCleaned;
    } catch (e) {
      print('❌ Error limpiando blobs: $e');
      return 0;
    }
  }

  /// Debug: imprime info de categorías
  static Future<void> debugCategories() async {
    try {
      final db = await SyncDatabase.database;
      final tablesResult = await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE type='table' AND name='categories'");
      print('📋 Tabla categories existe: ${tablesResult.isNotEmpty}');
      if (tablesResult.isEmpty) return;

      final countResult =
          await db.rawQuery('SELECT COUNT(*) as count FROM categories');
      print('📊 Total categorías: ${countResult.first['count']}');

      final sample = await db.query(
        'categories',
        columns: ['cat_id', 'category_name', 'category_status', 'sort_order'],
        limit: 10,
      );
      for (final category in sample) {
        print(
            '  - ${category['category_name']} (ID: ${category['cat_id']}, Status: ${category['category_status']}, order: ${category['sort_order']})');
      }
    } catch (e) {
      print('❌ Error debug categorías: $e');
    }
  }
}
