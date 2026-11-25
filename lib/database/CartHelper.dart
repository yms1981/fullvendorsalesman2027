import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../Models/Customers.dart';
import '../application/globalVariables.dart';
import '../network/apis.dart';
import 'SyncDatabase.dart';

/// Helper para manejar operaciones del carrito
class CartHelper {
  /// Notificador para que la UI actualice el ícono del carrito al instante
  static final ValueNotifier<int> cartCountNotifier = ValueNotifier<int>(0);

  /// Se incrementa al crear una orden con éxito; otras pantallas (ej. tab Productos) lo escuchan para refrescar.
  static final ValueNotifier<int> orderCreatedNotifier = ValueNotifier<int>(0);

  /// Actualiza el valor del notificador con el conteo actual del carrito
  static Future<void> _notifyCartCountChanged() async {
    final count = await getCartCount();
    cartCountNotifier.value = count;
  }

  /// Verifica y crea la tabla cart_session (datos del cliente y grupo) si no existe
  static Future<void> _ensureCartSessionTable() async {
    try {
      final db = await SyncDatabase.database;
      await db.execute('''
        CREATE TABLE IF NOT EXISTS cart_session (
          id INTEGER PRIMARY KEY CHECK (id = 1),
          customer_json TEXT,
          group_json TEXT,
          order_notes TEXT,
          updated_at TEXT
        )
      ''');
      try {
        await db.execute('ALTER TABLE cart_session ADD COLUMN order_notes TEXT');
      } catch (_) {}
    } catch (e) {
      print('❌ Error creando tabla cart_session: $e');
      rethrow;
    }
  }

  /// Guarda los datos del cliente y del grupo del cliente en la sesión del carrito.
  /// Se usa para no perder los datos al realizar cálculos (precios según grupo).
  /// [customerJson] y [groupJson] son los mapas serializables (ej. customer.toJson()).
  static Future<void> saveCartCustomerAndGroup(
    Map<String, dynamic>? customerJson,
    Map<String, dynamic>? groupJson,
  ) async {
    try {
      await _ensureCartTable();
      await _ensureCartSessionTable();
      final db = await SyncDatabase.database;
      final now = DateTime.now().toIso8601String();
      final customerStr = customerJson != null ? jsonEncode(customerJson) : null;
      final groupStr = groupJson != null ? jsonEncode(groupJson) : null;

      final existing = await db.query('cart_session', where: 'id = 1');
      if (existing.isEmpty) {
        await db.insert('cart_session', {
          'id': 1,
          'customer_json': customerStr,
          'group_json': groupStr,
          'order_notes': null,
          'updated_at': now,
        });
      } else {
        await db.update(
          'cart_session',
          {
            'customer_json': customerStr,
            'group_json': groupStr,
            'updated_at': now,
          },
          where: 'id = 1',
        );
      }
    } catch (e) {
      print('❌ Error guardando cliente/grupo en cart_session: $e');
      rethrow;
    }
  }

  /// Obtiene los datos del cliente y del grupo guardados en la sesión del carrito.
  /// Retorna un Map con las claves 'customer' y 'group' (cada uno Map<String, dynamic> o null).
  static Future<Map<String, dynamic>> getCartCustomerAndGroup() async {
    try {
      await _ensureCartSessionTable();
      final db = await SyncDatabase.database;
      final rows = await db.query('cart_session', where: 'id = 1');
      if (rows.isEmpty) {
        return {'customer': null, 'group': null, 'order_notes': ''};
      }
      final row = rows.first;
      Map<String, dynamic>? customer;
      Map<String, dynamic>? group;
      final customerStr = row['customer_json'] as String?;
      final groupStr = row['group_json'] as String?;
      if (customerStr != null && customerStr.isNotEmpty) {
        try {
          customer = jsonDecode(customerStr) as Map<String, dynamic>?;
        } catch (_) {}
      }
      if (groupStr != null && groupStr.isNotEmpty) {
        try {
          group = jsonDecode(groupStr) as Map<String, dynamic>?;
        } catch (_) {}
      }
      final orderNotes = row['order_notes'] as String?;
      return {
        'customer': customer,
        'group': group,
        'order_notes': orderNotes ?? '',
      };
    } catch (e) {
      print('❌ Error leyendo cliente/grupo de cart_session: $e');
      return {'customer': null, 'group': null, 'order_notes': ''};
    }
  }

