import 'package:sqflite/sqflite.dart';

import 'SyncDatabase.dart';

/// Catálogo local de estados de orden (`status_order`).
///
/// Usa **cod_status** de `status_orders` (NO `id_status`):
/// | cod | ES                      | EN                     |
/// |-----|-------------------------|------------------------|
/// | 0   | Nuevo                   | New                    |
/// | 1   | Leido                   | Read                   |
/// | 2   | Pendiente               | Pending                |
/// | 3   | Despachado              | Dispatched             |
/// | 4   | Entregado               | Delivered              |
/// | 5   | Solicitud de Devolucion | Return Request         |
/// | 6   | Devuelto                | Returned               |
/// | 7   | Cancelado               | Canceled               |
/// | 8   | Aprobado                | Approved               |
/// | 9   | Deposito Asignado       | Warehouse Assigned     |
/// | 10  | Parcialmente Completado | Partially Completed    |
/// | 11  | Deposito Completado     | Warehouse Completed    |
/// | 12  | Completado              | Completed              |
/// | 13  | Rechazado               | Rejected               |
/// | 14  | Retornado por deposito  | Returned by Warehouse  |
/// | 15  | Nota de Crédito         | Credit Note            |
/// | 16  | En Proceso              | In Process             |
///
/// - **pending** (tab Pending): 0 New, 1 Read, 2 Pending, 9 Warehouse Assigned
/// - **completed** (tab Completed): 8 Approved, 11 Warehouse Completed, 12 Completed
/// - Cualquier otro código no se lista en Sales.
class OrderStatusCatalog {
  OrderStatusCatalog._();

  static const String table = 'status_order';

  static const String bucketPending = 'pending';
  static const String bucketCompleted = 'completed';

  /// Pending: New, Read, Pending, Warehouse Assigned.
  static const Set<int> defaultPendingCodes = {0, 1, 2, 9};

  /// Completed: Approved, Warehouse Completed, Completed.
  static const Set<int> defaultCompletedCodes = {8, 11, 12};

  /// Versión del seed: si cambia, se reescribe el catálogo local.
  static const int seedVersion = 3;

  static Set<int>? _pendingCache;
  static Set<int>? _completedCache;

