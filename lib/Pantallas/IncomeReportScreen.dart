import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../Models/Customers.dart';
import '../Models/Order_Model.dart';
import '../network/apis.dart';
import '../theme/app_theme.dart';
import '../utils/AppBrandAppBar.dart';
import '../utils/NumberFormatters.dart';
import 'OrderDetailScreen.dart';

/// Reporte detallado de ingresos (ventas) con filtros.
class IncomeReportScreen extends StatefulWidget {
  const IncomeReportScreen({super.key});

  @override
  State<IncomeReportScreen> createState() => _IncomeReportScreenState();
}

class _IncomeReportScreenState extends State<IncomeReportScreen> {
  final TextEditingController _searchController = TextEditingController();

  List<Order> _allOrders = [];
  Map<int, Customers> _customers = {};
  bool _isLoading = true;
  String? _error;

  DateTime _from = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _to = DateTime.now();
  int? _statusFilter; // null = todos
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final customers = await Apis.instance.getCustomersFromDatabase() ?? [];
      final map = <int, Customers>{};
      for (final c in customers) {
        if (c.customerId != null) map[c.customerId!] = c;
      }

      final orders = <Order>[];
      var page = 1;
      var lastPage = 1;
      do {
        final result = await Apis.instance.getOrders(page: page);
        if (result == null) break;
        orders.addAll(result.orders);
        lastPage = result.lastPage;
        page++;
      } while (page <= lastPage && page <= 50);

