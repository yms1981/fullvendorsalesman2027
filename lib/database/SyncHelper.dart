import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:easy_localization/easy_localization.dart';

import 'SyncDatabase.dart';
import 'GeoDatabase.dart';
import 'ImageDatabaseHelper.dart';
import '../network/apis.dart';
import '../network/mobile_sync_api.dart';
import '../Models/Categories.dart';
import '../Models/Products.dart';
import '../Models/Customers.dart';
import '../Models/City_Model.dart';
import '../Models/State_Model.dart';
import '../Models/Country_Model.dart';
import '../Models/CustomerGroup_Model.dart';
import '../Models/TermsOfSale_Model.dart';
import '../Models/Seller_Model.dart';
import '../Models/Order_Model.dart';
import '../application/globalVariables.dart';
import '../db/shared_pref.dart';

/// Helper para manejar la sincronización de datos
class SyncHelper {
  /// Solo decide si el próximo sync debe ser **total** (sin descargar datos).
  /// Usado para abrir [AutoSyncScreen] en sync full vs overlay en parcial.
  static Future<bool> willNeedTotalSync({bool softTimeouts = true}) async {
    final resolved = await _resolveSyncMode(softTimeouts: softTimeouts);
    return resolved.isTotal;
  }

  /// Sync inteligente vía MobileSync (`/api/v3/movilregister` + `movilsync`).
  ///
  /// - **total** (nunca sincronizó o >500 cambios): descarga completa v2.
  /// - **parcial**: aplica deltas de products/customers/categories/orders.
  /// - Si el API v3 no está disponible → fallback a sync total local.
  ///
  /// [includeReferenceData]: ciudades/estados/países/grupos/términos/sellers
  /// (solo en sync total o primera vez; en parcial se omiten).
  /// [softTimeouts]: timeouts por paso para no colgarse en redes lentas
  /// (ideal para sync en background).
  /// [onMode]: se invoca apenas se decide total vs parcial.
  static Future<MobileSyncDecision?> runSmartSync({
    Future<void> Function(String label, int stepIndex, int totalSteps)? onStep,
    Function(String, int, int, String)? onProgress,
    void Function(bool isTotal, MobileSyncDecision? decision)? onMode,
    bool includeReferenceData = true,
    bool softTimeouts = false,
  }) async {
    Future<void> step(String label, int index, int total) async {
      if (onStep != null) await onStep(label, index, total);
    }

    Apis.skipTokenVerifyDuringSync = true;
    Apis.instance.markTokenVerified();

    try {
      final resolved = await _resolveSyncMode(softTimeouts: softTimeouts);
      final decision = resolved.decision;
      final usedMobileSync = resolved.usedMobileSync;
      final isTotal = resolved.isTotal;

      print(
          '🧭 Sync mode: ${isTotal ? 'TOTAL' : 'PARTIAL'} '
          '(mobileApi=$usedMobileSync changes=${decision?.changesCount} '
          'threshold=${decision?.threshold})');
      onMode?.call(isTotal, decision);

      if (isTotal) {
        await _runTotalSync(
          onStep: step,
          onProgress: onProgress,
          includeReferenceData: includeReferenceData,
          softTimeouts: softTimeouts,
        );
      } else {
        await _runPartialSync(
          decision: decision!,
          onStep: step,
          onProgress: onProgress,
          softTimeouts: softTimeouts,
        );
      }

      final localOk = !await _isLocalCatalogEmpty();
      if (usedMobileSync &&
          decision != null &&
          decision.syncLogId > 0 &&
          localOk) {
        try {
          final completeFuture = MobileSyncApi.instance
              .completeSync(syncLogId: decision.syncLogId);
          if (softTimeouts) {
            await completeFuture.timeout(
              const Duration(seconds: 10),
              onTimeout: () {
                print('⚠️ MobileSync complete timeout 10s');
                return false;
              },
            );
          } else {
            await completeFuture;
          }
        } catch (e) {
          print('⚠️ MobileSync complete falló: $e');
        }
      } else if (usedMobileSync && !localOk) {
        print(
            '⚠️ Sync terminó sin catálogo local — no se marca complete en servidor');
      }

      await _logSync(
        isTotal ? 'mobile_total' : 'mobile_partial',
        localOk ? 'completed' : 'failed',
        decision?.changesCount ?? 0,
        decision?.changesCount ?? 0,
        localOk ? 0 : 1,
        errorMessage: localOk ? null : 'local_catalog_empty_after_sync',
      );

      return decision;
    } finally {
      Apis.skipTokenVerifyDuringSync = false;
    }
  }

  /// register + evaluate + empty-catalog force-total.
  static Future<
      ({
        bool isTotal,
        MobileSyncDecision? decision,
        bool usedMobileSync,
      })> _resolveSyncMode({required bool softTimeouts}) async {
    final syncApi = MobileSyncApi.instance;
    MobileSyncDecision? decision;
    var usedMobileSync = false;

    print('📱 MobileSync: registrando dispositivo...');
    try {
      final registerFuture = syncApi.registerDevice();
      final registered = softTimeouts
          ? await registerFuture.timeout(
              const Duration(seconds: 12),
              onTimeout: () {
                print('⚠️ MobileSync register timeout 12s');
                return false;
              },
            )
          : await registerFuture;
      if (registered) {
        try {
          decision = softTimeouts
              ? await syncApi.evaluateSync().timeout(
                  const Duration(seconds: 12),
                )
              : await syncApi.evaluateSync();
          usedMobileSync = true;
        } on TimeoutException {
          print('⚠️ MobileSync evaluate timeout 12s → total');
          decision = null;
          usedMobileSync = false;
        }
      } else {
        print('⚠️ MobileSync register falló — sync total (fallback)');
      }
    } catch (e) {
      print('⚠️ MobileSync no disponible ($e) — sync total (fallback)');
      decision = null;
      usedMobileSync = false;
    }

    var isTotal = decision == null || decision.isTotal;

    final prefs = fullvendorsalesmanSharedPref.instance;
    if (prefs.forceTotalSync) {
      print('⚠️ forceTotalSync activo (logout o cambio de compañía/usuario) → TOTAL');
      isTotal = true;
      prefs.forceTotalSync = false;
    }

    // Si el servidor dice "parcial" pero la BD local está vacía (p. ej. tras
    // upgrade que recreó tablas), forzar descarga total.
    if (!isTotal && await _isLocalCatalogEmpty()) {
      print(
          '⚠️ BD local vacía con sync parcial del servidor → forzando TOTAL');
      isTotal = true;
    }

    // Categorías a 0 con productos ya cargados (caso típico iPhone/parcial):
    // forzar total para no dejar el catálogo sin categorías.
    if (!isTotal && await _categoriesMissing()) {
      print('⚠️ Categorías locales vacías → forzando sync TOTAL');
      isTotal = true;
    }

    return (
      isTotal: isTotal,
      decision: decision,
      usedMobileSync: usedMobileSync,
    );
  }

