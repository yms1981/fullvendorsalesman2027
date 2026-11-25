import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../Models/Country_Model.dart';
import '../Models/Customers.dart';
import '../Models/Order_Model.dart';
import '../application/globalVariables.dart';
import '../database/CartHelper.dart';
import '../database/OrderStatusCatalog.dart';
import '../db/shared_pref.dart';
import '../network/apis.dart';
import '../theme/app_theme.dart';
import '../utils/ConnectivityHelper.dart';
import '../utils/NumberFormatters.dart';
import '../utils/PhoneFormatter.dart';
import 'CartFormScreen.dart';
import 'OrderDetailScreen.dart';
import 'SelectCustomerForOrderScreen.dart';

class SalesTab extends StatefulWidget {
  /// Se llama cuando el usuario elige un cliente para iniciar una nueva orden.
  /// El padre debe guardar el cliente y navegar a Productos.
  final Future<void> Function(Customers customer)? onCustomerSelectedForNewOrder;

  const SalesTab({
    super.key,
    this.onCustomerSelectedForNewOrder,
  });

  @override
  State<SalesTab> createState() => SalesTabState();
}

class SalesTabState extends State<SalesTab> {
  int _cartCount = 0;
  final List<Order> _orders = [];
  final Map<int, Customers> _customersById = {};
  List<Country_Model> _countries = [];
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  bool _isLoading = false;
  bool _isLoadingMore = false;
  String? _errorMessage;
  String _searchQuery = '';
  int _currentPage = 1;
  int _lastPage = 1;
  int _totalOrders = 0;
  /// 0 = pendientes, 1 = completadas
  int _statusTab = 0;
  int _sellerId = 0;
  /// Completadas: 0 = mes actual; 60/90/120/180 = últimos N días.
  int _completedPeriodDays = 0;

  @override
  void initState() {
    super.initState();
    _loadCartCount();
    CartHelper.cartCountNotifier.addListener(_onCartCountChanged);
    CartHelper.orderCreatedNotifier.addListener(_onOrderCreated);
    _scrollController.addListener(_onScroll);
    _bootstrap();
  }

  @override
  void dispose() {
    CartHelper.cartCountNotifier.removeListener(_onCartCountChanged);
    CartHelper.orderCreatedNotifier.removeListener(_onOrderCreated);
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    // Catálogo local status_order (pending/completed por cod_status).
    await OrderStatusCatalog.ensureTable();
    // Primero seller local + órdenes locales (sin esperar API/países).
    await _resolveSellerId();
    await _loadOrders(refresh: true);
    // Enriquecer en paralelo; no bloquean la lista.
    // ignore: unawaited_futures
    Future.wait([
      _loadCustomersMap(),
      _loadCountries(),
    ]);
  }

  Future<void> _resolveSellerId() async {
    try {
      final userId = GlobalVariables().profile?.id ??
          fullvendorsalesmanSharedPref.instance.userId ??
          0;
      if (userId <= 0) {
        _sellerId = 0;
        return;
      }
      final sellerId = await Apis.instance.getSellerIdByUserId(userId);
      _sellerId = sellerId ?? 0;
    } catch (_) {
      _sellerId = 0;
    }
  }

  /// Primer día del mes actual (local) y primer día del mes siguiente.
  (DateTime, DateTime) _currentMonthRange() {
    final now = DateTime.now();
    final from = DateTime(now.year, now.month, 1);
    final to = DateTime(now.year, now.month + 1, 1);
    return (from, to);
  }

  (DateTime, DateTime) _lastDaysRange(int days) {
    final now = DateTime.now();
    final startToday = DateTime(now.year, now.month, now.day);
    final from = startToday.subtract(Duration(days: days));
    final to = startToday.add(const Duration(days: 1));
    return (from, to);
  }

  /// Rango activo según tab/periodo (completadas puede usar últimos N días).
  (DateTime, DateTime) _activeDateRange() {
    if (_statusTab == 1 && _completedPeriodDays > 0) {
      return _lastDaysRange(_completedPeriodDays);
    }
    return _currentMonthRange();
  }

