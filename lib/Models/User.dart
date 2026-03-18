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
      id: json['id'] as int?,
      name: json['name'] as String?,
      email: json['email'] as String?,
      emailVerifiedAt: json['email_verified_at'] != null
          ? DateTime.parse(json['email_verified_at'] as String)
          : null,
      languageId: json['language_id'] as int?,
      password: json['password'] as String?,
      image: json['image'] as String?,
      phone: json['phone'] as String?,
      cellphone: json['cellphone'] as String?,
      fax: json['fax'] as String?,
      twoFactorRecoveryCodes: json['two_factor_recovery_codes'] as String?,
      twoFactorConfirmedAt: json['two_factor_confirmed_at'] != null
          ? DateTime.parse(json['two_factor_confirmed_at'] as String)
          : null,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'] as String)
          : null,
      deletedAt: json['deleted_at'] != null
          ? DateTime.parse(json['deleted_at'] as String)
          : null,
      token: json['token'] as String?,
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
