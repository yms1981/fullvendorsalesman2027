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

  /// Constructor factory para crear una instancia desde JSON
  factory TermsOfSale.fromJson(Map<String, dynamic> json) {
    return TermsOfSale(
      termId: json['term_id'] as int?,
      languageId: json['language_id'] as int?,
      companyId: json['company_id'] as int?,
      userId: json['user_id'] as int?,
      name: json['name'] as String?,
      termStatus: json['term_status']?.toString(),
      defaultTerm: json['default']?.toString(),
      deletedAt: json['deleted_at'] != null
          ? DateTime.tryParse(json['deleted_at'] as String)
          : null,
    );
  }

  /// Convierte la instancia a JSON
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
}

