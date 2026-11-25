class TermsOfSale {
  final int? termId;
  final int? languageId;
  final int? companyId;
  final int? userId;
  final String? name;
  final String? termStatus;
  final String? defaultTerm;
  final DateTime? deletedAt;

  TermsOfSale({
    this.termId,
    this.languageId,
    this.companyId,
    this.userId,
    this.name,
    this.termStatus,
    this.defaultTerm,
    this.deletedAt,
  });

  factory TermsOfSale.fromJson(Map<String, dynamic> json) {
    return TermsOfSale(
      termId: _parseInt(json['term_id']),
      languageId: _parseInt(json['language_id']),
      companyId: _parseInt(json['company_id']),
      userId: _parseInt(json['user_id']),
      name: _parseString(json['name']),
      termStatus: json['term_status']?.toString(),
      defaultTerm: _parseDefaultFlag(
        json['default'] ??
            json['default_term'] ??
            json['isDefault'] ??
            json['is_default'],
      ),
      deletedAt: _parseDateTime(json['deleted_at']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'term_id': termId,
      'language_id': languageId,
      'company_id': companyId,
      'user_id': userId,
      'name': name,
      'term_status': termStatus,
      'default': defaultTerm,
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

  bool get isDefault => defaultTerm == '1';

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