  static int? _customerIdFromMap(Map<String, dynamic>? map) {
    if (map == null || map.isEmpty) return null;
    final raw = map['customer_id'] ?? map['customerId'] ?? map['id'];
    if (raw is int) return raw;
    if (raw is String) return int.tryParse(raw);
    if (raw is double) return raw.toInt();
    return null;
  }

  /// Sesión del carrito + fallback a globals/BD.
  /// Si recupera el cliente desde globals, lo persiste en `cart_session`
  /// para que Home y CartForm vean el mismo cliente.
  static Future<Map<String, dynamic>> getCartCustomerAndGroupResolved() async {
    final session = await getCartCustomerAndGroup();
    var customer = session['customer'];
    var group = session['group'];
    final orderNotes = session['order_notes']?.toString() ?? '';

    final sessionId = customer is Map<String, dynamic>
        ? _customerIdFromMap(customer)
        : null;
    if (sessionId != null && sessionId > 0) {
      return {
        'customer': customer,
        'group': group,
        'order_notes': orderNotes,
      };
    }

    final globals = GlobalVariables();
    final fallbackId = globals.tempCustomerId;
    if (fallbackId == null || fallbackId <= 0) {
      return {
        'customer': null,
        'group': group,
        'order_notes': orderNotes,
      };
    }

    try {
      final customers = await Apis.instance.getCustomersFromDatabase();
      Customers? match;
      if (customers != null) {
        for (final c in customers) {
          if (c.customerId == fallbackId) {
            match = c;
            break;
          }
        }
      }
      if (match == null) {
        return {
          'customer': null,
          'group': group,
          'order_notes': orderNotes,
        };
      }

      Map<String, dynamic>? groupJson =
          group is Map<String, dynamic> ? group : null;
      final groupId = match.groupId ?? globals.tempCustomerGroupId;
      if ((groupJson == null || groupJson.isEmpty) &&
          groupId != null &&
          groupId > 0) {
        final groups = await Apis.instance.getCustomerGroupsFromDatabase();
        if (groups != null) {
          for (final g in groups) {
            if (g.groupId == groupId) {
              groupJson = g.toJson();
              break;
            }
          }
        }
      }

      final customerJson = match.toJson();
      await saveCartCustomerAndGroup(customerJson, groupJson);
      globals.setOrderCustomer(
        customerId: match.customerId,
        groupId: match.groupId ?? groupId,
        discount: match.discount?.toDouble() ?? globals.tempCustomerDiscount,
        name: match.companyTitleName,
      );

      return {
        'customer': customerJson,
        'group': groupJson,
        'order_notes': orderNotes,
      };
    } catch (e) {
      print('⚠️ resolve cart customer: $e');
      return {
        'customer': null,
        'group': group,
        'order_notes': orderNotes,
      };
    }
  }

  /// Guarda las notas generales del pedido en la sesión del carrito.
  static Future<void> saveCartOrderNotes(String? notes) async {
    try {
      await _ensureCartSessionTable();
      final db = await SyncDatabase.database;
      final existing = await db.query('cart_session', where: 'id = 1');
      final now = DateTime.now().toIso8601String();
      if (existing.isEmpty) {
        await db.insert('cart_session', {
          'id': 1,
          'customer_json': null,
          'group_json': null,
          'order_notes': notes,
          'updated_at': now,
        });
      } else {
        await db.update(
          'cart_session',
          {'order_notes': notes, 'updated_at': now},
          where: 'id = 1',
        );
      }
    } catch (e) {
      print('❌ Error guardando order_notes: $e');
    }
  }

