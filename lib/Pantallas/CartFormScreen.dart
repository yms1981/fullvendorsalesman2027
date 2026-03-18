import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../application/globalVariables.dart';
import '../database/CartHelper.dart';
import '../Models/Seller_Model.dart';
import '../network/apis.dart';
import '../theme/app_theme.dart';

/// Pantalla del carrito: datos del cliente, productos y totales con descuento
class CartFormScreen extends StatefulWidget {
  const CartFormScreen({super.key});

  @override
  State<CartFormScreen> createState() => _CartFormScreenState();
}

class _CartFormScreenState extends State<CartFormScreen> {
  Map<String, dynamic>? _customerMap;
  Map<String, dynamic>? _groupMap;
  List<Map<String, dynamic>> _cartItems = [];
  List<Seller_Model>? _sellers;
  int? _selectedSellerId;
  bool _isLoading = true;
  bool _isCreatingOrder = false;
  late TextEditingController _orderNotesController;

  @override
  void initState() {
    super.initState();
    _orderNotesController = TextEditingController();
    _loadData();
  }

  @override
  void dispose() {
    _orderNotesController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final session = await CartHelper.getCartCustomerAndGroup();
    final customer = session['customer'];
    final group = session['group'];
    final orderNotes = session['order_notes']?.toString() ?? '';
    final groupMap = group is Map<String, dynamic> ? group : null;
    var items = await CartHelper.getCartItems();
    final List<Map<String, dynamic>> validItems = [];
    for (final item in items) {
      final product = item['product'] as Map<String, dynamic>?;
      if (product == null) continue;
      final qty = (item['quantity'] as int?) ?? 1;
      final salePrice = _safeDouble(product['sale_price'] ?? product['price']);
      final adjustedPrice = _calculateAdjustedPrice(salePrice, groupMap);
      if (qty <= 0 || adjustedPrice <= 0) {
        final proId =
            _safeInt(item['pro_id'] ?? product['pro_id'] ?? product['id']);
        if (proId > 0) await CartHelper.removeFromCart(proId);
      } else {
        validItems.add(item);
      }
    }
    List<Seller_Model>? sellers;
    int? defaultSellerId;
    try {
      sellers = await Apis.instance.getSellers();
      final userId = GlobalVariables().profile?.id ?? 0;
      if (userId > 0) defaultSellerId = await Apis.instance.getSellerIdByUserId(userId);
    } catch (_) {}
    if (mounted) {
      setState(() {
        _customerMap = customer is Map<String, dynamic> ? customer : null;
        _groupMap = groupMap;
        _cartItems = validItems;
        _sellers = sellers;
        _selectedSellerId = _selectedSellerId ?? defaultSellerId;
        if (_selectedSellerId == null && sellers != null && sellers.isNotEmpty) {
          final firstId = sellers.first.id;
          _selectedSellerId = firstId ?? 0;
        }
        _isLoading = false;
      });
      _orderNotesController.text = orderNotes;
    }
  }

