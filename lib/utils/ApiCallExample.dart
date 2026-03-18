import 'package:flutter/material.dart';
import '../network/apis.dart';
import 'LoginRedirectHelper.dart';

/// Ejemplo de cómo manejar llamadas a APIs con redirección automática a login
class ApiCallExample {
  /// Ejemplo de llamada a API con manejo de redirección a login
  static Future<void> exampleApiCall(BuildContext context) async {
    try {
      // Hacer llamada a API (automáticamente verificará el token)
      final response = await Apis().get('some-endpoint');

      // Procesar respuesta
      print('Respuesta exitosa: $response');
    } catch (e) {
      print('Error en llamada API: $e');

      // Manejar redirección a login si es necesario
      await LoginRedirectHelper.handleTokenException(context, e);
    }
  }

  /// Ejemplo de llamada a API con manejo específico de errores
  static Future<Map<String, dynamic>?> safeApiCall(
    BuildContext context,
    String endpoint, {
    Map<String, dynamic>? data,
  }) async {
    try {
      final response = await Apis().post(endpoint, data: data);
      return response as Map<String, dynamic>?;
    } catch (e) {
      print('Error en API call: $e');

      // Verificar si es un error de token
      if (e.toString().contains('Token inválido - Redirigir a login')) {
        await LoginRedirectHelper.redirectToLogin(context);
        return null;
      }

      // Re-lanzar otros errores
      rethrow;
    }
  }
}
