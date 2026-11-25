import '../database/OrderStatusCatalog.dart';
import 'json_parsers.dart';

/// Detalle de producto dentro de una orden
/// (order_details del API /order o product_list de orderListCompany)
class OrderDetail {
  final int? detailId;
  final int? orderId;
  final int? productId;
  final int? qty;
  final int? deliveredQuantity;
  final num? discount;
  final int? discountType;
  final double? salePrice;
  final double? fobPrice;
  final double? salePriceApp;
  final double? purchasePrice;
  final String? comment;
  final String? comments;
  final DateTime? created;
  final DateTime? modifyDate;
  final DateTime? deliveredDate;
  final DateTime? deletedAt;
  final double? amountSales;
  final double? discountAmount;
  final double? totalAmount;
  final double? amountDelivered;
  final double? discountDelivered;
  final double? totalDelivered;
  final double? amount;
  final double? total;
  final int? pack;
  final int? deliveredPack;
  final int? companyId;
  final int? idKor;
  /// Nombre/SKU embebidos (API orderListCompany → product_list)
  final String? productName;
  final String? sku;
  final String? barcode;
  final String? currencyType;

  const OrderDetail({
    this.detailId,
    this.orderId,
    this.productId,
    this.qty,
    this.deliveredQuantity,
    this.discount,
    this.discountType,
    this.salePrice,
    this.fobPrice,
    this.salePriceApp,
    this.purchasePrice,
    this.comment,
    this.comments,
    this.created,
    this.modifyDate,
    this.deliveredDate,
    this.deletedAt,
    this.amountSales,
    this.discountAmount,
    this.totalAmount,
    this.amountDelivered,
    this.discountDelivered,
    this.totalDelivered,
    this.amount,
    this.total,
    this.pack,
    this.deliveredPack,
    this.companyId,
    this.idKor,
    this.productName,
    this.sku,
    this.barcode,
    this.currencyType,
  });

  static double? asDouble(dynamic v) {
    if (v == null) return null;
    if (v is double) return v;
    if (v is int) return v.toDouble();
    if (v is num) return v.toDouble();
    if (v is String) {
      // PHP number_format → "1,234.56"
      final cleaned = v.trim().replaceAll(',', '');
      if (cleaned.isEmpty) return null;
      return double.tryParse(cleaned);
    }
    return null;
  }

