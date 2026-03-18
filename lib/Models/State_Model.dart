class State_Model {
  final int? id;
  final String? name;
  final int? countryId;
  final DateTime? createdOn;
  final DateTime? updatedAt;
  final DateTime? deletedAt;

  State_Model({
    this.id,
    this.name,
    this.countryId,
    this.createdOn,
    this.updatedAt,
    this.deletedAt,
  });

  factory State_Model.fromJson(Map<String, dynamic> json) {
    return State_Model(
      id: _parseInt(json['id']),
      name: _parseString(json['name']),
      countryId: _parseInt(json['country_id']),
      createdOn: _parseDateTime(json['created_on']),
      updatedAt: _parseDateTime(json['updated_at']),
      deletedAt: _parseDateTime(json['deleted_at']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'country_id': countryId,
      'created_on': createdOn?.toIso8601String(),
      'updated_at': updatedAt?.toIso8601String(),
      'deleted_at': deletedAt?.toIso8601String(),
    };
  }

  State_Model copyWith({
    int? id,
    String? name,
    int? countryId,
    DateTime? createdOn,
    DateTime? updatedAt,
    DateTime? deletedAt,
  }) {
    return State_Model(
      id: id ?? this.id,
      name: name ?? this.name,
      countryId: countryId ?? this.countryId,
      createdOn: createdOn ?? this.createdOn,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  // Helpers para parsing seguro
  static String? _parseString(dynamic value) {
    if (value == null) return null;
    if (value is String) return value.isEmpty ? null : value;
    return value.toString();
  }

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
    if (value is String) {
      try {
        return DateTime.parse(value);
      } catch (e) {
        return null;
      }
    }
    return null;
  }

  @override
  String toString() {
    return 'State_Model(id: $id, name: $name, countryId: $countryId, createdOn: $createdOn, updatedAt: $updatedAt, deletedAt: $deletedAt)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is State_Model &&
        other.id == id &&
        other.name == name &&
        other.countryId == countryId &&
        other.createdOn == createdOn &&
        other.updatedAt == updatedAt &&
        other.deletedAt == deletedAt;
  }

  @override
  int get hashCode {
    return id.hashCode ^
        name.hashCode ^
        countryId.hashCode ^
        createdOn.hashCode ^
        updatedAt.hashCode ^
        deletedAt.hashCode;
  }
}
