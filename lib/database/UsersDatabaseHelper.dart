import 'UsersDatabase.dart';

/// Clase helper para operaciones de usuarios logueados
class UsersDatabaseHelper {
  /// Guarda o actualiza un usuario logueado
  static Future<int> saveLoggedUser(Map<String, dynamic> userData) async {
    final db = await UsersDatabase.database;

    // Verificar si el usuario ya existe
    final existing = await db.query('logged_users',
        where: 'user_id = ?', whereArgs: [userData['user_id']]);

    if (existing.isNotEmpty) {
      // Actualizar usuario existente
      return await db.update(
          'logged_users',
          {
            ...userData,
            'updated_at': DateTime.now().toIso8601String(),
          },
          where: 'user_id = ?',
          whereArgs: [userData['user_id']]);
    } else {
      // Insertar nuevo usuario
      return await db.insert('logged_users', {
        ...userData,
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      });
    }
  }

  /// Obtiene todos los usuarios logueados
  static Future<List<Map<String, dynamic>>> getAllLoggedUsers() async {
    final db = await UsersDatabase.database;
    return await db.query('logged_users', orderBy: 'last_login_date DESC');
  }

  /// Obtiene un usuario logueado por ID
  static Future<Map<String, dynamic>?> getLoggedUser(int userId) async {
    final db = await UsersDatabase.database;
    final results = await db
        .query('logged_users', where: 'user_id = ?', whereArgs: [userId]);
    return results.isNotEmpty ? results.first : null;
  }

  /// Obtiene usuarios activos
  static Future<List<Map<String, dynamic>>> getActiveUsers() async {
    final db = await UsersDatabase.database;
    return await db.query('logged_users',
        where: 'is_active = ?',
        whereArgs: [1],
        orderBy: 'last_login_date DESC');
  }

  /// Actualiza la fecha de último login
  static Future<int> updateLastLogin(int userId) async {
    final db = await UsersDatabase.database;

    // Obtener el conteo actual de logins
    final user = await getLoggedUser(userId);
    final currentCount = user?['login_count'] ?? 0;

    return await db.update(
        'logged_users',
        {
          'last_login_date': DateTime.now().toIso8601String(),
          'login_count': currentCount + 1,
          'updated_at': DateTime.now().toIso8601String(),
        },
        where: 'user_id = ?',
        whereArgs: [userId]);
  }

  /// Marca un usuario como inactivo
  static Future<int> deactivateUser(int userId) async {
    final db = await UsersDatabase.database;
    return await db.update(
        'logged_users',
        {
          'is_active': 0,
          'updated_at': DateTime.now().toIso8601String(),
        },
        where: 'user_id = ?',
        whereArgs: [userId]);
  }

  /// Elimina un usuario de la base de datos
  static Future<int> deleteUser(int userId) async {
    final db = await UsersDatabase.database;
    return await db
        .delete('logged_users', where: 'user_id = ?', whereArgs: [userId]);
  }

  /// Deja solo el usuario indicado en logged_users / historial / sesiones.
  static Future<void> keepOnlyUser(int userId) async {
    final db = await UsersDatabase.database;
    if (userId > 0) {
      await db.delete('logged_users',
          where: 'user_id != ?', whereArgs: [userId]);
      await db.delete('login_history',
          where: 'user_id != ?', whereArgs: [userId]);
      await db.delete('active_sessions',
          where: 'user_id != ?', whereArgs: [userId]);
      await db.delete('user_settings',
          where: 'user_id != ?', whereArgs: [userId]);
    } else {
      await db.delete('logged_users');
      await db.delete('login_history');
      await db.delete('active_sessions');
      await db.delete('user_settings');
    }
  }