  factory OrderDetail.fromJson(Map<String, dynamic> json) {
    final qtyRaw = json['qty'] ?? json['delivered_qty'];
    final qtyVal = JsonParsers.asInt(qtyRaw) ?? asDouble(qtyRaw)?.toInt();
    final name = JsonParsers.asString(
      json['name'] ?? json['product_name'] ?? json['productName'],
    );
    final sale = asDouble(json['sale_price']);
    final saleApp = asDouble(json['sale_price_app']);
    final fob = asDouble(json['fob_price']);
    final unit = sale ?? saleApp ?? fob;
    final qtyNum = asDouble(qtyRaw) ?? (qtyVal?.toDouble());
    // Si no hay total de línea, calcular qty * precio unitario
    final lineTotal = asDouble(json['total']) ??
        asDouble(json['total_amount']) ??
        asDouble(json['amount']) ??
        ((qtyNum != null && unit != null) ? qtyNum * unit : null);

    return OrderDetail(
      detailId: JsonParsers.asInt(json['detail_id']),
      orderId: JsonParsers.asInt(json['order_id']),
      productId: JsonParsers.asInt(json['product_id']),
      qty: qtyVal,
      deliveredQuantity: JsonParsers.asInt(
            json['delivered_quantity'] ?? json['delivered_qty'],
          ) ??
          asDouble(json['delivered_quantity'] ?? json['delivered_qty'])
              ?.round(),
      discount: json['discount'] is num
          ? json['discount'] as num
          : num.tryParse('${json['discount'] ?? ''}'),
      discountType: JsonParsers.asInt(json['discount_type']),
      salePrice: sale,
      fobPrice: fob,
      salePriceApp: saleApp,
      purchasePrice: asDouble(json['purchase_price']),
      comment: JsonParsers.asString(json['comment']),
      comments: JsonParsers.asString(json['comments']),
      created: JsonParsers.asDateTime(json['created']),
      modifyDate: JsonParsers.asDateTime(json['modify_date']),
      deliveredDate: JsonParsers.asDateTime(json['delivered_date']),
      deletedAt: JsonParsers.asDateTime(json['deleted_at']),
      amountSales: asDouble(json['amount_sales']),
      discountAmount: asDouble(json['discount_amount']),
      totalAmount: asDouble(json['total_amount']) ?? lineTotal,
      amountDelivered: asDouble(json['amount_delivered']),
      discountDelivered: asDouble(json['discount_delivered']),
      totalDelivered: asDouble(json['total_delivered']),
      amount: asDouble(json['amount']) ?? lineTotal,
      total: asDouble(json['total']) ?? lineTotal,
      pack: JsonParsers.asInt(json['pack']),
      deliveredPack: JsonParsers.asInt(json['delivered_pack']),
      companyId: JsonParsers.asInt(json['company_id']),
      idKor: JsonParsers.asInt(json['id_kor']),
      productName: name,
      sku: JsonParsers.asString(json['sku']),
      barcode: JsonParsers.asString(json['barcode']),
      currencyType: JsonParsers.asString(json['currency_type']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'detail_id': detailId,
      'order_id': orderId,
      'product_id': productId,
      'qty': qty,
      'delivered_quantity': deliveredQuantity,
      'discount': discount,
      'discount_type': discountType,
      'sale_price': salePrice,
      'fob_price': fobPrice,
      'sale_price_app': salePriceApp,
      'purchase_price': purchasePrice,
      'comment': comment,
      'comments': comments,
      'created': created?.toIso8601String(),
      'modify_date': modifyDate?.toIso8601String(),
      'delivered_date': deliveredDate?.toIso8601String(),
      'deleted_at': deletedAt?.toIso8601String(),
      'amount_sales': amountSales,
      'discount_amount': discountAmount,
      'total_amount': totalAmount,
      'amount_delivered': amountDelivered,
      'discount_delivered': discountDelivered,
      'total_delivered': totalDelivered,
      'amount': amount,
      'total': total,
      'pack': pack,
      'delivered_pack': deliveredPack,
      'company_id': companyId,
      'id_kor': idKor,
      'name': productName,
      'sku': sku,
      'barcode': barcode,
      'currency_type': currencyType,
    };
  }

  /// En órdenes canceladas el API marca qty = -1.
  static const int cancelledQtySentinel = -1;

  bool get isCancelledLine =>
      qty == cancelledQtySentinel || (qty != null && qty! < 0);

  /// Cantidad para UI (nunca negativa).
  int get displayQty {
    if (isCancelledLine) return 0;
    final q = qty ?? 0;
    return q < 0 ? 0 : q;
  }

  String get qtyBadgeLabel {
    if (isCancelledLine) return 'X';
    return 'x$displayQty';
  }

  /// Cantidad asignada/entregada (misma regla que web).
  int get displayAssignedQty {
    if (isCancelledLine) return 0;
    final dq = deliveredQuantity ?? 0;
    return dq < 0 ? 0 : dq;
  }

  String get assignedQtyBadgeLabel {
    if (isCancelledLine) return 'X';
    return 'x$displayAssignedQty';
  }

  double get displayUnitPrice => salePrice ?? salePriceApp ?? fobPrice ?? 0;

  /// Total de línea solicitado (Requested).
  double get displayLineTotal {
    for (final v in [total, totalAmount, amount, amountSales]) {
      if (v != null && v != 0) return v.abs();
    }
    if (isCancelledLine) return displayUnitPrice.abs();
    final q = displayQty;
    final p = displayUnitPrice;
    if (q > 0 && p != 0) return q * p;
    return 0;
  }

  /// Total de línea asignado: delivered_quantity × sale_price (como web).
  double get displayAssignedLineTotal {
    if (isCancelledLine) return 0;
    final dq = displayAssignedQty;
    if (dq <= 0) return 0;
    return dq * displayUnitPrice;
  }

  String get displayName {
    final n = productName?.trim();
    if (n != null && n.isNotEmpty) return n;
    final s = sku?.trim();
    if (s != null && s.isNotEmpty) return s;
    return '';
  }
}

/// Orden (GET /order o POST app-salesman/orderListCompany)
class Order {
  final String? tipoD;
  final int? orderId;
  final String? uuid;
  final String? orderNumber;
  final int? companyId;
  final int? warehouseUserId;
  final int? warehouseId;
  final int? sellerId;
  final int? languageId;
  final int? customerId;
  final int? paymentMethod;
  final int? paymentStatus;
  final String? transactionId;
  final String? deliveryStatus;
  final num? discount;
  final int? discountType;
  final DateTime? created;
  final DateTime? updated;
  final String? approvedBy;
  final DateTime? warehouseAssignDate;
  final String? source;
  final double? amount;
  final double? discountA;
  final double? totalAmount;
  final double? amountDelivered;
  final double? discountDelivered;
  final double? totalDelivered;
  final int? proforma;
  final DateTime? deletedAt;
  final int? statusId;
  final int? addressId;
  final double? subtotal;
  final double? subtotalAsignado;
  final double? descuento;
  final double? descuentoAsignado;
  final double? total;
  final double? totalAsignado;
  final int? leido;
  final List<OrderDetail> orderDetails;
  /// Campos embebidos de orderListCompany
  final String? businessName;
  final String? customerName;
  final String? customerEmail;
  final String? customerPhone;
  final String? sellerName;
  final String? statusNameSpanish;
  final String? statusNameEnglish;
  final String? statusColorHex;
  final String? orderComments;
  /// Número de factura si la orden ya fue facturada.
  final String? invoiceNumber;

