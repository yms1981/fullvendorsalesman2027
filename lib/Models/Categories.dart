class Categories {
  final int? catId;
  final String? categoryId;
  final String? languageId;
  final int? companyId;
  final String? categoryName;
  final String? images;
  final String? imageurl;
  final String? categoryStatus;
  final DateTime? categoryCreatedAt;
  final String? idKor;
  final String? categoryDefault;
  final DateTime? updatedAt;
  final DateTime? deletedAt;
  /// Orden del catálogo FullVendor (API / posición en lista).
  final int? sortOrder;

  Categories({
    this.catId,
    this.categoryId,
    this.languageId,
    this.companyId,
    this.categoryName,
    this.images,
    this.imageurl,
    this.categoryStatus,
    this.categoryCreatedAt,
    this.idKor,
    this.categoryDefault,
    this.updatedAt,
    this.deletedAt,
    this.sortOrder,
  });

  /// Constructor factory para crear una instancia desde JSON
  factory Categories.fromJson(Map<String, dynamic> json) {
    final imageRecord = json['image_record'];
    final imageRecordUrl = imageRecord is Map
        ? (imageRecord['imageurl'] ??
            imageRecord['image_url'] ??
            imageRecord['url'] ??
            imageRecord['path'])
        : null;

    return Categories(
      catId: _parseInt(json['cat_id'] ?? json['id']),
      categoryId: _parseString(json['category_id']),
      languageId: _parseString(json['language_id']),
      companyId: _parseInt(json['company_id']),
      categoryName: _parseString(json['category_name'] ?? json['name']),
      images: _parseString(json['images'] ?? json['image']),
      imageurl: _parseString(
        json['image_url'] ??
            json['imageurl'] ??
            json['imageUrl'] ??
            imageRecordUrl ??
            json['image'] ??
            json['images'],
      ),
      categoryStatus: _parseString(
        json['category_status'] ?? json['status'],
      ),
      categoryCreatedAt: _parseDate(json['category_created_at']),
      idKor: _parseString(json['id_kor']),
      categoryDefault: _parseString(json['category_default']),
      updatedAt: _parseDate(json['updated_at']),
      deletedAt: _parseDate(json['deleted_at']),
      sortOrder: _parseInt(
        json['sort_order'] ??
            json['order'] ??
            json['position'] ??
            json['display_order'] ??
            json['category_order'] ??
            json['orden'],
      ),
    );
  }

  static DateTime? _parseDate(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is int) {
      // epoch segundos o milisegundos
      final ms = value > 9999999999 ? value : value * 1000;
      return DateTime.fromMillisecondsSinceEpoch(ms);
    }
    final s = value.toString().trim();
    if (s.isEmpty || s == 'null') return null;
    try {
      return DateTime.parse(s);
    } catch (_) {
      return null;
    }
  }

  /// Helper method para parsear valores que pueden ser int o String
  static String? _parseString(dynamic value) {
    if (value == null) return null;
    if (value is String) return value;
    if (value is int) return value.toString();
    return value.toString();
  }

  /// Helper method para parsear valores que pueden ser int, String o null
  static int? _parseInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is String) {
      final parsed = int.tryParse(value);
      return parsed;
    }
    if (value is double) return value.toInt();
    return null;
  }

  /// Convierte la instancia a JSON
  Map<String, dynamic> toJson() {
    return {
      'cat_id': catId,
      'category_id': categoryId,
      'language_id': languageId,
      'company_id': companyId,
      'category_name': categoryName,
      'images': images,
      // Columna local SQLite (no image_url) para no romper verify/recreate
      'imageurl': imageurl ?? images,
      'category_status': categoryStatus,
      'category_created_at': categoryCreatedAt?.toIso8601String(),
      'id_kor': idKor,
      'category_default': categoryDefault,
      'updated_at': updatedAt?.toIso8601String(),
      'deleted_at': deletedAt?.toIso8601String(),
      'sort_order': sortOrder ?? 0,
    };
  }

  /// Crea una copia de la instancia con los campos especificados modificados
  Categories copyWith({
    int? catId,
    int? categoryId,
    int? languageId,
    int? companyId,
    String? categoryName,
    String? images,
    String? imageurl,
    String? categoryStatus,
    DateTime? categoryCreatedAt,
    int? idKor,
    String? categoryDefault,
    DateTime? updatedAt,
    DateTime? deletedAt,
  }) {
    return Categories(
      catId: catId ?? this.catId,
      categoryId: categoryId as String?,
      languageId: languageId as String?,
      companyId: companyId ?? this.companyId,
      categoryName: categoryName ?? this.categoryName,
      images: images ?? this.images,
      imageurl: imageurl ?? this.imageurl,
      categoryStatus: categoryStatus ?? this.categoryStatus,
      categoryCreatedAt: categoryCreatedAt ?? this.categoryCreatedAt,
      idKor: idKor as String?,
      categoryDefault: categoryDefault ?? this.categoryDefault,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  /// Representación en string de la instancia
  @override
  String toString() {
    return 'Categories('
        'catId: $catId, '
        'categoryId: $categoryId, '
        'languageId: $languageId, '
        'companyId: $companyId, '
        'categoryName: $categoryName, '
        'images: $images, '
        'imageurl: $imageurl, '
        'categoryStatus: $categoryStatus, '
        'categoryCreatedAt: $categoryCreatedAt, '
        'idKor: $idKor, '
        'categoryDefault: $categoryDefault, '
        'updatedAt: $updatedAt, '
        'deletedAt: $deletedAt'
        ')';
  }

  /// Compara dos instancias de Categories
  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Categories &&
        other.catId == catId &&
        other.categoryId == categoryId &&
        other.languageId == languageId &&
        other.companyId == companyId &&
        other.categoryName == categoryName &&
        other.images == images &&
        other.imageurl == imageurl &&
        other.categoryStatus == categoryStatus &&
        other.categoryCreatedAt == categoryCreatedAt &&
        other.idKor == idKor &&
        other.categoryDefault == categoryDefault &&
        other.updatedAt == updatedAt &&
        other.deletedAt == deletedAt;
  }

  /// Hash code para la instancia
  @override
  int get hashCode {
    return Object.hash(
      catId,
      categoryId,
      languageId,
      companyId,
      categoryName,
      images,
      imageurl,
      categoryStatus,
      categoryCreatedAt,
      idKor,
      categoryDefault,
      updatedAt,
      deletedAt,
    );
  }

  /// Getters de utilidad
  bool get isActive => categoryStatus == 'active';
  bool get isDeleted => deletedAt != null;
  bool get hasImage =>
      (images != null && images!.isNotEmpty) ||
      (imageurl != null && imageurl!.isNotEmpty);
  bool get isDefault => categoryDefault == 'default';

  /// Obtiene la URL de la imagen (prioriza imageurl, luego images)
  String? get imageUrlOrImages => imageurl ?? images;

  /// Obtiene el nombre de la categoría o un valor por defecto
  String get displayName => categoryName ?? 'Sin nombre';

  /// Obtiene el estado de la categoría o un valor por defecto
  String get statusDisplay => categoryStatus ?? 'unknown';

  /// Verifica si la categoría pertenece a una empresa específica
  bool belongsToCompany(String companyId) => this.companyId == companyId;

  /// Verifica si la categoría está en un idioma específico
  bool isInLanguage(String languageId) => this.languageId == languageId;
}
