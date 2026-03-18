import 'package:flutter/material.dart';
import 'SyncScreen.dart';

/// Helper para navegar a la pantalla de sincronización
class SyncNavigationHelper {
  /// Navega a la pantalla de sincronización y ejecuta el proceso
  static Future<void> navigateToSyncScreen(BuildContext context) async {
    // Navegar a la pantalla de sincronización
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const SyncScreen(),
      ),
    );
  }

  /// Navega a la pantalla de sincronización con callback
  static Future<void> navigateToSyncScreenWithCallback(
    BuildContext context,
    VoidCallback? onComplete,
  ) async {
    // Navegar a la pantalla de sincronización
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const SyncScreen(),
      ),
    );

    // Ejecutar callback si se proporciona
    if (onComplete != null) {
      onComplete();
    }
  }

  /// Navega a la pantalla de sincronización y retorna el resultado
  static Future<bool> navigateToSyncScreenWithResult(
      BuildContext context) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => const SyncScreen(),
      ),
    );

    return result ?? false;
  }
}
