import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'SyncScreen.dart';
import '../database/SyncHelper.dart';

/// Ejemplo de uso del formulario de sincronización
class SyncExample {
  /// Ejemplo de cómo navegar al formulario de sincronización
  static void navigateToSyncScreen(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const SyncScreen(),
      ),
    );
  }

  /// Ejemplo de cómo ejecutar sincronización programáticamente
  static Future<void> executeSyncProgrammatically() async {
    try {
      print('🔄 Ejecutando sincronización programática...');

      // Paso 1: Preparar base de datos
      print('📋 Paso 1: Preparando base de datos...');
      await SyncHelper.syncCategories();

      // Paso 2: Sincronizar categorías
      print('📋 Paso 2: Sincronizando categorías...');
      await SyncHelper.syncCategories();

      // Paso 3: Sincronizar productos
      print('📋 Paso 3: Sincronizando productos...');
      await SyncHelper.syncProducts();

      // Paso 4: Verificar integridad
      print('📋 Paso 4: Verificando integridad...');
      await SyncHelper.verifyDataIntegrity();

      // Paso 5: Actualizar estadísticas
      print('📋 Paso 5: Actualizando estadísticas...');
      await SyncHelper.updateGlobalStatistics();

      print('✅ Sincronización programática completada');
    } catch (e) {
      print('❌ Error en sincronización programática: $e');
    }
  }

  /// Ejemplo de cómo obtener estadísticas de sincronización
  static Future<void> getSyncStatistics() async {
    try {
      print('📊 Obteniendo estadísticas de sincronización...');

      final stats = await SyncHelper.getSyncStats();

      print('📈 Estadísticas de sincronización:');
      print('  - Total sincronizaciones: ${stats['total_syncs']}');
      print('  - Exitosas: ${stats['successful_syncs']}');
      print('  - Fallidas: ${stats['failed_syncs']}');
      print('  - Tasa de éxito: ${stats['success_rate']}%');
      print('  - Última sincronización: ${stats['last_sync']}');
    } catch (e) {
      print('❌ Error obteniendo estadísticas: $e');
    }
  }

  /// Ejemplo de cómo obtener historial de sincronización
  static Future<void> getSyncHistory() async {
    try {
      print('📜 Obteniendo historial de sincronización...');

      final history = await SyncHelper.getSyncHistory();

      print('📋 Historial de sincronización:');
      for (int i = 0; i < history.length; i++) {
        final sync = history[i];
        print('--- Sincronización ${i + 1} ---');
        print('  - Tipo: ${sync['sync_type']}');
        print('  - Estado: ${sync['sync_status']}');
        print('  - Registros procesados: ${sync['records_processed']}');
        print('  - Exitosos: ${sync['records_success']}');
        print('  - Fallidos: ${sync['records_failed']}');
        print('  - Iniciado: ${sync['sync_started_at']}');
        print('  - Completado: ${sync['sync_completed_at']}');
        if (sync['error_message'] != null) {
          print('  - Error: ${sync['error_message']}');
        }
        print('');
      }
    } catch (e) {
      print('❌ Error obteniendo historial: $e');
    }
  }

  /// Ejemplo de cómo limpiar logs antiguos
  static Future<void> cleanOldLogs() async {
    try {
      print('🧹 Limpiando logs antiguos...');

      await SyncHelper.cleanOldSyncLogs();

      print('✅ Logs antiguos limpiados');
    } catch (e) {
      print('❌ Error limpiando logs: $e');
    }
  }

  /// Ejemplo completo de uso del sistema de sincronización
  static Future<void> runCompleteSyncExample() async {
    print('=== Ejemplo completo de sincronización ===');
    print('');

    // 1. Ejecutar sincronización programática
    await executeSyncProgrammatically();
    print('');

    // 2. Obtener estadísticas
    await getSyncStatistics();
    print('');

    // 3. Obtener historial
    await getSyncHistory();
    print('');

    // 4. Limpiar logs antiguos
    await cleanOldLogs();
    print('');

    print('=== Fin del ejemplo ===');
  }

  /// Ejemplo de cómo usar el formulario de sincronización en una app
  static Widget buildSyncButton(BuildContext context) {
    return ElevatedButton.icon(
      onPressed: () => navigateToSyncScreen(context),
      icon: const Icon(Icons.sync),
      label: Text('sync_data'.tr()),
      style: ElevatedButton.styleFrom(
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
      ),
    );
  }

  /// Ejemplo de cómo mostrar estadísticas en un widget
  static Future<Widget> buildSyncStatsWidget() async {
    try {
      final stats = await SyncHelper.getSyncStats();

      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'sync_statistics_title'.tr(),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('total'.tr()),
                  Text('${stats['total_syncs']}'),
                ],
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('successful'.tr()),
                  Text('${stats['successful_syncs']}'),
                ],
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('failed'.tr()),
                  Text('${stats['failed_syncs']}'),
                ],
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('success_rate'.tr()),
                  Text('${stats['success_rate']}%'),
                ],
              ),
              if (stats['last_sync'] != null) ...[
                const SizedBox(height: 8),
                Text(
                  '${'last_sync'.tr()}: ${stats['last_sync']}',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ],
          ),
        ),
      );
    } catch (e) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text('${'error_loading_statistics'.tr()}: $e'),
        ),
      );
    }
  }
}
