import 'apis.dart';
import '../Models/Categories.dart';

/// Ejemplos de uso de la API de categorías
class ApisExample {
  /// Ejemplo de cómo obtener categorías
  static Future<void> getCategoriesExample() async {
    try {
      print('Obteniendo categorías...');

      // Llamar al método getCategories
      final List<Categories>? categories = await Apis().getCategories();

      if (categories != null && categories.isNotEmpty) {
        print('✅ Categorías obtenidas exitosamente: ${categories.length}');

        // Mostrar información de cada categoría
        for (int i = 0; i < categories.length; i++) {
          final category = categories[i];
          print('--- Categoría ${i + 1} ---');
          print('ID: ${category.catId}');
          print('Category ID: ${category.categoryId}');
          print('Nombre: ${category.categoryName}');
          print('Estado: ${category.categoryStatus}');
          print('Compañía ID: ${category.companyId}');
          print('Idioma ID: ${category.languageId}');
          print('Imágenes: ${category.images}');
          print('Creado: ${category.categoryCreatedAt}');
          print('Actualizado: ${category.updatedAt}');
          print('');
        }

        // Mostrar estadísticas
        print('📊 Estadísticas:');
        print('Total categorías: ${categories.length}');

        // Contar categorías por estado
        final activeCategories =
            categories.where((c) => c.categoryStatus == 'active').length;
        final inactiveCategories =
            categories.where((c) => c.categoryStatus == 'inactive').length;

        print('Categorías activas: $activeCategories');
        print('Categorías inactivas: $inactiveCategories');

        // Agrupar por compañía
        final categoriesByCompany = <int, int>{};
        for (final category in categories) {
          if (category.companyId != null) {
            categoriesByCompany[category.companyId!] =
                (categoriesByCompany[category.companyId!] ?? 0) + 1;
          }
        }

        print('Categorías por compañía:');
        categoriesByCompany.forEach((companyId, count) {
          print('  Compañía $companyId: $count categorías');
        });
      } else {
        print('❌ No se pudieron obtener las categorías o la lista está vacía');
      }
    } catch (e) {
      print('❌ Error obteniendo categorías: $e');
    }
  }

  /// Ejemplo de cómo filtrar categorías
  static Future<void> filterCategoriesExample() async {
    try {
      final List<Categories>? categories = await Apis().getCategories();

      if (categories != null && categories.isNotEmpty) {
        print('🔍 Filtrando categorías...');

        // Filtrar categorías activas
        final activeCategories =
            categories.where((c) => c.categoryStatus == 'active').toList();
        print('Categorías activas: ${activeCategories.length}');

        // Filtrar por compañía específica
        final companyCategories =
            categories.where((c) => c.companyId == 1).toList();
        print('Categorías de la compañía 1: ${companyCategories.length}');

        // Filtrar por idioma específico
        final spanishCategories =
            categories.where((c) => c.languageId == 1).toList();
        print('Categorías en español: ${spanishCategories.length}');

        // Buscar categorías que contengan una palabra específica
        final searchTerm = 'electr';
        final searchResults = categories
            .where((c) =>
                c.categoryName
                    ?.toLowerCase()
                    .contains(searchTerm.toLowerCase()) ??
                false)
            .toList();
        print(
            'Categorías que contienen "$searchTerm": ${searchResults.length}');

        // Mostrar resultados de búsqueda
        for (final category in searchResults) {
          print('  - ${category.categoryName}');
        }
      }
    } catch (e) {
      print('❌ Error filtrando categorías: $e');
    }
  }

  /// Ejemplo de cómo manejar errores
  static Future<void> handleErrorsExample() async {
    try {
      print('🔄 Intentando obtener categorías...');

      final List<Categories>? categories = await Apis().getCategories();

      if (categories == null) {
        print('⚠️ La respuesta fue null - posible error de conexión o API');
        return;
      }

      if (categories.isEmpty) {
        print('⚠️ La lista de categorías está vacía');
        return;
      }

      print('✅ Categorías obtenidas correctamente');
    } catch (e) {
      print('❌ Error capturado: $e');

      // Manejar diferentes tipos de errores
      if (e.toString().contains('DioException')) {
        print('🔌 Error de conexión con la API');
      } else if (e.toString().contains('FormatException')) {
        print('📄 Error de formato en la respuesta');
      } else {
        print('❓ Error desconocido');
      }
    }
  }

  /// Ejemplo de cómo usar las categorías en una interfaz
  static Future<void> useCategoriesInUIExample() async {
    try {
      final List<Categories>? categories = await Apis().getCategories();

      if (categories != null && categories.isNotEmpty) {
        print('🎨 Simulando uso en interfaz de usuario...');

        // Simular creación de widgets para cada categoría
        for (int i = 0; i < categories.length; i++) {
          final category = categories[i];

          print('Creando widget para categoría: ${category.categoryName}');

          // Simular propiedades del widget
          final widgetProperties = {
            'title': category.categoryName ?? 'Sin nombre',
            'id': category.catId ?? 0,
            'isActive': category.categoryStatus == 'active',
            'imageUrl': category.images,
            'companyId': category.companyId,
          };

          print('  Propiedades del widget: $widgetProperties');
        }

        // Simular agrupación para mostrar en grid
        final categoriesPerRow = 3;
        final totalRows = (categories.length / categoriesPerRow).ceil();

        print('📱 Grid de categorías:');
        print('  Filas: $totalRows');
        print('  Categorías por fila: $categoriesPerRow');
        print('  Total categorías: ${categories.length}');
      }
    } catch (e) {
      print('❌ Error en ejemplo de UI: $e');
    }
  }

  /// Ejemplo completo de uso
  static Future<void> runCompleteExample() async {
    print('=== Ejemplo completo de API de categorías ===');
    print('');

    // 1. Obtener categorías
    await getCategoriesExample();
    print('');

    // 2. Filtrar categorías
    await filterCategoriesExample();
    print('');

    // 3. Manejar errores
    await handleErrorsExample();
    print('');

    // 4. Usar en interfaz
    await useCategoriesInUIExample();
    print('');

    print('=== Fin del ejemplo ===');
  }
}
