import 'dart:convert';

import '../db/shared_pref.dart';
import 'User.dart';
import 'AppAccess.dart';
import 'Company.dart';
import 'json_parsers.dart';

class LoginDataModel {
  final User? user;
  final AppAccess? appAccess;
  final List<Company>? companies;

  LoginDataModel({
    this.user,
    this.appAccess,
    this.companies,
  });

  // Constructor desde JSON
  factory LoginDataModel.fromJson(Map<String, dynamic> json) {
    User? user;
    final userMap = JsonParsers.asMap(json['user']);
    if (userMap != null) {
      user = User.fromJson(userMap);
    }

    // Algunas APIs envían el token en la raíz en lugar de dentro de user
    final rootToken = JsonParsers.asString(json['token']);
    if (user != null &&
        (user.token == null || user.token!.isEmpty) &&
        rootToken != null &&
        rootToken.isNotEmpty) {
      user = user.copyWith(token: rootToken);
    }

    final appAccessMap = JsonParsers.asMap(json['app_access']);
    final appAccess =
        appAccessMap != null ? AppAccess.fromJson(appAccessMap) : null;

    final companiesJson = json['companies'] ?? json['company'];

    List<Company>? companies;
    if (companiesJson is List) {
      companies = companiesJson
          .map((e) => Company.fromJson(JsonParsers.asMap(e) ?? {}))
          .toList();
    } else {
      final single = JsonParsers.asMap(companiesJson);
      if (single != null) {
        companies = [Company.fromJson(single)];
      }
    }

    // Login salesman: compañías vienen en app_access.salesman.companies
    if (companies == null || companies.isEmpty) {
      companies = appAccess?.salesman?.companies ??
          appAccess?.company?.companies ??
          appAccess?.warehouse?.companies ??
          appAccess?.marketplace?.companies;
    }

    // Logo de compañía también puede venir en la raíz del login
    // (NO usar avatar_url de raíz: puede confundirse con el del usuario)
    final rootLogo = JsonParsers.firstImageUrl(json, const [
      'company_logo',
      'logo',
      'logo_url',
      'company_image',
    ]);
    if (rootLogo != null &&
        rootLogo.isNotEmpty &&
        companies != null &&
        companies.isNotEmpty) {
      final first = companies.first;
      if ((first.logo ?? '').trim().isEmpty) {
        companies = [
          first.copyWith(logo: rootLogo),
          ...companies.skip(1),
        ];
      }
    }

    // Asegurar logos desde salesman si alguna compañía quedó sin logo
    final salesmanCos = appAccess?.salesman?.companies;
    if (companies != null &&
        salesmanCos != null &&
        salesmanCos.isNotEmpty) {
      companies = companies!.map((c) {
        if ((c.logo ?? '').trim().isNotEmpty) return c;
        for (final s in salesmanCos) {
          final logo = (s.logo ?? '').trim();
          if (logo.isEmpty) continue;
          if ((c.companyId ?? 0) > 0 &&
              (c.companyId ?? 0) == (s.companyId ?? 0)) {
            return c.copyWith(logo: logo);
          }
        }
        final fallback = (salesmanCos.first.logo ?? '').trim();
        return fallback.isNotEmpty ? c.copyWith(logo: fallback) : c;
      }).toList();
    }

    return LoginDataModel(
      user: user,
      appAccess: appAccess,
      companies: companies,
    );
  }

  // Convertir a JSON
  Map<String, dynamic> toJson() {
    return {
      'user': user?.toJson(),
      'app_access': appAccess?.toJson(),
      'companies': companies?.map((e) => e.toJson()).toList(),
    };
  }

  Future<void> save() async {
    final map = toJson();
    // Do not keep auth token in plaintext SharedPreferences (userInfo).
    final userMap = map['user'];
    if (userMap is Map) {
      userMap.remove('token');
      userMap.remove('password');
    }
    fullvendorsalesmanSharedPref.instance.userInfo = jsonEncode(map);
  }

  // Método para crear una copia con algunos campos modificados
  LoginDataModel copyWith({
    User? user,
    AppAccess? appAccess,
    List<Company>? companies,
  }) {
    return LoginDataModel(
      user: user ?? this.user,
      appAccess: appAccess ?? this.appAccess,
      companies: companies ?? this.companies,
    );
  }

  // Método toString para debugging
  @override
  String toString() {
    return 'LoginDataModel{user: $user, appAccess: $appAccess, companies: $companies}';
  }

  // Método para comparar objetos
  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LoginDataModel &&
        other.user == user &&
        other.appAccess == appAccess &&
        other.companies == companies;
  }

  @override
  int get hashCode {
    return Object.hash(user, appAccess, companies);
  }

  // Métodos de utilidad
  bool get isEmailVerified => user?.isEmailVerified ?? false;
  bool get isTwoFactorEnabled => user?.isTwoFactorEnabled ?? false;
  bool get isDeleted => user?.isDeleted ?? false;

  // Método para obtener el nombre completo o email como fallback
  String get displayName => user?.displayName ?? 'Usuario';

  // Método para verificar si el usuario está activo
  bool get isActive => user?.isActive ?? false;

  // Método para verificar si tiene acceso a warehouse
  bool get hasWarehouseAccess => appAccess?.warehouse?.access ?? false;

  // Método para verificar si tiene acceso a admin
  bool get hasAdminAccess => appAccess?.admin?.access ?? false;

  // Método para verificar si tiene acceso a company
  bool get hasCompanyAccess => appAccess?.company?.access ?? false;

  // Método para verificar si tiene acceso a marketplace
  bool get hasMarketplaceAccess => appAccess?.marketplace?.access ?? false;

  // Método para verificar si tiene acceso a salesman
  bool get hasSalesmanAccess => appAccess?.salesman?.access ?? false;

  // Método estático para cargar LoginDataModel desde SharedPreferences
  static Future<LoginDataModel?> loadFromStorage() async {
    try {
      final userInfoJson = fullvendorsalesmanSharedPref.instance.userInfo;
      if (userInfoJson.isNotEmpty) {
        final Map<String, dynamic> userInfoMap = jsonDecode(userInfoJson);
        return LoginDataModel.fromJson(userInfoMap);
      }
      return null;
    } catch (e) {
      print('Error loading LoginDataModel from storage: $e');
      return null;
    }
  }
}
