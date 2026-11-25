import '../application/globalVariables.dart';
import '../database/CartHelper.dart';
import '../database/SyncDatabase.dart';
import '../database/UserDatabase.dart';
import '../db/offline_saved_db.dart';
import '../db/shared_pref.dart';
import '../network/apis.dart';

/// Limpia estado de pedido/cliente al hacer logout o cambiar de usuario.
class SessionCleanup {
  /// Cliente seleccionado, carrito y flags temporales de la orden.
  static Future<void> clearOrderState({int? forUserId}) async {
    final globals = GlobalVariables();
    globals.clearOrderCustomer();
    globals.pendingCategoryFilterId = null;
    globals.customerId = 0;

    try {
      await SyncDatabase.withBusyRetry(() async {
        await CartHelper.clearCart();
      });
    } catch (e) {
      print('⚠️ SessionCleanup clearCart: $e');
      try {
        await CartHelper.clearCartCustomerAndGroup();
      } catch (_) {}
    }

    final prefs = fullvendorsalesmanSharedPref.instance;
    try {
      await prefs.clearUserOrderConfig(forUserId: forUserId);
    } catch (_) {
      prefs.orderComment = '';
      prefs.defaultCustomer = {};
    }
  }

  /// Logout:
  /// - limpia carrito/cliente/config del usuario
  /// - elimina órdenes offline pendientes (no deben volver)
  /// - borra TODAS las BD temporales de usuarios en el directorio
  /// - conserva cuentas guardadas (logins)
  /// - fuerza sync total en el próximo login
  static Future<void> onLogout() async {
    final prefs = fullvendorsalesmanSharedPref.instance;
    final userId = prefs.userId ?? 0;

    print('🧹 Logout — limpiando config/carrito user=$userId, pendientes y BD');
    await clearOrderState(forUserId: userId);
    token = '';

    // Órdenes offline / GPS de sesión: no deben reaparecer.
    try {
      await OfflineSavedDB.instance.clearLogoutSessionData();
    } catch (e) {
      print('⚠️ clearLogoutSessionData: $e');
      try {
        await OfflineSavedDB.instance.clearPendingOrders();
      } catch (_) {}
    }

    // BD temporales de todos los usuarios (documents + databasesPath).
    try {
      GlobalVariables().userDatabase = null;
      await SyncDatabase.deleteAllUserSyncDatabases();
      await UserDatabase.deleteAllUserDatabases();
    } catch (e) {
      print('⚠️ wipe user DBs: $e');
    }

    prefs.forceTotalSync = true;
    print('🔄 Logout — forceTotalSync=true (próximo login = sync TOTAL)');

    final globals = GlobalVariables();
    globals.profile = null;
    globals.Acceso = null;
    globals.Companies = null;
    globals.companyFormats = null;
    globals.companyId = 0;
    globals.userDatabase = null;
    globals.salesCount = 0;
    globals.productsCount = 0;
    globals.customersCount = 0;
    globals.categoriesCount = 0;
    globals.ordersCount = 0;
    globals.notifyStatsChanged();

    // Badge de pendientes a 0.
    try {
      CartHelper.orderCreatedNotifier.value++;
    } catch (_) {}
  }

  /// Tras login: sync total siempre.
  static Future<void> onLoginUserChanged({
    required int previousUserId,
    required int newUserId,
    required int previousCompanyId,
    required int newCompanyId,
  }) async {
    fullvendorsalesmanSharedPref.instance.forceTotalSync = true;
    if (previousUserId > 0 &&
        newUserId > 0 &&
        previousUserId != newUserId) {
      GlobalVariables().clearOrderCustomer();
      GlobalVariables().pendingCategoryFilterId = null;
      GlobalVariables().customerId = 0;
    }
    print(
        '🔄 Login — forceTotalSync=true '
        '(user $previousUserId→$newUserId, company $previousCompanyId→$newCompanyId)');
  }
}
