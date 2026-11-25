import 'dart:typed_data';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../Models/Country_Model.dart';
import '../Models/Customers.dart';
import '../Models/Order_Model.dart';
import '../Models/Products.dart';
import '../database/SyncDatabase.dart';
import '../network/apis.dart';
import '../theme/app_theme.dart';
import '../utils/AppBrandAppBar.dart';
import '../utils/NumberFormatters.dart';
import '../utils/PhoneFormatter.dart';
import '../utils/web_online_mode.dart';

/// Pantalla formulario profesional del detalle de una orden.
class OrderDetailScreen extends StatefulWidget {
  final Order order;
  final Customers? customer;

  const OrderDetailScreen({
    super.key,
    required this.order,
    this.customer,
  });

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  List<Country_Model> _countries = [];
  Map<int, Products> _productsById = {};
  final Map<int, Uint8List?> _productImages = {};
  /// En web: URL pública (Image.network) sin esperar descarga de bytes.
  final Map<int, String> _productImageUrls = {};

  @override
  void initState() {
    super.initState();
    _loadCountries();
    _loadProducts();
  }

  Future<void> _loadCountries() async {
    try {
      final countries = await Apis.instance.getCountries();
      if (!mounted || countries == null) return;
      setState(() => _countries = countries);
    } catch (e) {
      print('Error cargando países: $e');
    }
  }

  String _productRawImageRef(Products p) {
    for (final v in [p.simgURL, p.imgURL, p.img]) {
      final s = (v ?? '').trim();
      if (s.isNotEmpty && s.toLowerCase() != 'null') return s;
    }
    return '';
  }

  Future<void> _loadProducts() async {
    try {
      final db = await SyncDatabase.database;
      final ids = widget.order.orderDetails
          .map((d) => d.productId)
          .whereType<int>()
          .toSet()
          .toList();
      if (ids.isEmpty) return;

      final placeholders = List.filled(ids.length, '?').join(',');
      final rows = await db.query(
        'products',
        where: 'pro_id IN ($placeholders) OR product_id IN ($placeholders)',
        whereArgs: [...ids, ...ids],
      );
      final map = <int, Products>{};
      final images = <int, Uint8List?>{};
      final urls = <int, String>{};

      void putProduct(Products p, {Uint8List? bytes, String? imageUrl}) {
        final proId = p.proId;
        final productId = p.productId;
        if (proId != null) map[proId] = p;
        if (productId != null) map[productId] = p;
        void putImg(int? id) {
          if (id == null) return;
          if (bytes != null) images[id] = bytes;
          if (imageUrl != null && imageUrl.isNotEmpty) urls[id] = imageUrl;
        }
        putImg(proId);
        putImg(productId);
      }

      // 1) Datos locales al instante (UI no espera fotos).
      for (final row in rows) {
        try {
          final p = Products.fromJson(row);
          if (p.proId == null && p.productId == null) continue;
          final ref = _productRawImageRef(p);
          String? url;
          if (kIsWeb) {
            final id = p.proId ?? p.productId ?? 0;
            url = id > 0
                ? WebOnlineMode.productImageUrl(id)
                : (ref.isNotEmpty ? WebOnlineMode.imageUrl(ref) : '');
          } else if (ref.isNotEmpty) {
            url = WebOnlineMode.imageUrl(ref);
          }
          Uint8List? blob;
          final rawBlob = row['image_blob'];
          if (!kIsWeb) {
            if (rawBlob is Uint8List && rawBlob.isNotEmpty) {
              blob = rawBlob;
            } else if (rawBlob is List<int> && rawBlob.isNotEmpty) {
              blob = Uint8List.fromList(rawBlob);
            }
          }
          putProduct(p, bytes: blob, imageUrl: url);
        } catch (e) {
          print('⚠️ Producto local descartado: $e');
        }
      }

      if (mounted) {
        setState(() {
          _productsById = Map<int, Products>.from(map);
          _productImages
            ..clear()
            ..addAll(images);
          _productImageUrls
            ..clear()
            ..addAll(urls);
        });
      }

      // 2) IDs faltantes desde API (sin fotos todavía).
      final missing =
          ids.where((id) => !map.containsKey(id)).toList(growable: false);
      if (missing.isNotEmpty) {
        await Future.wait(missing.map((id) async {
          final p = await Apis.instance.getProductById(id);
          if (p == null) return;
          final ref = _productRawImageRef(p);
          final url = kIsWeb
              ? WebOnlineMode.productImageUrl(p.proId ?? id)
              : (ref.isNotEmpty ? WebOnlineMode.imageUrl(ref) : '');
          putProduct(p, imageUrl: url);
        }));
        if (mounted) {
          setState(() {
            _productsById = Map<int, Products>.from(map);
            _productImageUrls
              ..clear()
              ..addAll(urls);
          });
        }
      }

      // 3) Móvil: descargar bytes en paralelo (web usa Image.network).
      if (!kIsWeb) {
        final toFetch = <int, String>{};
        for (final id in ids) {
          if (images[id] != null && images[id]!.isNotEmpty) continue;
          final p = map[id];
          final ref = p != null ? _productRawImageRef(p) : '';
          if (ref.isNotEmpty) toFetch[id] = ref;
        }
        if (toFetch.isNotEmpty) {
          await Future.wait(toFetch.entries.map((e) async {
            try {
              final bytes = await Apis.instance
                  .getImage(e.value)
                  .timeout(const Duration(seconds: 8));
              if (bytes == null || bytes.isEmpty) return;
              images[e.key] = bytes;
              final p = map[e.key];
              if (p?.proId != null) images[p!.proId!] = bytes;
              if (p?.productId != null) images[p!.productId!] = bytes;
            } catch (_) {}
          }));
          if (mounted) {
            setState(() {
              _productImages
                ..clear()
                ..addAll(images);
            });
          }
        }
      }
    } catch (e) {
      print('Error cargando productos: $e');
    }
  }