  const Order({
    this.tipoD,
    this.orderId,
    this.uuid,
    this.orderNumber,
    this.companyId,
    this.warehouseUserId,
    this.warehouseId,
    this.sellerId,
    this.languageId,
    this.customerId,
    this.paymentMethod,
    this.paymentStatus,
    this.transactionId,
    this.deliveryStatus,
    this.discount,
    this.discountType,
    this.created,
    this.updated,
    this.approvedBy,
    this.warehouseAssignDate,
    this.source,
    this.amount,
    this.discountA,
    this.totalAmount,
    this.amountDelivered,
    this.discountDelivered,
    this.totalDelivered,
    this.proforma,
    this.deletedAt,
    this.statusId,
    this.addressId,
    this.subtotal,
    this.subtotalAsignado,
    this.descuento,
    this.descuentoAsignado,
    this.total,
    this.totalAsignado,
    this.leido,
    this.orderDetails = const [],
    this.businessName,
    this.customerName,
    this.customerEmail,
    this.customerPhone,
    this.sellerName,
    this.statusNameSpanish,
    this.statusNameEnglish,
    this.statusColorHex,
    this.orderComments,
    this.invoiceNumber,
  });

  static List<OrderDetail> _parseDetails(Map<String, dynamic> json) {
    final details = <OrderDetail>[];
    final detailsJson = json['product_list'] ?? json['order_details'];
    if (detailsJson is List) {
      for (final item in detailsJson) {
        final map = JsonParsers.asMap(item);
        if (map != null) {
          details.add(OrderDetail.fromJson(map));
        }
      }
    }
    return details;
  }