  Future<void> _createOrder({
    required List<Map<String, dynamic>> lines,
    required double discountPct,
  }) async {
    if (_customerMap == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('no_customer_selected'.tr()),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    if (lines.isEmpty) return;

    final globals = GlobalVariables();
    int companyId = globals.companyId;
    if (companyId <= 0 && _customerMap!.containsKey('company_id')) {
      companyId = _safeInt(_customerMap!['company_id']);
    }
    final customerId = _safeInt(_customerMap!['customer_id']);
    final sellerId = _selectedSellerId ?? 0;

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
    if (customerId <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('no_customer_selected'.tr()),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    if (sellerId <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('select_seller'.tr()),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final productsList = <Map<String, dynamic>>[];
    for (final line in lines) {
      final itemNotes = (line['itemNotes'] as String?)?.trim() ?? '';
      final productMap = <String, dynamic>{
        'pro_id': line['proId'] as int,
        'qty': line['quantity'] as int,
        'price': line['price'] as double,
        'fixed_price': true,
      };
      if (itemNotes.isNotEmpty) productMap['comment'] = itemNotes;
      productsList.add(productMap);
    }

    final orderMap = <String, dynamic>{
      'company_id': companyId,
      'customer_id': customerId,
      'seller_id': sellerId,
      'discount_type': 1,
      'discount': discountPct,
      'proforma': false,
      'products': productsList,
    };
    final internalComments = _orderNotesController.text.trim();
    if (internalComments.isNotEmpty) orderMap['internal_comments'] = internalComments;

    setState(() => _isCreatingOrder = true);
    try {
      await Apis.instance.createOrder(orderMap);
      if (!mounted) return;
      await CartHelper.clearCart();
      if (!mounted) return;
      CartHelper.orderCreatedNotifier.value++;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('order_created_success'.tr()),
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on Exception catch (e) {
      debugPrint('Create order error: $e');
      if (!mounted) return;
      setState(() => _isCreatingOrder = false);
      String message = 'something_went_wrong'.tr();
      if (e is DioException) {
        final statusCode = e.response?.statusCode;
        if (e.response?.data != null) {
          final data = e.response!.data;
          if (data is Map<String, dynamic>) {
            message = (data['message'] ?? data['error'] ?? data['msg'] ?? message).toString();
          }
        }
        if (message == 'something_went_wrong'.tr() && statusCode == 403) {
          message = 'no_permission_create_order'.tr();
        } else if (message == 'something_went_wrong'.tr() &&
            (e.type == DioExceptionType.connectionError ||
                e.type == DioExceptionType.connectionTimeout ||
                e.type == DioExceptionType.sendTimeout)) {
          message = 'connection_error'.tr();
        }
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isCreatingOrder = false);
    }
  }

  static double _calculateAdjustedPrice(
      double originalPrice, Map<String, dynamic>? groupMap) {
    if (groupMap == null) return originalPrice;
    final percentageOnPrice =
        (groupMap['percentage_on_price'] as String?)?.toLowerCase() ?? '';
    final percentPriceAmount =
        double.tryParse(groupMap['percent_price_amount']?.toString() ?? '0') ?? 0.0;
    if (percentPriceAmount == 0.0) return originalPrice;
    if (percentageOnPrice.contains('increase')) {
      return originalPrice * (1 + (percentPriceAmount / 100));
    }
    if (percentageOnPrice.contains('decrease')) {
      return originalPrice * (1 - (percentPriceAmount / 100));
    }
    return originalPrice;
  }

  static double _safeDouble(dynamic v) {
    if (v == null) return 0.0;
    if (v is double) return v;
    if (v is int) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? 0.0;
    return 0.0;
  }

  static int _safeInt(dynamic v) {
    if (v == null) return 0;
    if (v is int) return v;
    if (v is double) return v.toInt();
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(
          title: Text('cart'.tr()),
          backgroundColor: AppTheme.primaryColor,
          foregroundColor: Colors.white,
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    double subtotal = 0.0;
    int totalQuantity = 0;
    final List<Map<String, dynamic>> lines = [];
    for (final item in _cartItems) {
      final product = item['product'] as Map<String, dynamic>?;
      if (product == null) continue;
      final proId = _safeInt(item['pro_id'] ?? product['pro_id'] ?? product['id']);
      final qty = (item['quantity'] as int?) ?? 1;
      final itemNotes = (item['notes'] as String?)?.trim() ?? '';
      final salePrice = _safeDouble(product['sale_price'] ?? product['price']);
      final adjustedPrice = _calculateAdjustedPrice(salePrice, _groupMap);
      final lineTotal = qty * adjustedPrice;
      subtotal += lineTotal;
      totalQuantity += qty;
      lines.add({
        'proId': proId,
        'name': product['name'] ?? 'Producto',
        'sku': product['sku'] ?? '',
        'quantity': qty,
        'price': adjustedPrice,
        'lineTotal': lineTotal,
        'itemNotes': itemNotes,
        'product': product,
      });
    }

    final discountPct = (_customerMap != null)
        ? (_customerMap!['discount'] is int
            ? (_customerMap!['discount'] as int).toDouble()
            : _safeDouble(_customerMap!['discount']))
        : 0.0;
    final discountAmount = discountPct > 0 ? subtotal * (discountPct / 100) : 0.0;
    final total = subtotal - discountAmount;

    return Scaffold(
      appBar: AppBar(
        title: Text('cart'.tr()),
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildCustomerCard(),
            const SizedBox(height: 16),
            Text(
              'products'.tr(),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppTheme.secondaryColor,
                  ),
            ),
            const SizedBox(height: 8),
            if (lines.isEmpty) _buildEmptyCartCard() else ...lines.map((line) => _buildCartLineItem(line)),
            const SizedBox(height: 16),
            _buildTotalsCard(
              subtotal: subtotal,
              totalQuantity: totalQuantity,
              discountPct: discountPct,
              discountAmount: discountAmount,
              total: total,
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text('cancel'.tr()),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: ElevatedButton(
                    onPressed: (lines.isEmpty || _isCreatingOrder)
                        ? null
                        : () => _createOrder(lines: lines, discountPct: discountPct),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryColor,
                      foregroundColor: Colors.white,
                    ),
                    child: _isCreatingOrder
                        ? const SizedBox(
                            height: 22,
                            width: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text('create_order'.tr()),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyCartCard() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Center(
        child: Column(
          children: [
            Icon(Icons.shopping_cart_outlined, size: 48, color: Colors.grey[400]),
            const SizedBox(height: 12),
            Text(
              'no_products_in_cart'.tr(),
              style: TextStyle(fontSize: 15, color: Colors.grey[600]),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCartProductAvatar(Map<String, dynamic>? product) {
    if (product == null) {
      return Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: Colors.grey.shade200,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(Icons.image_not_supported_outlined, color: Colors.grey[600], size: 24),
      );
    }
    final imageBlob = product['image_blob'];
    final imgUrl = _safeString(product['Img'] ?? product['img'] ?? '');
    final imgUrlAlt = _safeString(product['imgURL'] ?? product['img_url'] ?? '');
    final url = imgUrl.isNotEmpty ? imgUrl : imgUrlAlt;

    Widget imageWidget;
    if (imageBlob != null && imageBlob is Uint8List && imageBlob.isNotEmpty) {
      imageWidget = ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.memory(imageBlob, width: 48, height: 48, fit: BoxFit.cover),
      );
    } else if (url.isNotEmpty) {
      imageWidget = ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.network(
          url,
          width: 48,
          height: 48,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Container(
            width: 48,
            height: 48,
            color: Colors.grey.shade200,
            child: Icon(Icons.broken_image_outlined, color: Colors.grey[600], size: 24),
          ),
        ),
      );
    } else {
      imageWidget = Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: Colors.grey.shade200,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(Icons.inventory_2_outlined, color: Colors.grey[600], size: 24),
      );
    }
    return SizedBox(width: 48, height: 48, child: imageWidget);
  }

  static String _safeString(dynamic v) {
    if (v == null) return '';
    if (v is String) return v.trim();
    return v.toString().trim();
  }

  Widget _buildCartLineItem(Map<String, dynamic> line) {
    final proId = line['proId'] as int;
    final name = line['name'] as String;
    final sku = line['sku'] as String;
    final qty = line['quantity'] as int;
    final price = line['price'] as double;
    final lineTotal = line['lineTotal'] as double;
    final itemNotes = line['itemNotes'] as String? ?? '';
    final product = line['product'] as Map<String, dynamic>?;

    void openEditModal() => _showEditItemDialog(line);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  onTap: openEditModal,
                  borderRadius: BorderRadius.circular(10),
                  child: _buildCartProductAvatar(product),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                          color: AppTheme.secondaryColor,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (sku.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text('SKU: $sku', style: TextStyle(fontSize: 12, color: Colors.grey[600])),
                      ],
                      if (itemNotes.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.amber.shade50,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.note_outlined, size: 14, color: Colors.amber.shade800),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  itemNotes,
                                  style: TextStyle(fontSize: 12, color: Colors.amber.shade900),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      onPressed: openEditModal,
                      icon: Icon(Icons.edit_outlined, size: 20, color: AppTheme.primaryColor),
                      style: IconButton.styleFrom(
                        backgroundColor: AppTheme.primaryColor.withOpacity(0.1),
                        padding: const EdgeInsets.all(8),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      onPressed: () async {
                        final confirm = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: Text('remove'.tr()),
                            content: Text('remove_item_from_cart'.tr()),
                            actions: [
                              TextButton(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child: Text('cancel'.tr())),
                              TextButton(
                                  onPressed: () => Navigator.pop(ctx, true),
                                  child: Text('remove'.tr(), style: const TextStyle(color: Colors.red))),
                            ],
                          ),
                        );
                        if (confirm == true && mounted) {
                          await CartHelper.removeFromCart(proId);
                          await _loadData();
                        }
                      },
                      icon: const Icon(Icons.delete_outline, size: 20, color: Colors.red),
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.red.withOpacity(0.1),
                        padding: const EdgeInsets.all(8),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('$qty x \$${price.toStringAsFixed(2)}', style: TextStyle(fontSize: 13, color: Colors.grey[700])),
                Text(
                  '\$${lineTotal.toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: AppTheme.primaryColor,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showEditItemDialog(Map<String, dynamic> line) async {
    final proId = line['proId'] as int;
    final currentQty = line['quantity'] as int;
    final currentNotes = line['itemNotes'] as String? ?? '';
    final product = line['product'] as Map<String, dynamic>?;
    final name = line['name'] as String;
    final sku = line['sku'] as String;
    final price = line['price'] as double;
    final qtyController = TextEditingController(text: currentQty.toString());
    final notesController = TextEditingController(text: currentNotes);

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.edit, color: AppTheme.primaryColor, size: 24),
            const SizedBox(width: 8),
            Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis)),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildCartProductAvatar(product),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                        if (sku.isNotEmpty) Text('SKU: $sku', style: TextStyle(fontSize: 12, color: Colors.grey[600])),
                        const SizedBox(height: 4),
                        Text(
                          '\$${price.toStringAsFixed(2)} ${'unit_price'.tr()}',
                          style: const TextStyle(fontWeight: FontWeight.w600, color: AppTheme.primaryColor),
                        ),
                        if (product != null) ...[
                          if (_safeString(product['unit_type']).isNotEmpty)
                            Text('${'unit_type'.tr()}: ${product['unit_type']}', style: TextStyle(fontSize: 12, color: Colors.grey[600])),
                          if (product['stock'] != null)
                            Text('${'stock'.tr()}: ${product['stock']}', style: TextStyle(fontSize: 12, color: Colors.grey[600])),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text('quantity'.tr(), style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              TextField(
                controller: qtyController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  hintText: 'quantity'.tr(),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
              ),
              const SizedBox(height: 16),
              Text('note'.tr(), style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              TextField(
                controller: notesController,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: 'note_optional'.tr(),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('cancel'.tr())),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: AppTheme.primaryColor, foregroundColor: Colors.white),
            child: Text('save'.tr()),
          ),
        ],
      ),
    );

    if (saved == true && mounted) {
      final qty = int.tryParse(qtyController.text.trim()) ?? currentQty;
      final notes = notesController.text.trim();
      if (qty <= 0) {
        await CartHelper.removeFromCart(proId);
      } else {
        await CartHelper.updateQuantity(proId, qty);
        await CartHelper.updateNotes(proId, notes.isEmpty ? null : notes);
      }
      await _loadData();
    }
  }

  Widget _buildCustomerCard() {
    if (_customerMap == null) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 12, offset: const Offset(0, 4)),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(color: Colors.grey.shade200, shape: BoxShape.circle),
              child: Icon(Icons.person_outline, color: Colors.grey[600], size: 28),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                'no_customer_selected'.tr(),
                style: TextStyle(fontSize: 15, color: Colors.grey[600], height: 1.3),
              ),
            ),
          ],
        ),
      );
    }

    String _s(dynamic v) => (v == null || v.toString().trim().isEmpty) ? '' : v.toString().trim();

    final name = _s(_customerMap!['name']).isEmpty ? 'N/A' : _s(_customerMap!['name']);
    final businessName = _s(_customerMap!['business_name']);
    final email = _s(_customerMap!['email']);
    final phone = _s(_customerMap!['phone']);
    final cellPhone = _s(_customerMap!['cell_phone']);
    final address = _s(_customerMap!['commercial_address']);
    final city = _s(_customerMap!['commercial_city']);
    final state = _s(_customerMap!['commercial_state']);
    final country = _s(_customerMap!['commercial_country']);
    final zipCode = _s(_customerMap!['commercial_zip_code']);
    final zone = _s(_customerMap!['commercial_zone']);

    final addressParts = [
      address,
      if (zone.isNotEmpty) zone,
      if (city.isNotEmpty) city,
      if (state.isNotEmpty) state,
      if (country.isNotEmpty) country,
      if (zipCode.isNotEmpty) zipCode,
    ].where((e) => e.isNotEmpty);
    final fullAddress = addressParts.join(', ');

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 12, offset: const Offset(0, 4)),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: AppTheme.primaryColor.withOpacity(0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.person, color: AppTheme.primaryColor, size: 28),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: AppTheme.secondaryColor,
                  ),
                ),
                if (businessName.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.business_outlined, size: 16, color: Colors.grey[600]),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          businessName,
                          style: TextStyle(fontSize: 14, color: Colors.grey[700], height: 1.3),
                        ),
                      ),
                    ],
                  ),
                ],
                if (fullAddress.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.location_on_outlined, size: 16, color: Colors.grey[600]),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          fullAddress,
                          style: TextStyle(fontSize: 13, color: Colors.grey[600], height: 1.3),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
                if (phone.isNotEmpty || cellPhone.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(Icons.phone_outlined, size: 16, color: Colors.grey[600]),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          cellPhone.isNotEmpty ? cellPhone : phone,
                          style: TextStyle(fontSize: 13, color: Colors.grey[700], height: 1.3),
                        ),
                      ),
                    ],
                  ),
                ],
                if (email.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(Icons.email_outlined, size: 16, color: Colors.grey[600]),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          email,
                          style: TextStyle(fontSize: 13, color: Colors.grey[600], height: 1.3),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTotalsCard({
    required double subtotal,
    required int totalQuantity,
    required double discountPct,
    required double discountAmount,
    required double total,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 12, offset: const Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'order_details'.tr(),
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppTheme.secondaryColor,
                ),
          ),
          const SizedBox(height: 14),
          Text(
            'seller'.tr(),
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 14,
              color: AppTheme.secondaryColor,
            ),
          ),
          const SizedBox(height: 6),
          Builder(
            builder: (context) {
              final validSellers = (_sellers ?? []).where((s) => (s.id ?? 0) > 0).toList();
              final validIds = validSellers.map((s) => s.id as int).toSet();
              final value = _selectedSellerId != null && validIds.contains(_selectedSellerId)
                  ? _selectedSellerId
                  : null;
              return DropdownButtonFormField<int>(
                value: value,
                decoration: InputDecoration(
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: Colors.grey.shade300),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: Colors.grey.shade300),
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  filled: true,
                  fillColor: Colors.grey.shade50,
                ),
                hint: Text('select_seller'.tr()),
                items: validSellers
                    .map((s) => DropdownMenuItem<int>(
                          value: s.id,
                          child: Text(
                            (s.userName ?? s.userEmail ?? '').trim().isEmpty
                                ? '${'seller'.tr()} #${s.id}'
                                : (s.userName ?? s.userEmail ?? '${'seller'.tr()} #${s.id}'),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ))
                    .toList(),
                onChanged: (int? v) {
                  if (v != null) setState(() => _selectedSellerId = v);
                },
              );
            },
          ),
          const SizedBox(height: 14),
          _row('subtotal'.tr(), '\$${subtotal.toStringAsFixed(2)}'),
          _row('total_items'.tr(), '$totalQuantity'),
          if (discountPct > 0) ...[
            _row('discount'.tr(), '${discountPct.toStringAsFixed(0)}%'),
            _row('discount_applied'.tr(), '-\$${discountAmount.toStringAsFixed(2)}'),
          ],
          const Divider(height: 28),
          _row('total'.tr(), '\$${total.toStringAsFixed(2)}', isTotal: true),
          const Divider(height: 24),
          Text(
            'order_notes'.tr(),
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 14,
              color: AppTheme.secondaryColor,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _orderNotesController,
            maxLines: 3,
            minLines: 2,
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
                borderSide: const BorderSide(color: AppTheme.primaryColor, width: 1.5),
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              filled: true,
              fillColor: Colors.grey.shade50,
            ),
            onChanged: (value) {
              CartHelper.saveCartOrderNotes(value.trim().isEmpty ? null : value);
            },
          ),
        ],
      ),
    );
  }

  Widget _row(String label, String value, {bool isTotal = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontWeight: isTotal ? FontWeight.bold : FontWeight.normal,
              fontSize: isTotal ? 16 : 14,
              color: isTotal ? AppTheme.primaryColor : null,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: isTotal ? FontWeight.bold : FontWeight.normal,
              fontSize: isTotal ? 16 : 14,
              color: isTotal ? AppTheme.primaryColor : null,
            ),
          ),
        ],
      ),
    );
  }
}