  /// Registra un login en el historial
  static Future<int> logLogin(int userId,
      {String? loginIp,
      String? deviceInfo,
      bool success = true,
      String? failureReason}) async {
    final db = await UsersDatabase.database;
    return await db.insert('login_history', {
      'user_id': userId,
      'login_date': DateTime.now().toIso8601String(),
      'login_ip': loginIp,
      'device_info': deviceInfo,
      'success': success ? 1 : 0,
      'failure_reason': failureReason,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  /// Obtiene el historial de logins de un usuario
  static Future<List<Map<String, dynamic>>> getLoginHistory(int userId) async {
    final db = await UsersDatabase.database;
    return await db.query('login_history',
        where: 'user_id = ?', whereArgs: [userId], orderBy: 'login_date DESC');
  }

  /// Obtiene el historial de logins de todos los usuarios
  static Future<List<Map<String, dynamic>>> getAllLoginHistory() async {
    final db = await UsersDatabase.database;
    return await db.query('login_history', orderBy: 'login_date DESC');
  }

  /// Crea una sesión activa
  static Future<int> createActiveSession(int userId, String sessionToken,
      {String? deviceInfo}) async {
    final db = await UsersDatabase.database;
    return await db.insert('active_sessions', {
      'user_id': userId,
      'session_token': sessionToken,
      'login_date': DateTime.now().toIso8601String(),
      'last_activity': DateTime.now().toIso8601String(),
      'device_info': deviceInfo,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  /// Obtiene sesiones activas
  static Future<List<Map<String, dynamic>>> getActiveSessions() async {
    final db = await UsersDatabase.database;
    return await db.query('active_sessions',
        where: 'is_active = ?', whereArgs: [1], orderBy: 'last_activity DESC');
  }

  /// Actualiza la última actividad de una sesión
  static Future<int> updateSessionActivity(String sessionToken) async {
    final db = await UsersDatabase.database;
    return await db.update(
        'active_sessions',
        {
          'last_activity': DateTime.now().toIso8601String(),
        },
        where: 'session_token = ?',
        whereArgs: [sessionToken]);
  }

  /// Cierra una sesión
  static Future<int> closeSession(String sessionToken) async {
    final db = await UsersDatabase.database;
    return await db.update(
        'active_sessions',
        {
          'is_active': 0,
        },
        where: 'session_token = ?',
        whereArgs: [sessionToken]);
  }

  /// Cierra todas las sesiones de un usuario
  static Future<int> closeAllUserSessions(int userId) async {
    final db = await UsersDatabase.database;
    return await db.update(
        'active_sessions',
        {
          'is_active': 0,
        },
        where: 'user_id = ?',
        whereArgs: [userId]);
  }

  /// Guarda configuraciones de usuario
  static Future<int> saveUserSettings(
      int userId, Map<String, dynamic> settings) async {
    final db = await UsersDatabase.database;

    // Verificar si ya existen configuraciones
    final existing = await db
        .query('user_settings', where: 'user_id = ?', whereArgs: [userId]);

    if (existing.isNotEmpty) {
      // Actualizar configuraciones existentes
      return await db.update(
          'user_settings',
          {
            ...settings,
            'updated_at': DateTime.now().toIso8601String(),
          },
          where: 'user_id = ?',
          whereArgs: [userId]);
    } else {
      // Insertar nuevas configuraciones
      return await db.insert('user_settings', {
        'user_id': userId,
        ...settings,
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      });
    }
  }

  /// Obtiene configuraciones de usuario
  static Future<Map<String, dynamic>?> getUserSettings(int userId) async {
    final db = await UsersDatabase.database;
    final results = await db
        .query('user_settings', where: 'user_id = ?', whereArgs: [userId]);
    return results.isNotEmpty ? results.first : null;
  }

  /// Obtiene estadísticas de usuarios
  static Future<Map<String, dynamic>> getUserStats() async {
    final db = await UsersDatabase.database;

    // Total de usuarios
    final totalUsersResult =
        await db.rawQuery('SELECT COUNT(*) as count FROM logged_users');
    final totalUsers = totalUsersResult.first['count'] as int;

    // Usuarios activos
    final activeUsersResult = await db.rawQuery(
        'SELECT COUNT(*) as count FROM logged_users WHERE is_active = 1');
    final activeUsers = activeUsersResult.first['count'] as int;

    // Total de logins
    final totalLoginsResult =
        await db.rawQuery('SELECT COUNT(*) as count FROM login_history');
    final totalLogins = totalLoginsResult.first['count'] as int;

    // Logins exitosos
    final successfulLoginsResult = await db.rawQuery(
        'SELECT COUNT(*) as count FROM login_history WHERE success = 1');
    final successfulLogins = successfulLoginsResult.first['count'] as int;

    // Sesiones activas
    final activeSessionsResult = await db.rawQuery(
        'SELECT COUNT(*) as count FROM active_sessions WHERE is_active = 1');
    final activeSessions = activeSessionsResult.first['count'] as int;

    return {
      'total_users': totalUsers,
      'active_users': activeUsers,
      'total_logins': totalLogins,
      'successful_logins': successfulLogins,
      'active_sessions': activeSessions,
    };
  }

  /// Limpia datos antiguos (usuarios inactivos por más de 30 días)
  static Future<int> cleanOldData() async {
    final db = await UsersDatabase.database;
    final thirtyDaysAgo =
        DateTime.now().subtract(const Duration(days: 30)).toIso8601String();

    // Marcar usuarios inactivos como inactivos
    final result = await db.update(
        'logged_users',
        {
          'is_active': 0,
          'updated_at': DateTime.now().toIso8601String(),
        },
        where: 'last_login_date < ?',
        whereArgs: [thirtyDaysAgo]);

    return result;
  }
}
