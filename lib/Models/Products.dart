class Products {
  final int? proId;
  final int? productId;
  final int? languageId;
  final int? companyId;
  final int? warehouseUserId;
  final String? sku;
  final String? name;
  final String? salePrice;
  final String? categoryId;
  final String? barcode;
  final String? barcodeImages;
  final String? tags;
  final String? descriptions;
  final String? unitType;
  final double? stock;
  final int? minimumStock;
  final int? notifyMinimumStock;
  final String? currencyType;
  final double? fobPrice;
  final double? purchasePrice;
  final String? locations;
  final String? createdBy;
  final DateTime? createdOn;
  final DateTime? modifiedOn;
  final int? status;
  final String? img;
  final String? imgURL;
  final String? simgURL;
  final String? idKor;
  final int? catId;
  final String? catsId;
  final String? sellWithInventory;
  final String? imageUpdated;
  final double? priceReduced;
  final String? semRedHasta;
  final String? semAmarilloDesde;
  final String? semAmarilloHasta;
  final String? semVerdeDesde;
  final String? semVerdeHasta;
  final DateTime? updatedAt;
  final DateTime? deletedAt;

  Products({
    this.proId,
    this.productId,
    this.languageId,
    this.companyId,
    this.warehouseUserId,
    this.sku,
    this.name,
    this.salePrice,
    this.categoryId,
    this.barcode,
    this.barcodeImages,
    this.tags,
    this.descriptions,
    this.unitType,
    this.stock,
    this.minimumStock,
    this.notifyMinimumStock,
    this.currencyType,
    this.fobPrice,
    this.purchasePrice,
    this.locations,
    this.createdBy,
    this.createdOn,
    this.modifiedOn,
    this.status,
    this.img,
    this.imgURL,
    this.simgURL,
    this.idKor,
    this.catId,
    this.catsId,
    this.sellWithInventory,
    this.imageUpdated,
    this.priceReduced,
    this.semRedHasta,
    this.semAmarilloDesde,
    this.semAmarilloHasta,
    this.semVerdeDesde,
    this.semVerdeHasta,
    this.updatedAt,
    this.deletedAt,
  });

  /// Helper para parsear valores que pueden ser int o String
  static String? _parseString(dynamic value) {
    if (value == null) return null;
    if (value is String) return value;
    if (value is int) return value.toString();
    if (value is double) return value.toString();
    return value.toString();
  }

  /// Helper para parsear valores dynamic a double
  static double? _parseDoubleFromDynamic(dynamic value) {
    if (value == null) return null;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is String) {
      if (value.isEmpty) return null;
      return double.tryParse(value);
    }
    return null;
  }

  /// Helper para parsear valores dynamic a int
  static int? _parseIntFromDynamic(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is double) return value.toInt();
    if (value is String) {
      if (value.isEmpty) return null;
      return int.tryParse(value);
    }
    return null;
  }

  /// status API: 0/1 o "enabled"/"disabled"/"active"...
  static int? _parseProductStatus(dynamic value) {
    if (value == null) return null;
    if (value is bool) return value ? 1 : 0;
    if (value is int) return value;
    if (value is double) return value.toInt();
    final s = value.toString().trim().toLowerCase();
    if (s.isEmpty) return null;
    final n = int.tryParse(s);
    if (n != null) return n;
    const active = {
      'active',
      'enabled',
      'enable',
      'true',
      'yes',
      'on',
    };
    const inactive = {
      'inactive',
      'disabled',
      'disable',
      'false',
      'no',
      'off',
    };
    if (active.contains(s)) return 1;
    if (inactive.contains(s)) return 0;
    return null;
  }

  /// Helper para parsear fechas sin tumbar el fromJson con strings vacíos.
  static DateTime? _parseDateTime(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    final s = value.toString().trim();
    if (s.isEmpty || s == 'null' || s == '0') return null;
    return DateTime.tryParse(s);
  }

  /// Constructor factory para crear una instancia desde JSON
  factory Products.fromJson(Map<String, dynamic> json) {
    return Products(
      proId: _parseIntFromDynamic(json['pro_id']),
      productId: _parseIntFromDynamic(json['product_id']),
      languageId: _parseIntFromDynamic(json['language_id']),
      companyId: _parseIntFromDynamic(json['company_id']),
      warehouseUserId: _parseIntFromDynamic(json['warehouse_user_id']),
      sku: _parseString(json['sku']),
      name: _parseString(
            json['name'] ??
                json['product_name'] ??
                json['Name'] ??
                json['title'] ??
                json['product_title']),
      salePrice: _parseString(json['sale_price']),
      categoryId: _parseString(json['category_id']),
      barcode: _parseString(json['barcode']),
      barcodeImages: _parseString(json['barcode_images']),
      tags: _parseString(json['tags']),
      descriptions: _parseString(json['descriptions']),
      unitType: _parseString(json['unit_type']),
      stock: _parseDoubleFromDynamic(json['stock']),
      minimumStock: _parseIntFromDynamic(json['minimum_stock']),
      notifyMinimumStock: _parseIntFromDynamic(json['notify_minimum_stock']),
      currencyType: _parseString(json['currency_type']),
      fobPrice: _parseDoubleFromDynamic(json['fob_price']),
      purchasePrice: _parseDoubleFromDynamic(json['purchase_price']),
      locations: _parseString(json['locations']),
      createdBy: _parseString(json['created_by']),
      createdOn: _parseDateTime(json['created_on']),
      modifiedOn: _parseDateTime(json['modified_on']),
      status: _parseProductStatus(json['status']),
      // En BD real la foto vive en default_image_id / product_images; Img suele ir vacío.
      img: _parseString(
        json['Img'] ??
            json['img'] ??
            json['default_image_id'] ??
            json['defaultImageId'],
      ),
      imgURL: _parseString(
        json['imgURL'] ??
            json['img_url'] ??
            json['default_image_id'] ??
            json['defaultImageId'],
      ),
      simgURL: _parseString(json['simgURL'] ?? json['simg_url']),
      idKor: _parseString(json['id_kor']),
      catId: _parseIntFromDynamic(json['cat_id']),
      catsId: _parseString(json['cats_id']),
      sellWithInventory: _parseString(json['sell_with_inventory']),
      imageUpdated: _parseString(json['image_updated']),
      priceReduced: _parseDoubleFromDynamic(json['price_reduced']),
      semRedHasta: _parseString(json['sem_red_hasta']),
      semAmarilloDesde: _parseString(json['sem_amarillo_desde']),
      semAmarilloHasta: _parseString(json['sem_amarillo_hasta']),
      semVerdeDesde: _parseString(json['sem_verde_desde']),
      semVerdeHasta: _parseString(json['sem_verde_hasta']),
      updatedAt: _parseDateTime(json['updated_at']),
      deletedAt: _parseDateTime(json['deleted_at']),
    );
  }

  /// Convierte la instancia a JSON
  Map<String, dynamic> toJson() {
    return {
      'pro_id': proId,
      'product_id': productId,
      'language_id': languageId,
      'company_id': companyId,
      'warehouse_user_id': warehouseUserId,
      'sku': sku,
      'name': name,
      'sale_price': salePrice,
      'category_id': categoryId,
      'barcode': barcode,
      'barcode_images': barcodeImages,
      'tags': tags,
      'descriptions': descriptions,
      'unit_type': unitType,
      'stock': stock,
      'minimum_stock': minimumStock,
      'notify_minimum_stock': notifyMinimumStock,
      'currency_type': currencyType,
      'fob_price': fobPrice,
      'purchase_price': purchasePrice,
      'locations': locations,
      'created_by': createdBy,
      'created_on': createdOn?.toIso8601String(),
      'modified_on': modifiedOn?.toIso8601String(),
      'status': status,
      'Img': img,
      'imgURL': imgURL,
      'simgURL': simgURL,
      'id_kor': idKor,
      'cat_id': catId,
      'cats_id': catsId,
      'sell_with_inventory': sellWithInventory,
      'image_updated': imageUpdated,
      'price_reduced': priceReduced,
      'sem_red_hasta': semRedHasta,
      'sem_amarillo_desde': semAmarilloDesde,
      'sem_amarillo_hasta': semAmarilloHasta,
      'sem_verde_desde': semVerdeDesde,
      'sem_verde_hasta': semVerdeHasta,
      'updated_at': updatedAt?.toIso8601String(),
      'deleted_at': deletedAt?.toIso8601String(),
    };
  }

  /// Crea una copia de la instancia con los campos especificados modificados
  Products copyWith({
    int? proId,
    int? productId,
    int? languageId,
    int? companyId,
    int? warehouseUserId,
    String? sku,
    String? name,
    String? salePrice,
    String? categoryId,
    String? barcode,
    String? barcodeImages,
    String? tags,
    String? descriptions,
    String? unitType,
    double? stock,
    double? minimumStock,
    int? notifyMinimumStock,
    String? currencyType,
    double? fobPrice,
    double? purchasePrice,
    String? locations,
    String? createdBy,
    DateTime? createdOn,
    DateTime? modifiedOn,
    int? status,
    String? img,
    String? imgURL,
    String? simgURL,
    String? idKor,
    int? catId,
    String? catsId,
    String? sellWithInventory,
    String? imageUpdated,
    double? priceReduced,
    String? semRedHasta,
    String? semAmarilloDesde,
    String? semAmarilloHasta,
    String? semVerdeDesde,
    String? semVerdeHasta,
    DateTime? updatedAt,
    DateTime? deletedAt,
  }) {
    return Products(
      proId: proId ?? this.proId,
      productId: productId,
      languageId: languageId,
      companyId: companyId,
      warehouseUserId: warehouseUserId,
      sku: sku ?? this.sku,
      name: name ?? this.name,
      salePrice: salePrice ?? this.salePrice,
      categoryId: categoryId ?? this.categoryId,
      barcode: barcode ?? this.barcode,
      barcodeImages: barcodeImages ?? this.barcodeImages,
      tags: tags ?? this.tags,
      descriptions: descriptions ?? this.descriptions,
      unitType: unitType ?? this.unitType,
      stock: stock ?? this.stock,
      minimumStock: minimumStock as int?,
      notifyMinimumStock: notifyMinimumStock ?? this.notifyMinimumStock,
      currencyType: currencyType ?? this.currencyType,
      fobPrice: fobPrice ?? this.fobPrice,
      purchasePrice: purchasePrice ?? this.purchasePrice,
      locations: locations ?? this.locations,
      createdBy: createdBy ?? this.createdBy,
      createdOn: createdOn ?? this.createdOn,
      modifiedOn: modifiedOn ?? this.modifiedOn,
      status: status ?? this.status,
      img: img ?? this.img,
      imgURL: imgURL ?? this.imgURL,
      simgURL: simgURL ?? this.simgURL,
      idKor: idKor,
      catId: catId ?? this.catId,
      catsId: catsId ?? this.catsId,
      sellWithInventory: sellWithInventory ?? this.sellWithInventory,
      imageUpdated: imageUpdated ?? this.imageUpdated,
      priceReduced: priceReduced ?? this.priceReduced,
      semRedHasta: semRedHasta ?? this.semRedHasta,
      semAmarilloDesde: semAmarilloDesde ?? this.semAmarilloDesde,
      semAmarilloHasta: semAmarilloHasta ?? this.semAmarilloHasta,
      semVerdeDesde: semVerdeDesde ?? this.semVerdeDesde,
      semVerdeHasta: semVerdeHasta ?? this.semVerdeHasta,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  /// Representación en string de la instancia
  @override
  String toString() {
    return 'Products('
        'proId: $proId, '
        'productId: $productId, '
        'name: $name, '
        'sku: $sku, '
        'salePrice: $salePrice, '
        'stock: $stock, '
        'status: $status'
        ')';
  }

  /// Compara dos instancias de Products
  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Products &&
        other.proId == proId &&
        other.productId == productId &&
        other.languageId == languageId &&
        other.companyId == companyId &&
        other.warehouseUserId == warehouseUserId &&
        other.sku == sku &&
        other.name == name &&
        other.salePrice == salePrice &&
        other.categoryId == categoryId &&
        other.barcode == barcode &&
        other.barcodeImages == barcodeImages &&
        other.tags == tags &&
        other.descriptions == descriptions &&
        other.unitType == unitType &&
        other.stock == stock &&
        other.minimumStock == minimumStock &&
        other.notifyMinimumStock == notifyMinimumStock &&
        other.currencyType == currencyType &&
        other.fobPrice == fobPrice &&
        other.purchasePrice == purchasePrice &&
        other.locations == locations &&
        other.createdBy == createdBy &&
        other.createdOn == createdOn &&
        other.modifiedOn == modifiedOn &&
        other.status == status &&
        other.img == img &&
        other.imgURL == imgURL &&
        other.simgURL == simgURL &&
        other.idKor == idKor &&
        other.catId == catId &&
        other.catsId == catsId &&
        other.sellWithInventory == sellWithInventory &&
        other.imageUpdated == imageUpdated &&
        other.priceReduced == priceReduced &&
        other.semRedHasta == semRedHasta &&
        other.semAmarilloDesde == semAmarilloDesde &&
        other.semAmarilloHasta == semAmarilloHasta &&
        other.semVerdeDesde == semVerdeDesde &&
        other.semVerdeHasta == semVerdeHasta &&
        other.updatedAt == updatedAt &&
        other.deletedAt == deletedAt;
  }

  /// Hash code para la instancia
  @override
  int get hashCode {
    return Object.hashAll([
      proId,
      productId,
      languageId,
      companyId,
      warehouseUserId,
      sku,
      name,
      salePrice,
      categoryId,
      barcode,
      barcodeImages,
      tags,
      descriptions,
      unitType,
      stock,
      minimumStock,
      notifyMinimumStock,
      currencyType,
      fobPrice,
      purchasePrice,
      locations,
      createdBy,
      createdOn,
      modifiedOn,
      status,
      img,
      imgURL,
      simgURL,
      idKor,
      catId,
      catsId,
      sellWithInventory,
      imageUpdated,
      priceReduced,
      semRedHasta,
      semAmarilloDesde,
      semAmarilloHasta,
      semVerdeDesde,
      semVerdeHasta,
      updatedAt,
      deletedAt,
    ]);
  }

  /// Getters de utilidad (status 0 = inactivo; null/1 = activo)
  bool get isActive => status == null || status != 0;
  bool get isDeleted => deletedAt != null;
  bool get hasImage => imgURL != null && imgURL!.isNotEmpty;
  bool get hasBarcode => barcode != null && barcode!.isNotEmpty;
  bool get isLowStock => _isLowStock();
  bool get isOutOfStock => _isOutOfStock();
  bool get canSellWithInventory => sellWithInventory == 'yes';

  /// Obtiene el nombre del producto o un valor por defecto
  String get displayName => name ?? 'Sin nombre';

  /// Obtiene el SKU del producto o un valor por defecto
  String get displaySku => sku ?? 'Sin SKU';

  /// Obtiene el precio de venta como double
  double get salePriceAsDouble => _parseDouble(salePrice);

  /// Obtiene el stock como int
  int get stockAsInt => stock?.toInt() ?? 0;

  /// Obtiene el stock mínimo como int
  int get minimumStockAsInt => minimumStock?.toInt() ?? 0;

  /// Obtiene el precio de compra como double
  double get purchasePriceAsDouble => purchasePrice ?? 0.0;

  /// Obtiene el precio FOB como double
  double get fobPriceAsDouble => fobPrice ?? 0.0;

  /// Verifica si el producto pertenece a una empresa específica
  bool belongsToCompany(int companyId) => this.companyId == companyId;

  /// Verifica si el producto está en un idioma específico
  bool isInLanguage(int languageId) => this.languageId == languageId;

  /// Verifica si el producto pertenece a una categoría específica
  bool belongsToCategory(String categoryId) => this.categoryId == categoryId;

  /// Obtiene la imagen principal del producto
  String? get mainImage => imgURL ?? img;

  /// Obtiene la imagen pequeña del producto
  String? get smallImage => simgURL;

  /// Obtiene las etiquetas como lista
  List<String> get tagsList => tags?.split(',') ?? [];

  /// Obtiene las ubicaciones como lista
  List<String> get locationsList => locations?.split(',') ?? [];

  /// Verifica si el producto está en stock bajo
  bool _isLowStock() {
    final currentStock = stockAsInt;
    final minStock = minimumStockAsInt;
    return currentStock <= minStock && currentStock > 0;
  }

  /// Verifica si el producto está agotado
  bool _isOutOfStock() {
    return stockAsInt <= 0;
  }

  /// Convierte string a double de forma segura
  double _parseDouble(String? value) {
    if (value == null || value.isEmpty) return 0.0;
    return double.tryParse(value) ?? 0.0;
  }

  /// Convierte string a int de forma segura
  int _parseInt(String? value) {
    if (value == null || value.isEmpty) return 0;
    return int.tryParse(value) ?? 0;
  }
}