  int? get _activeDaysParam =>
      (_statusTab == 1 && _completedPeriodDays > 0)
          ? _completedPeriodDays
          : null;

  String get _periodLabel {
    if (_statusTab != 1 || _completedPeriodDays <= 0) {
      return 'current_month'.tr();
    }
    switch (_completedPeriodDays) {
      case 60:
        return 'last_60_days'.tr();
      case 90:
        return 'last_90_days'.tr();
      case 120:
        return 'last_120_days'.tr();
      case 180:
        return 'last_180_days'.tr();
      default:
        return 'current_month'.tr();
    }
  }

  Future<void> _onCompletedPeriodChanged(int days) async {
    if (_completedPeriodDays == days) return;
    setState(() => _completedPeriodDays = days);
    await _loadOrders(refresh: true, forceRemote: true);
  }

  Future<void> _loadCountries() async {
    try {
      final countries = await Apis.instance.getCountries();
      if (!mounted || countries == null) return;
      setState(() => _countries = countries);
    } catch (e) {
      print('⚠️ No se pudieron cargar países: $e');
    }
  }

  String _formatCustomerPhone(Customers? customer) {
    if (customer == null) return '';
    final raw = customer.phone ?? customer.cellPhone;
    if (raw == null || raw.trim().isEmpty) return '';
    final country = PhoneFormatter.findCountryByName(
      _countries,
      customer.commercialCountry,
    );
    return PhoneFormatter.formatForDisplay(raw, country);
  }

  String? _cleanLocation(Customers? customer) {
    if (customer == null) return null;
    final cleaned = customer.cardAddressDisplay.trim();
    return cleaned.isEmpty ? null : cleaned;
  }

  Future<void> _loadCustomersMap() async {
    try {
      // Solo BD local — el API es para Sync / Refresh.
      final customers = await Apis.instance.getCustomersFromDatabase();
      if (!mounted || customers == null) return;
      final map = <int, Customers>{};
      for (final c in customers) {
        final id = c.customerId;
        if (id != null && id > 0) map[id] = c;
      }
      setState(() {
        _customersById
          ..clear()
          ..addAll(map);
      });
    } catch (e) {
      print('⚠️ No se pudieron cargar clientes para órdenes: $e');
    }
  }

  void _onCartCountChanged() {
    if (mounted) {
      setState(() => _cartCount = CartHelper.cartCountNotifier.value);
    }
  }

  void _onOrderCreated() {
    _loadOrders(refresh: true);
  }

  Future<void> _loadCartCount() async {
    final count = await CartHelper.getCartCount();
    if (mounted) setState(() => _cartCount = count);
  }