  factory Order.fromJson(Map<String, dynamic> json) {
    final details = _parseDetails(json);

    final totalVal = OrderDetail.asDouble(
          json['total'] ??
              json['total_amount'] ??
              json['ordered_total'] ??
              json['total_value'],
        );
    final amountVal = OrderDetail.asDouble(json['amount']);
    // API guarda order_status = id_status; internamente usamos cod_status.
    final statusId = OrderStatusCatalog.resolveCodStatus(json);

    return Order(
      tipoD: JsonParsers.asString(json['tipo_d']),
      orderId: JsonParsers.asInt(json['order_id'] ?? json['id']),
      uuid: JsonParsers.asString(json['UUID'] ?? json['uuid']),
      orderNumber: JsonParsers.asString(json['order_number']),
      companyId: JsonParsers.asInt(json['company_id']),
      warehouseUserId: JsonParsers.asInt(json['warehouse_user_id']),
      warehouseId: JsonParsers.asInt(json['warehouse_id']),
      sellerId: JsonParsers.asInt(json['seller_id']),
      languageId: JsonParsers.asInt(json['language_id']),
      customerId: JsonParsers.asInt(json['customer_id']),
      paymentMethod: JsonParsers.asInt(json['payment_method']),
      paymentStatus: JsonParsers.asInt(json['payment_status']),
      transactionId: JsonParsers.asString(json['transaction_id']),
      deliveryStatus: JsonParsers.asString(json['delivery_status']),
      discount: json['discount'] is num
          ? json['discount'] as num
          : num.tryParse('${json['discount'] ?? ''}'),
      discountType: JsonParsers.asInt(json['discount_type']),
      created: JsonParsers.asDateTime(
        json['created'] ?? json['order_date'] ?? json['date'],
      ),
      updated: JsonParsers.asDateTime(json['updated']),
      approvedBy: JsonParsers.asString(json['approved_by']),
      warehouseAssignDate: JsonParsers.asDateTime(json['warehouse_assign_date']),
      source: JsonParsers.asString(json['source']),
      amount: amountVal,
      discountA: OrderDetail.asDouble(json['discount_a']),
      totalAmount: OrderDetail.asDouble(json['total_amount']) ?? totalVal,
      amountDelivered: OrderDetail.asDouble(json['amount_delivered']),
      discountDelivered: OrderDetail.asDouble(json['discount_delivered']),
      totalDelivered: OrderDetail.asDouble(json['total_delivered']),
      proforma: JsonParsers.asInt(json['proforma']),
      deletedAt: JsonParsers.asDateTime(json['deleted_at']),
      statusId: statusId,
      addressId: JsonParsers.asInt(json['address_id']),
      subtotal: OrderDetail.asDouble(json['subtotal']) ?? amountVal,
      subtotalAsignado: OrderDetail.asDouble(json['subtotal_asignado']),
      descuento: OrderDetail.asDouble(json['descuento'] ?? json['discount']),
      descuentoAsignado: OrderDetail.asDouble(json['descuento_asignado']),
      total: totalVal,
      totalAsignado: OrderDetail.asDouble(json['total_asignado']),
      leido: JsonParsers.asInt(json['leido']),
      orderDetails: details,
      businessName: JsonParsers.asString(json['business_name']),
      customerName: JsonParsers.asString(json['name']),
      customerEmail: JsonParsers.asString(json['email']),
      customerPhone: JsonParsers.asString(json['phone']),
      sellerName: JsonParsers.asString(json['seller_name']),
      statusNameSpanish: JsonParsers.asString(json['name_status_spanish']),
      statusNameEnglish: JsonParsers.asString(json['name_status_english']),
      statusColorHex: JsonParsers.asString(
        json['scolor'] ?? json['status_color'],
      ),
      orderComments: JsonParsers.asString(json['order_comments']),
      invoiceNumber: JsonParsers.asString(
        json['invoice_number'] ??
            json['nfactura'] ??
            json['factura'] ??
            json['factura_number'] ??
            json['doc_number'] ??
            json['invoice'],
      ),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'tipo_d': tipoD,
      'order_id': orderId,
      'UUID': uuid,
      'order_number': orderNumber,
      'company_id': companyId,
      'warehouse_user_id': warehouseUserId,
      'warehouse_id': warehouseId,
      'seller_id': sellerId,
      'language_id': languageId,
      'customer_id': customerId,
      'payment_method': paymentMethod,
      'payment_status': paymentStatus,
      'transaction_id': transactionId,
      'delivery_status': deliveryStatus,
      'discount': discount,
      'discount_type': discountType,
      'created': created?.toIso8601String(),
      'updated': updated?.toIso8601String(),
      'approved_by': approvedBy,
      'warehouse_assign_date': warehouseAssignDate?.toIso8601String(),
      'source': source,
      'amount': amount,
      'discount_a': discountA,
      'total_amount': totalAmount,
      'amount_delivered': amountDelivered,
      'discount_delivered': discountDelivered,
      'total_delivered': totalDelivered,
      'proforma': proforma,
      'deleted_at': deletedAt?.toIso8601String(),
      // Interno / SQLite: cod_status. order_status / id_status = FK API.
      'status_id': statusId,
      'cod_status': statusId,
      'id_status': OrderStatusCatalog.idFromCod(statusId),
      'order_status':
          OrderStatusCatalog.idFromCod(statusId) ?? statusId,
      'address_id': addressId,
      'subtotal': subtotal,
      'subtotal_asignado': subtotalAsignado,
      'descuento': descuento,
      'descuento_asignado': descuentoAsignado,
      'total': total,
      'total_asignado': totalAsignado,
      'leido': leido,
      'order_details': orderDetails.map((e) => e.toJson()).toList(),
      'product_list': orderDetails.map((e) => e.toJson()).toList(),
      'business_name': businessName,
      'name': customerName,
      'email': customerEmail,
      'phone': customerPhone,
      'seller_name': sellerName,
      'name_status_spanish': statusNameSpanish,
      'name_status_english': statusNameEnglish,
      'scolor': statusColorHex,
      'order_comments': orderComments,
      'invoice_number': invoiceNumber,
    };
  }

