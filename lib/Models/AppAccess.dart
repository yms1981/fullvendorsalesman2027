import 'Company.dart';
import 'json_parsers.dart';

class AppAccess {
  final AdminAccess? admin;
  final CompanyAccess? company;
  final MarketplaceAccess? marketplace;
  final WarehouseAccess? warehouse;
  final SalesmanAccess? salesman;

  AppAccess({
    this.admin,
    this.company,
    this.marketplace,
    this.warehouse,
    this.salesman,
  });

  factory AppAccess.fromJson(Map<String, dynamic> json) {
    return AppAccess(
      admin: _parseModuleAccess(json['admin'], AdminAccess.fromJson),
      company: _parseModuleAccess(json['company'], CompanyAccess.fromJson),
      marketplace:
          _parseModuleAccess(json['marketplace'], MarketplaceAccess.fromJson),
      warehouse: _parseModuleAccess(
          json['wharehouse'] ?? json['warehouse'], WarehouseAccess.fromJson),
      salesman: _parseModuleAccess(json['salesman'], SalesmanAccess.fromJson),
    );
  }

  static T? _parseModuleAccess<T>(
    dynamic value,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    if (value == null) return null;
    final asMap = JsonParsers.asMap(value);
    if (asMap != null) return fromJson(asMap);

    // Formato corto: "salesman": true / 1
    final asBool = JsonParsers.asBool(value);
    if (asBool != null) {
      return fromJson({'access': asBool});
    }
    return null;
  }

  Map<String, dynamic> toJson() {
    return {
      'admin': admin?.toJson(),
      'company': company?.toJson(),
      'marketplace': marketplace?.toJson(),
      'wharehouse': warehouse?.toJson(),
      'salesman': salesman?.toJson(),
    };
  }

  AppAccess copyWith({
    AdminAccess? admin,
    CompanyAccess? company,
    MarketplaceAccess? marketplace,
    WarehouseAccess? warehouse,
    SalesmanAccess? salesman,
  }) {
    return AppAccess(
      admin: admin ?? this.admin,
      company: company ?? this.company,
      marketplace: marketplace ?? this.marketplace,
      warehouse: warehouse ?? this.warehouse,
      salesman: salesman ?? this.salesman,
    );
  }

  @override
  String toString() {
    return 'AppAccess{admin: $admin, company: $company, marketplace: $marketplace, warehouse: $warehouse, salesman: $salesman}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AppAccess &&
        other.admin == admin &&
        other.company == company &&
        other.marketplace == marketplace &&
        other.warehouse == warehouse &&
        other.salesman == salesman;
  }

  @override
  int get hashCode {
    return Object.hash(admin, company, marketplace, warehouse, salesman);
  }
}

class AdminAccess {
  final bool? access;

  AdminAccess({this.access});

  factory AdminAccess.fromJson(Map<String, dynamic> json) {
    return AdminAccess(
      access: JsonParsers.asBool(json['access']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'access': access,
    };
  }

  AdminAccess copyWith({bool? access}) {
    return AdminAccess(access: access ?? this.access);
  }

  @override
  String toString() => 'AdminAccess{access: $access}';

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AdminAccess && other.access == access;
  }

  @override
  int get hashCode => access.hashCode;
}

class CompanyAccess {
  final bool? access;
  final List<Company>? companies;

  CompanyAccess({this.access, this.companies});

  factory CompanyAccess.fromJson(Map<String, dynamic> json) {
    return CompanyAccess(
      access: JsonParsers.asBool(json['access']),
      companies: json['companies'] != null
          ? (json['companies'] as List)
              .map((e) => Company.fromJson(JsonParsers.asMap(e) ?? {}))
              .toList()
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'access': access,
      'companies': companies?.map((e) => e.toJson()).toList(),
    };
  }

  CompanyAccess copyWith({bool? access, List<Company>? companies}) {
    return CompanyAccess(
      access: access ?? this.access,
      companies: companies ?? this.companies,
    );
  }

  @override
  String toString() => 'CompanyAccess{access: $access, companies: $companies}';

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CompanyAccess &&
        other.access == access &&
        other.companies == companies;
  }

  @override
  int get hashCode => Object.hash(access, companies);
}

class MarketplaceAccess {
  final bool? access;
  final List<Company>? companies;

  MarketplaceAccess({this.access, this.companies});

  factory MarketplaceAccess.fromJson(Map<String, dynamic> json) {
    return MarketplaceAccess(
      access: JsonParsers.asBool(json['access']),
      companies: json['companies'] != null
          ? (json['companies'] as List)
              .map((e) => Company.fromJson(JsonParsers.asMap(e) ?? {}))
              .toList()
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'access': access,
      'companies': companies?.map((e) => e.toJson()).toList(),
    };
  }

  MarketplaceAccess copyWith({bool? access, List<Company>? companies}) {
    return MarketplaceAccess(
      access: access ?? this.access,
      companies: companies ?? this.companies,
    );
  }

  @override
  String toString() =>
      'MarketplaceAccess{access: $access, companies: $companies}';

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is MarketplaceAccess &&
        other.access == access &&
        other.companies == companies;
  }

  @override
  int get hashCode => Object.hash(access, companies);
}

class WarehouseAccess {
  final bool? access;
  final List<Company>? companies;

  WarehouseAccess({this.access, this.companies});

  factory WarehouseAccess.fromJson(Map<String, dynamic> json) {
    return WarehouseAccess(
      access: JsonParsers.asBool(json['access']),
      companies: json['companies'] != null
          ? (json['companies'] as List)
              .map((e) => Company.fromJson(JsonParsers.asMap(e) ?? {}))
              .toList()
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'access': access,
      'companies': companies?.map((e) => e.toJson()).toList(),
    };
  }

  WarehouseAccess copyWith({bool? access, List<Company>? companies}) {
    return WarehouseAccess(
      access: access ?? this.access,
      companies: companies ?? this.companies,
    );
  }

  @override
  String toString() =>
      'WarehouseAccess{access: $access, companies: $companies}';

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is WarehouseAccess &&
        other.access == access &&
        other.companies == companies;
  }

  @override
  int get hashCode => Object.hash(access, companies);
}

class SalesmanAccess {
  final bool? access;
  final List<Company>? companies;

  SalesmanAccess({this.access, this.companies});

  factory SalesmanAccess.fromJson(Map<String, dynamic> json) {
    List<Company>? companies;
    final raw = json['companies'];
    if (raw is List) {
      companies = raw
          .map((e) => Company.fromJson(JsonParsers.asMap(e) ?? {}))
          .toList();
    }
    return SalesmanAccess(
      access: JsonParsers.asBool(json['access']),
      companies: companies,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'access': access,
      'companies': companies?.map((e) => e.toJson()).toList(),
    };
  }

  SalesmanAccess copyWith({bool? access, List<Company>? companies}) {
    return SalesmanAccess(
      access: access ?? this.access,
      companies: companies ?? this.companies,
    );
  }

  @override
  String toString() => 'SalesmanAccess{access: $access, companies: $companies}';

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SalesmanAccess &&
        other.access == access &&
        other.companies == companies;
  }

  @override
  int get hashCode => Object.hash(access, companies);
}