  Country_Model? get _customerCountry {
    final customer = widget.customer;
    if (customer == null) return null;
    return PhoneFormatter.findCountryByName(
      _countries,
      customer.commercialCountry,
    );
  }

  String _formatPhone(String? phone) {
    return PhoneFormatter.formatForDisplay(phone, _customerCountry);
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
    switch (order.statusId) {
      case 1:
        return 'pending'.tr();
      case 2:
        return 'confirmed'.tr();
      case 3:
        return 'cancelled'.tr();
      case 4:
        return 'delivered'.tr();
      default:
        return order.statusId != null ? 'Status ${order.statusId}' : '-';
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

  String _initials(String text) {
    final parts = text
        .trim()
        .split(RegExp(r'\s+'))
        .where((e) => e.isNotEmpty)
        .take(2)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }

  String _productName(OrderDetail detail) {
    final embedded = detail.displayName;
    if (embedded.isNotEmpty) return embedded;
    final id = detail.productId;
    if (id != null && _productsById.containsKey(id)) {
      final p = _productsById[id]!;
      final name = p.name?.trim();
      if (name != null && name.isNotEmpty) return name;
      if (p.sku != null && p.sku!.isNotEmpty) return p.sku!;
    }
    final comment = detail.comment?.trim() ?? detail.comments?.trim();
    if (comment != null && comment.isNotEmpty) return comment;
    return '${'product'.tr()} #${id ?? '-'}';
  }

  String _productSku(OrderDetail detail) {
    final embedded = detail.sku?.trim();
    if (embedded != null && embedded.isNotEmpty) return embedded;
    final id = detail.productId;
    if (id != null && _productsById.containsKey(id)) {
      final sku = _productsById[id]!.sku?.trim();
      if (sku != null && sku.isNotEmpty) return sku;
    }
    return id?.toString() ?? '-';
  }

  Future<void> _launchPhone(String phone) async {
    final digits = phone.replaceAll(RegExp(r'[^\d+]'), '');
    if (digits.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: digits);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  Future<void> _launchEmail(String email) async {
    final uri = Uri(scheme: 'mailto', path: email);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final customer = widget.customer;
    final statusColor = _statusColor(order.statusId);
    final title = (customer != null &&
            customer.businessDisplayName.trim().isNotEmpty)
        ? customer.businessDisplayName
        : (order.displayCustomerTitle.isNotEmpty
            ? order.displayCustomerTitle
            : '${'customer'.tr()} #${order.customerId ?? '-'}');

    return Scaffold(
      backgroundColor: const Color(0xFFF6F7F9),
      appBar: AppBrandAppBar(
        titleText: 'order_details'.tr(),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          _headerCard(order, statusColor),
          const SizedBox(height: 14),
          _sectionLabel('customer'.tr()),
          const SizedBox(height: 8),
          _customerCard(customer, title),
          const SizedBox(height: 14),
          _sectionLabel('order_summary'.tr()),
          const SizedBox(height: 8),
          _summaryCard(order),
          const SizedBox(height: 14),
          Builder(
            builder: (_) {
              final useAssigned = order.hasAssignedAmount;
              final products = useAssigned
                  ? order.orderDetails
                      .where((d) => d.displayAssignedQty > 0)
                      .toList()
                  : order.orderDetails;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _sectionLabel(
                    '${'products'.tr()} (${products.length})',
                  ),
                  const SizedBox(height: 8),
                  ...products.map(
                    (d) => _productCard(d, showAssigned: useAssigned),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _headerCard(Order order, Color statusColor) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  order.orderNumber ?? '#${order.orderId ?? '-'}',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.secondaryColor,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _statusLabel(order),
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.schedule, size: 16, color: Colors.grey[500]),
              const SizedBox(width: 6),
              Text(
                _formatDate(order.created),
                style: TextStyle(color: Colors.grey[600], fontSize: 13),
              ),
              if (order.isProforma) ...[
                const SizedBox(width: 10),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.purple.withValues(alpha: 0.1),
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
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppTheme.primaryColor.withValues(alpha: 0.08),
                  AppTheme.primaryColor.withValues(alpha: 0.02),
                ],
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'requested'.tr(),
                        style: TextStyle(
                          color: Colors.grey[700],
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      _formatMoney(order.displayRequested),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'assigned'.tr(),
                        style: TextStyle(
                          color: Colors.grey[700],
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      _formatMoney(order.displayAssigned),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.secondaryColor,
                      ),
                    ),
                  ],
                ),
                if (order.hasInvoice) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'invoice'.tr(),
                          style: TextStyle(
                            color: Colors.grey[700],
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        order.displayInvoiceNumber,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Colors.grey[800],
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

  Widget _customerCard(Customers? customer, String title) {
    final order = widget.order;
    if (customer == null) {
      final phone = PhoneFormatter.formatForDisplay(
        order.customerPhone,
        null,
      );
      final email = order.customerEmail?.trim() ?? '';
      return _card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (order.customerName != null &&
                order.customerName!.trim().isNotEmpty &&
                order.customerName != order.businessName) ...[
              const SizedBox(height: 4),
              Text(order.customerName!),
            ],
            if (email.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(email),
            ],
            if (phone.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(phone),
            ],
          ],
        ),
      );
    }

    final phone = _formatPhone(customer.phone);
    final cell = _formatPhone(customer.cellPhone);
    final email = (customer.email?.trim().isNotEmpty == true)
        ? customer.email!.trim()
        : (order.customerEmail?.trim() ?? '');
    final taxId = customer.taxId?.trim() ?? '';
    final address = customer.cardAddressDisplay.trim().isNotEmpty
        ? customer.cardAddressDisplay.trim()
        : customer.fullCommercialAddress.trim();
    final country = _customerCountry;

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: AppTheme.primaryColor.withValues(alpha: 0.12),
                foregroundColor: AppTheme.primaryColor,
                child: Text(
                  _initials(title),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        height: 1.25,
                      ),
                    ),
                    if (customer.name != null &&
                        customer.name!.trim().isNotEmpty &&
                        customer.name != customer.businessName) ...[
                      const SizedBox(height: 4),
                      Text(
                        customer.name!,
                        style: TextStyle(
                          color: Colors.grey[700],
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                    if (country != null) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          if (country.sortname != null &&
                              country.sortname!.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: Image.asset(
                                'assets/flags/${country.sortname!.toLowerCase()}.png',
                                width: 20,
                                height: 14,
                                errorBuilder: (_, __, ___) =>
                                    const SizedBox.shrink(),
                              ),
                            ),
                          Flexible(
                            child: Text(
                              country.name ?? '',
                              style: TextStyle(
                                color: Colors.grey[600],
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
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
          const SizedBox(height: 16),
          const Divider(height: 1),
          const SizedBox(height: 12),
          if (email.isNotEmpty)
            _contactTile(
              Icons.email_outlined,
              'email'.tr(),
              email,
              onTap: () => _launchEmail(email),
            ),
          if (phone.isNotEmpty)
            _contactTile(
              Icons.phone_outlined,
              'phone'.tr(),
              phone,
              onTap: () => _launchPhone(phone),
            ),
          if (cell.isNotEmpty && cell != phone)
            _contactTile(
              Icons.smartphone_outlined,
              'cellphone'.tr(),
              cell,
              onTap: () => _launchPhone(cell),
            ),
          if (taxId.isNotEmpty)
            _contactTile(Icons.badge_outlined, 'tax_id'.tr(), taxId),
          if (address.isNotEmpty)
            _contactTile(
              Icons.location_on_outlined,
              'address'.tr(),
              address,
            ),
        ],
      ),
    );
  }

  Widget _contactTile(
    IconData icon,
    String label,
    String value, {
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: Colors.grey[700]),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.grey[500],
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 14,
                      color: onTap != null
                          ? AppTheme.primaryColor
                          : AppTheme.secondaryColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            if (onTap != null)
              Icon(Icons.chevron_right, color: Colors.grey[400], size: 20),
          ],
        ),
      ),
    );
  }

  Widget _summaryCard(Order order) {
    return _card(
      child: Column(
        children: [
          _kv('subtotal'.tr(),
              _formatMoney(order.displaySubtotal)),
          _kv('discount'.tr(), _formatMoney(order.displayDiscount)),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Divider(height: 1),
          ),
          _kv(
            'requested'.tr(),
            _formatMoney(order.displayRequested),
            emphasize: true,
          ),
          _kv(
            'assigned'.tr(),
            _formatMoney(order.displayAssigned),
            emphasize: true,
          ),
          if (order.hasInvoice)
            _kv('invoice'.tr(), order.displayInvoiceNumber, emphasize: true),
          const SizedBox(height: 6),
          _kv(
            'products'.tr(),
            '${order.hasAssignedAmount ? order.orderDetails.where((d) => d.displayAssignedQty > 0).length : order.orderDetails.length}',
          ),
          if (order.source != null && order.source!.isNotEmpty)
            _kv('source'.tr(), order.source!),
        ],
      ),
    );
  }

  Widget _productThumb(OrderDetail detail) {
    final productId = detail.productId;
    final imageBytes =
        productId != null ? _productImages[productId] : null;
    final imageUrl = productId != null ? _productImageUrls[productId] : null;
    // Chrome/PWA: siempre URL de origen por producto.
    final networkUrl = kIsWeb
        ? ((productId != null && productId > 0)
            ? WebOnlineMode.productImageUrl(productId)
            : (imageUrl ?? ''))
        : ((imageUrl != null && imageUrl.isNotEmpty) ? imageUrl : '');

    if (!kIsWeb && imageBytes != null && imageBytes.isNotEmpty) {
      return Image.memory(
        imageBytes,
        width: 64,
        height: 64,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => _productImageFallback(),
      );
    }
    if (networkUrl.isNotEmpty) {
      return Image.network(
        networkUrl,
        width: 64,
        height: 64,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.low,
        errorBuilder: (_, __, ___) => _productImageFallback(),
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return const Center(
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        },
      );
    }
    return _productImageFallback();
  }

  Widget _productCard(OrderDetail detail, {bool showAssigned = false}) {
    final name = _productName(detail);
    final sku = _productSku(detail);
    final qtyLabel = showAssigned
        ? detail.assignedQtyBadgeLabel
        : detail.qtyBadgeLabel;
    final lineTotal = showAssigned
        ? detail.displayAssignedLineTotal
        : detail.displayLineTotal;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE8EAED)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 64,
                  height: 64,
                  child: _productThumb(detail),
                ),
              ),
              Positioned(
                right: -4,
                bottom: -4,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: detail.isCancelledLine
                        ? Colors.grey[700]
                        : (showAssigned
                            ? AppTheme.successColor
                            : AppTheme.primaryColor),
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.15),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Text(
                    qtyLabel,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 11,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'SKU: $sku',
                  style: TextStyle(color: Colors.grey[500], fontSize: 12),
                ),
                const SizedBox(height: 4),
                Text(
                  '${'unit_price'.tr()}: ${_formatMoney(detail.displayUnitPrice)}',
                  style: TextStyle(color: Colors.grey[700], fontSize: 12),
                ),
                if (showAssigned &&
                    detail.displayQty != detail.displayAssignedQty) ...[
                  const SizedBox(height: 2),
                  Text(
                    '${'requested'.tr()}: x${detail.displayQty}',
                    style: TextStyle(color: Colors.grey[500], fontSize: 11),
                  ),
                ],
              ],
            ),
          ),
          Text(
            _formatMoney(lineTotal),
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 15,
              color: showAssigned
                  ? AppTheme.successColor
                  : AppTheme.secondaryColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _productImageFallback() {
    return Container(
      width: 64,
      height: 64,
      color: AppTheme.primaryColor.withValues(alpha: 0.08),
      alignment: Alignment.center,
      child: Icon(
        Icons.inventory_2_outlined,
        color: AppTheme.primaryColor.withValues(alpha: 0.7),
        size: 28,
      ),
    );
  }

  Widget _sectionLabel(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w800,
        color: AppTheme.secondaryColor,
      ),
    );
  }

  Widget _card({required Widget child, EdgeInsetsGeometry? padding}) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE8EAED)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _kv(String label, String value, {bool emphasize = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: Colors.grey[600],
                fontWeight: emphasize ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: emphasize ? FontWeight.w800 : FontWeight.w600,
              color:
                  emphasize ? AppTheme.primaryColor : AppTheme.secondaryColor,
              fontSize: emphasize ? 17 : 14,
            ),
          ),
        ],
      ),
    );
  }
}