  int get itemsCount => orderDetails.fold<int>(
        0,
        (sum, d) => sum + (d.isCancelledLine ? 0 : d.displayQty),
      );

  /// Cancelado = cod_status 7 (no confundir con 3 = Despachado).
  bool get isCancelled => statusId == 7;

  /// Completada: cod_status 8 / 11 / 12 (ver [OrderStatusCatalog]).
  /// Se mantiene por compatibilidad; el listado usa el catálogo local.
  bool get isCompleted {
    const completed = {8, 11, 12};
    if (statusId != null && completed.contains(statusId)) return true;
    final en = (statusNameEnglish ?? '').toLowerCase();
    final es = (statusNameSpanish ?? '').toLowerCase();
    if (en.contains('completed')) return true;
    if (es.contains('completad')) return true;
    return false;
  }

  /// Suma líneas cuando el API deja el total en 0 pero hay productos.
  double get _recalculatedFromDetails {
    if (orderDetails.isEmpty) return 0;
    var sum = 0.0;
    for (final d in orderDetails) {
      if (d.isCancelledLine) continue;
      sum += d.displayLineTotal;
    }
    return sum;
  }

  /// Total para UI. Canceladas llegan con total negativo desde el API.
  /// Si el total llega en 0 y hay productos, se recalcula desde las líneas.
  double get displayTotal {
    final raw = total ?? totalAmount ?? amount ?? subtotal ?? 0;
    final absRaw = raw < 0 ? raw.abs() : raw;
    if (absRaw > 0.0001) return absRaw;
    final rebuilt = _recalculatedFromDetails;
    if (rebuilt > 0) return rebuilt;
    return 0;
  }

  /// Importe solicitado (Requested).
  double get displayRequested => displayTotal;

  /// Importe asignado / entregado (Assigned).
  /// Misma regla que web: Σ(delivered_quantity × sale_price) − descuento asignado.
  /// No usa amount_delivered de línea si delivered_quantity = 0 (datos stale).
  double get displayAssigned {
    for (final v in [totalAsignado, totalDelivered]) {
      if (v != null && v.abs() > 0.0001) return v.abs();
    }
    if (orderDetails.isNotEmpty) {
      var sum = 0.0;
      for (final d in orderDetails) {
        sum += d.displayAssignedLineTotal;
      }
      if (sum.abs() > 0.0001) {
        final disc = descuentoAsignado ?? discountDelivered ?? 0;
        final net = sum - (disc < 0 ? disc.abs() : disc);
        return net < 0 ? 0 : net;
      }
    }
    return 0;
  }

  bool get hasAssignedAmount => displayAssigned > 0.0001;

  double get displaySubtotal {
    final raw = subtotal ?? amount ?? 0;
    return raw < 0 ? raw.abs() : raw;
  }

  double get displayDiscount {
    final raw = descuento ?? discountA ?? 0;
    return raw < 0 ? raw.abs() : raw;
  }

  bool get isProforma => proforma == 1;

  bool get hasInvoice {
    final n = invoiceNumber?.trim() ?? '';
    return n.isNotEmpty && n.toLowerCase() != 'null';
  }

  String get displayInvoiceNumber => invoiceNumber?.trim() ?? '';

  String get displayCustomerTitle {
    final b = businessName?.trim();
    if (b != null && b.isNotEmpty) return b;
    final n = customerName?.trim();
    if (n != null && n.isNotEmpty) return n;
    return '';
  }

  String? statusLabelForLocale(String languageCode) {
    if (languageCode.toLowerCase().startsWith('es')) {
      final es = statusNameSpanish?.trim();
      if (es != null && es.isNotEmpty) return es;
    }
    final en = statusNameEnglish?.trim();
    if (en != null && en.isNotEmpty) return en;
    final es = statusNameSpanish?.trim();
    if (es != null && es.isNotEmpty) return es;
    return null;
  }
}

/// Resultado paginado de GET /order
class OrderListResult {
  final List<Order> orders;
  final int currentPage;
  final int lastPage;
  final int total;
  final int perPage;

  const OrderListResult({
    required this.orders,
    this.currentPage = 1,
    this.lastPage = 1,
    this.total = 0,
    this.perPage = 30,
  });

  bool get hasMore => currentPage < lastPage;
}
