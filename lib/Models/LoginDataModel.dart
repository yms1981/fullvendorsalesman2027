import 'dart:convert';

import '../db/shared_pref.dart';
import 'User.dart';
import 'AppAccess.dart';
import 'Company.dart';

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
    return LoginDataModel(
      user: json['user'] != null
          ? User.fromJson(json['user'] as Map<String, dynamic>)
          : null,
      appAccess: json['app_access'] != null
          ? AppAccess.fromJson(json['app_access'] as Map<String, dynamic>)
          : null,
      companies: json['companies'] != null
          ? (json['companies'] as List)
              .map((e) => Company.fromJson(e as Map<String, dynamic>))
              .toList()
          : null,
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
    String jsonEncoded = jsonEncode(toJson());
    fullvendorsalesmanSharedPref.instance.userInfo = jsonEncoded;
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
