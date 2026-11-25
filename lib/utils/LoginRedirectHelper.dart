import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../db/shared_pref.dart';
import '../database/LoginTracker.dart';
import '../network/apis.dart';
import 'CompanyChatPoller.dart';
import 'SellerGpsTracker.dart';
import 'SessionCleanup.dart';

/// Helper para manejar redirecciones a login cuando el token es inválido
class LoginRedirectHelper {
  /// Redirige a la pantalla de login y limpia los datos
  static Future<void> redirectToLogin(BuildContext context) async {
    try {
      await clearLoginData();

      if (!context.mounted) return;
      Navigator.of(context).pushNamedAndRemoveUntil(
        '/login',
        (Route<dynamic> route) => false,
      );
    } catch (e) {
      if (kDebugMode) debugPrint('Error al redirigir a login: $e');
      try {
        if (context.mounted) {
          Navigator.of(context).pushReplacementNamed('/login');
        }
      } catch (e2) {
        if (kDebugMode) debugPrint('Error crítico en navegación: $e2');
      }
    }
  }

  /// Limpia todos los datos de login / sesión
  static Future<void> clearLoginData() async {
    try {
      SellerGpsTracker.instance.stop();
      CompanyChatPoller.instance.stop();
      await SessionCleanup.onLogout();
      await fullvendorsalesmanSharedPref.instance.clearSession();
      try {
        await LoginTracker.clearAllLogins();
      } catch (_) {}
    } catch (e) {
      if (kDebugMode) debugPrint('Error al limpiar datos de login: $e');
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
