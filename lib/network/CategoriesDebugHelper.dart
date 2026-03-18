import '../Models/Categories.dart';

/// Helper para debuggear problemas con el parseo de categorías
class CategoriesDebugHelper {
  /// Prueba el parseo de una categoría individual
  static void testCategoryParsing(Map<String, dynamic> categoryJson) {
    print('🧪 Probando parseo de categoría:');
    print('📄 JSON: $categoryJson');

    try {
      final category = Categories.fromJson(categoryJson);
      print('✅ Parseo exitoso:');
      print('  - catId: ${category.catId} (${category.catId.runtimeType})');
      print(
          '  - categoryId: ${category.categoryId} (${category.categoryId.runtimeType})');
      print(
          '  - languageId: ${category.languageId} (${category.languageId.runtimeType})');
      print(
          '  - companyId: ${category.companyId} (${category.companyId.runtimeType})');
      print(
          '  - categoryName: ${category.categoryName} (${category.categoryName.runtimeType})');
      print('  - images: ${category.images} (${category.images.runtimeType})');
      print(
          '  - categoryStatus: ${category.categoryStatus} (${category.categoryStatus.runtimeType})');
      print('  - idKor: ${category.idKor} (${category.idKor.runtimeType})');
      print(
          '  - categoryDefault: ${category.categoryDefault} (${category.categoryDefault.runtimeType})');
    } catch (e) {
      print('❌ Error en parseo: $e');
      print('🔍 Tipos de campos problemáticos:');

      // Verificar cada campo individualmente
      categoryJson.forEach((key, value) {
        print('  - $key: $value (${value.runtimeType})');
      });
    }
  }

  /// Prueba el parseo de una lista de categorías
  static void testCategoriesListParsing(List<dynamic> categoriesJson) {
    print('🧪 Probando parseo de lista de categorías:');
    print('📄 Total elementos: ${categoriesJson.length}');

    for (int i = 0; i < categoriesJson.length; i++) {
      print('\n--- Categoría ${i + 1} ---');
      if (categoriesJson[i] is Map<String, dynamic>) {
        testCategoryParsing(categoriesJson[i] as Map<String, dynamic>);
      } else {
        print(
            '❌ Elemento ${i + 1} no es un Map: ${categoriesJson[i].runtimeType}');
      }
    }
  }

  /// Analiza la estructura de la respuesta de la API
  static void analyzeApiResponse(dynamic response) {
    print('🔍 Analizando respuesta de API:');
    print('📄 Tipo: ${response.runtimeType}');

    if (response is List) {
      print('📋 Es una lista con ${response.length} elementos');
      if (response.isNotEmpty) {
        print('🔍 Primer elemento: ${response.first}');
        print('🔍 Tipo del primer elemento: ${response.first.runtimeType}');
      }
    } else if (response is Map<String, dynamic>) {
      print('📋 Es un mapa con claves: ${response.keys.toList()}');
      if (response.containsKey('data')) {
        final data = response['data'];
        print('🔍 Campo data: ${data.runtimeType}');
        if (data is List) {
          print('📋 Data es una lista con ${data.length} elementos');
          if (data.isNotEmpty) {
            print('🔍 Primer elemento de data: ${data.first}');
            print(
                '🔍 Tipo del primer elemento de data: ${data.first.runtimeType}');
          }
        }
      }
    } else {
      print('⚠️ Tipo de respuesta no reconocido: ${response.runtimeType}');
    }
  }

  /// Crea un ejemplo de categoría para pruebas
  static Map<String, dynamic> createTestCategory() {
    return {
      'cat_id': 1,
      'category_id': 'cat_001',
      'language_id': 1,
      'company_id': 1,
      'category_name': 'Electrónicos',
      'images': 'electronics.jpg',
      'category_status': 'active',
      'category_created_at': '2024-01-01T00:00:00Z',
      'id_kor': 'kor_001',
      'category_default': 'default',
      'updated_at': '2024-01-01T00:00:00Z',
      'deleted_at': null,
    };
  }

  /// Crea un ejemplo de categoría con tipos mixtos (int/string)
  static Map<String, dynamic> createTestCategoryWithMixedTypes() {
    return {
      'cat_id': 1,
      'category_id': 123, // int en lugar de string
      'language_id': 1, // int en lugar de string
      'company_id': 1,
      'category_name': 'Electrónicos',
      'images': 'electronics.jpg',
      'category_status': 'active',
      'category_created_at': '2024-01-01T00:00:00Z',
      'id_kor': 456, // int en lugar de string
      'category_default': 'default',
      'updated_at': '2024-01-01T00:00:00Z',
      'deleted_at': null,
    };
  }

  /// Ejecuta todas las pruebas
  static void runAllTests() {
    print('🧪 === Ejecutando pruebas de parseo de categorías ===\n');

    // Prueba 1: Categoría normal
    print('📋 Prueba 1: Categoría con tipos correctos');
    testCategoryParsing(createTestCategory());

    print('\n' + '=' * 50 + '\n');

    // Prueba 2: Categoría con tipos mixtos
    print('📋 Prueba 2: Categoría con tipos mixtos (int/string)');
    testCategoryParsing(createTestCategoryWithMixedTypes());

    print('\n' + '=' * 50 + '\n');

    // Prueba 3: Lista de categorías
    print('📋 Prueba 3: Lista de categorías');
    final testList = [
      createTestCategory(),
      createTestCategoryWithMixedTypes(),
    ];
    testCategoriesListParsing(testList);

    print('\n🧪 === Fin de las pruebas ===');
  }
}
