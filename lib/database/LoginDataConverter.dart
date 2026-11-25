import '../Models/LoginDataModel.dart';
import '../Models/User.dart';
import '../Models/AppAccess.dart';
import '../Models/Company.dart';

/// Clase para convertir LoginDataModel a formato de base de datos
class LoginDataConverter {
  /// Convierte LoginDataModel a un mapa para la base de datos
  static Map<String, dynamic> toDatabaseMap(LoginDataModel loginData) {
    final user = loginData.user;
    final appAccess = loginData.appAccess;
    final companies = loginData.companies;

    // Obtener la primera empresa si existe
    final firstCompany =
        companies != null && companies.isNotEmpty ? companies.first : null;
    final companyRoles = firstCompany?.roles;

    return {
      'user_id': user?.id,
      'user_name': user?.name,
      'user_email': user?.email,
      'user_token': user?.token,
      'user_image': user?.image,
      'user_language_id': user?.languageId,
      'user_email_verified_at': user?.emailVerifiedAt?.toIso8601String(),
      'user_created_at': user?.createdAt?.toIso8601String(),
      'user_updated_at': user?.updatedAt?.toIso8601String(),
      'app_access_admin': appAccess?.admin?.access == true ? 1 : 0,
      'app_access_company': appAccess?.company?.access == true ? 1 : 0,
      'app_access_marketplace': appAccess?.marketplace?.access == true ? 1 : 0,
      'app_access_warehouse': appAccess?.warehouse?.access == true ? 1 : 0,
      'app_access_salesman': appAccess?.salesman?.access == true ? 1 : 0,
      'company_id': firstCompany?.companyId,
      'company_name': firstCompany?.name,
      'company_logo': firstCompany?.logo,
      'company_roles_type': companyRoles?.type,
      'company_roles_abilities': companyRoles?.abilities?.join(','),
      'login_timestamp': DateTime.now().toIso8601String(),
    };
  }

  /// Convierte un mapa de base de datos a LoginDataModel
  static LoginDataModel? fromDatabaseMap(Map<String, dynamic> data) {
    try {
      // Crear User
      final user = User(
        id: data['user_id'],
        name: data['user_name'],
        email: data['user_email'],
        token: data['user_token'],
        image: data['user_image']?.toString(),
        languageId: data['user_language_id'],
        emailVerifiedAt: data['user_email_verified_at'] != null
            ? DateTime.parse(data['user_email_verified_at'])
            : null,
        createdAt: data['user_created_at'] != null
            ? DateTime.parse(data['user_created_at'])
            : null,
        updatedAt: data['user_updated_at'] != null
            ? DateTime.parse(data['user_updated_at'])
            : null,
      );

      // Crear AppAccess
      final appAccess = AppAccess(
        admin: AdminAccess(access: data['app_access_admin'] == 1),
        company: CompanyAccess(access: data['app_access_company'] == 1),
        marketplace:
            MarketplaceAccess(access: data['app_access_marketplace'] == 1),
        warehouse: WarehouseAccess(access: data['app_access_warehouse'] == 1),
        salesman: SalesmanAccess(access: data['app_access_salesman'] == 1),
      );

      // Crear Company
      Company? company;
      if (data['company_id'] != null) {
        final roles = Roles(
          type: data['company_roles_type'],
          abilities: data['company_roles_abilities']?.split(','),
        );

        company = Company(
          companyId: data['company_id'],
          name: data['company_name'],
          logo: data['company_logo']?.toString(),
          roles: roles,
        );
      }

      return LoginDataModel(
        user: user,
        appAccess: appAccess,
        companies: company != null ? [company] : null,
      );
    } catch (e) {
      print('Error convirtiendo datos de base de datos: $e');
      return null;
    }
  }

  /// Obtiene solo los datos del usuario desde la base de datos
  static Map<String, dynamic>? getUserDataFromDatabase(
      Map<String, dynamic> data) {
    return {
      'id': data['user_id'],
      'name': data['user_name'],
      'email': data['user_email'],
      'token': data['user_token'],
      'image': data['user_image'],
      'language_id': data['user_language_id'],
      'email_verified_at': data['user_email_verified_at'],
      'created_at': data['user_created_at'],
      'updated_at': data['user_updated_at'],
    };
  }

  /// Obtiene solo los accesos desde la base de datos
  static Map<String, dynamic>? getAppAccessFromDatabase(
      Map<String, dynamic> data) {
    return {
      'admin': {'access': data['app_access_admin'] == 1},
      'company': {'access': data['app_access_company'] == 1},
      'marketplace': {'access': data['app_access_marketplace'] == 1},
      'warehouse': {'access': data['app_access_warehouse'] == 1},
      'salesman': {'access': data['app_access_salesman'] == 1},
    };
  }

  /// Obtiene solo los datos de la empresa desde la base de datos
  static Map<String, dynamic>? getCompanyDataFromDatabase(
      Map<String, dynamic> data) {
    if (data['company_id'] == null) return null;

    return {
      'company_id': data['company_id'],
      'name': data['company_name'],
      'logo': data['company_logo'],
      'roles': {
        'type': data['company_roles_type'],
        'abilities': data['company_roles_abilities']?.split(','),
      },
    };
  }
}
