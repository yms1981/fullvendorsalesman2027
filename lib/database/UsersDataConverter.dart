import '../Models/LoginDataModel.dart';

/// Clase para convertir datos de LoginDataModel a formato de base de datos de usuarios
class UsersDataConverter {
  /// Convierte LoginDataModel a formato para la tabla logged_users
  static Map<String, dynamic> toLoggedUserMap(LoginDataModel loginData) {
    return {
      'user_id': loginData.user?.id ?? 0,
      'user_name': loginData.user?.name ?? '',
      'user_email': loginData.user?.email ?? '',
      'user_token': loginData.user?.token,
      'company_id': loginData.companies?.isNotEmpty == true
          ? loginData.companies!.first.companyId
          : null,
      'company_name': loginData.companies?.isNotEmpty == true
          ? loginData.companies!.first.name
          : null,
      'language_id': loginData.user?.languageId,
      'last_login_date': DateTime.now().toIso8601String(),
      'login_count': 1,
      'is_active': 1,
    };
  }

  /// Convierte LoginDataModel a formato para la tabla login_history
  static Map<String, dynamic> toLoginHistoryMap(
    LoginDataModel loginData, {
    String? loginIp,
    String? deviceInfo,
    bool success = true,
    String? failureReason,
  }) {
    return {
      'user_id': loginData.user?.id ?? 0,
      'login_date': DateTime.now().toIso8601String(),
      'login_ip': loginIp,
      'device_info': deviceInfo,
      'success': success ? 1 : 0,
      'failure_reason': failureReason,
    };
  }

  /// Convierte LoginDataModel a formato para la tabla active_sessions
  static Map<String, dynamic> toActiveSessionMap(
    LoginDataModel loginData,
    String sessionToken, {
    String? deviceInfo,
  }) {
    return {
      'user_id': loginData.user?.id ?? 0,
      'session_token': sessionToken,
      'login_date': DateTime.now().toIso8601String(),
      'last_activity': DateTime.now().toIso8601String(),
      'device_info': deviceInfo,
    };
  }

  /// Convierte LoginDataModel a formato para la tabla user_settings
  static Map<String, dynamic> toUserSettingsMap(
    LoginDataModel loginData, {
    bool rememberLogin = false,
    bool autoLogin = false,
    String? languagePreference,
    String? themePreference,
    bool notificationsEnabled = true,
  }) {
    return {
      'user_id': loginData.user?.id ?? 0,
      'remember_login': rememberLogin ? 1 : 0,
      'auto_login': autoLogin ? 1 : 0,
      'language_preference':
          languagePreference ?? loginData.user?.languageId?.toString(),
      'theme_preference': themePreference,
      'notifications_enabled': notificationsEnabled ? 1 : 0,
    };
  }

  /// Obtiene información del dispositivo (simplificada)
  static String getDeviceInfo() {
    // En una implementación real, aquí se obtendría información del dispositivo
    return 'Flutter App - ${DateTime.now().toIso8601String()}';
  }

  /// Obtiene la IP del usuario (simplificada)
  static String? getLoginIp() {
    // En una implementación real, aquí se obtendría la IP real del usuario
    return '127.0.0.1'; // IP local para desarrollo
  }

  /// Genera un token de sesión único
  static String generateSessionToken() {
    return 'session_${DateTime.now().millisecondsSinceEpoch}_${(DateTime.now().microsecondsSinceEpoch % 1000)}';
  }

  /// Valida si un usuario tiene acceso al módulo salesman
  static bool hasSalesmanAccess(LoginDataModel loginData) {
    return loginData.appAccess?.salesman?.access == true;
  }

  /// Obtiene el nombre completo del usuario
  static String getUserFullName(LoginDataModel loginData) {
    return loginData.user?.name ?? 'Usuario';
  }

  /// Obtiene el email del usuario
  static String getUserEmail(LoginDataModel loginData) {
    return loginData.user?.email ?? '';
  }

  /// Obtiene el ID del usuario
  static int getUserId(LoginDataModel loginData) {
    return loginData.user?.id ?? 0;
  }

  /// Obtiene el ID de la compañía principal
  static int? getPrimaryCompanyId(LoginDataModel loginData) {
    if (loginData.companies?.isNotEmpty == true) {
      return loginData.companies!.first.companyId;
    }
    return null;
  }

  /// Obtiene el nombre de la compañía principal
  static String? getPrimaryCompanyName(LoginDataModel loginData) {
    if (loginData.companies?.isNotEmpty == true) {
      return loginData.companies!.first.name;
    }
    return null;
  }

  /// Obtiene el ID del idioma del usuario
  static int? getUserLanguageId(LoginDataModel loginData) {
    return loginData.user?.languageId;
  }

  /// Obtiene el token del usuario
  static String? getUserToken(LoginDataModel loginData) {
    return loginData.user?.token;
  }

  /// Verifica si el usuario tiene token válido
  static bool hasValidToken(LoginDataModel loginData) {
    final token = loginData.user?.token;
    return token != null && token.isNotEmpty;
  }

  /// Obtiene información resumida del usuario para mostrar
  static Map<String, dynamic> getUserSummary(LoginDataModel loginData) {
    return {
      'id': getUserId(loginData),
      'name': getUserFullName(loginData),
      'email': getUserEmail(loginData),
      'company_id': getPrimaryCompanyId(loginData),
      'company_name': getPrimaryCompanyName(loginData),
      'language_id': getUserLanguageId(loginData),
      'has_salesman_access': hasSalesmanAccess(loginData),
      'has_valid_token': hasValidToken(loginData),
      'login_date': DateTime.now().toIso8601String(),
    };
  }
}
