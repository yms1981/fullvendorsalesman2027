import 'json_parsers.dart';

class User {
  final int? id;
  final String? name;
  final String? email;
  final DateTime? emailVerifiedAt;
  final int? languageId;
  final String? password;
  final String? image;
  final String? phone;
  final String? cellphone;
  final String? fax;
  final String? twoFactorRecoveryCodes;
  final DateTime? twoFactorConfirmedAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? deletedAt;
  final String? token;

  User({
    this.id,
    this.name,
    this.email,
    this.emailVerifiedAt,
    this.languageId,
    this.password,
    this.image,
    this.phone,
    this.cellphone,
    this.fax,
    this.twoFactorRecoveryCodes,
    this.twoFactorConfirmedAt,
    this.createdAt,
    this.updatedAt,
    this.deletedAt,
    this.token,
  });

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: JsonParsers.asInt(json['id']),
      name: JsonParsers.asString(json['name']),
      email: JsonParsers.asString(json['email']),
      emailVerifiedAt: JsonParsers.asDateTime(json['email_verified_at']),
      languageId: JsonParsers.asInt(json['language_id']),
      password: JsonParsers.asString(json['password']),
      image: JsonParsers.resolveUserAvatarUrl(json),
      phone: JsonParsers.asString(json['phone']),
      cellphone: JsonParsers.asString(json['cellphone']),
      fax: JsonParsers.asString(json['fax']),
      twoFactorRecoveryCodes:
          JsonParsers.asString(json['two_factor_recovery_codes']),
      twoFactorConfirmedAt:
          JsonParsers.asDateTime(json['two_factor_confirmed_at']),
      createdAt: JsonParsers.asDateTime(json['created_at']),
      updatedAt: JsonParsers.asDateTime(json['updated_at']),
      deletedAt: JsonParsers.asDateTime(json['deleted_at']),
      token: JsonParsers.asString(json['token']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'email': email,
      'email_verified_at': emailVerifiedAt?.toIso8601String(),
      'language_id': languageId,
      'password': password,
      'image': image,
      'phone': phone,
      'cellphone': cellphone,
      'fax': fax,
      'two_factor_recovery_codes': twoFactorRecoveryCodes,
      'two_factor_confirmed_at': twoFactorConfirmedAt?.toIso8601String(),
      'created_at': createdAt?.toIso8601String(),
      'updated_at': updatedAt?.toIso8601String(),
      'deleted_at': deletedAt?.toIso8601String(),
      'token': token,
    };
  }

  User copyWith({
    int? id,
    String? name,
    String? email,
    DateTime? emailVerifiedAt,
    int? languageId,
    String? password,
    String? image,
    String? phone,
    String? cellphone,
    String? fax,
    String? twoFactorRecoveryCodes,
    DateTime? twoFactorConfirmedAt,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
    String? token,
  }) {
    return User(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      emailVerifiedAt: emailVerifiedAt ?? this.emailVerifiedAt,
      languageId: languageId ?? this.languageId,
      password: password ?? this.password,
      image: image ?? this.image,
      phone: phone ?? this.phone,
      cellphone: cellphone ?? this.cellphone,
      fax: fax ?? this.fax,
      twoFactorRecoveryCodes:
          twoFactorRecoveryCodes ?? this.twoFactorRecoveryCodes,
      twoFactorConfirmedAt: twoFactorConfirmedAt ?? this.twoFactorConfirmedAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      token: token ?? this.token,
    );
  }

  @override
  String toString() {
    return 'User{id: $id, name: $name, email: $email, emailVerifiedAt: $emailVerifiedAt, languageId: $languageId, password: ${password != null ? '[HIDDEN]' : null}, image: $image, phone: $phone, cellphone: $cellphone, fax: $fax, twoFactorRecoveryCodes: ${twoFactorRecoveryCodes != null ? '[HIDDEN]' : null}, twoFactorConfirmedAt: $twoFactorConfirmedAt, createdAt: $createdAt, updatedAt: $updatedAt, deletedAt: $deletedAt, token: $token}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is User &&
        other.id == id &&
        other.name == name &&
        other.email == email &&
        other.emailVerifiedAt == emailVerifiedAt &&
        other.languageId == languageId &&
        other.password == password &&
        other.image == image &&
        other.phone == phone &&
        other.cellphone == cellphone &&
        other.fax == fax &&
        other.twoFactorRecoveryCodes == twoFactorRecoveryCodes &&
        other.twoFactorConfirmedAt == twoFactorConfirmedAt &&
        other.createdAt == createdAt &&
        other.updatedAt == updatedAt &&
        other.deletedAt == deletedAt &&
        other.token == token;
  }

  @override
  int get hashCode {
    return Object.hash(
      id,
      name,
      email,
      emailVerifiedAt,
      languageId,
      password,
      image,
      phone,
      cellphone,
      fax,
      twoFactorRecoveryCodes,
      twoFactorConfirmedAt,
      createdAt,
      updatedAt,
      deletedAt,
      token,
    );
  }

  bool get isEmailVerified => emailVerifiedAt != null;
  bool get isTwoFactorEnabled => twoFactorConfirmedAt != null;
  bool get isDeleted => deletedAt != null;
  String get displayName =>
      name?.isNotEmpty == true ? name! : email ?? 'Usuario';
  bool get isActive => !isDeleted && email != null;
}