  static Future<bool> _categoriesMissing() async {
    try {
      final db = await SyncDatabase.database;
      final rows = await db.rawQuery('SELECT COUNT(*) AS c FROM categories');
      final count = (rows.first['c'] as int?) ?? 0;
      return count == 0;
    } catch (_) {
      return true;
    }
  }

  static Future<bool> _isLocalCatalogEmpty() async {
    try {
      final db = await SyncDatabase.database;
      Future<int> count(String table) async {
        try {
          final rows =
              await db.rawQuery('SELECT COUNT(*) AS c FROM $table');
          return (rows.first['c'] as int?) ?? 0;
        } catch (_) {
          return 0;
        }
      }

      final products = await count('products');
      final categories = await count('categories');
      final customers = await count('customers');
      print(
          '📊 Local catalog counts: products=$products categories=$categories customers=$customers');
      return products == 0 && categories == 0 && customers == 0;
    } catch (e) {
      print('⚠️ _isLocalCatalogEmpty: $e');
      return true;
    }
  }

  static Future<void> _runTotalSync({
    required Future<void> Function(String, int, int) onStep,
    Function(String, int, int, String)? onProgress,
    required bool includeReferenceData,
    bool softTimeouts = false,
  }) async {
    const totalSteps = 5;

    // Catálogo principal en paralelo (más rápido en red lenta).
    await onStep('sync_products'.tr(), 1, totalSteps);
    await Future.wait([
      _safeSync(
        'categories',
          () => _maybeTimeout(
          softTimeouts,
          const Duration(seconds: 90),
          () => syncCategories(onProgress: onProgress),
          'categories',
        ),
      ),
      _safeSync(
        'products',
        () => _maybeTimeout(
          softTimeouts,
          const Duration(seconds: 90),
          () => syncProducts(onProgress: onProgress),
          'products',
        ),
      ),
      _safeSync(
        'customers',
        () => _maybeTimeout(
          softTimeouts,
          const Duration(seconds: 60),
          () => syncCustomers(onProgress: onProgress),
          'customers',
        ),
      ),
    ]);

    if (includeReferenceData) {
      await onStep('sync_cities'.tr(), 2, totalSteps);
      await Future.wait([
        _safeSync('cities', () => syncCities(onProgress: onProgress)),
        _safeSync('states', () => syncStates(onProgress: onProgress)),
        _safeSync('countries', () => syncCountries(onProgress: onProgress)),
        _safeSync('customer_groups',
            () => syncCustomerGroups(onProgress: onProgress)),
        _safeSync(
            'terms_of_sale', () => syncTermsOfSale(onProgress: onProgress)),
        _safeSync('sellers', () => syncSellers(onProgress: onProgress)),
      ]);
      // ZIP del país de la compañía (tras countries).
      await _safeSync(
        'postal_codes',
        () => syncPostalCodes(onProgress: onProgress),
      );
    }

    await onStep('sync_orders'.tr(), 3, totalSteps);
    // Solo órdenes del seller/mes. NUNCA requested aquí.
    await _safeSync(
      'orders',
      () => syncOrders(onProgress: onProgress).timeout(
        Duration(seconds: softTimeouts ? 30 : 45),
        onTimeout: () {
          print('⚠️ syncOrders timeout — se continúa sin bloquear');
        },
      ),
    );

    await onStep('sync_verifying'.tr(), 4, totalSteps);
    // Solo conteos rápidos — sin backfill ni requested.
    await verifyDataIntegrity();
    await updateGlobalStatistics(light: true);
  }

  static Future<void> _runPartialSync({
    required MobileSyncDecision decision,
    required Future<void> Function(String, int, int) onStep,
    Function(String, int, int, String)? onProgress,
    bool softTimeouts = false,
  }) async {
    final groups = decision.groups;
    final active = <String>[
      if ((groups['categories'] ?? 0) > 0) 'categories',
      if ((groups['products'] ?? 0) > 0) 'products',
      if ((groups['customers'] ?? 0) > 0) 'customers',
      if ((groups['orders'] ?? 0) > 0) 'orders',
    ];
    // +1 verificación (requested va on-demand por cliente)
    const extraSteps = 1;
    final totalSteps = (active.isEmpty ? 0 : 1) + extraSteps;
    var stepIdx = 0;

    print(
        '📦 Partial groups: ${active.isEmpty ? "(ninguno — solo verify)" : active.join(", ")} '
        '(counts=$groups)');

    if (active.isNotEmpty) {
      stepIdx++;
      await onStep('sync_in_progress'.tr(), stepIdx, totalSteps);
      await Future.wait([
        for (final group in active)
          _safeSync(
            'partial_$group',
            () => _maybeTimeout(
              softTimeouts,
              Duration(seconds: group == 'orders' ? 30 : 60),
              () => _applyPartialGroup(group, onProgress: onProgress),
              'partial_$group',
            ),
          ),
      ]);
    }

    // Safety net: si tras el parcial no hay categorías, descarga completa.
    if (await _categoriesMissing()) {
      print('⚠️ Partial sync sin categorías → backfill syncCategories');
      await _safeSync(
        'categories_backfill',
        () => _maybeTimeout(
          softTimeouts,
          const Duration(seconds: 90),
          () => syncCategories(onProgress: onProgress),
          'categories_backfill',
        ),
      );
    }

    stepIdx++;
    await onStep('sync_verifying'.tr(), stepIdx, totalSteps);
    await verifyDataIntegrity();
    await updateGlobalStatistics(light: true);
  }

