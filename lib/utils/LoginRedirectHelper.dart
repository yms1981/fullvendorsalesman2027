import 'package:flutter/material.dart';
import '../db/shared_pref.dart';
import '../database/LoginTracker.dart';

/// Helper para manejar redirecciones a login cuando el token es inválido
class LoginRedirectHelper {
  /// Redirige a la pantalla de login y limpia los datos
  static Future<void> redirectToLogin(BuildContext context) async {
    try {
      print('🔄 Redirigiendo a pantalla de login...');

      // Limpiar datos de login
      await _clearLoginData();

      // Navegar a login y limpiar el stack de navegación
      Navigator.of(context).pushNamedAndRemoveUntil(
        '/login', // Asegúrate de que esta ruta esté definida en tu app
        (Route<dynamic> route) => false,
      );

      print('✅ Redirigido a login exitosamente');
    } catch (e) {
      print('❌ Error al redirigir a login: $e');
      // En caso de error, intentar navegación básica
      try {
        Navigator.of(context).pushReplacementNamed('/login');
      } catch (e2) {
        print('❌ Error crítico en navegación: $e2');
      }
    }
  }

  /// Limpia todos los datos de login
  static Future<void> _clearLoginData() async {
    try {
      // Limpiar SharedPreferences
      fullvendorsalesmanSharedPref.instance.userInfo = '';
      fullvendorsalesmanSharedPref.instance.token = '';

      // Limpiar tracking de login
      await LoginTracker.clearAllLogins();

      print('🧹 Datos de login limpiados');
    } catch (e) {
      print('❌ Error al limpiar datos de login: $e');
    }
  }

  /// Maneja excepciones de token inválido
  static Future<void> handleTokenException(
      BuildContext context, dynamic error) async {
    if (error.toString().contains('Token inválido - Redirigir a login')) {
      await redirectToLogin(context);
    }
  }
}
