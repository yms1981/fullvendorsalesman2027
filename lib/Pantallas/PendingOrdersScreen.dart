import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../db/offline_saved_db.dart';
import '../database/SyncDatabase.dart';
import '../network/apis.dart';
import '../theme/app_theme.dart';
import '../utils/AppBrandAppBar.dart';
import '../utils/ConnectivityHelper.dart';
import '../utils/GlobalChatFab.dart';
import '../database/CartHelper.dart';

/// Lista de pedidos guardados offline pendientes de enviar al servidor.
class PendingOrdersScreen extends StatefulWidget {
  const PendingOrdersScreen({super.key});

  @override
  State<PendingOrdersScreen> createState() => _PendingOrdersScreenState();
}

class _PendingOrdersScreenState extends State<PendingOrdersScreen> {
  List<Map<String, dynamic>> _orders = [];
  /// Nombres resueltos por customer_id (pedidos viejos sin customer_name).
  final Map<int, String> _customerNamesById = {};
  bool _loading = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await OfflineSavedDB.instance.getPendingOrders(limit: 200);
      await _resolveMissingCustomerNames(rows);
      if (!mounted) return;
      setState(() {
        _orders = rows;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _resolveMissingCustomerNames(
    List<Map<String, dynamic>> rows,
  ) async {
    final missingIds = <int>{};
    for (final row in rows) {
      final order = _parseOrderData(row);
      final stored = '${order['customer_name'] ?? ''}'.trim();
      if (stored.isNotEmpty) continue;
      final id = _asInt(order['customer_id']);
      if (id > 0 && !_customerNamesById.containsKey(id)) {
        missingIds.add(id);
      }
    }
    if (missingIds.isEmpty) return;
    try {
      final db = await SyncDatabase.database;
      for (final id in missingIds) {
        final found = await db.query(
          'customers',
          columns: ['name', 'business_name'],
          where: 'customer_id = ?',
          whereArgs: [id],
          limit: 1,
        );
        if (found.isEmpty) continue;
        final name = '${found.first['name'] ?? ''}'.trim();
        final business = '${found.first['business_name'] ?? ''}'.trim();
        final label = name.isNotEmpty
            ? name
            : (business.isNotEmpty ? business : '');
        if (label.isNotEmpty) {
          _customerNamesById[id] = label;
        }
      }
    } catch (_) {}
  }

  int _asInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse('$v') ?? 0;
  }

  String _customerLabel(Map<String, dynamic> order) {
    final stored = '${order['customer_name'] ?? ''}'.trim();
    if (stored.isNotEmpty) return stored;
    final business = '${order['business_name'] ?? ''}'.trim();
    if (business.isNotEmpty) return business;
    final id = _asInt(order['customer_id']);
    final lookedUp = _customerNamesById[id];
    if (lookedUp != null && lookedUp.isNotEmpty) return lookedUp;
    if (id > 0) return '${'customer'.tr()} $id';
    return 'customer'.tr();
  }

  Map<String, dynamic> _parseOrderData(Map<String, dynamic> row) {
    try {
      final raw = row['orderData'] as String? ?? '{}';
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) {
        return decoded.map((k, v) => MapEntry(k.toString(), v));
      }
    } catch (_) {}
    return {};
  }

  int _productCount(Map<String, dynamic> order) {
    final products = order['products'];
    if (products is List) return products.length;
    return 0;
  }

  double _estimateTotal(Map<String, dynamic> order) {
    final stored = order['order_total'];
    if (stored is num) return stored.toDouble();
    final parsed = double.tryParse('$stored');
    if (parsed != null && parsed > 0) return parsed;

    final products = order['products'];
    if (products is! List) return 0;
    double total = 0;
    for (final p in products) {
      if (p is! Map) continue;
      final qty = (p['qty'] is num)
          ? (p['qty'] as num).toDouble()
          : double.tryParse('${p['qty']}') ?? 0;
      final price = (p['price'] is num)
          ? (p['price'] as num).toDouble()
          : double.tryParse('${p['price']}') ?? 0;
      total += qty * price;
    }
    final discount = (order['discount'] is num)
        ? (order['discount'] as num).toDouble()
        : double.tryParse('${order['discount']}') ?? 0;
    if (discount > 0 && discount <= 100) {
      total = total * (1 - discount / 100);
    }
    return total;
  }