  static Future<void> _maybeTimeout(
    bool enabled,
    Duration limit,
    Future<void> Function() run,
    String name,
  ) async {
    if (!enabled) {
      await run();
      return;
    }
    await run().timeout(limit, onTimeout: () {
      print('⚠️ Sync "$name" timeout ${limit.inSeconds}s — se continúa');
    });
  }

  static Future<void> _safeSync(
    String name,
    Future<void> Function() run,
  ) async {
    try {
      await run();
    } catch (e) {
      print('⚠️ Sync paralelo "$name" falló (se continúa): $e');
    }
  }

  static Future<void> _applyPartialGroup(
    String group, {
    Function(String, int, int, String)? onProgress,
  }) async {
    // Órdenes: listado mensual completo es más fiable que deltas slim.
    if (group == 'orders') {
      await syncOrders(onProgress: onProgress);
      return;
    }

    final items = await MobileSyncApi.instance.pullDeltas(group);
    print('📥 Partial $group: ${items.length} ítems');
    if (onProgress != null) {
      onProgress(group, 0, items.length, 'connecting_to_server'.tr());
    }

    final apis = Apis.instance;
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      try {
        switch (group) {
          case 'products':
            await apis.applyProductDelta(
              entityId: item.entityId,
              deleted: item.isDeleted,
              data: item.data,
            );
            break;
          case 'customers':
            await apis.applyCustomerDelta(
              entityId: item.entityId,
              deleted: item.isDeleted,
              data: item.data,
            );
            break;
          case 'categories':
            await apis.applyCategoryDelta(
              entityId: item.entityId,
              deleted: item.isDeleted,
              data: item.data,
            );
            break;
        }
      } catch (e) {
        print('❌ Delta $group #${item.entityId}: $e');
      }
      if (onProgress != null &&
          ((i + 1) % 5 == 0 || i == items.length - 1)) {
        onProgress(group, i + 1, items.length,
            '${i + 1}/${items.length}');
      }
    }

