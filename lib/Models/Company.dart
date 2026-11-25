import 'json_parsers.dart';

class Company {
  final int? companyId;
  final String? name;
  final String? logo;
  final Roles? roles;

  Company({
    this.companyId,
    this.name,
    this.logo,
    this.roles,
  });

  factory Company.fromJson(Map<String, dynamic> json) {
    return Company(
      companyId: JsonParsers.asInt(json['company_id'] ?? json['id']),
      name: JsonParsers.asString(json['name'] ?? json['company_name']),
      logo: JsonParsers.resolveCompanyAvatarUrl(json),
      roles: _parseRoles(json['roles']),
    );
  }

  static Roles? _parseRoles(dynamic rolesJson) {
    if (rolesJson == null) return null;

    // Formato esperado: { "type": "...", "abilities": [...] }
    final asMap = JsonParsers.asMap(rolesJson);
    if (asMap != null) {
      return Roles.fromJson(asMap);
    }

    // Formato alternativo: ["manager", "manage_users", ...]
    if (rolesJson is List) {
      final abilities = rolesJson.map((e) => e.toString()).toList();
      return Roles(
        type: abilities.isNotEmpty ? abilities.first : null,
        abilities: abilities,
      );
    }

    if (rolesJson is String && rolesJson.isNotEmpty) {
      return Roles(type: rolesJson, abilities: [rolesJson]);
    }

    return null;
  }

  Map<String, dynamic> toJson() {
    return {
      'company_id': companyId,
      'name': name,
      'logo': logo,
      // Persistir también como avatar_url (así viene del login API)
      'avatar_url': logo,
      'roles': roles?.toJson(),
    };
  }

  Company copyWith({
    int? companyId,
    String? name,
    String? logo,
    Roles? roles,
  }) {
    return Company(
      companyId: companyId ?? this.companyId,
      name: name ?? this.name,
      logo: logo ?? this.logo,
      roles: roles ?? this.roles,
    );
  }

  @override
  String toString() {
    return 'Company{companyId: $companyId, name: $name, logo: $logo, roles: $roles}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Company &&
        other.companyId == companyId &&
        other.name == name &&
        other.logo == logo &&
        other.roles == roles;
  }

  @override
  int get hashCode {
    return Object.hash(companyId, name, logo, roles);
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
    List<String>? abilities;
    if (json['abilities'] != null && json['abilities'] is List) {
      abilities =
          (json['abilities'] as List).map((e) => e.toString()).toList();
    }
    return Roles(
      type: JsonParsers.asString(json['type']),
      abilities: abilities,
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
