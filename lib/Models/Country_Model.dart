class Country_Model {
  final int? id;
  final String? sortname;
  final String? name;
  final String? phonecode;
  final String? phonemask;
  final String? timeZone;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? deletedAt;

  Country_Model({
    this.id,
    this.sortname,
    this.name,
    this.phonecode,
    this.phonemask,
    this.timeZone,
    this.createdAt,
    this.updatedAt,
    this.deletedAt,
  });

  factory Country_Model.fromJson(Map<String, dynamic> json) {
    return Country_Model(
      id: _parseInt(json['id']),
      sortname: _parseString(json['sortname']),
      name: _parseString(json['name']),
      phonecode: _parseString(json['phonecode']),
      phonemask: _parseString(json['phonemask']),
      timeZone: _parseString(json['time_zone']),
      createdAt: _parseDateTime(json['created_at']),
      updatedAt: _parseDateTime(json['updated_at']),
      deletedAt: _parseDateTime(json['deleted_at']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'sortname': sortname,
      'name': name,
      'phonecode': phonecode,
      'phonemask': phonemask,
      'time_zone': timeZone,
      'created_at': createdAt?.toIso8601String(),
      'updated_at': updatedAt?.toIso8601String(),
      'deleted_at': deletedAt?.toIso8601String(),
    };
  }

  Country_Model copyWith({
    int? id,
    String? sortname,
    String? name,
    String? phonecode,
    String? phonemask,
    String? timeZone,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
  }) {
    return Country_Model(
      id: id ?? this.id,
      sortname: sortname ?? this.sortname,
      name: name ?? this.name,
      phonecode: phonecode ?? this.phonecode,
      phonemask: phonemask ?? this.phonemask,
      timeZone: timeZone ?? this.timeZone,
      createdAt: createdAt ?? this.createdAt,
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
    return 'Country_Model(id: $id, sortname: $sortname, name: $name, phonecode: $phonecode, phonemask: $phonemask, timeZone: $timeZone, createdAt: $createdAt, updatedAt: $updatedAt, deletedAt: $deletedAt)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Country_Model &&
        other.id == id &&
        other.sortname == sortname &&
        other.name == name &&
        other.phonecode == phonecode &&
        other.phonemask == phonemask &&
        other.timeZone == timeZone &&
        other.createdAt == createdAt &&
        other.updatedAt == updatedAt &&
        other.deletedAt == deletedAt;
  }

  @override
  int get hashCode {
    return id.hashCode ^
        sortname.hashCode ^
        name.hashCode ^
        phonecode.hashCode ^
        phonemask.hashCode ^
        timeZone.hashCode ^
        createdAt.hashCode ^
        updatedAt.hashCode ^
        deletedAt.hashCode;
  }
}
