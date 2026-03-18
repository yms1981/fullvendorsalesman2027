class CustomerGroup {
  final int? groupId;
  final int? languageId;
  final int? companyId;
  final int? userId;
  final String? name;
  final String? percentageOnPrice;
  final String? percentPriceAmount;
  final DateTime? createdAt;
  final String? groupStatus;
  final int? idKor;
  final String? defaultGroup;
  final DateTime? updatedAt;
  final DateTime? deletedAt;

  CustomerGroup({
    this.groupId,
    this.languageId,
    this.companyId,
    this.userId,
    this.name,
    this.percentageOnPrice,
    this.percentPriceAmount,
    this.createdAt,
    this.groupStatus,
    this.idKor,
    this.defaultGroup,
    this.updatedAt,
    this.deletedAt,
  });

  /// Constructor factory para crear una instancia desde JSON
  factory CustomerGroup.fromJson(Map<String, dynamic> json) {
    return CustomerGroup(
      groupId: json['group_id'] as int?,
      languageId: json['language_id'] as int?,
      companyId: json['company_id'] as int?,
      userId: json['user_id'] as int?,
      name: json['name'] as String?,
      percentageOnPrice: json['percentage_on_price']?.toString(),
      percentPriceAmount: json['percent_price_amount']?.toString(),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
      groupStatus: json['group_status']?.toString(),
      idKor: json['id_kor'] as int?,
      defaultGroup: json['default']?.toString(),
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'] as String)
          : null,
      deletedAt: json['deleted_at'] != null
          ? DateTime.tryParse(json['deleted_at'] as String)
          : null,
    );
  }

  /// Convierte la instancia a JSON
  Map<String, dynamic> toJson() {
    return {
      'group_id': groupId,
      'language_id': languageId,
      'company_id': companyId,
      'user_id': userId,
      'name': name,
      'percentage_on_price': percentageOnPrice,
      'percent_price_amount': percentPriceAmount,
      'created_at': createdAt?.toIso8601String(),
      'group_status': groupStatus,
      'id_kor': idKor,
      'default': defaultGroup,
      'updated_at': updatedAt?.toIso8601String(),
      'deleted_at': deletedAt?.toIso8601String(),
    };
  }
}
