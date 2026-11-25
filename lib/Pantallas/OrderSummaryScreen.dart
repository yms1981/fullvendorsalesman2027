import 'package:dio/dio.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../Models/Customers.dart';
import '../application/globalVariables.dart';
import '../database/CartHelper.dart';
import '../db/offline_saved_db.dart';
import '../network/apis.dart';
import '../theme/app_theme.dart';
import '../utils/AppBrandAppBar.dart';
import '../utils/ConnectivityHelper.dart';
import '../utils/GlobalChatFab.dart';
import '../utils/NumberFormatters.dart';
import 'SelectCustomerForOrderScreen.dart';

/// Pantalla final antes de crear la orden: cliente, shipping y comentarios.
/// Permite elegir/cambiar cliente sin vaciar el carrito y recalcula precios
/// según el grupo del cliente.
class OrderSummaryScreen extends StatefulWidget {
  final Map<String, dynamic> customerMap;
  final List<Map<String, dynamic>> lines;
  final double discountPct;
  final double subtotal;
  final double total;
  final int totalQuantity;
  final String initialNotes;

  const OrderSummaryScreen({
    super.key,
    required this.customerMap,
    required this.lines,
    required this.discountPct,
    required this.subtotal,
    required this.total,
    required this.totalQuantity,
    this.initialNotes = '',
  });

  @override
  State<OrderSummaryScreen> createState() => _OrderSummaryScreenState();
}

class _OrderSummaryScreenState extends State<OrderSummaryScreen> {
  late final TextEditingController _notesController;
  bool _isPlacingOrder = false;
  bool _isUpdatingCustomer = false;

  late Map<String, dynamic> _customerMap;
  late List<Map<String, dynamic>> _lines;
  late double _discountPct;
  late double _subtotal;
  late double _total;
  late int _totalQuantity;
  Map<String, dynamic>? _groupMap;

  @override
  void initState() {
    super.initState();
    _notesController = TextEditingController(text: widget.initialNotes);
    _customerMap = Map<String, dynamic>.from(widget.customerMap);
    _lines = widget.lines
        .map((l) => Map<String, dynamic>.from(l))
        .toList(growable: true);
    _discountPct = widget.discountPct;
    _subtotal = widget.subtotal;
    _total = widget.total;
    _totalQuantity = widget.totalQuantity;
    _loadInitialGroup();
  }

