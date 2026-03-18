import 'UsersDatabase.dart';
import 'UsersDatabaseHelper.dart';
import 'UsersDataConverter.dart';
import '../Models/LoginDataModel.dart';
import '../Models/User.dart';
import '../Models/AppAccess.dart';
import '../Models/Company.dart';

/// Ejemplos de uso de la base de datos de usuarios logueados
class UsersDatabaseExample {
  /// Ejemplo de cómo guardar un usuario logueado
  static Future<void> saveLoggedUserExample() async {
    // Simular datos de login
    final loginData = LoginDataModel(
      user: User(
        id: 1,
        name: 'Juan Pérez',
        email: 'juan@example.com',
        token: 'token123',
        languageId: 1,
      ),
      appAccess: AppAccess(
        salesman: SalesmanAccess(access: true),
      ),
      companies: [
        Company(
          companyId: 1,
          name: 'Mi Empresa',
        ),
      ],
    );

    try {
      // Convertir y guardar usuario
      final loggedUserMap = UsersDataConverter.toLoggedUserMap(loginData);
      await UsersDatabaseHelper.saveLoggedUser(loggedUserMap);
      print('Usuario guardado exitosamente');
    } catch (e) {
      print('Error guardando usuario: $e');
    }
  }

  /// Ejemplo de cómo obtener todos los usuarios logueados
  static Future<void> getAllLoggedUsersExample() async {
    try {
      final users = await UsersDatabaseHelper.getAllLoggedUsers();
      print('Usuarios logueados: ${users.length}');

      for (final user in users) {
        print('Usuario: ${user['user_name']} (${user['user_email']})');
        print('Último login: ${user['last_login_date']}');
        print('Conteo de logins: ${user['login_count']}');
        print('Activo: ${user['is_active'] == 1 ? 'Sí' : 'No'}');
        print('---');
      }
    } catch (e) {
      print('Error obteniendo usuarios: $e');
    }
  }

  /// Ejemplo de cómo obtener usuarios activos
  static Future<void> getActiveUsersExample() async {
    try {
      final activeUsers = await UsersDatabaseHelper.getActiveUsers();
      print('Usuarios activos: ${activeUsers.length}');

      for (final user in activeUsers) {
        print('Usuario activo: ${user['user_name']}');
        print('Último login: ${user['last_login_date']}');
      }
    } catch (e) {
      print('Error obteniendo usuarios activos: $e');
    }
  }

  /// Ejemplo de cómo registrar un login en el historial
  static Future<void> logLoginExample() async {
    try {
      await UsersDatabaseHelper.logLogin(
        1, // user_id
        loginIp: '192.168.1.1',
        deviceInfo: 'Android 12 - Samsung Galaxy',
        success: true,
      );
      print('Login registrado en historial');
    } catch (e) {
      print('Error registrando login: $e');
    }
  }

  /// Ejemplo de cómo obtener historial de logins
  static Future<void> getLoginHistoryExample() async {
    try {
      final history = await UsersDatabaseHelper.getLoginHistory(1);
      print('Historial de logins: ${history.length}');

      for (final login in history) {
        print('Fecha: ${login['login_date']}');
        print('IP: ${login['login_ip']}');
        print('Dispositivo: ${login['device_info']}');
        print('Éxito: ${login['success'] == 1 ? 'Sí' : 'No'}');
        print('---');
      }
    } catch (e) {
      print('Error obteniendo historial: $e');
    }
  }

  /// Ejemplo de cómo crear una sesión activa
  static Future<void> createActiveSessionExample() async {
    try {
      final sessionToken = UsersDataConverter.generateSessionToken();
      await UsersDatabaseHelper.createActiveSession(
        1, // user_id
        sessionToken,
        deviceInfo: 'Flutter App - iOS',
      );
      print('Sesión activa creada: $sessionToken');
    } catch (e) {
      print('Error creando sesión: $e');
    }
  }

  /// Ejemplo de cómo obtener sesiones activas
  static Future<void> getActiveSessionsExample() async {
    try {
      final sessions = await UsersDatabaseHelper.getActiveSessions();
      print('Sesiones activas: ${sessions.length}');

      for (final session in sessions) {
        print('Usuario: ${session['user_id']}');
        print('Token: ${session['session_token']}');
        print('Login: ${session['login_date']}');
        print('Última actividad: ${session['last_activity']}');
        print('---');
      }
    } catch (e) {
      print('Error obteniendo sesiones: $e');
    }
  }

