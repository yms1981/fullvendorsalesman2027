class Company {
  final int? companyId;
  final String? name;
  final Roles? roles;

  Company({
    this.companyId,
    this.name,
    this.roles,
  });

  factory Company.fromJson(Map<String, dynamic> json) {
    return Company(
      companyId: json['company_id'] as int?,
      name: json['name'] as String?,
      roles: json['roles'] != null
          ? Roles.fromJson(json['roles'] as Map<String, dynamic>)
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'company_id': companyId,
      'name': name,
      'roles': roles?.toJson(),
    };
  }

  Company copyWith({
    int? companyId,
    String? name,
    Roles? roles,
  }) {
    return Company(
      companyId: companyId ?? this.companyId,
      name: name ?? this.name,
      roles: roles ?? this.roles,
    );
  }

  @override
  String toString() {
    return 'Company{companyId: $companyId, name: $name, roles: $roles}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Company &&
        other.companyId == companyId &&
        other.name == name &&
        other.roles == roles;
  }

  @override
  int get hashCode {
    return Object.hash(companyId, name, roles);
  }
}

class Roles {
  final String? type;
  final List<String>? abilities;

  Roles({
    this.type,
    this.abilities,
  });

  factory Roles.fromJson(Map<String, dynamic> json) {
    return Roles(
      type: json['type'] as String?,
      abilities: json['abilities'] != null
          ? List<String>.from(json['abilities'] as List)
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'type': type,
      'abilities': abilities,
    };
  }

  Roles copyWith({
    String? type,
    List<String>? abilities,
  }) {
    return Roles(
      type: type ?? this.type,
      abilities: abilities ?? this.abilities,
    );
  }

  @override
  String toString() {
    return 'Roles{type: $type, abilities: $abilities}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Roles && other.type == type && other.abilities == abilities;
  }

  @override
  int get hashCode {
    return Object.hash(type, abilities);
  }
}