  String _formatTime(dynamic ms) {
    final millis = ms is int ? ms : int.tryParse('$ms') ?? 0;
    if (millis <= 0) return '—';
    final dt = DateTime.fromMillisecondsSinceEpoch(millis);
    return DateFormat('dd/MM/yyyy HH:mm').format(dt);
  }

  Future<void> _sendOne(Map<String, dynamic> row) async {
    final online = await ConnectivityHelper.hasInternetConnection();
    if (!online) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('no_internet_connection'.tr()),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final id = row['order_id'] as int;
    final order = OfflineSavedDB.orderPayloadForApi(_parseOrderData(row));
    setState(() => _sending = true);
    try {
      await Apis.instance.createOrder(order);
      await OfflineSavedDB.instance.deleteOfflineOrder(id);
      CartHelper.orderCreatedNotifier.value++;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('order_created_success'.tr()),
          backgroundColor: Colors.green,
        ),
      );
      await _load();
    } on DioException catch (e) {
      if (!mounted) return;
      final msg = e.response?.data?.toString() ?? e.message ?? 'error'.tr();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${'error'.tr()}: $msg'),
          backgroundColor: Colors.red,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${'error'.tr()}: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _sendAll() async {
    if (_orders.isEmpty) return;
    final online = await ConnectivityHelper.hasInternetConnection();
    if (!online) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('no_internet_connection'.tr()),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() => _sending = true);
    try {
      final count = await OfflineSavedDB.instance.flushPendingOrders(
        (order) => Apis.instance.createOrder(order),
      );
      if (count > 0) {
        CartHelper.orderCreatedNotifier.value++;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            count > 0
                ? 'orders_sent_count'.tr(args: ['$count'])
                : 'order_created_success'.tr(),
          ),
          backgroundColor: count > 0 ? Colors.green : Colors.orange,
        ),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${'error'.tr()}: $e'),
          backgroundColor: Colors.red,
        ),
      );
      await _load();
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBrandAppBar(
        titleText: 'pending_orders'.tr(),
        actions: [
          const CompanyChatAppBarButton(),
          if (_orders.isNotEmpty)
            TextButton(
              onPressed: _sending ? null : _sendAll,
              child: Text(
                'send_all'.tr(),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: _load,
                          child: Text('retry'.tr()),
                        ),
                      ],
                    ),
                  ),
                )
              : _orders.isEmpty
                  ? Center(
                      child: Text(
                        'no_pending_orders'.tr(),
                        style: TextStyle(
                          color: Colors.grey[600],
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                  : Stack(
                      children: [
                        RefreshIndicator(
                          color: AppTheme.primaryColor,
                          onRefresh: _load,
                          child: ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
                            itemCount: _orders.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final row = _orders[index];
                              final order = _parseOrderData(row);
                              final customerLabel = _customerLabel(order);
                              final items = _productCount(order);
                              final total = _estimateTotal(order);
                              final when =
                                  _formatTime(row['orderCreateTime']);
                              final localId = row['order_id'];

                              return Material(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                elevation: 0,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: _sending
                                      ? null
                                      : () => _sendOne(row),
                                  child: Container(
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: const Color(0xFFE5E7EB),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 44,
                                          height: 44,
                                          decoration: BoxDecoration(
                                            color: AppTheme.primaryColor
                                                .withValues(alpha: 0.1),
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                          child: const Icon(
                                            Icons.send_rounded,
                                            color: AppTheme.primaryColor,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '#$localId · $customerLabel',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 15,
                                                  color:
                                                      AppTheme.secondaryColor,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                '$when · $items ${'products'.tr()}',
                                                style: TextStyle(
                                                  color: Colors.grey[600],
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              if (total > 0) ...[
                                                const SizedBox(height: 2),
                                                Text(
                                                  '\$${total.toStringAsFixed(2)}',
                                                  style: const TextStyle(
                                                    color:
                                                        AppTheme.primaryColor,
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 14,
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        Icon(
                                          Icons.cloud_upload_outlined,
                                          color: AppTheme.primaryColor
                                              .withValues(alpha: 0.9),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        if (_sending)
                          Positioned.fill(
                            child: ColoredBox(
                              color: Colors.black26,
                              child: Center(
                                child: Card(
                                  child: Padding(
                                    padding: const EdgeInsets.all(20),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const CircularProgressIndicator(),
                                        const SizedBox(height: 12),
                                        Text('syncing'.tr()),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
    );
  }
}