  /// Verifica y crea la tabla cart si no existe
  static Future<void> _ensureCartTable() async {
    try {
      final db = await SyncDatabase.database;
      await db.execute('''
        CREATE TABLE IF NOT EXISTS cart (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          pro_id INTEGER NOT NULL,
          quantity INTEGER DEFAULT 1,
          notes TEXT,
          created_at TEXT NOT NULL,
          updated_at TEXT,
          UNIQUE(pro_id)
        )
      ''');
    } catch (e) {
      print('❌ Error creando tabla cart: $e');
      rethrow;
    }
  }

  /// Agrega un producto al carrito
  static Future<void> addToCart(int proId, {int quantity = 1}) async {
    if (quantity <= 0) return;
    try {
      await _ensureCartTable();
      final db = await SyncDatabase.database;
      final now = DateTime.now().toIso8601String();

      // Verificar si el producto ya está en el carrito
      final existing = await db.query(
        'cart',
        where: 'pro_id = ?',
        whereArgs: [proId],
      );

      if (existing.isNotEmpty) {
        // Actualizar cantidad
        final currentQuantity = existing.first['quantity'] as int;
        await db.update(
          'cart',
          {
            'quantity': currentQuantity + quantity,
            'updated_at': now,
          },
          where: 'pro_id = ?',
          whereArgs: [proId],
        );
      } else {
        // Insertar nuevo
        await db.insert(
          'cart',
          {
            'pro_id': proId,
            'quantity': quantity,
            'notes': null,
            'created_at': now,
            'updated_at': now,
          },
        );
      }
      await _notifyCartCountChanged();
    } catch (e) {
      print('❌ Error agregando producto al carrito: $e');
      rethrow;
    }
  }

  /// Elimina un producto del carrito
  static Future<void> removeFromCart(int proId) async {
    try {
      await _ensureCartTable();
      final db = await SyncDatabase.database;
      await db.delete(
        'cart',
        where: 'pro_id = ?',
        whereArgs: [proId],
      );
      await _notifyCartCountChanged();
    } catch (e) {
      print('❌ Error eliminando producto del carrito: $e');
      rethrow;
    }
  }

  /// Actualiza la cantidad de un producto en el carrito.
  /// Cantidad 0 se conserva en la lista (se limpia al ir a Order Summary).
  static Future<void> updateQuantity(int proId, int quantity) async {
    try {
      await _ensureCartTable();
      final db = await SyncDatabase.database;
      final qty = quantity < 0 ? 0 : quantity;

      await db.update(
        'cart',
        {
          'quantity': qty,
          'updated_at': DateTime.now().toIso8601String(),
        },
        where: 'pro_id = ?',
        whereArgs: [proId],
      );
      await _notifyCartCountChanged();
    } catch (e) {
      print('❌ Error actualizando cantidad: $e');
      rethrow;
    }
  }

  /// Quita del carrito los ítems con cantidad 0 (p. ej. al abrir Order Summary).
  static Future<int> removeZeroQuantityItems() async {
    try {
      await _ensureCartTable();
      final db = await SyncDatabase.database;
      final deleted = await db.delete(
        'cart',
        where: 'quantity <= ?',
        whereArgs: [0],
      );
      if (deleted > 0) await _notifyCartCountChanged();
      return deleted;
    } catch (e) {
      print('❌ Error eliminando ítems en 0: $e');
      return 0;
    }
  }

  /// Actualiza las notas de un producto en el carrito
  static Future<void> updateNotes(int proId, String? notes) async {
    try {
      await _ensureCartTable();
      final db = await SyncDatabase.database;
      await db.update(
        'cart',
        {
          'notes': notes,
          'updated_at': DateTime.now().toIso8601String(),
        },
        where: 'pro_id = ?',
        whereArgs: [proId],
      );
    } catch (e) {
      print('❌ Error actualizando notas: $e');
      rethrow;
    }
  }

  /// Verifica si un producto está en el carrito
  static Future<bool> isInCart(int proId) async {
    try {
      await _ensureCartTable();
      final db = await SyncDatabase.database;
      final result = await db.query(
        'cart',
        where: 'pro_id = ?',
        whereArgs: [proId],
      );
      return result.isNotEmpty;
    } catch (e) {
      print('❌ Error verificando producto en carrito: $e');
      return false;
    }
  }

