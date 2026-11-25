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

  factory CustomerGroup.fromJson(Map<String, dynamic> json) {
    return CustomerGroup(
      groupId: _parseInt(json['group_id']),
      languageId: _parseInt(json['language_id']),
      companyId: _parseInt(json['company_id']),
      userId: _parseInt(json['user_id']),
      name: _parseString(json['name']),
      percentageOnPrice: json['percentage_on_price']?.toString(),
      percentPriceAmount: json['percent_price_amount']?.toString(),
      createdAt: _parseDateTime(json['created_at']),
      groupStatus: json['group_status']?.toString(),
      idKor: _parseInt(json['id_kor']),
      defaultGroup: _parseDefaultFlag(
        json['default'] ??
            json['default_group'] ??
            json['isDefault'] ??
            json['is_default'],
      ),
      updatedAt: _parseDateTime(json['updated_at']),
      deletedAt: _parseDateTime(json['deleted_at']),
    );
  }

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

  static String? _parseString(dynamic value) {
    if (value == null) return null;
    final s = value.toString();
    return s.isEmpty ? null : s;
  }

  /// Normaliza default/isDefault a "1" / "0".
  static String? _parseDefaultFlag(dynamic value) {
    if (value == null) return null;
    if (value is bool) return value ? '1' : '0';
    if (value is num) return value != 0 ? '1' : '0';
    final s = value.toString().trim().toLowerCase();
    if (s.isEmpty) return null;
    if (s == '1' || s == 'true' || s == 'yes' || s == 'y') return '1';
    if (s == '0' || s == 'false' || s == 'no' || s == 'n') return '0';
    return s;
  }

  bool get isDefault => defaultGroup == '1';

  static int? _parseInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is double) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  static DateTime? _parseDateTime(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is String && value.isNotEmpty) {
      return DateTime.tryParse(value);
    }
    return null;
  }
}
