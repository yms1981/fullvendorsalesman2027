/// Modelo de un ítem de producto dentro de una nueva orden.
class NewOrderProduct {
  final int proId;
  final int qty;
  final double price;
  final bool fixedPrice;
  final String? comment;

  const NewOrderProduct({
    required this.proId,
    required this.qty,
    required this.price,
    this.fixedPrice = true,
    this.comment,
  });

  Map<String, dynamic> toJson() {
    return {
      'pro_id': proId,
      'qty': qty,
      'price': price,
      'fixed_price': fixedPrice,
      if (comment != null && comment!.isNotEmpty) 'comment': comment,
    };
  }

  factory NewOrderProduct.fromJson(Map<String, dynamic> json) {
    final q = _intFrom(json['qty']);
    return NewOrderProduct(
      proId: _intFrom(json['pro_id']),
      qty: q > 0 ? q : 1,
      price: _doubleFrom(json['price']) ?? 0.0,
      fixedPrice: json['fixed_price'] == true,
      comment: json['comment']?.toString().trim(),
    );
  }

  static int _intFrom(dynamic v) {
    if (v == null) return 0;
    if (v is int) return v;
    if (v is double) return v.toInt();
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }

  static double? _doubleFrom(dynamic v) {
    if (v == null) return null;
    if (v is double) return v;
    if (v is int) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }
}

/// Modelo para enviar los datos de una nueva orden.
class NewOrder {
  final int companyId;
  final int customerId;
  final int sellerId;
  final int discountType;
  final num discount;
  final bool proforma;
  final String? internalComments;
  final List<NewOrderProduct> products;

  const NewOrder({
    required this.companyId,
    required this.customerId,
    required this.sellerId,
    this.discountType = 1,
    this.discount = 0,
    this.proforma = false,
    this.internalComments,
    required this.products,
  });

  Map<String, dynamic> toJson() {
    return {
      'company_id': companyId,
      'customer_id': customerId,
      'seller_id': sellerId,
      'discount_type': discountType,
      'discount': discount,
      'proforma': proforma,
      if (internalComments != null && internalComments!.isNotEmpty)
        'internal_comments': internalComments,
      'products': products.map((p) => p.toJson()).toList(),
    };
  }

  factory NewOrder.fromJson(Map<String, dynamic> json) {
    final productsList = json['products'];
    final List<NewOrderProduct> list = [];
    if (productsList is List) {
      for (final e in productsList) {
        if (e is Map<String, dynamic>) {
          list.add(NewOrderProduct.fromJson(e));
        }
      }
    }
    return NewOrder(
      companyId: _intFrom(json['company_id']) ?? 0,
      customerId: _intFrom(json['customer_id']) ?? 0,
      sellerId: _intFrom(json['seller_id']) ?? 0,
      discountType: _intFrom(json['discount_type']) ?? 1,
      discount: _numFrom(json['discount']) ?? 0,
      proforma: json['proforma'] == true,
      internalComments: json['internal_comments']?.toString().trim(),
      products: list,
    );
  }

  static int? _intFrom(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    if (v is double) return v.toInt();
    if (v is String) return int.tryParse(v);
    return null;
  }

  static num? _numFrom(dynamic v) {
    if (v == null) return null;
    if (v is num) return v;
    if (v is String) return num.tryParse(v);
    return null;
  }
}