  static Future<void> ensureTable([Database? database]) async {
    final db = database ?? await SyncDatabase.database;
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $table (
        cod_status INTEGER PRIMARY KEY,
        bucket TEXT NOT NULL,
        name_es TEXT,
        name_en TEXT,
        color TEXT,
        sort_order INTEGER DEFAULT 0
      )
    ''');
    await _syncDefaultRows(db);
    await _reloadCache(db);
  }

  /// Upsert de códigos oficiales + limpia códigos obsoletos (p.ej. 18).
  static Future<void> _syncDefaultRows(Database db) async {
    // Quitar códigos que ya no existen / no deben listarse.
    await db.delete(table, where: 'cod_status NOT IN (${[
      ...defaultPendingCodes,
      ...defaultCompletedCodes,
    ].join(',')})');

    final batch = db.batch();
    var sort = 0;
    for (final code in defaultPendingCodes) {
      batch.insert(
        table,
        {
          'cod_status': code,
          'bucket': bucketPending,
          'name_es': nameEs(code),
          'name_en': nameEn(code),
          'color': '#F59E0B',
          'sort_order': sort++,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    for (final code in defaultCompletedCodes) {
      batch.insert(
        table,
        {
          'cod_status': code,
          'bucket': bucketCompleted,
          'name_es': nameEs(code),
          'name_en': nameEn(code),
          'color': '#16A34A',
          'sort_order': sort++,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
    print('✅ status_order: sync pending=$defaultPendingCodes '
        'completed=$defaultCompletedCodes (v$seedVersion)');
  }

  static String nameEs(int code) {
    switch (code) {
      case 0:
        return 'Nuevo';
      case 1:
        return 'Leido';
      case 2:
        return 'Pendiente';
      case 3:
        return 'Despachado';
      case 4:
        return 'Entregado';
      case 5:
        return 'Solicitud de Devolucion';
      case 6:
        return 'Devuelto';
      case 7:
        return 'Cancelado';
      case 8:
        return 'Aprobado';
      case 9:
        return 'Deposito Asignado';
      case 10:
        return 'Parcialmente Completado';
      case 11:
        return 'Deposito Completado';
      case 12:
        return 'Completado';
      case 13:
        return 'Rechazado';
      case 14:
        return 'Retornado por deposito';
      case 15:
        return 'Nota de Credito';
      case 16:
        return 'En Proceso';
      default:
        return 'Estado $code';
    }
  }

  static String nameEn(int code) {
    switch (code) {
      case 0:
        return 'New';
      case 1:
        return 'Read';
      case 2:
        return 'Pending';
      case 3:
        return 'Dispatched';
      case 4:
        return 'Delivered';
      case 5:
        return 'Return Request';
      case 6:
        return 'Returned';
      case 7:
        return 'Canceled';
      case 8:
        return 'Approved';
      case 9:
        return 'Warehouse Assigned';
      case 10:
        return 'Partially Completed';
      case 11:
        return 'Warehouse Completed';
      case 12:
        return 'Completed';
      case 13:
        return 'Rejected';
      case 14:
        return 'Returned by Warehouse';
      case 15:
        return 'Credit Note';
      case 16:
        return 'In Process';
      default:
        return 'Status $code';
    }
  }

  static Future<void> _reloadCache(Database db) async {
    final rows = await db.query(table, columns: ['cod_status', 'bucket']);
    final pending = <int>{};
    final completed = <int>{};
    for (final row in rows) {
      final code = row['cod_status'];
      final n = code is int ? code : int.tryParse('$code') ?? -1;
      if (n < 0) continue;
      final bucket = '${row['bucket'] ?? ''}';
      if (bucket == bucketCompleted) {
        completed.add(n);
      } else if (bucket == bucketPending) {
        pending.add(n);
      }
    }
    _pendingCache = pending.isEmpty ? {...defaultPendingCodes} : pending;
    _completedCache =
        completed.isEmpty ? {...defaultCompletedCodes} : completed;
  }

  static Future<void> refreshCache() async {
    final db = await SyncDatabase.database;
    await ensureTable(db);
    await _reloadCache(db);
  }

  static Set<int> get pendingCodes =>
      _pendingCache ?? defaultPendingCodes;

  static Set<int> get completedCodes =>
      _completedCache ?? defaultCompletedCodes;

  static bool isPending(int? codStatus) {
    if (codStatus == null) return false;
    return pendingCodes.contains(codStatus);
  }

  static bool isCompleted(int? codStatus) {
    if (codStatus == null) return false;
    return completedCodes.contains(codStatus);
  }

  /// Visible en el listado (pending o completed).
  static bool isListable(int? codStatus) {
    return isPending(codStatus) || isCompleted(codStatus);
  }

  static String labelFor(int? codStatus, {required bool spanish}) {
    if (codStatus == null) return '-';
    return spanish ? nameEs(codStatus) : nameEn(codStatus);
  }

  /// `status_orders.id_status` → `cod_status`.
  /// En FullVendor `orders.order_status` guarda **id_status**, no cod_status.
  static const Map<int, int> idStatusToCod = {
    1: 0, // New
    2: 1, // Read
    3: 2, // Pending
    5: 3, // Dispatched
    6: 4, // Delivered
    7: 5, // Return Request
    8: 6, // Returned
    9: 7, // Canceled
    10: 8, // Approved
    11: 9, // Warehouse Assigned
    12: 10, // Partially Completed
    13: 11, // Warehouse Completed
    14: 12, // Completed
    15: 13, // Rejected
    16: 14, // Returned by Warehouse
    17: 15, // Credit Note
    18: 16, // In Process
    19: -1, // NULL
  };

  static int? idFromCod(int? codStatus) {
    if (codStatus == null) return null;
    for (final e in idStatusToCod.entries) {
      if (e.value == codStatus) return e.key;
    }
    return null;
  }

  static int? codFromIdStatus(int? idStatus) {
    if (idStatus == null) return null;
    return idStatusToCod[idStatus];
  }

  /// Resuelve cod_status por nombre de estado (fiable en cache/API).
  static int? codFromNames(String? nameEs, String? nameEn) {
    final e = (nameEn ?? '').toLowerCase().trim();
    final s = (nameEs ?? '')
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u')
        .trim();
    if (e.isEmpty && s.isEmpty) return null;

    bool match(String en, String es) =>
        e == en.toLowerCase() || s == es.toLowerCase();

    if (match('New', 'Nuevo')) return 0;
    if (match('Read', 'Leido')) return 1;
    if (match('Pending', 'Pendiente')) return 2;
    if (match('Dispatched', 'Despachado')) return 3;
    if (match('Delivered', 'Entregado')) return 4;
    if (match('Return Request', 'Solicitud de Devolucion')) return 5;
    if (match('Returned', 'Devuelto')) return 6;
    if (match('Canceled', 'Cancelado') || match('Cancelled', 'Cancelado')) {
      return 7;
    }
    if (match('Approved', 'Aprobado')) return 8;
    if (match('Warehouse Assigned', 'Deposito Asignado')) return 9;
    if (match('Partially Completed', 'Parcialmente Completado')) return 10;
    if (match('Warehouse Completed', 'Deposito Completado')) return 11;
    if (match('Completed', 'Completado')) return 12;
    if (match('Rejected', 'Rechazado')) return 13;
    if (match('Returned by Warehouse', 'Retornado por deposito')) return 14;
    if (e.contains('credit') || s.contains('credito') || s.contains('crédito')) {
      return 15;
    }
    if (match('In Process', 'En Proceso') ||
        match('In Proccess', 'En Proceso')) {
      return 16;
    }
    return null;
  }

  /// Normaliza cualquier payload de orden a **cod_status**.
  ///
  /// Prioridad: nombres → id_status → order_status (como id) → cod_status.
  static int? resolveCodStatus(Map<dynamic, dynamic> json) {
    int? asInt(dynamic v) {
      if (v == null) return null;
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse('$v');
    }

    final fromName = codFromNames(
      json['name_status_spanish']?.toString(),
      json['name_status_english']?.toString(),
    );
    if (fromName != null) return fromName;

    final idStatus = asInt(json['id_status']);
    final mappedId = codFromIdStatus(idStatus);
    if (mappedId != null) return mappedId;

    final orderStatus = asInt(json['order_status']);
    final codStatus = asInt(json['cod_status']);
    final statusId = asInt(json['status_id']);
    final statusOrdersId = asInt(json['status_orders_id']);

    // cod y order_status distintos → confiar en cod_status (ya normalizado).
    if (codStatus != null &&
        orderStatus != null &&
        codStatus != orderStatus) {
      return codStatus;
    }

    // Misma cifra / solo order_status: en API es id_status.
    final raw = orderStatus ?? statusOrdersId ?? statusId ?? codStatus;
    if (raw == null) return null;
    final mapped = codFromIdStatus(raw);
    if (mapped != null) return mapped;
    // 0 / 4 u otros valores que no son id_status conocidos → ya es cod.
    return raw;
  }
}
