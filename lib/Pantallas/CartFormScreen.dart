import 'dart:typed_data';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../database/CartHelper.dart';
import '../network/apis.dart';
import '../theme/app_theme.dart';
import '../utils/AppBrandAppBar.dart';
import '../utils/GlobalChatFab.dart';
import '../utils/NumberFormatters.dart';
import '../utils/web_online_mode.dart';
import 'OrderSummaryScreen.dart';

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
  bool _isLoading = true;
  String _savedOrderNotes = '';

  @override
  void initState() {
    super.initState();
    NumberFormatters.loadCached();
    NumberFormatters.revision.addListener(_onFormatsChanged);
    // ignore: unawaited_futures
    Apis.instance.fetchCompanyFormats();
    _loadData();
  }

  void _onFormatsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    NumberFormatters.revision.removeListener(_onFormatsChanged);
    super.dispose();
  }

  Future<void> _loadData() async {
    // Mismo cliente que Home: sesión + fallback globals/BD (y re-persiste).
    final session = await CartHelper.getCartCustomerAndGroupResolved();
    final customer = session['customer'];
    final group = session['group'];
    final orderNotes = session['order_notes']?.toString() ?? '';
    final groupMap = group is Map<String, dynamic> ? group : null;
    var items = await CartHelper.getCartItems();
    final List<Map<String, dynamic>> validItems = [];
    for (final item in items) {
      final product = item['product'] as Map<String, dynamic>?;
      if (product == null) continue;
      final salePrice = _safeDouble(product['sale_price'] ?? product['price']);
      final adjustedPrice = _calculateAdjustedPrice(salePrice, groupMap);
      // Cantidad 0 se mantiene en la lista; se limpia al ir a Order Summary.
      if (adjustedPrice <= 0) {
        final proId =
            _safeInt(item['pro_id'] ?? product['pro_id'] ?? product['id']);
        if (proId > 0) await CartHelper.removeFromCart(proId);
      } else {
        validItems.add(item);
      }
    }
    if (mounted) {
      setState(() {
        _customerMap = customer is Map<String, dynamic> ? customer : null;
        _groupMap = groupMap;
        _cartItems = validItems;
        _savedOrderNotes = orderNotes;
        _isLoading = false;
      });
    }
  }

  Future<void> _openOrderSummary({
    required List<Map<String, dynamic>> lines,
    required double discountPct,
    required double subtotal,
    required double total,
    required int totalQuantity,
  }) async {
    // Se puede abrir sin cliente: en el summary se elige/cambia sin perder ítems.
    // Al ir a resumen: sacar del carrito los que quedaron en 0.
    await CartHelper.removeZeroQuantityItems();
    final positiveLines = lines
        .where((l) => ((l['quantity'] as int?) ?? 0) > 0)
        .toList();
    if (positiveLines.isEmpty) {
      if (mounted) await _loadData();
      return;
    }

    double posSubtotal = 0;
    int posQty = 0;
    for (final l in positiveLines) {
      posSubtotal += (l['lineTotal'] as double?) ?? 0;
      posQty += (l['quantity'] as int?) ?? 0;
    }
    final posDiscount =
        discountPct > 0 ? posSubtotal * (discountPct / 100) : 0.0;
    final posTotal = posSubtotal - posDiscount;

    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => OrderSummaryScreen(
          customerMap: _customerMap ?? const <String, dynamic>{},
          lines: positiveLines,
          discountPct: discountPct,
          subtotal: posSubtotal,
          total: posTotal,
          totalQuantity: posQty,
          initialNotes: _savedOrderNotes,
        ),
      ),
    );
    if (mounted) await _loadData();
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
        appBar: AppBrandAppBar(
          titleText: 'cart'.tr(),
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
      appBar: AppBrandAppBar(
        titleText: 'cart'.tr(),
        actions: [
          const CompanyChatAppBarButton(),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            style: TextButton.styleFrom(
              foregroundColor: Colors.white,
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
              onPressed: lines.any((l) => ((l['quantity'] as int?) ?? 0) > 0)
                  ? () => _openOrderSummary(
                        lines: lines,
                        discountPct: discountPct,
                        subtotal: subtotal,
                        total: total,
                        totalQuantity: totalQuantity,
                      )
                  : null,
              style: TextButton.styleFrom(
                foregroundColor: AppTheme.primaryColor,
                backgroundColor: Colors.white,
                disabledForegroundColor:
                    AppTheme.primaryColor.withValues(alpha: 0.4),
                disabledBackgroundColor:
                    Colors.white.withValues(alpha: 0.55),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                visualDensity: VisualDensity.compact,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text(
                'order_summary'.tr(),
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
            if (lines.isEmpty)
              _buildEmptyCartCard()
            else
              ...lines.map((line) => _buildCartLineItem(line)),
            const SizedBox(height: 16),
            _buildTotalsCard(
              totalSku: lines.length,
              subtotal: subtotal,
              totalQuantity: totalQuantity,
              discountPct: discountPct,
              discountAmount: discountAmount,
              total: total,
            ),
            const SizedBox(height: 16),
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
            color: Colors.black.withValues(alpha: 0.04),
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
      return _cartAvatarPlaceholder(Icons.image_not_supported_outlined);
    }

    // Chrome/PWA: URL de origen (sin descargar bytes).
    if (kIsWeb) {
      final url = _cartProductOriginUrl(product);
      if (url.isEmpty) {
        return _cartAvatarPlaceholder(Icons.inventory_2_outlined);
      }
      return _cartAvatarFrame(
        Image.network(
          url,
          width: 48,
          height: 48,
          fit: BoxFit.contain,
          alignment: Alignment.center,
          errorBuilder: (_, __, ___) =>
              _cartAvatarPlaceholder(Icons.broken_image_outlined),
        ),
      );
    }

    // Blob ya en el mapa del producto
    final inlineBlob = _bytesFromDynamic(product['image_blob']);
    if (inlineBlob != null) {
      return _cartAvatarMemory(inlineBlob);
    }

    // 1) tabla local `imagenes` (tipo=1 producto)
    // 2) descarga vía Apis.getImage si hay URL
    return _cartAvatarFrame(
      FutureBuilder<Uint8List?>(
        future: _resolveCartProductImage(product),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    AppTheme.primaryColor.withValues(alpha: 0.7),
                  ),
                ),
              ),
            );
          }
          final data = snapshot.data;
          if (data != null && data.isNotEmpty) {
            return Image.memory(
              data,
              width: 48,
              height: 48,
              fit: BoxFit.contain,
              alignment: Alignment.center,
              errorBuilder: (_, __, ___) =>
                  _cartAvatarPlaceholder(Icons.broken_image_outlined),
            );
          }
          return _cartAvatarPlaceholder(Icons.inventory_2_outlined);
        },
      ),
    );
  }

  String _cartProductOriginUrl(Map<String, dynamic> product) {
    final proId = _safeInt(
      product['pro_id'] ?? product['proId'] ?? product['product_id'],
    );
    if (proId > 0) return WebOnlineMode.productImageUrl(proId);
    final raw = _safeString(
      product['imgURL'] ??
          product['img_url'] ??
          product['Img'] ??
          product['img'] ??
          product['simgURL'] ??
          product['simg_url'] ??
          '',
    );
    return WebOnlineMode.imageUrl(raw);
  }

  Widget _buildCartDetailNetworkImage(Map<String, dynamic> product) {
    final url = _cartProductOriginUrl(product);
    if (url.isEmpty) {
      return const ColoredBox(
        color: Color(0xFFF5F5F7),
        child: Center(
          child: Icon(
            Icons.inventory_2_outlined,
            color: Color(0xFF9CA3AF),
            size: 36,
          ),
        ),
      );
    }
    return ColoredBox(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Image.network(
          url,
          fit: BoxFit.contain,
          alignment: Alignment.center,
          errorBuilder: (_, __, ___) => const ColoredBox(
            color: Color(0xFFF5F5F7),
            child: Center(
              child: Icon(
                Icons.broken_image_outlined,
                color: Color(0xFF9CA3AF),
                size: 36,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Prioridad: BD local `imagenes` (sin placeholders) → URL remota
  Future<Uint8List?> _resolveCartProductImage(
    Map<String, dynamic> product,
  ) async {
    final proId = _safeInt(
      product['pro_id'] ?? product['proId'] ?? product['product_id'],
    );

    if (proId > 0) {
      final local = await Apis.instance.getImageFromDatabase(1, proId);
      if (local != null && !Apis.isPlaceholderImageBytes(local)) return local;
    }

    final url = _safeString(
      product['imgURL'] ??
          product['img_url'] ??
          product['Img'] ??
          product['img'] ??
          product['simgURL'] ??
          product['simg_url'] ??
          '',
    );
    if (url.isEmpty) return null;
    return Apis.instance.getImage(url);
  }

  static Uint8List? _bytesFromDynamic(dynamic value) {
    if (value is Uint8List && value.isNotEmpty) return value;
    if (value is List<int> && value.isNotEmpty) {
      return Uint8List.fromList(value);
    }
    return null;
  }

  Widget _cartAvatarMemory(Uint8List bytes) {
    return _cartAvatarFrame(
      Image.memory(
        bytes,
        width: 48,
        height: 48,
        fit: BoxFit.contain,
        alignment: Alignment.center,
        errorBuilder: (_, __, ___) =>
            _cartAvatarPlaceholder(Icons.broken_image_outlined),
      ),
    );
  }

  Widget _cartAvatarFrame(Widget child) {
    return SizedBox(
      width: 48,
      height: 48,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: ColoredBox(
          color: const Color(0xFFF5F5F7),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: child,
          ),
        ),
      ),
    );
  }

  Widget _cartAvatarPlaceholder(IconData icon) {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: Colors.grey.shade200,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, color: Colors.grey[600], size: 24),
    );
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
    final itemNotes = line['itemNotes'] as String? ?? '';
    final product = line['product'] as Map<String, dynamic>?;
    final notesCount = itemNotes.trim().isEmpty ? 0 : 1;

    final status = product == null ? 1 : _safeInt(product['status'] ?? 1);
    final isEnabled = status != 0;
    final stock = product == null
        ? 0.0
        : _safeDouble(product['stock'] ?? product['Stock'] ?? 0);
    final moqRaw = product == null
        ? 1.0
        : _safeDouble(product['minimum_stock'] ?? product['minimumStock'] ?? 1);
    final moq = (moqRaw == 0 ? 1 : moqRaw).toInt();

    Future<void> adjustQty(int newQty) async {
      // Permitir 0 en la lista; solo se elimina con el basurero o en Order Summary.
      final qty = newQty < 0 ? 0 : newQty;
      await CartHelper.updateQuantity(proId, qty);
      if (mounted) await _loadData();
    }

    Future<void> removeItem() async {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('remove'.tr()),
          content: Text('remove_item_from_cart'.tr()),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('cancel'.tr()),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(
                'remove'.tr(),
                style: const TextStyle(color: Colors.red),
              ),
            ),
          ],
        ),
      );
      if (confirm == true && mounted) {
        await CartHelper.removeFromCart(proId);
        await _loadData();
      }
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildCartLinePhoto(
                  product: product,
                  isEnabled: isEnabled,
                  onTap: () => _showEditItemDialog(line),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (sku.isNotEmpty)
                        Text(
                          sku,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.primaryColor,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      const SizedBox(height: 2),
                      Text(
                        name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: AppTheme.secondaryColor,
                          height: 1.2,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        NumberFormatters.currency(price),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 18,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'MOQ $moq',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                      Text(
                        '${'stock'.tr()}: ${stock.toStringAsFixed(2)}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey[700],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                // Notas / chat
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => _showEditItemDialog(line),
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      width: 40,
                      height: 40,
                      child: Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.center,
                        children: [
                          const Icon(
                            Icons.chat_bubble_outline,
                            color: AppTheme.primaryColor,
                            size: 26,
                          ),
                          Positioned(
                            right: 2,
                            top: 2,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.primaryColor,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              constraints: const BoxConstraints(minWidth: 16),
                              child: Text(
                                '$notesCount',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                // Stepper cantidad
                Container(
                  height: 40,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE5E7EB),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkWell(
                        onTap: () => adjustQty(qty - 1),
                        borderRadius: BorderRadius.circular(10),
                        child: const SizedBox(
                          width: 40,
                          height: 40,
                          child: Icon(Icons.remove, color: Color(0xFF374151)),
                        ),
                      ),
                      InkWell(
                        onTap: () => _showEditItemDialog(line),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text(
                            '$qty',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                              color: AppTheme.secondaryColor,
                            ),
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: () => adjustQty(qty + 1),
                        borderRadius: BorderRadius.circular(10),
                        child: const SizedBox(
                          width: 40,
                          height: 40,
                          child: Icon(Icons.add, color: Color(0xFF374151)),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                // Eliminar
                Material(
                  color: const Color(0xFF6B7280),
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    onTap: removeItem,
                    borderRadius: BorderRadius.circular(10),
                    child: const SizedBox(
                      width: 40,
                      height: 40,
                      child: Icon(
                        Icons.delete_outline,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Foto del ítem en carrito: borde + badge Enabled (estilo resumen).
  Widget _buildCartLinePhoto({
    required Map<String, dynamic>? product,
    required bool isEnabled,
    VoidCallback? onTap,
  }) {
    const size = 96.0;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          children: [
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFF9CA3AF),
                    width: 1.2,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(11),
                  child: product == null
                      ? const ColoredBox(
                          color: Color(0xFFF5F5F7),
                          child: Center(
                            child: Icon(
                              Icons.inventory_2_outlined,
                              color: Color(0xFF9CA3AF),
                              size: 36,
                            ),
                          ),
                        )
                      : (kIsWeb
                          ? _buildCartDetailNetworkImage(product)
                          : FutureBuilder<Uint8List?>(
                              future: _resolveCartProductImage(product),
                              builder: (context, snapshot) {
                                if (snapshot.connectionState ==
                                    ConnectionState.waiting) {
                                  return const ColoredBox(
                                    color: Color(0xFFF5F5F7),
                                    child: Center(
                                      child: SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      ),
                                    ),
                                  );
                                }
                                final bytes = snapshot.data;
                                if (bytes != null && bytes.isNotEmpty) {
                                  return ColoredBox(
                                    color: Colors.white,
                                    child: Padding(
                                      padding: const EdgeInsets.all(8),
                                      child: Image.memory(
                                        bytes,
                                        fit: BoxFit.contain,
                                        alignment: Alignment.center,
                                      ),
                                    ),
                                  );
                                }
                                return const ColoredBox(
                                  color: Color(0xFFF5F5F7),
                                  child: Center(
                                    child: Icon(
                                      Icons.inventory_2_outlined,
                                      color: Color(0xFF9CA3AF),
                                      size: 36,
                                    ),
                                  ),
                                );
                              },
                            )),
                ),
              ),
            ),
            Positioned(
              top: 6,
              left: 6,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: isEnabled
                      ? const Color(0xFF22C55E)
                      : Colors.grey[500],
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  isEnabled ? 'enabled'.tr() : 'disabled'.tr(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                  ),
                ),
              ),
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
                          '${NumberFormatters.currency(price)} ${'unit_price'.tr()}',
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
      await CartHelper.updateQuantity(proId, qty < 0 ? 0 : qty);
      await CartHelper.updateNotes(proId, notes.isEmpty ? null : notes);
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
            BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 12, offset: const Offset(0, 4)),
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

    String s(dynamic v) => (v == null || v.toString().trim().isEmpty) ? '' : v.toString().trim();

    final name = s(_customerMap!['name']).isEmpty ? 'N/A' : s(_customerMap!['name']);
    final businessName = s(_customerMap!['business_name']);
    final email = s(_customerMap!['email']);
    final phone = s(_customerMap!['phone']);
    final cellPhone = s(_customerMap!['cell_phone']);
    final address = s(_customerMap!['commercial_address']);
    final city = s(_customerMap!['commercial_city']);
    final state = s(_customerMap!['commercial_state']);
    final country = s(_customerMap!['commercial_country']);
    final zipCode = s(_customerMap!['commercial_zip_code']);
    final zone = s(_customerMap!['commercial_zone']);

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
          BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 12, offset: const Offset(0, 4)),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: AppTheme.primaryColor.withValues(alpha: 0.12),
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
    required int totalSku,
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
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'order_details'.tr(),
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: AppTheme.secondaryColor,
                ),
          ),
          const SizedBox(height: 16),
          _summarySkuQtyRow(
            totalSku: totalSku,
            totalQuantity: totalQuantity,
          ),
          _summaryIconRow(
            icon: Icons.receipt_long_outlined,
            label: 'total_order_value'.tr(),
            value: NumberFormatters.currency(subtotal),
          ),
          _summaryIconRow(
            icon: Icons.local_offer_outlined,
            label: '${'discount'.tr()} (${discountPct.toStringAsFixed(0)}%)',
            value: NumberFormatters.currency(discountAmount),
            valueColor: const Color(0xFF5B5F97),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1, thickness: 1, color: Color(0xFFE5E7EB)),
          ),
          _summaryIconRow(
            icon: Icons.payments_outlined,
            label: 'total_amount'.tr(),
            value: NumberFormatters.currency(total),
            emphasized: true,
          ),
        ],
      ),
    );
  }

  Widget _summarySkuQtyRow({
    required int totalSku,
    required int totalQuantity,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: const Color(0xFFF3F4F6),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.inventory_2_outlined,
              size: 18,
              color: Color(0xFF6B7280),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '${'total_sku'.tr()}: $totalSku  ·  ${'total_quantity'.tr()}: $totalQuantity',
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 14,
                color: Color(0xFF374151),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryIconRow({
    required IconData icon,
    required String label,
    required String value,
    bool emphasized = false,
    Color? valueColor,
  }) {
    final accent = emphasized ? AppTheme.primaryColor : const Color(0xFF6B7280);
    final iconBg = emphasized
        ? AppTheme.primaryColor.withValues(alpha: 0.12)
        : const Color(0xFFF3F4F6);
    final labelColor =
        emphasized ? AppTheme.primaryColor : const Color(0xFF6B7280);
    final amountColor = emphasized
        ? AppTheme.primaryColor
        : (valueColor ?? const Color(0xFF111827));

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: emphasized ? FontWeight.w800 : FontWeight.w500,
                fontSize: emphasized ? 15 : 14,
                color: labelColor,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: emphasized ? 16 : 14,
              color: amountColor,
            ),
          ),
        ],
      ),
    );
  }
}
