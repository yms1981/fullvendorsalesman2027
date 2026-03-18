import 'DatabaseHelper.dart';
import 'LoginDataConverter.dart';
import '../Models/LoginDataModel.dart';
import '../Models/User.dart';
import '../Models/AppAccess.dart';
import '../Models/Company.dart';

/// Ejemplo de cómo usar la funcionalidad de datos de login
class LoginDataExample {
  /// Ejemplo de cómo guardar datos de login
  static Future<void> saveLoginDataExample() async {
    try {
      // Crear un LoginDataModel de ejemplo
      final loginData = LoginDataModel(
        user: User(
          id: 123,
          name: 'Juan Pérez',
          email: 'juan@example.com',
          token: 'abc123token',
          languageId: 1,
          emailVerifiedAt: DateTime.now(),
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
        appAccess: AppAccess(
          admin: AdminAccess(access: true),
          company: CompanyAccess(access: true),
          marketplace: MarketplaceAccess(access: false),
          warehouse: WarehouseAccess(access: true),
          salesman: SalesmanAccess(access: true),
        ),
        companies: [
          Company(
            companyId: 456,
            name: 'Mi Empresa S.A.',
            roles: Roles(
              type: 'admin',
              abilities: ['read', 'write', 'delete'],
            ),
          ),
        ],
      );

      // Convertir a formato de base de datos
      final loginDataMap = LoginDataConverter.toDatabaseMap(loginData);

      // Guardar en la base de datos
      final id = await DatabaseHelper.saveLoginData(loginDataMap);
      print('Datos de login guardados con ID: $id');
    } catch (e) {
      print('Error guardando datos de login: $e');
    }
  }

  /// Ejemplo de cómo obtener datos de login
  static Future<void> getLoginDataExample() async {
    try {
      final userId = 123;

      // Obtener datos de login del usuario
      final loginData = await DatabaseHelper.getLoginData(userId);

      if (loginData != null) {
        print('=== DATOS DE LOGIN ENCONTRADOS ===');
        print('Usuario: ${loginData['user_name']}');
        print('Email: ${loginData['user_email']}');
        print('Token: ${loginData['user_token']}');
        print('Admin Access: ${loginData['app_access_admin'] == 1}');
        print('Company Access: ${loginData['app_access_company'] == 1}');
        print('Warehouse Access: ${loginData['app_access_warehouse'] == 1}');
        print('Salesman Access: ${loginData['app_access_salesman'] == 1}');
        print('Company: ${loginData['company_name']}');
        print('Login Timestamp: ${loginData['login_timestamp']}');

        // Convertir de vuelta a LoginDataModel
        final loginDataModel = LoginDataConverter.fromDatabaseMap(loginData);
        if (loginDataModel != null) {
          print('\n=== CONVERTIDO A LOGINDATAMODEL ===');
          print('User ID: ${loginDataModel.user?.id}');
          print('User Name: ${loginDataModel.user?.name}');
          print('Has Admin Access: ${loginDataModel.hasAdminAccess}');
          print('Has Warehouse Access: ${loginDataModel.hasWarehouseAccess}');
        }
      } else {
        print('No se encontraron datos de login para el usuario $userId');
      }
    } catch (e) {
      print('Error obteniendo datos de login: $e');
    }
  }

  /// Ejemplo de cómo obtener todos los datos de login
  static Future<void> getAllLoginDataExample() async {
    try {
      final allLoginData = await DatabaseHelper.getAllLoginData();

      print('=== TODOS LOS DATOS DE LOGIN ===');
      print('Total de registros: ${allLoginData.length}');

      for (var data in allLoginData) {
        print('\n--- Usuario: ${data['user_name']} ---');
        print('Email: ${data['user_email']}');
        print('Último login: ${data['login_timestamp']}');
        print('Company: ${data['company_name']}');
      }
    } catch (e) {
      print('Error obteniendo todos los datos de login: $e');
    }
  }

  /// Ejemplo de cómo actualizar timestamp de login
  static Future<void> updateLoginTimestampExample() async {
    try {
      final userId = 123;

      // Actualizar timestamp de login
      final result = await DatabaseHelper.updateLoginTimestamp(userId);

      if (result > 0) {
        print('Timestamp de login actualizado para usuario $userId');
      } else {
        print('No se encontró el usuario $userId para actualizar');
      }
    } catch (e) {
      print('Error actualizando timestamp: $e');
    }
  }

  /// Ejemplo de cómo eliminar datos de login
  static Future<void> deleteLoginDataExample() async {
    try {
      final userId = 123;

      // Eliminar datos de login
      final result = await DatabaseHelper.deleteLoginData(userId);

      if (result > 0) {
        print('Datos de login eliminados para usuario $userId');
      } else {
        print('No se encontraron datos para eliminar del usuario $userId');
      }
    } catch (e) {
      print('Error eliminando datos de login: $e');
    }
  }

  /// Ejemplo de cómo obtener datos específicos del usuario
  static Future<void> getUserSpecificDataExample() async {
    try {
      final userId = 123;
      final loginData = await DatabaseHelper.getLoginData(userId);

      if (loginData != null) {
        // Obtener solo datos del usuario
        final userData = LoginDataConverter.getUserDataFromDatabase(loginData);
        print('=== DATOS DEL USUARIO ===');
        print('ID: ${userData?['id']}');
        print('Name: ${userData?['name']}');
        print('Email: ${userData?['email']}');
        print('Token: ${userData?['token']}');

        // Obtener solo accesos
        final appAccess =
            LoginDataConverter.getAppAccessFromDatabase(loginData);
        print('\n=== ACCESOS ===');
        print('Admin: ${appAccess?['admin']?['access']}');
        print('Company: ${appAccess?['company']?['access']}');
        print('Warehouse: ${appAccess?['warehouse']?['access']}');
        print('Salesman: ${appAccess?['salesman']?['access']}');

        // Obtener solo datos de la empresa
        final companyData =
            LoginDataConverter.getCompanyDataFromDatabase(loginData);
        print('\n=== DATOS DE LA EMPRESA ===');
        print('Company ID: ${companyData?['company_id']}');
        print('Company Name: ${companyData?['name']}');
        print('Roles Type: ${companyData?['roles']?['type']}');
        print('Abilities: ${companyData?['roles']?['abilities']}');
      }
    } catch (e) {
      print('Error obteniendo datos específicos: $e');
    }
  }

  /// Ejemplo completo de uso
  static Future<void> runCompleteExample() async {
    print('=== INICIANDO EJEMPLO COMPLETO DE DATOS DE LOGIN ===');

    await saveLoginDataExample();
    await getLoginDataExample();
    await getAllLoginDataExample();
    await updateLoginTimestampExample();
    await getUserSpecificDataExample();
    // await deleteLoginDataExample(); // Descomenta para probar eliminación

    print('\n=== EJEMPLO COMPLETADO ===');
  }
}