  Future<void> _loadInitialGroup() async {
    final groupId = _safeInt(_customerMap['group_id']);
    if (groupId <= 0) return;
    try {
      final groups = await Apis.instance.getCustomerGroupsFromDatabase();
      if (groups == null) return;
      for (final g in groups) {
        if (g.groupId == groupId) {
          if (!mounted) return;
          setState(() => _groupMap = g.toJson());
          return;
        }
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  static String _s(dynamic v) =>
      (v == null || v.toString().trim().isEmpty) ? '' : v.toString().trim();

  static int _safeInt(dynamic v) {
    if (v == null) return 0;
    if (v is int) return v;
    if (v is double) return v.toInt();
    return int.tryParse(v.toString()) ?? 0;
  }

  static double _safeDouble(dynamic v) {
    if (v == null) return 0.0;
    if (v is double) return v;
    if (v is int) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0.0;
  }

  static double _calculateAdjustedPrice(
    double originalPrice,
    Map<String, dynamic>? groupMap,
  ) {
    if (groupMap == null) return originalPrice;
    final percentageOnPrice =
        (groupMap['percentage_on_price'] as String?)?.toLowerCase() ?? '';
    final percentPriceAmount =
        double.tryParse(groupMap['percent_price_amount']?.toString() ?? '0') ??
            0.0;
    if (percentPriceAmount == 0.0) return originalPrice;
    if (percentageOnPrice.contains('increase')) {
      return originalPrice * (1 + (percentPriceAmount / 100));
    }
    if (percentageOnPrice.contains('decrease')) {
      return originalPrice * (1 - (percentPriceAmount / 100));
    }
    return originalPrice;
  }

  bool get _hasCustomer => _safeInt(_customerMap['customer_id']) > 0;

  String get _customerName {
    if (!_hasCustomer) return 'no_customer_selected'.tr();
    final name = _s(_customerMap['name']);
    if (name.isNotEmpty) return name;
    final business = _s(_customerMap['business_name']);
    return business.isNotEmpty ? business : 'N/A';
  }

  String get _businessName => _s(_customerMap['business_name']);

  String get _phone {
    final cell = _s(_customerMap['cell_phone']);
    if (cell.isNotEmpty) return cell;
    return _s(_customerMap['phone']);
  }

  String get _email => _s(_customerMap['email']);

  String get _shippingAddress {
    final delivery = _s(_customerMap['commercial_delivery_address']);
    if (delivery.isNotEmpty) return delivery;
    final dispatch = _s(_customerMap['dispatch_delivery_address']);
    if (dispatch.isNotEmpty) return dispatch;

    final parts = [
      _s(_customerMap['commercial_address']),
      _s(_customerMap['commercial_zone']),
      _s(_customerMap['commercial_city']),
      _s(_customerMap['commercial_state']),
      _s(_customerMap['commercial_country']),
      _s(_customerMap['commercial_zip_code']),
    ].where((e) => e.isNotEmpty);
    return parts.join(', ');
  }

  void _recalculateTotals({
    required Map<String, dynamic> customerMap,
    required Map<String, dynamic>? groupMap,
  }) {
    final discountPct = _safeDouble(customerMap['discount']);
    double subtotal = 0;
    int totalQty = 0;
    final newLines = <Map<String, dynamic>>[];

    for (final line in _lines) {
      final product = line['product'];
      final productMap =
          product is Map<String, dynamic> ? product : <String, dynamic>{};
      final qty = (line['quantity'] as int?) ?? 0;
      final salePrice = _safeDouble(
        productMap['sale_price'] ?? productMap['price'] ?? line['price'],
      );
      final adjusted = _calculateAdjustedPrice(salePrice, groupMap);
      final lineTotal = qty * adjusted;
      subtotal += lineTotal;
      totalQty += qty;
      newLines.add({
        ...line,
        'price': adjusted,
        'lineTotal': lineTotal,
      });
    }

    final discountAmount =
        discountPct > 0 ? subtotal * (discountPct / 100) : 0.0;

    setState(() {
      _customerMap = customerMap;
      _groupMap = groupMap;
      _lines = newLines;
      _discountPct = discountPct;
      _subtotal = subtotal;
      _total = subtotal - discountAmount;
      _totalQuantity = totalQty;
    });
  }

  Future<void> _changeCustomer() async {
    if (_isPlacingOrder || _isUpdatingCustomer) return;

    final selected = await Navigator.of(context).push<Customers>(
      MaterialPageRoute(
        builder: (_) => const SelectCustomerForOrderScreen(),
      ),
    );
    if (selected == null || !mounted) return;

    setState(() => _isUpdatingCustomer = true);
    try {
      Map<String, dynamic>? groupJson;
      final groupId = selected.groupId ?? 0;
      if (groupId > 0) {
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

      final customerJson = selected.toJson();
      // No vaciar productos: solo asociar cliente/grupo a la sesión del carrito.
      await CartHelper.saveCartCustomerAndGroup(customerJson, groupJson);

      final globals = GlobalVariables();
      globals.setOrderCustomer(
        customerId: selected.customerId,
        groupId: selected.groupId,
        discount: selected.discount?.toDouble() ?? 0.0,
        name: selected.companyTitleName,
      );

      if (!mounted) return;
      _recalculateTotals(customerMap: customerJson, groupMap: groupJson);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${'customer'.tr()}: ${selected.companyTitleName}',
          ),
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${'error'.tr()}: $e'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isUpdatingCustomer = false);
    }
  }

  Future<void> _placeOrder() async {
    final globals = GlobalVariables();
    int companyId = globals.companyId;
    if (companyId <= 0 && _customerMap.containsKey('company_id')) {
      companyId = _safeInt(_customerMap['company_id']);
    }
    final customerId = _safeInt(_customerMap['customer_id']);

    if (!_hasCustomer || customerId <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('please_select_customer'.tr()),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _changeCustomer();
      return;
    }
    if (companyId <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('missing_company_order'.tr()),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _isPlacingOrder = true);
    // Backend (StoreOrderRequest + OrderController):
    // - seller_id != 0 → debe existir en sellers.id
    // - seller_id == 0 → resuelve por user_id del token (rol seller)
    // No bloquear ni mandar userId: eso provoca "seller id is invalid".
    var sellerId =
        await Apis.instance.resolveLoggedInSellerId(tryApiRefresh: true);
    if (sellerId <= 0) sellerId = 0;
    if (!mounted) return;

    final productsList = <Map<String, dynamic>>[];
    for (final line in _lines) {
      final itemNotes = (line['itemNotes'] as String?)?.trim() ?? '';
      final productMap = <String, dynamic>{
        'pro_id': line['proId'] as int,
        'qty': line['quantity'] as int,
        'price': line['price'] as double,
        'fixed_price': true,
      };
      if (itemNotes.isNotEmpty) {
        productMap['comment'] = itemNotes;
        productMap['comments'] = itemNotes;
      }
      productsList.add(productMap);
    }

    final orderMap = <String, dynamic>{
      'company_id': companyId,
      'customer_id': customerId,
      'seller_id': sellerId,
      'discount_type': 1,
      'discount': _discountPct,
      'proforma': false,
      'products': productsList,
    };
    final notes = _notesController.text.trim();
    if (notes.isNotEmpty) orderMap['internal_comments'] = notes;
    await CartHelper.saveCartOrderNotes(notes.isEmpty ? null : notes);

    try {
      final online = await ConnectivityHelper.hasInternetConnection();

      // Con conexión: enviar de inmediato al servidor.
      if (online) {
        try {
          await Apis.instance.createOrder(orderMap);
          if (!mounted) return;
          await CartHelper.clearCart();
          if (!mounted) return;
          CartHelper.orderCreatedNotifier.value++;
          Navigator.of(context).popUntil((route) => route.isFirst);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('order_created_success'.tr()),
              backgroundColor: Colors.green,
              behavior: SnackBarBehavior.floating,
            ),
          );
          return;
        } on DioException catch (e) {
          final noResponse = e.response == null;
          final networkFail = noResponse &&
              (e.type == DioExceptionType.connectionTimeout ||
                  e.type == DioExceptionType.sendTimeout ||
                  e.type == DioExceptionType.receiveTimeout ||
                  e.type == DioExceptionType.connectionError ||
                  e.type == DioExceptionType.unknown);
          if (!networkFail) rethrow;
          print('⚠️ createOrder red falló → cola offline: ${e.message}');
        }
      }

      orderMap['customer_name'] = _customerName;
      if (_businessName.isNotEmpty) {
        orderMap['business_name'] = _businessName;
      }
      orderMap['order_total'] = _total;
      await OfflineSavedDB.instance.enqueueOrder(orderData: orderMap);
      if (!mounted) return;
      await CartHelper.clearCart();
      if (!mounted) return;
      CartHelper.orderCreatedNotifier.value++;
      Navigator.of(context).popUntil((route) => route.isFirst);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('order_queued_offline'.tr()),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on DioException catch (e) {
      if (!mounted) return;
      setState(() => _isPlacingOrder = false);
      final msg = e.response?.data?.toString() ?? e.message ?? 'error'.tr();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${'error'.tr()}: $msg'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isPlacingOrder = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${'error'.tr()}: $e'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final shipping = _shippingAddress;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBrandAppBar(
        titleText: 'order_summary'.tr(),
        actions: [
          const CompanyChatAppBarButton(),
          TextButton(
            onPressed:
                _isPlacingOrder ? null : () => Navigator.of(context).pop(),
            style: TextButton.styleFrom(
              foregroundColor: Colors.white,
              disabledForegroundColor: Colors.white.withValues(alpha: 0.45),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: Text(
              'cancel'.tr(),
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8, top: 8, bottom: 8),
            child: TextButton(
              onPressed: _isPlacingOrder ? null : _placeOrder,
              style: TextButton.styleFrom(
                foregroundColor: AppTheme.primaryColor,
                backgroundColor: Colors.white,
                disabledForegroundColor:
                    AppTheme.primaryColor.withValues(alpha: 0.4),
                disabledBackgroundColor: Colors.white.withValues(alpha: 0.55),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                visualDensity: VisualDensity.compact,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: _isPlacingOrder
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppTheme.primaryColor,
                      ),
                    )
                  : Text(
                      'place_order'.tr(),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _sectionCard(
              title: 'customer'.tr(),
              icon: Icons.person_outline,
              trailing: IconButton(
                tooltip: _hasCustomer
                    ? 'change_customer'.tr()
                    : 'select_customer'.tr(),
                onPressed: (_isPlacingOrder || _isUpdatingCustomer)
                    ? null
                    : _changeCustomer,
                icon: _isUpdatingCustomer
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        _hasCustomer
                            ? Icons.swap_horiz_rounded
                            : Icons.person_add_alt_1_outlined,
                        color: AppTheme.primaryColor,
                      ),
              ),
              child: InkWell(
                onTap: (_isPlacingOrder || _isUpdatingCustomer)
                    ? null
                    : _changeCustomer,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _customerName,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                          color: _hasCustomer
                              ? const Color(0xFF111827)
                              : Colors.orange[800],
                        ),
                      ),
                      if (_hasCustomer &&
                          _businessName.isNotEmpty &&
                          _businessName != _customerName) ...[
                        const SizedBox(height: 4),
                        Text(
                          _businessName,
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey[700],
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      if (_hasCustomer && _phone.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        _infoLine(Icons.phone_outlined, _phone),
                      ],
                      if (_hasCustomer && _email.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        _infoLine(Icons.email_outlined, _email),
                      ],
                      const SizedBox(height: 8),
                      Text(
                        _hasCustomer
                            ? 'tap_to_change_customer'.tr()
                            : 'please_select_customer'.tr(),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.primaryColor.withValues(alpha: 0.9),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            _sectionCard(
              title: 'shipping_address'.tr(),
              icon: Icons.local_shipping_outlined,
              child: Text(
                _hasCustomer && shipping.isNotEmpty ? shipping : 'N/A',
                style: TextStyle(
                  fontSize: 14,
                  height: 1.4,
                  color: _hasCustomer && shipping.isNotEmpty
                      ? const Color(0xFF374151)
                      : Colors.grey[500],
                ),
              ),
            ),
            const SizedBox(height: 12),
            _sectionCard(
              title: 'additional_comments'.tr(),
              icon: Icons.notes_outlined,
              child: TextField(
                controller: _notesController,
                maxLines: 4,
                minLines: 3,
                decoration: InputDecoration(
                  hintText: 'note_optional'.tr(),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: Colors.grey.shade300),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: Colors.grey.shade300),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                        color: AppTheme.primaryColor, width: 1.5),
                  ),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  filled: true,
                  fillColor: Colors.grey.shade50,
                ),
                onChanged: (value) {
                  CartHelper.saveCartOrderNotes(
                      value.trim().isEmpty ? null : value);
                },
              ),
            ),
            const SizedBox(height: 12),
            _sectionCard(
              title: 'cart_summary'.tr(),
              icon: Icons.receipt_long_outlined,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Icon(Icons.inventory_2_outlined,
                            size: 18, color: Colors.grey[600]),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${'total_sku'.tr()}: ${_lines.length}  ·  ${'total_quantity'.tr()}: $_totalQuantity',
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.grey[800],
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  _kv(
                    'total_order_value'.tr(),
                    NumberFormatters.currency(_subtotal),
                  ),
                  _kv(
                    '${'discount'.tr()} (${_discountPct.toStringAsFixed(0)}%)',
                    NumberFormatters.currency(
                      _discountPct > 0
                          ? _subtotal * (_discountPct / 100)
                          : 0.0,
                    ),
                    valueColor: const Color(0xFF5B5F97),
                  ),
                  const Divider(height: 20),
                  _kv(
                    'total_amount'.tr(),
                    NumberFormatters.currency(_total),
                    emphasize: true,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionCard({
    required String title,
    required IconData icon,
    required Widget child,
    Widget? trailing,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: AppTheme.primaryColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: Color(0xFF111827),
                  ),
                ),
              ),
              if (trailing != null) trailing,
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _infoLine(IconData icon, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: Colors.grey[600]),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontSize: 13, color: Colors.grey[800]),
          ),
        ),
      ],
    );
  }

  Widget _kv(
    String label,
    String value, {
    bool emphasize = false,
    Color? valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: emphasize ? FontWeight.w800 : FontWeight.w500,
                color: emphasize ? AppTheme.primaryColor : Colors.grey[700],
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: emphasize ? 15 : 13,
              fontWeight: FontWeight.w800,
              color: emphasize
                  ? AppTheme.primaryColor
                  : (valueColor ?? const Color(0xFF111827)),
            ),
          ),
        ],
      ),
    );
  }
}
