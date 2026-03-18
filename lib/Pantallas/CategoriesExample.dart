import '../network/apis.dart';
import '../Models/Categories.dart';

/// Ejemplo de uso de la funcionalidad de categorías en HomeScreen
class CategoriesExample {
  /// Ejemplo de cómo usar el método getCategories en HomeScreen
  static Future<void> loadCategoriesInHomeScreen() async {
    try {
      print('🔄 Cargando categorías en HomeScreen...');

      // Llamar al método getCategories
      final List<Categories>? categories = await Apis().getCategories();

      if (categories != null && categories.isNotEmpty) {
        print('✅ Categorías cargadas exitosamente: ${categories.length}');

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

        // Simular uso en interfaz
        print('🎨 Simulando uso en HomeScreen...');

        // Mostrar estadísticas
        final activeCategories =
            categories.where((c) => c.categoryStatus == 'active').length;
        final inactiveCategories =
            categories.where((c) => c.categoryStatus == 'inactive').length;

        print('📊 Estadísticas para HomeScreen:');
        print('Total categorías: ${categories.length}');
        print('Categorías activas: $activeCategories');
        print('Categorías inactivas: $inactiveCategories');

        // Simular creación de widgets
        print('🔧 Creando widgets para HomeScreen...');
        for (final category in categories) {
          final widgetInfo = {
            'title': category.categoryName ?? 'Sin nombre',
            'id': category.catId ?? 0,
            'isActive': category.categoryStatus == 'active',
            'imageUrl': category.images,
            'companyId': category.companyId,
            'status': category.categoryStatus,
          };

          print('Widget creado: $widgetInfo');
        }
      } else {
        print('❌ No se pudieron cargar las categorías o la lista está vacía');
      }
    } catch (e) {
      print('❌ Error cargando categorías en HomeScreen: $e');
    }
  }

  /// Ejemplo de cómo manejar estados de carga
  static Future<void> handleLoadingStates() async {
    print('🔄 Simulando estados de carga en HomeScreen...');

    // Estado de carga
    print('⏳ Estado: Cargando...');
    // En HomeScreen: _isLoading = true

    try {
      final List<Categories>? categories = await Apis().getCategories();

      if (categories != null && categories.isNotEmpty) {
        // Estado exitoso
        print('✅ Estado: Categorías cargadas (${categories.length})');
        // En HomeScreen: _isLoading = false, _categories = categories

        // Simular actualización de UI
        print('🎨 Actualizando interfaz de usuario...');
        print('  - Mostrando ${categories.length} categorías en grid');
        print('  - Actualizando contador en header');
        print('  - Habilitando botón de refresh');
      } else {
        // Estado vacío
        print('📭 Estado: Lista vacía');
        // En HomeScreen: _isLoading = false, _categories = []

        print('🎨 Mostrando mensaje de "No hay categorías"');
      }
    } catch (e) {
      // Estado de error
      print('❌ Estado: Error - $e');
      // En HomeScreen: _isLoading = false, _errorMessage = e.toString()

      print('🎨 Mostrando pantalla de error con botón de reintentar');
    }
  }

  /// Ejemplo de cómo usar el botón de refresh
  static Future<void> handleRefreshButton() async {
    print('🔄 Simulando uso del botón de refresh...');

    // Simular tap en botón de refresh
    print('👆 Usuario presiona botón de refresh');

    // Simular llamada a _loadCategories()
    print('🔄 Ejecutando _loadCategories()...');

    try {
      final List<Categories>? categories = await Apis().getCategories();

      if (categories != null && categories.isNotEmpty) {
        print('✅ Refresh exitoso: ${categories.length} categorías');

        // Simular actualización de UI
        print('🎨 Actualizando interfaz después del refresh:');
        print('  - Limpiando lista anterior');
        print('  - Cargando nuevas categorías');
        print('  - Actualizando grid');
        print('  - Mostrando mensaje de éxito');
      } else {
        print('📭 Refresh completado: Lista vacía');
      }
    } catch (e) {
      print('❌ Error en refresh: $e');
      print('🎨 Mostrando mensaje de error');
    }
  }

  /// Ejemplo de cómo mostrar categorías en grid
  static Future<void> displayCategoriesInGrid() async {
    try {
      final List<Categories>? categories = await Apis().getCategories();

      if (categories != null && categories.isNotEmpty) {
        print('🎨 Simulando grid de categorías en HomeScreen...');

        // Simular configuración del grid
        final crossAxisCount = 2;
        final totalRows = (categories.length / crossAxisCount).ceil();

        print('📱 Configuración del grid:');
        print('  - Columnas: $crossAxisCount');
        print('  - Filas: $totalRows');
        print('  - Total categorías: ${categories.length}');

        // Simular creación de cada card
        for (int i = 0; i < categories.length; i++) {
          final category = categories[i];
          final row = (i / crossAxisCount).floor();
          final col = i % crossAxisCount;

          print('📦 Card ${i + 1} (Fila $row, Columna $col):');
          print('  - Título: ${category.categoryName}');
          print('  - Estado: ${category.categoryStatus}');
          print('  - ID: ${category.catId}');
          print('  - Color: ${_getCategoryColor(category.catId ?? 0)}');
          print('  - Icono: ${_getCategoryIcon(category.catId ?? 0)}');
        }

        // Simular scroll y interacciones
        print('📱 Interacciones del grid:');
        print('  - Scroll vertical habilitado');
        print('  - Tap en card muestra detalles');
        print('  - Long press para opciones');
        print('  - Pull to refresh disponible');
      }
    } catch (e) {
      print('❌ Error mostrando grid: $e');
    }
  }

  /// Obtener color para categoría
  static String _getCategoryColor(int categoryId) {
    final colors = [
      'primary',
      'success',
      'warning',
      'accent',
      'purple',
      'teal',
      'orange',
      'pink'
    ];
    return colors[categoryId % colors.length];
  }

  /// Obtener icono para categoría
  static String _getCategoryIcon(int categoryId) {
    final icons = [
      'category',
      'devices',
      'checkroom',
      'home',
      'sports',
      'book',
      'toys',
      'store'
    ];
    return icons[categoryId % icons.length];
  }

  /// Ejemplo completo de integración en HomeScreen
  static Future<void> runCompleteHomeScreenExample() async {
    print('=== Ejemplo completo de categorías en HomeScreen ===');
    print('');

    // 1. Cargar categorías
    await loadCategoriesInHomeScreen();
    print('');

    // 2. Manejar estados
    await handleLoadingStates();
    print('');

    // 3. Usar botón refresh
    await handleRefreshButton();
    print('');

    // 4. Mostrar en grid
    await displayCategoriesInGrid();
    print('');

    print('=== Fin del ejemplo ===');
  }
}