  Future<void> _openCart() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => const CartFormScreen()),
    );
    await _loadCartCount();
  }

  Future<void> _startNewOrder() async {
    final customer = await Navigator.of(context).push<Customers>(
      MaterialPageRoute(
        builder: (context) => const SelectCustomerForOrderScreen(),
      ),
    );
    if (customer == null || !mounted) return;

    if (widget.onCustomerSelectedForNewOrder != null) {
      await widget.onCustomerSelectedForNewOrder!(customer);
    }
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 200 &&
        !_isLoadingMore &&
        !_isLoading &&
        _currentPage < _lastPage) {
      _loadOrders(page: _currentPage + 1);
    }
  }

  /// Refresh desde AppBar de Home: API seller+mes → BD local → lista.
  Future<void> refreshFromApi() async {
    final online = await ConnectivityHelper.hasInternetConnection();
    if (!online) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('no_internet_connection'.tr()),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
        ),
      );
      // Sin red: al menos refrescar desde BD local
      await _loadOrders(refresh: true);
      return;
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('syncing'.tr()),
        backgroundColor: AppTheme.primaryColor,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 1),
      ),
    );

    await Future.wait([
      _loadCustomersMap(),
      _loadCountries(),
      _resolveSellerId(),
    ]);
    await _loadOrders(refresh: true, forceRemote: true);

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${'orders'.tr()}: $_totalOrders · $_periodLabel',
        ),
        backgroundColor: Colors.green,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _loadOrders({
    bool refresh = false,
    int? page,
    bool forceRemote = false,
  }) async {
    final targetPage = page ?? (refresh ? 1 : _currentPage);
    if (refresh || targetPage == 1) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    } else {
      setState(() => _isLoadingMore = true);
    }

    try {
      if (_customersById.isEmpty) {
        await _loadCustomersMap();
      }
      if (_sellerId <= 0) {
        await _resolveSellerId();
      }

      final range = _activeDateRange();
      final days = _activeDaysParam;

      print(
        '📦 SalesTab orders seller=$_sellerId '
        'from=${range.$1.toIso8601String().substring(0, 10)} '
        'days=${days ?? 0} '
        'forceRemote=$forceRemote page=$targetPage',
      );

      // Solo el botón Refresh / cambio de periodo (forceRemote) llama API → BD.
      // Entrar a Orders / paginar = siempre BD local (aunque haya internet).
      if (forceRemote) {
        final online = await ConnectivityHelper.hasInternetConnection();
        if (online) {
          print('🌐 SalesTab: Refresh → orderListSeller → BD local');
          await Apis.instance.getOrders(
            page: 1,
            perPage: 9999,
            forceRefresh: true,
            sellerId: _sellerId > 0 ? _sellerId : null,
            fromDate: range.$1,
            toDate: range.$2,
            days: days,
          );
          if (_sellerId <= 0) {
            await _resolveSellerId();
          }
        }
      }

      var result = await Apis.instance.getOrdersFromDatabase(
        page: targetPage,
        perPage: 30,
        sellerId: _sellerId > 0 ? _sellerId : null,
        fromDate: range.$1,
        toDate: range.$2,
      );

      // Si BD estaba busy (sync imágenes), reintentar una vez más.
      if (result == null && targetPage == 1) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        result = await Apis.instance.getOrdersFromDatabase(
          page: targetPage,
          perPage: 30,
          sellerId: _sellerId > 0 ? _sellerId : null,
          fromDate: range.$1,
          toDate: range.$2,
        );
      }

      print('📦 SalesTab local total=${result?.total ?? 0}');
      if (result != null) {
        for (final o in result.orders) {
          final cod = o.statusId;
          final bucket = OrderStatusCatalog.isPending(cod)
              ? 'PENDING'
              : (OrderStatusCatalog.isCompleted(cod) ? 'COMPLETED' : 'HIDDEN');
          print(
            '  🧾 Sales order_id=${o.orderId} number=${o.orderNumber} '
            'cod_status=$cod (${OrderStatusCatalog.labelFor(cod, spanish: true)}) '
            'name_en=${o.statusNameEnglish} bucket=$bucket',
          );
        }
      }
      if (!mounted) return;

      // No vaciar la lista si la lectura falló (p.ej. SQLite locked).
      if (result == null) {
        if (_orders.isEmpty) {
          setState(() {
            _errorMessage = 'orders_load_error'.tr();
          });
        }
        return;
      }

      setState(() {
        if (targetPage == 1) {
          _orders
            ..clear()
            ..addAll(result!.orders);
        } else {
          _orders.addAll(result!.orders);
        }
        _currentPage = result.currentPage;
        _lastPage = result.lastPage;
        _totalOrders = result.total;
        _errorMessage = null;
      });
    } catch (e) {
      print('❌ SalesTab _loadOrders: $e');
      if (!mounted) return;
      // Conservar datos ya mostrados si hay error transitorio.
      if (_orders.isEmpty) {
        setState(() {
          _errorMessage = e.toString();
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isLoadingMore = false;
        });
      }
    }
  }

  Customers? _customerFor(Order order) {
    final id = order.customerId;
    if (id == null) return null;
    return _customersById[id];
  }

  String _customerTitle(Order order) {
    final embedded = order.displayCustomerTitle;
    if (embedded.isNotEmpty) return embedded;
    final c = _customerFor(order);
    if (c == null) return '${'customer'.tr()} #${order.customerId ?? '-'}';
    return c.businessDisplayName;
  }

  String? _customerSubtitle(Order order) {
    final business = order.businessName?.trim();
    final name = order.customerName?.trim();
    if (business != null &&
        business.isNotEmpty &&
        name != null &&
        name.isNotEmpty &&
        business.toLowerCase() != name.toLowerCase()) {
      return name;
    }
    final c = _customerFor(order);
    if (c == null) return null;
    final cName = c.name?.trim();
    final cBusiness = c.businessName?.trim();
    if (cBusiness != null &&
        cBusiness.isNotEmpty &&
        cName != null &&
        cName.isNotEmpty &&
        cBusiness.toLowerCase() != cName.toLowerCase()) {
      return cName;
    }
    return null;
  }

  /// Solo órdenes con cod_status mapeado (pending ∪ completed).
  List<Order> get _listableOrders => _orders
      .where((o) => OrderStatusCatalog.isListable(o.statusId))
      .toList();

  List<Order> get _ordersByStatusTab {
    if (_statusTab == 1) {
      return _listableOrders
          .where((o) => OrderStatusCatalog.isCompleted(o.statusId))
          .toList();
    }
    return _listableOrders
        .where((o) => OrderStatusCatalog.isPending(o.statusId))
        .toList();
  }

  int get _pendingCount => _listableOrders
      .where((o) => OrderStatusCatalog.isPending(o.statusId))
      .length;
  int get _completedCount => _listableOrders
      .where((o) => OrderStatusCatalog.isCompleted(o.statusId))
      .length;

  List<Order> get _filteredOrders {
    final base = _ordersByStatusTab;
    if (_searchQuery.trim().isEmpty) return base;
    final q = _searchQuery.trim().toLowerCase();
    return base.where((o) {
      final number = o.orderNumber?.toLowerCase() ?? '';
      final id = '${o.orderId ?? ''}';
      final customerId = '${o.customerId ?? ''}';
      final customer = _customerFor(o);
      final name = (customer?.name ?? o.customerName ?? '').toLowerCase();
      final business =
          (customer?.businessName ?? o.businessName ?? '').toLowerCase();
      final email = (customer?.email ?? o.customerEmail ?? '').toLowerCase();
      final phone = (customer?.primaryPhone ?? o.customerPhone ?? '')
          .toLowerCase();
      return number.contains(q) ||
          id.contains(q) ||
          customerId.contains(q) ||
          name.contains(q) ||
          business.contains(q) ||
          email.contains(q) ||
          phone.contains(q);
    }).toList();
  }

  String _formatDate(DateTime? date) {
    if (date == null) return '-';
    return NumberFormatters.date(date.toLocal(), withTime: true);
  }

  String _formatMoney(double value) {
    return NumberFormatters.currency(value);
  }

  String _statusLabel(Order order) {
    final fromApi =
        order.statusLabelForLocale(context.locale.languageCode);
    if (fromApi != null && fromApi.isNotEmpty) return fromApi;
    // Fallback por cod_status (tabla status_orders).
    final lang = context.locale.languageCode.toLowerCase();
    return OrderStatusCatalog.labelFor(
      order.statusId,
      spanish: lang.startsWith('es'),
    );
  }

  Color _statusColor(int? statusId) {
    if (OrderStatusCatalog.isCompleted(statusId)) {
      return AppTheme.successColor;
    }
    if (OrderStatusCatalog.isPending(statusId)) {
      return AppTheme.warningColor;
    }
    return Colors.blueGrey;
  }

  String _initials(String text) {
    final parts = text
        .trim()
        .split(RegExp(r'\s+'))
        .where((e) => e.isNotEmpty)
        .take(2)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
    }
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    // Sin AppBar propio: usa el de HomeScreen (evita doble title bar).
    return Scaffold(
      backgroundColor: const Color(0xFFF6F7F9),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _startNewOrder,
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_shopping_cart),
        label: Text('new_order'.tr()),
      ),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        onChanged: (value) =>
                            setState(() => _searchQuery = value),
                        decoration: InputDecoration(
                          hintText: 'search_orders_hint'.tr(),
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: _searchQuery.isEmpty
                              ? null
                              : IconButton(
                                  icon: const Icon(Icons.close, size: 18),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                ),
                          filled: true,
                          fillColor: const Color(0xFFF3F4F6),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                          contentPadding:
                              const EdgeInsets.symmetric(horizontal: 12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      icon: const Icon(Icons.refresh),
                      tooltip: 'refresh'.tr(),
                      color: AppTheme.primaryColor,
                      onPressed: _isLoading ? null : refreshFromApi,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _buildStatusTabs(),
                if (_statusTab == 1) ...[
                  const SizedBox(height: 10),
                  _buildCompletedPeriodFilter(),
                ],
                if (_listableOrders.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    '${_filteredOrders.length} ${'of'.tr()} ${_listableOrders.length} ${'orders'.tr().toLowerCase()} · $_periodLabel',
                    style: TextStyle(
                      color: Colors.grey[600],
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildCompletedPeriodFilter() {
    Widget periodChip({
      required String label,
      required int days,
    }) {
      final selected = _completedPeriodDays == days;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Material(
          color: selected
              ? AppTheme.primaryColor.withValues(alpha: 0.12)
              : Colors.white,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: _isLoading ? null : () => _onCompletedPeriodChanged(days),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: selected
                      ? AppTheme.primaryColor
                      : const Color(0xFFE5E7EB),
                ),
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: selected
                      ? AppTheme.primaryColor
                      : Colors.grey[700],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: 36,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          periodChip(label: 'current_month'.tr(), days: 0),
          periodChip(label: 'last_60_days'.tr(), days: 60),
          periodChip(label: 'last_90_days'.tr(), days: 90),
          periodChip(label: 'last_120_days'.tr(), days: 120),
          periodChip(label: 'last_180_days'.tr(), days: 180),
        ],
      ),
    );
  }

  Widget _buildStatusTabs() {
    Widget chip({
      required String label,
      required int count,
      required int tab,
    }) {
      final selected = _statusTab == tab;
      return Expanded(
        child: Material(
          color: selected
              ? AppTheme.primaryColor
              : const Color(0xFFF3F4F6),
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () async {
              if (_statusTab == tab) return;
              final wasCompleted = _statusTab == 1;
              setState(() => _statusTab = tab);
              // Al entrar a Completadas con periodo != mes, recargar rango.
              if (tab == 1 && _completedPeriodDays > 0) {
                await _loadOrders(refresh: true, forceRemote: true);
              } else if (wasCompleted &&
                  tab == 0 &&
                  _completedPeriodDays > 0) {
                // Volver a pendientes → mes actual en BD local.
                await _loadOrders(refresh: true);
              }
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: selected
                          ? Colors.white
                          : AppTheme.secondaryColor,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? Colors.white.withValues(alpha: 0.2)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$count',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: selected
                            ? Colors.white
                            : AppTheme.primaryColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        chip(
          label: 'pending'.tr(),
          count: _pendingCount,
          tab: 0,
        ),
        const SizedBox(width: 8),
        chip(
          label: 'completed'.tr(),
          count: _completedCount,
          tab: 1,
        ),
      ],
    );
  }

  Widget _buildBody() {
    if (_isLoading && _orders.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null && _orders.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline, size: 56, color: Colors.grey[400]),
              const SizedBox(height: 12),
              Text(
                'orders_load_error'.tr(),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                _errorMessage!,
                style: TextStyle(color: Colors.grey[600], fontSize: 13),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => _loadOrders(refresh: true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryColor,
                  foregroundColor: Colors.white,
                ),
                child: Text('retry'.tr()),
              ),
            ],
          ),
        ),
      );
    }

    final orders = _filteredOrders;
    if (orders.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.receipt_long_outlined, size: 64, color: Colors.grey[400]),
            const SizedBox(height: 12),
            Text(
              'no_orders_found'.tr(),
              style: TextStyle(color: Colors.grey[600], fontSize: 16),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () async {
        await _loadCustomersMap();
        await _loadOrders(refresh: true);
      },
      color: AppTheme.primaryColor,
      child: ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        itemCount: orders.length + (_isLoadingMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index >= orders.length) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          return _buildOrderCard(orders[index]);
        },
      ),
    );
  }

  Widget _buildOrderCard(Order order) {
    final customer = _customerFor(order);
    final statusColor = _statusColor(order.statusId);
    final title = _customerTitle(order);
    final subtitle = _customerSubtitle(order);
    final email = customer?.email ?? order.customerEmail;
    final phone = _formatCustomerPhone(customer);
    final phoneText = phone.isNotEmpty
        ? phone
        : PhoneFormatter.formatForDisplay(
            order.customerPhone,
            PhoneFormatter.findCountryByName(
              _countries,
              customer?.commercialCountry,
            ),
          );
    final location = _cleanLocation(customer);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE8EAED)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _showOrderDetails(order),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: AppTheme.primaryColor.withValues(alpha: 0.1),
                      foregroundColor: AppTheme.primaryColor,
                      child: Text(
                        _initials(title),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.secondaryColor,
                              height: 1.25,
                            ),
                          ),
                          if (subtitle != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.grey[600],
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        _statusLabel(order),
                        style: TextStyle(
                          color: statusColor,
                          fontWeight: FontWeight.w700,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8F9FB),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      if (email != null && email.isNotEmpty)
                        _infoRow(Icons.email_outlined, email),
                      if (phoneText.isNotEmpty) ...[
                        if (email != null && email.isNotEmpty)
                          const SizedBox(height: 8),
                        _infoRow(Icons.phone_outlined, phoneText),
                      ],
                      if (location != null && location.isNotEmpty) ...[
                        if ((email != null && email.isNotEmpty) ||
                            phoneText.isNotEmpty)
                          const SizedBox(height: 8),
                        _infoRow(Icons.location_on_outlined, location),
                      ],
                      if (customer == null)
                        _infoRow(
                          Icons.badge_outlined,
                          '${'customer'.tr()} #${order.customerId ?? '-'}',
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            order.orderNumber ?? '#${order.orderId ?? '-'}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: Colors.grey[800],
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _formatDate(order.created),
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey[500],
                            ),
                          ),
                          if (order.hasInvoice) ...[
                            const SizedBox(height: 4),
                            Text(
                              '${'invoice'.tr()}: ${order.displayInvoiceNumber}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Colors.grey[700],
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.grey[100],
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${order.orderDetails.length} ${'products'.tr()}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey[700],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        _amountLabel(
                          'requested'.tr(),
                          _formatMoney(order.displayRequested),
                          emphasize: true,
                        ),
                        const SizedBox(height: 4),
                        _amountLabel(
                          'assigned'.tr(),
                          _formatMoney(order.displayAssigned),
                        ),
                      ],
                    ),
                  ],
                ),
                if (order.isProforma) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.purple.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'proforma'.tr(),
                      style: const TextStyle(
                        color: Colors.purple,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _amountLabel(
    String label,
    String value, {
    bool emphasize = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: Colors.grey[600],
            height: 1.1,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: emphasize ? 16 : 14,
            fontWeight: FontWeight.w800,
            color: emphasize ? AppTheme.primaryColor : AppTheme.secondaryColor,
            height: 1.15,
          ),
        ),
      ],
    );
  }

  Widget _infoRow(IconData icon, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 15, color: Colors.grey[500]),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 13,
              color: Colors.grey[700],
              height: 1.25,
            ),
          ),
        ),
      ],
    );
  }

  void _showOrderDetails(Order order) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => OrderDetailScreen(
          order: order,
          customer: _customerFor(order),
        ),
      ),
    );
  }
}