    await _logSync(group, 'partial', items.length, items.length, 0);
  }

  /// Sincroniza las categorías desde la API
  static Future<void> syncCategories(
      {Function(String, int, int, String)? onProgress}) async {
    try {
      print('🔄 Iniciando sincronización de categorías...');

      // Notificar inicio
      if (onProgress != null) {
        onProgress('getting_categories'.tr(), 0, 100, 'connecting_to_server'.tr());
      }

      // Sync: forzar API → guardar local
      final List<Categories>? categories = await Apis().getCategories(
        onProgress: onProgress,
        forceRemote: true,
      );

      if (categories != null && categories.isNotEmpty) {
        print('📋 Obtenidas ${categories.length} categorías de la API');
        print(
            '🔍 Primera categoría: ${categories.first.categoryName} (ID: ${categories.first.catId})');

        // Notificar finalización
        if (onProgress != null) {
          onProgress(
            'sync_completed_message'.tr(),
            categories.length,
            categories.length,
            '✅ ${categories.length} ${'sync_completed_detail'.tr()}',
          );
        }

        // Registrar en log de sincronización
        await _logSync('categories', 'completed', categories.length,
            categories.length, 0);

        print('✅ Sincronización de categorías completada:');
        print('  - Total: ${categories.length}');

        // Verificar que las categorías se guardaron correctamente
        final db = await SyncDatabase.database;
        final verifyResult =
            await db.rawQuery('SELECT COUNT(*) as count FROM categories');
        final savedCount = verifyResult.first['count'] as int;
        print(
            '🔍 Verificación: $savedCount categorías guardadas en la base de datos');
      } else {
        print('⚠️ No se obtuvieron categorías de la API');
        await _logSync('categories', 'failed', 0, 0, 0,
            errorMessage: 'No se obtuvieron categorías');
      }
    } catch (e) {
      print('❌ Error en sincronización de categorías: $e');
      await _logSync('categories', 'failed', 0, 0, 0,
          errorMessage: e.toString());
      rethrow;
    }
  }

  /// Sincroniza los productos desde la API
  static Future<void> syncProducts(
      {Function(String, int, int, String)? onProgress}) async {
    final prevSkip = Apis.skipTokenVerifyDuringSync;
    Apis.skipTokenVerifyDuringSync = true;
    Apis.instance.markTokenVerified();
    try {
      print('🔄 Iniciando sincronización de productos...');

      // Notificar inicio
      if (onProgress != null) {
        onProgress('getting_products'.tr(), 0, 100, 'connecting_to_server'.tr());
      }

      // Sync: forzar API → guardar local
      final List<Products>? products = await Apis().getProductos(
        onProgress: onProgress,
        forceRemote: true,
      );

      if (products != null && products.isNotEmpty) {
        print('📋 Obtenidos ${products.length} productos de la API');
        print(
            '🔍 Primer producto: ${products.first.name} (ID: ${products.first.proId})');

        // Notificar finalización
        if (onProgress != null) {
          onProgress(
            'sync_completed_message'.tr(),
            products.length,
            products.length,
            '✅ ${products.length} ${'sync_completed_detail'.tr()}',
          );
        }

        await _logSync(
            'products', 'completed', products.length, products.length, 0);
        print('✅ Sincronización de productos completada:');
        print('  - Total: ${products.length}');
        print('  - Exitosos: ${products.length}');
        print('  - Fallidos: 0');

        // Limpiar placeholders de imagen sin bloquear UI
        await Apis.instance.purgePlaceholderImages();

        // Verificar que los productos se guardaron correctamente
        final db = await SyncDatabase.database;
        final verifyResult =
            await db.rawQuery('SELECT COUNT(*) as count FROM products');
        final savedCount = verifyResult.first['count'] as int;
        print(
            '🔍 Verificación: $savedCount productos guardados en la base de datos');

        // No llamar verifyDatabaseState aquí: puede DROP tablas y vaciar el catálogo.
      } else {
        print('⚠️ No se obtuvieron productos de la API');
        await _logSync('products', 'failed', 0, 0, 0,
            errorMessage: 'No se obtuvieron productos');
      }
    } catch (e) {
      print('❌ Error en sincronización de productos: $e');
      await _logSync('products', 'failed', 0, 0, 0, errorMessage: e.toString());
      rethrow;
    } finally {
      Apis.skipTokenVerifyDuringSync = prevSkip;
    }
  }

  /// Sincroniza los clientes desde la API
  static Future<void> syncCustomers(
      {Function(String, int, int, String)? onProgress}) async {
    try {
      print('🔄 Iniciando sincronización de clientes...');

      // Notificar inicio
      if (onProgress != null) {
        onProgress('getting_customers'.tr(), 0, 100, 'connecting_to_server'.tr());
      }

      // Sync: forzar API → guardar local
      final List<Customers>? customers = await Apis().getCustomers(
        onProgress: onProgress,
        forceRemote: true,
      );

      if (customers != null && customers.isNotEmpty) {
        print('📋 Obtenidos ${customers.length} clientes de la API');
        print(
            '🔍 Primer cliente: ${customers.first.name} (ID: ${customers.first.customerId})');

        // Log de sincronización exitosa
        await _logSync('customers', 'success', customers.length, 0, 0);

        // Notificar progreso final
        if (onProgress != null) {
          onProgress('customers_synced'.tr(), customers.length,
              customers.length, 'sync_completed_detail'.tr());
        }
      } else {
        print('⚠️ No se obtuvieron clientes de la API');
        await _logSync('customers', 'failed', 0, 0, 0,
            errorMessage: 'No se obtuvieron clientes');
      }
    } catch (e) {
      print('❌ Error en sincronización de clientes: $e');
      await _logSync('customers', 'failed', 0, 0, 0,
          errorMessage: e.toString());
      rethrow;
    }
  }

  /// Sincroniza los sellers desde la API
  static Future<void> syncSellers(
      {Function(String, int, int, String)? onProgress}) async {
    try {
      print('🔄 Iniciando sincronización de sellers...');

      // Notificar inicio
      if (onProgress != null) {
        onProgress('getting_sellers'.tr(), 0, 100, 'connecting_to_server'.tr());
      }

      // Obtener sellers de la API (esto ya los guarda automáticamente)
      final List<Seller_Model>? sellers = await Apis().getSellers(
        onProgress: onProgress,
      );

      if (sellers != null && sellers.isNotEmpty) {
        print('📋 Obtenidos ${sellers.length} sellers de la API');
        print(
            '🔍 Primer seller: ${sellers.first.userName} (ID: ${sellers.first.id})');

        // Log de sincronización exitosa
        await _logSync('sellers', 'success', sellers.length, 0, 0);

        // Notificar progreso final
        if (onProgress != null) {
          onProgress('sellers_synced'.tr(), sellers.length,
              sellers.length, 'sync_completed_detail'.tr());
        }
      } else {
        print('⚠️ No se obtuvieron sellers de la API');
        await _logSync('sellers', 'failed', 0, 0, 0,
            errorMessage: 'No se obtuvieron sellers');
      }
    } catch (e) {
      print('❌ Error en sincronización de sellers: $e');
      await _logSync('sellers', 'failed', 0, 0, 0,
          errorMessage: e.toString());
      rethrow;
    }
  }

  /// Sincroniza órdenes desde POST app-salesman/orderListSeller (seller + mes).
  static Future<void> syncOrders(
      {Function(String, int, int, String)? onProgress}) async {
    try {
      print('🔄 Iniciando sincronización de órdenes (seller / mes)...');

      if (onProgress != null) {
        onProgress('getting_orders'.tr(), 0, 100, 'connecting_to_server'.tr());
      }

      Apis.instance.clearOrdersCache();

      // Solo seller logueado + mes en curso (created)
      final userId = GlobalVariables().profile?.id ??
          fullvendorsalesmanSharedPref.instance.userId ??
          0;
      final sellerId = userId > 0
          ? (await Apis.instance.getSellerIdByUserId(userId) ?? 0)
          : 0;
      final now = DateTime.now();
      final from = DateTime(now.year, now.month, 1);
      final to = DateTime(now.year, now.month + 1, 1);
      print(
          '📦 syncOrders filtros seller=$sellerId month=${from.year}-${from.month.toString().padLeft(2, '0')}');

      final result = await Apis.instance.getOrders(
        page: 1,
        perPage: 9999,
        forceRefresh: true,
        sellerId: sellerId > 0 ? sellerId : null,
        fromDate: from,
        toDate: to,
      );
      // getOrders pagina en cliente; el total real está en el cache/API.
      final orders = result?.orders ?? <Order>[];
      final total = result?.total ?? orders.length;

      if (total > 0 || orders.isNotEmpty) {
        print(
            '📋 Obtenidas $total órdenes de orderListSeller (página=${orders.length})');
        if (onProgress != null) {
          onProgress(
            'sync_completed_message'.tr(),
            total,
            total,
            '✅ $total ${'sync_completed_detail'.tr()}',
          );
        }
        await _logSync('orders', 'completed', total, total, 0);
      } else {
        print('⚠️ No se obtuvieron órdenes de la API');
        await _logSync('orders', 'failed', 0, 0, 0,
            errorMessage: 'No se obtuvieron órdenes');
        if (onProgress != null) {
          onProgress('getting_orders'.tr(), 0, 0, 'no_orders_found'.tr());
        }
      }

      // Card Home = órdenes del seller en el mes (nunca COUNT(*) de toda la tabla).
      await _refreshSellerMonthOrderStats(
        sellerId: sellerId > 0 ? sellerId : null,
        from: from,
        to: to,
      );
    } catch (e) {
      print('❌ Error en sincronización de órdenes: $e');
      await _logSync('orders', 'failed', 0, 0, 0, errorMessage: e.toString());
      rethrow;
    }
  }

  /// NO descarga requested de toda la compañía.
  /// Solo asegura la tabla local; el summary se pide por customer al usarlo.
  static Future<void> ensureRequestedDataSilent() async {
    try {
      await SyncDatabase.ensureRequestedTable();
      print('🔕 requested: solo tabla local (sin dump compañía)');
    } catch (e) {
      print('⚠️ ensureRequestedDataSilent: $e');
    }
  }

  /// Conteos rápidos (sin backfill / sin requested).
  static Future<void> verifyDataIntegrity() async {
    try {
      print('🔍 Verificando integridad (rápida)...');
      final db = await SyncDatabase.database;
      final categoriesCount = _countFromQuery(
        await db.rawQuery('SELECT COUNT(*) as count FROM categories'),
      );
      final productsCount = _countFromQuery(
        await db.rawQuery('SELECT COUNT(*) as count FROM products'),
      );
      final customersCount = _countFromQuery(
        await db.rawQuery('SELECT COUNT(*) as count FROM customers'),
      );
      print(
          '📊 Integridad: cat=$categoriesCount prod=$productsCount cust=$customersCount');
      print('✅ Integridad OK');
    } catch (e) {
      print('❌ Error en verificación de integridad: $e');
      // No tumbar el sync por un COUNT fallido
    }
  }

  static int _countFromQuery(List<Map<String, Object?>> rows) {
    if (rows.isEmpty) return 0;
    final v = rows.first['count'] ?? rows.first.values.first;
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse('$v') ?? 0;
  }

  /// Órdenes del seller logueado en el mes en curso → globals.ordersCount/salesCount.
  static Future<void> _refreshSellerMonthOrderStats({
    int? sellerId,
    DateTime? from,
    DateTime? to,
  }) async {
    try {
      final now = DateTime.now();
      final fromDate = from ?? DateTime(now.year, now.month, 1);
      final toDate = to ?? DateTime(now.year, now.month + 1, 1);

      var sid = sellerId ?? 0;
      if (sid <= 0) {
        final userId = GlobalVariables().profile?.id ??
            fullvendorsalesmanSharedPref.instance.userId ??
            0;
        if (userId > 0) {
          sid = await Apis.instance.getSellerIdByUserId(userId) ?? 0;
        }
      }

      final stats = await Apis.instance.getSellerMonthOrderStats(
        sellerId: sid,
        fromDate: fromDate,
        toDate: toDate,
      );

      final globals = GlobalVariables();
      globals.ordersCount = stats.orderCount;
      globals.salesCount = stats.orderCount;
      globals.totalSales = stats.income;
      globals.notifyStatsChanged();
      print(
          '📈 Órdenes mes (seller=$sid): ${stats.orderCount} | income=${stats.income}');
    } catch (e) {
      print('⚠️ _refreshSellerMonthOrderStats: $e');
    }
  }

  /// Actualiza las estadísticas globales.
  /// [light]: en sync/login — sin backfill de órdenes (evita atrasar "Verifying").
  /// Órdenes = seller + mes actual (card Home), nunca COUNT(*) de toda la tabla.
  static Future<void> updateGlobalStatistics({bool light = false}) async {
    try {
      print('📊 Actualizando estadísticas globales${light ? ' (light)' : ''}...');

      final db = await SyncDatabase.database;
      final globals = GlobalVariables();

      // Mismo filtro que CategoriesTab (activas + con productos listables).
      final categoriesCount =
          await ImageDatabaseHelper.countListableCategories();

      // Preferir activos; si el filtro deja 0 pero hay filas, usar total crudo
      var productsCount = _countFromQuery(
        await db.rawQuery(
          "SELECT COUNT(*) as count FROM products "
          "WHERE LOWER(TRIM(CAST(IFNULL(status, '1') AS TEXT))) NOT IN "
          "('0', 'false', 'disabled', 'disable', 'inactive', 'no', 'off')",
        ),
      );
      if (productsCount == 0) {
        final raw = _countFromQuery(
          await db.rawQuery('SELECT COUNT(*) as count FROM products'),
        );
        if (raw > 0) productsCount = raw;
      }

      final customersCount = _countFromQuery(
        await db.rawQuery('SELECT COUNT(*) as count FROM customers'),
      );

      globals.productsCount = productsCount;
      globals.categoriesCount = categoriesCount;
      globals.customersCount = customersCount;

      try {
        await SyncDatabase.ensureCompanyOrdersTable(
          backfillSellerIds: !light,
        );
      } catch (_) {}

      await _refreshSellerMonthOrderStats();

      print('📈 Estadísticas actualizadas:');
      print('  - Productos: $productsCount');
      print('  - Categorías: $categoriesCount');
      print('  - Clientes: $customersCount');
      print('  - Órdenes (mes): ${globals.ordersCount}');
    } catch (e) {
      print('❌ Error actualizando estadísticas: $e');
      rethrow;
    }
  }

  /// Registra un evento de sincronización en el log
  static Future<void> _logSync(
    String syncType,
    String status,
    int recordsProcessed,
    int recordsSuccess,
    int recordsFailed, {
    String? errorMessage,
  }) async {
    try {
      final db = await SyncDatabase.database;
      await SyncDatabase.ensureSyncLogSchema(db);

      await db.insert('sync_log', {
        'sync_type': syncType,
        'sync_status': status,
        'records_processed': recordsProcessed,
        'records_success': recordsSuccess,
        'records_failed': recordsFailed,
        'sync_started_at': DateTime.now().toIso8601String(),
        'sync_completed_at':
            status == 'completed' ? DateTime.now().toIso8601String() : null,
        'error_message': errorMessage,
        'created_at': DateTime.now().toIso8601String(),
      });

      print('📝 Log de sincronización registrado: $syncType - $status');
    } catch (e) {
      print('❌ Error registrando log de sincronización: $e');
    }
  }

  /// Obtiene el historial de sincronización
  static Future<List<Map<String, dynamic>>> getSyncHistory() async {
    try {
      final db = await SyncDatabase.database;
      return await db.query('sync_log', orderBy: 'created_at DESC');
    } catch (e) {
      print('❌ Error obteniendo historial de sincronización: $e');
      return [];
    }
  }

  /// Obtiene estadísticas de sincronización
  static Future<Map<String, dynamic>> getSyncStats() async {
    try {
      final db = await SyncDatabase.database;

      // Total de sincronizaciones
      final totalResult =
          await db.rawQuery('SELECT COUNT(*) as count FROM sync_log');
      final total = totalResult.first['count'] as int;

      // Sincronizaciones exitosas
      final successResult = await db.rawQuery(
          'SELECT COUNT(*) as count FROM sync_log WHERE sync_status = ?',
          ['completed']);
      final success = successResult.first['count'] as int;

      // Sincronizaciones fallidas
      final failedResult = await db.rawQuery(
          'SELECT COUNT(*) as count FROM sync_log WHERE sync_status = ?',
          ['failed']);
      final failed = failedResult.first['count'] as int;

      // Última sincronización
      final lastSyncResult = await db.rawQuery(
          'SELECT sync_completed_at FROM sync_log WHERE sync_status = ? ORDER BY created_at DESC LIMIT 1',
          ['completed']);
      final lastSync = lastSyncResult.isNotEmpty
          ? lastSyncResult.first['sync_completed_at'] as String?
          : null;

      return {
        'total_syncs': total,
        'successful_syncs': success,
        'failed_syncs': failed,
        'last_sync': lastSync,
        'success_rate':
            total > 0 ? (success / total * 100).toStringAsFixed(1) : '0.0',
      };
    } catch (e) {
      print('❌ Error obteniendo estadísticas de sincronización: $e');
      return {};
    }
  }

  /// Limpia datos antiguos del log de sincronización
  static Future<void> cleanOldSyncLogs() async {
    try {
      final db = await SyncDatabase.database;

      // Eliminar logs más antiguos de 30 días
      final thirtyDaysAgo =
          DateTime.now().subtract(const Duration(days: 30)).toIso8601String();

      final result = await db.delete(
        'sync_log',
        where: 'created_at < ?',
        whereArgs: [thirtyDaysAgo],
      );

      print('🧹 Logs de sincronización antiguos eliminados: $result registros');
    } catch (e) {
      print('❌ Error limpiando logs antiguos: $e');
    }
  }

  /// Método de prueba para verificar la inserción de datos
  static Future<void> testDatabaseInsertion() async {
    try {
      print('🧪 === PRUEBA DE INSERCIÓN EN BASE DE DATOS ===');

      final db = await SyncDatabase.database;

      // Probar inserción de una categoría de prueba
      final testCategory = {
        'cat_id': 999999,
        'category_name': 'Categoría de Prueba',
        'category_status': 'active',
        'synced_at': DateTime.now().toIso8601String(),
        'created_at': DateTime.now().toIso8601String(),
      };

      print('💾 Insertando categoría de prueba...');
      final insertResult = await db.insert('categories', testCategory);
      print('✅ Categoría de prueba insertada con ID: $insertResult');

      // Verificar que se insertó
      final verifyResult = await db.rawQuery(
          'SELECT COUNT(*) as count FROM categories WHERE cat_id = ?',
          [999999]);
      final count = verifyResult.first['count'] as int;
      print('🔍 Verificación: $count categoría de prueba encontrada');

      // Limpiar la categoría de prueba
      await db.delete('categories', where: 'cat_id = ?', whereArgs: [999999]);
      print('🧹 Categoría de prueba eliminada');

      print('🧪 === FIN PRUEBA ===');
    } catch (e) {
      print('❌ Error en prueba de inserción: $e');
      print('❌ Stack trace: ${StackTrace.current}');
    }
  }

  /// Helper para manejar valores nulos de manera consistente
  static String _safeString(dynamic value) {
    if (value == null) return '';
    return value.toString();
  }

  /// Helper para manejar valores numéricos nulos
  static int _safeInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is double) return value.toInt();
    if (value is String) {
      final parsed = int.tryParse(value);
      return parsed ?? 0;
    }
    return 0;
  }

  /// Helper para manejar valores decimales nulos
  static double _safeDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is String) {
      final parsed = double.tryParse(value);
      return parsed ?? 0.0;
    }
    return 0.0;
  }

  /// Helper para manejar fechas nulas
  static String _safeDateTime(DateTime? value) {
    if (value == null) return '';
    return value.toIso8601String();
  }

  /// Verifica el estado completo de la base de datos
  static Future<void> verifyDatabaseState() async {
    try {
      print('🔍 === VERIFICACIÓN COMPLETA DE BASE DE DATOS ===');

      final db = await SyncDatabase.database;

      // Verificar si las tablas existen
      final tablesResult = await db
          .rawQuery("SELECT name FROM sqlite_master WHERE type='table'");
      print(
          '📋 Tablas existentes: ${tablesResult.map((t) => t['name']).join(', ')}');

      // Verificar categorías
      if (tablesResult.any((t) => t['name'] == 'categories')) {
        final categoriesCount =
            await db.rawQuery('SELECT COUNT(*) as count FROM categories');
        print('📊 Categorías en BD: ${categoriesCount.first['count']}');

        if (categoriesCount.first['count'] as int > 0) {
          final sampleCategories = await db.query('categories', limit: 3);
          print('📝 Primeras 3 categorías:');
          for (var cat in sampleCategories) {
            print('  - ${cat['category_name']} (ID: ${cat['cat_id']})');
          }
        }
      } else {
        print('❌ Tabla categories no existe');
      }

      // Verificar productos
      if (tablesResult.any((t) => t['name'] == 'products')) {
        final productsCount =
            await db.rawQuery('SELECT COUNT(*) as count FROM products');
        print('📦 Productos en BD: ${productsCount.first['count']}');

        if (productsCount.first['count'] as int > 0) {
          final sampleProducts = await db.query('products', limit: 3);
          print('📝 Primeros 3 productos:');
          for (var prod in sampleProducts) {
            print('  - ${prod['name']} (ID: ${prod['pro_id']})');
          }
        }
      } else {
        print('❌ Tabla products no existe');
      }

      // Verificar log de sincronización
      if (tablesResult.any((t) => t['name'] == 'sync_log')) {
        final syncLogCount =
            await db.rawQuery('SELECT COUNT(*) as count FROM sync_log');
        print('📝 Logs de sincronización: ${syncLogCount.first['count']}');

        if (syncLogCount.first['count'] as int > 0) {
          final recentLogs =
              await db.query('sync_log', orderBy: 'created_at DESC', limit: 3);
          print('📝 Últimos 3 logs:');
          for (var log in recentLogs) {
            print(
                '  - ${log['sync_type']}: ${log['sync_status']} (${log['records_success']}/${log['records_processed']})');
          }
        }
      } else {
        print('❌ Tabla sync_log no existe');
      }

      print('🔍 === FIN VERIFICACIÓN ===');
    } catch (e) {
      print('❌ Error verificando estado de BD: $e');
    }
  }

  /// Sincroniza las ciudades desde la API
  /// Sincroniza ciudades (solo la primera vez; queda en GeoDatabase).
  static Future<void> syncCities(
      {Function(String, int, int, String)? onProgress,
      bool forceRefresh = false}) async {
    try {
      print('🔄 Iniciando sincronización de ciudades...');
      onProgress?.call('sync_cities'.tr(), 0, 1, 'getting_cities'.tr());

      if (!forceRefresh && await GeoDatabase.isTableSynced('cities')) {
        final n = await GeoDatabase.count('cities');
        print('⏭️ Ciudades ya en GeoDatabase ($n) — omitiendo sync');
        onProgress?.call(
          'cities'.tr(),
          1,
          1,
          'already_synced_once'.tr(),
        );
        return;
      }

      final List<City_Model>? cities = await Apis().getCities(
        onProgress: onProgress,
        forceRefresh: forceRefresh,
      );

      if (cities != null && cities.isNotEmpty) {
        print('📋 Obtenidas ${cities.length} ciudades');
        onProgress?.call(
            'Ciudades', 1, 1, '${cities.length} ciudades sincronizadas');
        print('✅ Sincronización de ciudades completada');
      } else {
        print('⚠️ No se obtuvieron ciudades de la API');
        onProgress?.call('Ciudades', 1, 1, 'No se obtuvieron ciudades');
      }
    } catch (e) {
      print('❌ Error sincronizando ciudades: $e');
      onProgress?.call('Ciudades', 1, 1, 'Error: $e');
      rethrow;
    }
  }

  /// Sincroniza estados (solo la primera vez; queda en GeoDatabase).
  static Future<void> syncStates(
      {Function(String, int, int, String)? onProgress,
      bool forceRefresh = false}) async {
    try {
      print('🔄 Iniciando sincronización de estados...');
      onProgress?.call('sync_states'.tr(), 0, 1, 'getting_states'.tr());

      if (!forceRefresh && await GeoDatabase.isTableSynced('states')) {
        final n = await GeoDatabase.count('states');
        print('⏭️ Estados ya en GeoDatabase ($n) — omitiendo sync');
        onProgress?.call(
          'states'.tr(),
          1,
          1,
          'already_synced_once'.tr(),
        );
        return;
      }

      final List<State_Model>? states = await Apis().getStates(
        onProgress: onProgress,
        forceRefresh: forceRefresh,
      );

      if (states != null && states.isNotEmpty) {
        print('📋 Obtenidos ${states.length} estados');
        onProgress?.call(
            'Estados', 1, 1, '${states.length} estados sincronizados');
        print('✅ Sincronización de estados completada');
      } else {
        print('⚠️ No se obtuvieron estados de la API');
        onProgress?.call('Estados', 1, 1, 'No se obtuvieron estados');
      }
    } catch (e) {
      print('❌ Error sincronizando estados: $e');
      onProgress?.call('Estados', 1, 1, 'Error: $e');
      rethrow;
    }
  }

  /// Sincroniza países (solo la primera vez; queda en GeoDatabase).
  static Future<void> syncCountries(
      {Function(String, int, int, String)? onProgress,
      bool forceRefresh = false}) async {
    try {
      print('🔄 Iniciando sincronización de países...');
      onProgress?.call('sync_countries'.tr(), 0, 1, 'getting_countries'.tr());

      if (!forceRefresh && await GeoDatabase.isTableSynced('countries')) {
        final n = await GeoDatabase.count('countries');
        print('⏭️ Países ya en GeoDatabase ($n) — omitiendo sync');
        onProgress?.call(
          'countries'.tr(),
          1,
          1,
          'already_synced_once'.tr(),
        );
        return;
      }

      final List<Country_Model>? countries = await Apis().getCountries(
        onProgress: onProgress,
        forceRefresh: forceRefresh,
      );

      if (countries != null && countries.isNotEmpty) {
        print('📋 Obtenidos ${countries.length} países');
        onProgress?.call(
            'Países', 1, 1, '${countries.length} países sincronizados');
        print('✅ Sincronización de países completada');
      } else {
        print('⚠️ No se obtuvieron países de la API');
        onProgress?.call('Países', 1, 1, 'No se obtuvieron países');
      }
    } catch (e) {
      print('❌ Error sincronizando países: $e');
      onProgress?.call('Países', 1, 1, 'Error: $e');
      rethrow;
    }
  }

  /// Sincroniza postal_codes del país de la compañía (GeoDatabase).
  static Future<void> syncPostalCodes({
    Function(String, int, int, String)? onProgress,
    bool forceRefresh = false,
    int? countryId,
  }) async {
    try {
      print('🔄 Iniciando sincronización de postal_codes...');
      onProgress?.call('zip_code'.tr(), 0, 1, 'connecting_to_server'.tr());

      var resolvedCountryId = countryId ?? 0;
      String? iso2;

      if (resolvedCountryId <= 0) {
        final countries = await Apis().getCountriesFromDatabase() ?? [];
        final regional =
            (GlobalVariables().companyFormats?.codeRegional ?? '').trim();
        if (regional.isNotEmpty && countries.isNotEmpty) {
          final parts = regional.split(RegExp(r'[_-]'));
          final code = parts.isNotEmpty ? parts.last.toUpperCase() : '';
          if (code.length == 2) {
            for (final c in countries) {
              if ((c.sortname ?? '').toUpperCase() == code) {
                resolvedCountryId = c.id ?? 0;
                iso2 = code;
                break;
              }
            }
          }
        }
      }

      if (resolvedCountryId <= 0) {
        print('⚠️ syncPostalCodes: no se resolvió country_id — omitido');
        onProgress?.call('zip_code'.tr(), 1, 1, 'No country');
        return;
      }

      final n = await Apis().syncPostalCodesForCountry(
        resolvedCountryId,
        countryIso2: iso2,
        forceRefresh: forceRefresh,
        onProgress: onProgress,
      );
      onProgress?.call(
        'zip_code'.tr(),
        1,
        1,
        n > 0 ? '$n ZIP' : 'postal_codes',
      );
      print('✅ syncPostalCodes country=$resolvedCountryId → $n');
    } catch (e) {
      print('❌ Error sincronizando postal_codes: $e');
      onProgress?.call('zip_code'.tr(), 1, 1, 'Error: $e');
      // No tumbar sync completo por ZIP.
    }
  }

  /// Sincroniza los grupos de clientes desde la API
  static Future<void> syncCustomerGroups(
      {Function(String, int, int, String)? onProgress}) async {
    try {
      print('🔄 Iniciando sincronización de grupos de clientes...');
      onProgress?.call('sync_customer_groups'.tr(), 0, 1, 'getting_customer_groups'.tr());

      // Obtener grupos de clientes de la API
      final List<CustomerGroup>? customerGroups = await Apis().getCustomerGroups(
        onProgress: onProgress,
      );

      if (customerGroups != null && customerGroups.isNotEmpty) {
        print('📋 Obtenidos ${customerGroups.length} grupos de clientes de la API');
        onProgress?.call(
            'Grupos de clientes', 1, 1, '${customerGroups.length} grupos sincronizados');
        await _logSync('customer_groups', 'completed', customerGroups.length,
            customerGroups.length, 0);
        print('✅ Sincronización de grupos de clientes completada');
      } else {
        print('⚠️ No se obtuvieron grupos de clientes de la API');
        onProgress?.call('Grupos de clientes', 1, 1, 'No se obtuvieron grupos');
        await _logSync('customer_groups', 'failed', 0, 0, 0,
            errorMessage: 'No se obtuvieron grupos de clientes');
      }
    } catch (e) {
      print('❌ Error sincronizando grupos de clientes: $e');
      onProgress?.call('Grupos de clientes', 1, 1, 'Error: $e');
      await _logSync('customer_groups', 'failed', 0, 0, 0,
          errorMessage: e.toString());
      rethrow;
    }
  }

  /// Sincroniza los términos de venta desde la API
  static Future<void> syncTermsOfSale(
      {Function(String, int, int, String)? onProgress}) async {
    try {
      print('🔄 Iniciando sincronización de términos de venta...');
      onProgress?.call('sync_terms_of_sale'.tr(), 0, 1, 'getting_terms_of_sale'.tr());

      // Obtener términos de venta de la API
      final List<TermsOfSale>? termsOfSale = await Apis().getTermsOfSale(
        onProgress: onProgress,
      );

      if (termsOfSale != null && termsOfSale.isNotEmpty) {
        print('📋 Obtenidos ${termsOfSale.length} términos de venta de la API');
        onProgress?.call(
            'Términos de venta', 1, 1, '${termsOfSale.length} términos sincronizados');
        await _logSync('terms_of_sale', 'completed', termsOfSale.length,
            termsOfSale.length, 0);
        print('✅ Sincronización de términos de venta completada');
      } else {
        print('⚠️ No se obtuvieron términos de venta de la API');
        onProgress?.call('Términos de venta', 1, 1, 'No se obtuvieron términos');
        await _logSync('terms_of_sale', 'failed', 0, 0, 0,
            errorMessage: 'No se obtuvieron términos de venta');
      }
    } catch (e) {
      print('❌ Error sincronizando términos de venta: $e');
      onProgress?.call('Términos de venta', 1, 1, 'Error: $e');
      await _logSync('terms_of_sale', 'failed', 0, 0, 0,
          errorMessage: e.toString());
      rethrow;
    }
  }

  /// Sincroniza las imágenes de productos y categorías.
  /// En Chrome/PWA se omite: las fotos se leen desde su URL de origen.
  static Future<void> syncImages(
      {Function(String, int, int, String)? onProgress}) async {
    if (kIsWeb) {
      print('🌐 Web/PWA: skip sync de imágenes (URL de origen)');
      onProgress?.call('Imágenes', 1, 1, 'Omitido en web');
      return;
    }
    try {
      print('🔄 Iniciando sincronización de imágenes...');
      onProgress?.call('sync_images'.tr(), 0, 1, 'Descargando imágenes...');

      // Sincronizar imágenes usando el método de Apis
      await Apis.instance.syncImages(
        onProgress: onProgress,
      );

      print('✅ Sincronización de imágenes completada');
      onProgress?.call('Imágenes', 1, 1, 'Imágenes sincronizadas');
    } catch (e) {
      print('❌ Error sincronizando imágenes: $e');
      onProgress?.call('Imágenes', 1, 1, 'Error: $e');
      await _logSync('images', 'failed', 0, 0, 0,
          errorMessage: e.toString());
      rethrow;
    }
  }
}
