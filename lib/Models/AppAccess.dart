import 'Company.dart';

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
      admin: json['admin'] != null
          ? AdminAccess.fromJson(json['admin'] as Map<String, dynamic>)
          : null,
      company: json['company'] != null
          ? CompanyAccess.fromJson(json['company'] as Map<String, dynamic>)
          : null,
      marketplace: json['marketplace'] != null
          ? MarketplaceAccess.fromJson(
              json['marketplace'] as Map<String, dynamic>)
          : null,
      warehouse: json['wharehouse'] != null
          ? WarehouseAccess.fromJson(json['wharehouse'] as Map<String, dynamic>)
          : null,
      salesman: json['salesman'] != null
          ? SalesmanAccess.fromJson(json['salesman'] as Map<String, dynamic>)
          : null,
    );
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
      access: json['access'] as bool?,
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
      access: json['access'] as bool?,
      companies: json['companies'] != null
          ? (json['companies'] as List)
              .map((e) => Company.fromJson(e as Map<String, dynamic>))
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
      access: json['access'] as bool?,
      companies: json['companies'] != null
          ? (json['companies'] as List)
              .map((e) => Company.fromJson(e as Map<String, dynamic>))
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
      access: json['access'] as bool?,
      companies: json['companies'] != null
          ? (json['companies'] as List)
              .map((e) => Company.fromJson(e as Map<String, dynamic>))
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
    return SalesmanAccess(
      access: json['access'] as bool?,
      companies: json['companies'] != null
          ? (json['companies'] as List)
              .map((e) => Company.fromJson(e as Map<String, dynamic>))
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