  /// Ejemplo de cómo guardar configuraciones de usuario
  static Future<void> saveUserSettingsExample() async {
    try {
      final settings = {
        'remember_login': 1,
        'auto_login': 0,
        'language_preference': 'es',
        'theme_preference': 'dark',
        'notifications_enabled': 1,
      };

      await UsersDatabaseHelper.saveUserSettings(1, settings);
      print('Configuraciones guardadas');
    } catch (e) {
      print('Error guardando configuraciones: $e');
    }
  }

  /// Ejemplo de cómo obtener configuraciones de usuario
  static Future<void> getUserSettingsExample() async {
    try {
      final settings = await UsersDatabaseHelper.getUserSettings(1);
      if (settings != null) {
        print('Configuraciones del usuario:');
        print(
            'Recordar login: ${settings['remember_login'] == 1 ? 'Sí' : 'No'}');
        print('Auto login: ${settings['auto_login'] == 1 ? 'Sí' : 'No'}');
        print('Idioma: ${settings['language_preference']}');
        print('Tema: ${settings['theme_preference']}');
        print(
            'Notificaciones: ${settings['notifications_enabled'] == 1 ? 'Sí' : 'No'}');
      } else {
        print('No se encontraron configuraciones para el usuario');
      }
    } catch (e) {
      print('Error obteniendo configuraciones: $e');
    }
  }

  /// Ejemplo de cómo obtener estadísticas de usuarios
  static Future<void> getUserStatsExample() async {
    try {
      final stats = await UsersDatabaseHelper.getUserStats();
      print('Estadísticas de usuarios:');
      print('Total usuarios: ${stats['total_users']}');
      print('Usuarios activos: ${stats['active_users']}');
      print('Total logins: ${stats['total_logins']}');
      print('Logins exitosos: ${stats['successful_logins']}');
      print('Sesiones activas: ${stats['active_sessions']}');
    } catch (e) {
      print('Error obteniendo estadísticas: $e');
    }
  }

  /// Ejemplo de cómo actualizar último login
  static Future<void> updateLastLoginExample() async {
    try {
      await UsersDatabaseHelper.updateLastLogin(1);
      print('Último login actualizado');
    } catch (e) {
      print('Error actualizando último login: $e');
    }
  }

  /// Ejemplo de cómo desactivar un usuario
  static Future<void> deactivateUserExample() async {
    try {
      await UsersDatabaseHelper.deactivateUser(1);
      print('Usuario desactivado');
    } catch (e) {
      print('Error desactivando usuario: $e');
    }
  }

  /// Ejemplo de cómo cerrar una sesión
  static Future<void> closeSessionExample() async {
    try {
      final sessions = await UsersDatabaseHelper.getActiveSessions();
      if (sessions.isNotEmpty) {
        final sessionToken = sessions.first['session_token'] as String;
        await UsersDatabaseHelper.closeSession(sessionToken);
        print('Sesión cerrada: $sessionToken');
      } else {
        print('No hay sesiones activas');
      }
    } catch (e) {
      print('Error cerrando sesión: $e');
    }
  }

  /// Ejemplo de cómo limpiar datos antiguos
  static Future<void> cleanOldDataExample() async {
    try {
      final result = await UsersDatabaseHelper.cleanOldData();
      print('Datos antiguos limpiados: $result registros actualizados');
    } catch (e) {
      print('Error limpiando datos: $e');
    }
  }

  /// Ejemplo de cómo obtener información de la base de datos
  static Future<void> getDatabaseInfoExample() async {
    try {
      final info = await UsersDatabase.getDatabaseInfo();
      print('Información de la base de datos:');
      print('Nombre: ${info['database_name']}');
      print('Versión: ${info['version']}');
      print('Tablas: ${info['tables_count']}');
      print('Lista de tablas: ${info['tables']}');
    } catch (e) {
      print('Error obteniendo información: $e');
    }
  }

  /// Ejemplo completo de uso
  static Future<void> runCompleteExample() async {
    print('=== Ejemplo completo de base de datos de usuarios ===');

    // 1. Obtener información de la base de datos
    await getDatabaseInfoExample();
    print('');

    // 2. Guardar un usuario
    await saveLoggedUserExample();
    print('');

    // 3. Obtener todos los usuarios
    await getAllLoggedUsersExample();
    print('');

    // 4. Registrar un login
    await logLoginExample();
    print('');

    // 5. Crear una sesión activa
    await createActiveSessionExample();
    print('');

    // 6. Guardar configuraciones
    await saveUserSettingsExample();
    print('');

    // 7. Obtener estadísticas
    await getUserStatsExample();
    print('');

    print('=== Fin del ejemplo ===');
  }
}
