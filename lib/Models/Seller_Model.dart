class Seller_Model {
  final int? id;
  final int? userId;
  final int? companyId;
  final String? phoneNumber;
  final String? cellNumber;
  final String? fax;
  final DateTime? created;
  final DateTime? updatedAt;
  final int? status;
  final int? allCustomers;
  final int? proforma;
  final int? emailOnSalesmanOrder;
  final DateTime? deletedAt;
  final bool? isDefault;
  // Campos del usuario anidado
  final String? userName;
  final String? userEmail;
  final String? userPhone;
  final String? userCellphone;

  Seller_Model({
    this.id,
    this.userId,
    this.companyId,
    this.phoneNumber,
    this.cellNumber,
    this.fax,
    this.created,
    this.updatedAt,
    this.status,
    this.allCustomers,
    this.proforma,
    this.emailOnSalesmanOrder,
    this.deletedAt,
    this.isDefault,
    this.userName,
    this.userEmail,
    this.userPhone,
    this.userCellphone,
  });

  factory Seller_Model.fromJson(Map<String, dynamic> json) {
    // Extraer datos del usuario anidado si existe (API sellers a menudo trae user: {...})
    Map<String, dynamic>? userData;
    final rawUser = json['user'];
    if (rawUser is Map) {
      userData = Map<String, dynamic>.from(rawUser);
    }

    return Seller_Model(
      id: _parseInt(json['id']),
      // user_id plano o anidado en user.id
      userId: _parseInt(json['user_id']) ?? _parseInt(userData?['id']),
      companyId: _parseInt(json['company_id']),
      phoneNumber: _parseString(json['phone_number']),
      cellNumber: _parseString(json['cell_number']),
      fax: _parseString(json['fax']),
      created: _parseDateTime(json['created']),
      updatedAt: _parseDateTime(json['updated_at']),
      status: _parseInt(json['status']),
      allCustomers: _parseInt(json['all_customers']),
      proforma: _parseInt(json['proforma']),
      emailOnSalesmanOrder: _parseInt(json['email_on_salesman_order']),
      deletedAt: _parseDateTime(json['deleted_at']),
      isDefault: json['isDefault'] == true ||
          json['isDefault'] == 1 ||
          json['is_default'] == true ||
          json['is_default'] == 1,
      userName: _parseString(json['user_name']) ??
          (userData != null ? _parseString(userData['name']) : null),
      userEmail: _parseString(json['user_email']) ??
          (userData != null ? _parseString(userData['email']) : null),
      userPhone: _parseString(json['user_phone']) ??
          (userData != null ? _parseString(userData['phone']) : null),
      userCellphone: _parseString(json['user_cellphone']) ??
          (userData != null ? _parseString(userData['cellphone']) : null),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'company_id': companyId,
      'phone_number': phoneNumber,
      'cell_number': cellNumber,
      'fax': fax,
      'created': created?.toIso8601String(),
      'updated_at': updatedAt?.toIso8601String(),
      'status': status,
      'all_customers': allCustomers,
      'proforma': proforma,
      'email_on_salesman_order': emailOnSalesmanOrder,
      'deleted_at': deletedAt?.toIso8601String(),
      'is_default': isDefault == true ? 1 : 0,
      'user_name': userName,
      'user_email': userEmail,
      'user_phone': userPhone,
      'user_cellphone': userCellphone,
    };
  }

  Seller_Model copyWith({
    int? id,
    int? userId,
    int? companyId,
    String? phoneNumber,
    String? cellNumber,
    String? fax,
    DateTime? created,
    DateTime? updatedAt,
    int? status,
    int? allCustomers,
    int? proforma,
    int? emailOnSalesmanOrder,
    DateTime? deletedAt,
    bool? isDefault,
    String? userName,
    String? userEmail,
    String? userPhone,
    String? userCellphone,
  }) {
    return Seller_Model(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      companyId: companyId ?? this.companyId,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      cellNumber: cellNumber ?? this.cellNumber,
      fax: fax ?? this.fax,
      created: created ?? this.created,
      updatedAt: updatedAt ?? this.updatedAt,
      status: status ?? this.status,
      allCustomers: allCustomers ?? this.allCustomers,
      proforma: proforma ?? this.proforma,
      emailOnSalesmanOrder: emailOnSalesmanOrder ?? this.emailOnSalesmanOrder,
      deletedAt: deletedAt ?? this.deletedAt,
      isDefault: isDefault ?? this.isDefault,
      userName: userName ?? this.userName,
      userEmail: userEmail ?? this.userEmail,
      userPhone: userPhone ?? this.userPhone,
      userCellphone: userCellphone ?? this.userCellphone,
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
    return 'Seller_Model(id: $id, userId: $userId, companyId: $companyId, phoneNumber: $phoneNumber, cellNumber: $cellNumber, fax: $fax, created: $created, updatedAt: $updatedAt, status: $status, allCustomers: $allCustomers, proforma: $proforma, emailOnSalesmanOrder: $emailOnSalesmanOrder, deletedAt: $deletedAt, isDefault: $isDefault, userName: $userName, userEmail: $userEmail)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Seller_Model &&
        other.id == id &&
        other.userId == userId &&
        other.companyId == companyId &&
        other.phoneNumber == phoneNumber &&
        other.cellNumber == cellNumber &&
        other.fax == fax &&
        other.created == created &&
        other.updatedAt == updatedAt &&
        other.status == status &&
        other.allCustomers == allCustomers &&
        other.proforma == proforma &&
        other.emailOnSalesmanOrder == emailOnSalesmanOrder &&
        other.deletedAt == deletedAt &&
        other.isDefault == isDefault &&
        other.userName == userName &&
        other.userEmail == userEmail;
  }

  @override
  int get hashCode {
    return id.hashCode ^
        userId.hashCode ^
        companyId.hashCode ^
        phoneNumber.hashCode ^
        cellNumber.hashCode ^
        fax.hashCode ^
        created.hashCode ^
        updatedAt.hashCode ^
        status.hashCode ^
        allCustomers.hashCode ^
        proforma.hashCode ^
        emailOnSalesmanOrder.hashCode ^
        deletedAt.hashCode ^
        isDefault.hashCode ^
        userName.hashCode ^
        userEmail.hashCode;
  }
}
