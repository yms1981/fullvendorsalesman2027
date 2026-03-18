import 'SyncDatabase.dart';
import '../Models/LoginDataModel.dart';

/// Helper para manejar el tracking de login y verificación de token
class LoginTracker {
  static const int _tokenValidityHours = 2;

  /// Registra un nuevo login en la base de datos
  static Future<void> recordLogin(LoginDataModel loginData) async {
    try {
      final db = await SyncDatabase.database;
      final now = DateTime.now();

      // Desactivar todos los logins anteriores
      await db.update(
        'login_tracking',
        {'is_active': 0},
        where: 'user_id = ?',
        whereArgs: [loginData.user?.id],
      );

      // Insertar nuevo login
      await db.insert('login_tracking', {
        'user_id': loginData.user?.id,
        'login_timestamp': now.toIso8601String(),
        'token': loginData.user?.token,
        'is_active': 1,
        'created_at': now.toIso8601String(),
      });

      print('✅ Login registrado: ${now.toIso8601String()}');
    } catch (e) {
      print('❌ Error al registrar login: $e');
      rethrow;
    }
  }

  /// Verifica si el token actual es válido (menos de 2 horas)
  static Future<bool> isTokenValid() async {
    try {
      final db = await SyncDatabase.database;

      // Obtener el último login activo
      final result = await db.query(
        'login_tracking',
        where: 'is_active = 1',
        orderBy: 'login_timestamp DESC',
        limit: 1,
      );

      if (result.isEmpty) {
        print('⚠️ No hay login activo registrado');
        return false;
      }

      final loginRecord = result.first;
      final loginTimestamp =
          DateTime.parse(loginRecord['login_timestamp'] as String);
      final now = DateTime.now();
      final hoursDifference = now.difference(loginTimestamp).inHours;

      print('🕐 Último login: ${loginTimestamp.toIso8601String()}');
      print('🕐 Diferencia: $hoursDifference horas');
      print('⏰ Límite: $_tokenValidityHours horas');

      final isValid = hoursDifference < _tokenValidityHours;
      print(isValid ? '✅ Token válido' : '❌ Token expirado');

      return isValid;
    } catch (e) {
      print('❌ Error al verificar token: $e');
      return false;
    }
  }

  /// Obtiene el último login activo
  static Future<Map<String, dynamic>?> getLastActiveLogin() async {
    try {
      final db = await SyncDatabase.database;

      final result = await db.query(
        'login_tracking',
        where: 'is_active = 1',
        orderBy: 'login_timestamp DESC',
        limit: 1,
      );

      return result.isNotEmpty ? result.first : null;
    } catch (e) {
      print('❌ Error al obtener último login: $e');
      return null;
    }
  }

  /// Limpia los logins antiguos (más de 7 días)
  static Future<void> cleanupOldLogins() async {
    try {
      final db = await SyncDatabase.database;
      final cutoffDate = DateTime.now().subtract(const Duration(days: 7));

      final deletedRows = await db.delete(
        'login_tracking',
        where: 'created_at < ?',
        whereArgs: [cutoffDate.toIso8601String()],
      );

      if (deletedRows > 0) {
        print('🧹 Limpiados $deletedRows logins antiguos');
      }
    } catch (e) {
      print('❌ Error al limpiar logins antiguos: $e');
    }
  }

  /// Verifica si el token necesita ser refrescado
  static Future<bool> needsTokenRefresh() async {
    try {
      final isValid = await isTokenValid();
      return !isValid;
    } catch (e) {
      print('❌ Error al verificar si necesita refresh: $e');
      return true; // En caso de error, asumir que necesita refresh
    }
  }

  /// Limpia todos los logins de la base de datos
  static Future<void> clearAllLogins() async {
    try {
      final db = await SyncDatabase.database;

      final deletedRows = await db.delete('login_tracking');
      print('🧹 Limpiados $deletedRows logins de la base de datos');
    } catch (e) {
      print('❌ Error al limpiar todos los logins: $e');
    }
  }
}