      if (!mounted) return;
      setState(() {
        _customers = map;
        _allOrders = orders;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = e.toString();
      });
    }
  }

  double _orderTotal(Order o) =>
      o.totalAmount ?? o.total ?? o.amount ?? o.subtotal ?? 0;

  bool _inRange(Order o) {
    final d = o.created;
    if (d == null) return false;
    final day = DateTime(d.year, d.month, d.day);
    final from = DateTime(_from.year, _from.month, _from.day);
    final to = DateTime(_to.year, _to.month, _to.day);
    return !day.isBefore(from) && !day.isAfter(to);
  }

  String _customerName(Order o) {
    final id = o.customerId;
    if (id != null && _customers.containsKey(id)) {
      final c = _customers[id]!;
      return c.name?.trim().isNotEmpty == true
          ? c.name!
          : (c.businessName ?? '#$id');
    }
    return id != null ? 'Customer #$id' : '-';
  }

  List<Order> get _filtered {
    return _allOrders.where((o) {
      if (!_inRange(o)) return false;
      if (_statusFilter != null && o.statusId != _statusFilter) return false;
      if (_query.trim().isNotEmpty) {
        final q = _query.trim().toLowerCase();
        final name = _customerName(o).toLowerCase();
        final num = (o.orderNumber ?? '').toLowerCase();
        final id = '${o.orderId ?? ''}';
        if (!name.contains(q) && !num.contains(q) && !id.contains(q)) {
          return false;
        }
      }
      return true;
    }).toList()
      ..sort((a, b) {
        final da = a.created;
        final db = b.created;
        if (da == null && db == null) return 0;
        if (da == null) return 1;
        if (db == null) return -1;
        return db.compareTo(da);
      });
  }

  double get _totalIncome =>
      _filtered.fold<double>(0, (s, o) => s + _orderTotal(o));

  String _statusLabel(int? statusId) {
    switch (statusId) {
      case 1:
        return 'pending'.tr();
      case 2:
        return 'confirmed'.tr();
      case 3:
        return 'cancelled'.tr();
      case 4:
        return 'delivered'.tr();
      default:
        return statusId != null ? 'Status $statusId' : '-';
    }
  }

  Color _statusColor(int? statusId) {
    switch (statusId) {
      case 1:
        return AppTheme.warningColor;
      case 2:
        return AppTheme.successColor;
      case 3:
        return AppTheme.errorColor;
      case 4:
        return const Color(0xFF2563EB);
      default:
        return Colors.blueGrey;
    }
  }

  Future<void> _pickFrom() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _from,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null) setState(() => _from = picked);
  }

  Future<void> _pickTo() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _to,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null) setState(() => _to = picked);
  }

  void _setThisMonth() {
    final now = DateTime.now();
    setState(() {
      _from = DateTime(now.year, now.month, 1);
      _to = now;
    });
  }

  void _setLastMonth() {
    final now = DateTime.now();
    final firstThis = DateTime(now.year, now.month, 1);
    final lastPrev = firstThis.subtract(const Duration(days: 1));
    setState(() {
      _from = DateTime(lastPrev.year, lastPrev.month, 1);
      _to = lastPrev;
    });
  }

  void _setThisYear() {
    final now = DateTime.now();
    setState(() {
      _from = DateTime(now.year, 1, 1);
      _to = now;
    });
  }

  @override
  Widget build(BuildContext context) {
    final list = _filtered;

    return Scaffold(
      backgroundColor: const Color(0xFFF6F7F9),
      appBar: AppBrandAppBar(
        titleText: 'income_report'.tr(),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _load,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!, textAlign: TextAlign.center),
                      TextButton(onPressed: _load, child: Text('retry'.tr())),
                    ],
                  ),
                )
              : Column(
                  children: [
                    _buildSummaryHeader(list.length),
                    _buildFilters(),
                    Expanded(
                      child: list.isEmpty
                          ? Center(child: Text('no_orders_found'.tr()))
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                              itemCount: list.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, index) =>
                                  _buildOrderCard(list[index]),
                            ),
                    ),
                  ],
                ),
    );
  }

  Widget _buildSummaryHeader(int count) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppTheme.primaryGradient,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'total_income'.tr(),
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.9),
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            NumberFormatters.currency(_totalIncome),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '$count ${'orders'.tr().toLowerCase()} · '
            '${DateFormat.yMMMd().format(_from)} – ${DateFormat.yMMMd().format(_to)}',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilters() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _chip('this_month'.tr(), _setThisMonth),
                const SizedBox(width: 8),
                _chip('last_month'.tr(), _setLastMonth),
                const SizedBox(width: 8),
                _chip('this_year'.tr(), _setThisYear),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickFrom,
                  icon: const Icon(Icons.calendar_today, size: 16),
                  label: Text(DateFormat.yMMMd().format(_from)),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Text('–'),
              ),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickTo,
                  icon: const Icon(Icons.event, size: 16),
                  label: Text(DateFormat.yMMMd().format(_to)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<int?>(
            initialValue: _statusFilter,
            decoration: InputDecoration(
              labelText: 'status'.tr(),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            items: [
              DropdownMenuItem(value: null, child: Text('all'.tr())),
              DropdownMenuItem(value: 1, child: Text('pending'.tr())),
              DropdownMenuItem(value: 2, child: Text('confirmed'.tr())),
              DropdownMenuItem(value: 3, child: Text('cancelled'.tr())),
              DropdownMenuItem(value: 4, child: Text('delivered'.tr())),
            ],
            onChanged: (v) => setState(() => _statusFilter = v),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _searchController,
            decoration: InputDecoration(
              hintText: 'search_orders_hint'.tr(),
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _query.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                    )
                  : null,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 0),
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, VoidCallback onTap) {
    return ActionChip(
      label: Text(label),
      onPressed: onTap,
      backgroundColor: const Color(0xFFFEE2E2),
      labelStyle: const TextStyle(
        color: AppTheme.primaryColor,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  Widget _buildOrderCard(Order order) {
    final total = _orderTotal(order);
    final statusColor = _statusColor(order.statusId);
    final date = order.created;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      elevation: 0,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => OrderDetailScreen(
                order: order,
                customer: order.customerId != null
                    ? _customers[order.customerId!]
                    : null,
              ),
            ),
          );
        },
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE5E7EB)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      order.orderNumber ?? '#${order.orderId ?? '-'}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  Text(
                    NumberFormatters.currency(total),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                _customerName(order),
                style: TextStyle(color: Colors.grey[700], fontSize: 13.5),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      _statusLabel(order.statusId),
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (date != null)
                    Text(
                      DateFormat.yMMMd().add_Hm().format(date.toLocal()),
                      style: TextStyle(color: Colors.grey[500], fontSize: 12),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