  /// Obtiene la información del producto en el carrito
  static Future<Map<String, dynamic>?> getCartItem(int proId) async {
    try {
      await _ensureCartTable();
      final db = await SyncDatabase.database;
      final result = await db.query(
        'cart',
        where: 'pro_id = ?',
        whereArgs: [proId],
      );
      if (result.isNotEmpty) {
        return result.first;
      }
      return null;
    } catch (e) {
      print('❌ Error obteniendo item del carrito: $e');
      return null;
    }
  }

  /// Obtiene todos los productos del carrito con información completa
  static Future<List<Map<String, dynamic>>> getCartItems() async {
    try {
      await _ensureCartTable();
      final db = await SyncDatabase.database;
      final cartItems = await db.query('cart', orderBy: 'created_at DESC');

      // Obtener información completa de cada producto
      final List<Map<String, dynamic>> itemsWithProductInfo = [];
      for (final cartItem in cartItems) {
        final proId = cartItem['pro_id'] as int;
        final product = await db.query(
          'products',
          where: 'pro_id = ?',
          whereArgs: [proId],
        );

        if (product.isNotEmpty) {
          itemsWithProductInfo.add({
            ...cartItem,
            'product': product.first,
          });
        }
      }

      return itemsWithProductInfo;
    } catch (e) {
      print('❌ Error obteniendo items del carrito: $e');
      return [];
    }
  }

  /// Conteo de productos con cantidad > 0 (badge del carrito).
  static Future<int> getCartCount() async {
    try {
      await _ensureCartTable();
      final db = await SyncDatabase.database;
      final result = await db.rawQuery(
        'SELECT COUNT(*) as count FROM cart WHERE quantity > 0',
      );
      return result.first['count'] as int;
    } catch (e) {
      print('❌ Error obteniendo conteo del carrito: $e');
      return 0;
    }
  }

  /// Quita cliente/grupo de la sesión del carrito (no borra ítems).
  static Future<void> clearCartCustomerAndGroup() async {
    try {
      await _ensureCartSessionTable();
      final db = await SyncDatabase.database;
      await db.delete('cart_session');
    } catch (e) {
      print('⚠️ clearCartCustomerAndGroup delete: $e');
      await saveCartCustomerAndGroup(null, null);
    }
  }

  /// Limpia todo el carrito y los datos del cliente/grupo de la sesión
  static Future<void> clearCart() async {
    try {
      await _ensureCartTable();
      await _ensureCartSessionTable();
      final db = await SyncDatabase.database;
      await db.delete('cart');
      await db.delete('cart_session');
      // Asegurar fila de sesión vacía no queda con JSON viejo
      await db.delete('cart_session');
      await _notifyCartCountChanged();
      print('🧹 CartHelper.clearCart — carrito y cliente borrados');
    } catch (e) {
      print('❌ Error limpiando carrito: $e');
      rethrow;
    }
  }

  /// Si hay ítems en el carrito y el cliente cambia, pregunta antes de vaciar.
  /// Retorna `true` si se puede continuar el cambio de cliente.
  static Future<bool> confirmCustomerChangeClearsCart(
    BuildContext context, {
    int? currentCustomerId,
    int? newCustomerId,
  }) async {
    if (newCustomerId != null &&
        currentCustomerId != null &&
        newCustomerId > 0 &&
        currentCustomerId > 0 &&
        newCustomerId == currentCustomerId) {
      return true;
    }

    final count = await getCartCount();
    if (count <= 0) return true;
    if (!context.mounted) return false;

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text('change_customer'.tr()),
        content: Text(
          'cart_items_will_be_lost'.tr(args: ['$count']),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('no'.tr()),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: Colors.red,
            ),
            child: Text('yes'.tr()),
          ),
        ],
      ),
    );

    if (confirmed != true) return false;

    await clearCart();
    return true;
  }
}

