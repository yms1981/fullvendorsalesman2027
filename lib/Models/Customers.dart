class Customers {
  final int? customerId;
  final int? languageId;
  final int? companyId;
  final String? userId;
  final String? name;
  final String? businessName;
  final String? taxId;
  final int? termId;
  final int? groupId;
  final String? email;
  final String? phone;
  final String? cellPhone;
  final String? notes;
  final String? commercialAddress;
  final String? commercialDeliveryAddress;
  final String? commercialCountry;
  final String? commercialState;
  final String? commercialCity;
  final String? commercialZone;
  final String? commercialZipCode;
  final String? dispatchAddress;
  final String? dispatchDeliveryAddress;
  final String? dispatchCountry;
  final String? dispatchState;
  final String? dispatchCity;
  final String? dispatchZone;
  final String? dispatchZipCode;
  final String? dispatchShippingNotes;
  final int? catalogEmails;
  final DateTime? customerCreatedAt;
  final int? customerStatus;
  final String? custIdKor;
  final int? idKor;
  final int? assignCatalog;
  final int? discount;
  final DateTime? modifiedAt;
  final String? password;
  final int? balance;
  final int? sales;
  final DateTime? deletedAt;

  Customers({
    this.customerId,
    this.languageId,
    this.companyId,
    this.userId,
    this.name,
    this.businessName,
    this.taxId,
    this.termId,
    this.groupId,
    this.email,
    this.phone,
    this.cellPhone,
    this.notes,
    this.commercialAddress,
    this.commercialDeliveryAddress,
    this.commercialCountry,
    this.commercialState,
    this.commercialCity,
    this.commercialZone,
    this.commercialZipCode,
    this.dispatchAddress,
    this.dispatchDeliveryAddress,
    this.dispatchCountry,
    this.dispatchState,
    this.dispatchCity,
    this.dispatchZone,
    this.dispatchZipCode,
    this.dispatchShippingNotes,
    this.catalogEmails,
    this.customerCreatedAt,
    this.customerStatus,
    this.custIdKor,
    this.idKor,
    this.assignCatalog,
    this.discount,
    this.modifiedAt,
    this.password,
    this.balance,
    this.sales,
    this.deletedAt,
  });

  /// Constructor factory para crear una instancia desde JSON
  factory Customers.fromJson(Map<String, dynamic> json) {
    return Customers(
      customerId: _parseInt(json['customer_id']),
      languageId: _parseInt(json['language_id']),
      companyId: _parseInt(json['company_id']),
      userId: _parseString(json['user_id']),
      name: _parseString(json['name']),
      businessName: _parseString(json['business_name']),
      taxId: _parseString(json['tax_id']),
      termId: _parseInt(json['term_id']),
      groupId: _parseInt(json['group_id']),
      email: _parseString(json['email']),
      phone: _parseString(json['phone']),
      cellPhone: _parseString(json['cell_phone']),
      notes: _parseString(json['notes']),
      commercialAddress: _parseString(json['commercial_address']),
      commercialDeliveryAddress: _parseString(json['commercial_delivery_address']),
      commercialCountry: _parseString(json['commercial_country']),
      commercialState: _parseString(json['commercial_state']),
      commercialCity: _parseString(json['commercial_city']),
      commercialZone: _parseString(json['commercial_zone']),
      commercialZipCode: _parseString(json['commercial_zip_code']),
      dispatchAddress: _parseString(json['dispatch_address']),
      dispatchDeliveryAddress: _parseString(json['dispatch_delivery_address']),
      dispatchCountry: _parseString(json['dispatch_country']),
      dispatchState: _parseString(json['dispatch_state']),
      dispatchCity: _parseString(json['dispatch_city']),
      dispatchZone: _parseString(json['dispatch_zone']),
      dispatchZipCode: _parseString(json['dispatch_zip_code']),
      dispatchShippingNotes: _parseString(json['dispatch_shipping_notes']),
      catalogEmails: _parseInt(json['catalog_emails']),
      customerCreatedAt: _parseDateTime(json['customer_created_at']),
      customerStatus: _parseInt(json['customer_status']),
      custIdKor: _parseString(json['cust_id_kor']),
      idKor: _parseInt(json['id_kor']),
      assignCatalog: _parseInt(json['seller_assign_catalog']),
      discount: _parseInt(json['discount']),
      modifiedAt: _parseDateTime(json['modified_at']),
      password: _parseString(json['password']),
      balance: _parseInt(json['balance']),
      sales: _parseInt(json['sales']),
      deletedAt: _parseDateTime(json['deleted_at']),
    );
  }

  /// Helper method para parsear valores que pueden ser int, String o null
  static int? _parseInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is String) {
      final parsed = int.tryParse(value);
      return parsed;
    }
    if (value is double) return value.toInt();
    return null;
  }

  /// Helper method para parsear valores que pueden ser String o null
  static String? _parseString(dynamic value) {
    if (value == null) return null;
    if (value is String) return value;
    return value.toString();
  }

  /// Helper method para parsear valores DateTime desde String
  static DateTime? _parseDateTime(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is String && value.isNotEmpty) {
      try {
        return DateTime.parse(value);
      } catch (e) {
        return null;
      }
    }
    return null;
  }

  /// Convierte la instancia a JSON
  Map<String, dynamic> toJson() {
    return {
      'customer_id': customerId,
      'language_id': languageId,
      'company_id': companyId,
      'user_id': userId,
      'name': name,
      'business_name': businessName,
      'tax_id': taxId,
      'term_id': termId,
      'group_id': groupId,
      'email': email,
      'phone': phone,
      'cell_phone': cellPhone,
      'notes': notes,
      'commercial_address': commercialAddress,
      'commercial_delivery_address': commercialDeliveryAddress,
      'commercial_country': commercialCountry,
      'commercial_state': commercialState,
      'commercial_city': commercialCity,
      'commercial_zone': commercialZone,
      'commercial_zip_code': commercialZipCode,
      'dispatch_address': dispatchAddress,
      'dispatch_delivery_address': dispatchDeliveryAddress,
      'dispatch_country': dispatchCountry,
      'dispatch_state': dispatchState,
      'dispatch_city': dispatchCity,
      'dispatch_zone': dispatchZone,
      'dispatch_zip_code': dispatchZipCode,
      'dispatch_shipping_notes': dispatchShippingNotes,
      'catalog_emails': catalogEmails,
      'customer_created_at': customerCreatedAt?.toIso8601String(),
      'customer_status': customerStatus,
      'cust_id_kor': custIdKor,
      'id_kor': idKor,
      'seller_assign_catalog': assignCatalog,
      'discount': discount,
      'modified_at': modifiedAt?.toIso8601String(),
      'password': password,
      'balance': balance,
      'sales': sales,
      'deleted_at': deletedAt?.toIso8601String(),
    };
  }

  /// Crea una copia de la instancia con los campos especificados modificados
  Customers copyWith({
    int? customerId,
    int? languageId,
    int? companyId,
    String? userId,
    String? name,
    String? businessName,
    String? taxId,
    int? termId,
    int? groupId,
    String? email,
    String? phone,
    String? cellPhone,
    String? notes,
    String? commercialAddress,
    String? commercialDeliveryAddress,
    String? commercialCountry,
    String? commercialState,
    String? commercialCity,
    String? commercialZone,
    String? commercialZipCode,
    String? dispatchAddress,
    String? dispatchDeliveryAddress,
    String? dispatchCountry,
    String? dispatchState,
    String? dispatchCity,
    String? dispatchZone,
    String? dispatchZipCode,
    String? dispatchShippingNotes,
    int? catalogEmails,
    DateTime? customerCreatedAt,
    int? customerStatus,
    String? custIdKor,
    int? idKor,
    int? assignCatalog,
    int? discount,
    DateTime? modifiedAt,
    String? password,
    int? balance,
    int? sales,
    DateTime? deletedAt,
  }) {
    return Customers(
      customerId: customerId ?? this.customerId,
      languageId: languageId ?? this.languageId,
      companyId: companyId ?? this.companyId,
      userId: userId ?? this.userId,
      name: name ?? this.name,
      businessName: businessName ?? this.businessName,
      taxId: taxId ?? this.taxId,
      termId: termId ?? this.termId,
      groupId: groupId ?? this.groupId,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      cellPhone: cellPhone ?? this.cellPhone,
      notes: notes ?? this.notes,
      commercialAddress: commercialAddress ?? this.commercialAddress,
      commercialDeliveryAddress:
          commercialDeliveryAddress ?? this.commercialDeliveryAddress,
      commercialCountry: commercialCountry ?? this.commercialCountry,
      commercialState: commercialState ?? this.commercialState,
      commercialCity: commercialCity ?? this.commercialCity,
      commercialZone: commercialZone ?? this.commercialZone,
      commercialZipCode: commercialZipCode ?? this.commercialZipCode,
      dispatchAddress: dispatchAddress ?? this.dispatchAddress,
      dispatchDeliveryAddress:
          dispatchDeliveryAddress ?? this.dispatchDeliveryAddress,
      dispatchCountry: dispatchCountry ?? this.dispatchCountry,
      dispatchState: dispatchState ?? this.dispatchState,
      dispatchCity: dispatchCity ?? this.dispatchCity,
      dispatchZone: dispatchZone ?? this.dispatchZone,
      dispatchZipCode: dispatchZipCode ?? this.dispatchZipCode,
      dispatchShippingNotes:
          dispatchShippingNotes ?? this.dispatchShippingNotes,
      catalogEmails: catalogEmails ?? this.catalogEmails,
      customerCreatedAt: customerCreatedAt ?? this.customerCreatedAt,
      customerStatus: customerStatus ?? this.customerStatus,
      custIdKor: custIdKor ?? this.custIdKor,
      idKor: idKor ?? this.idKor,
      assignCatalog: assignCatalog ?? this.assignCatalog,
      discount: discount ?? this.discount,
      modifiedAt: modifiedAt ?? this.modifiedAt,
      password: password ?? this.password,
      balance: balance ?? this.balance,
      sales: sales ?? this.sales,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  /// Representación en string de la instancia
  @override
  String toString() {
    return 'Customers('
        'customerId: $customerId, '
        'name: $name, '
        'businessName: $businessName, '
        'email: $email, '
        'phone: $phone, '
        'customerStatus: $customerStatus'
        ')';
  }

  /// Compara dos instancias de Customers
  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Customers &&
        other.customerId == customerId &&
        other.languageId == languageId &&
        other.companyId == companyId &&
        other.userId == userId &&
        other.name == name &&
        other.businessName == businessName &&
        other.taxId == taxId &&
        other.termId == termId &&
        other.groupId == groupId &&
        other.email == email &&
        other.phone == phone &&
        other.cellPhone == cellPhone &&
        other.notes == notes &&
        other.commercialAddress == commercialAddress &&
        other.commercialDeliveryAddress == commercialDeliveryAddress &&
        other.commercialCountry == commercialCountry &&
        other.commercialState == commercialState &&
        other.commercialCity == commercialCity &&
        other.commercialZone == commercialZone &&
        other.commercialZipCode == commercialZipCode &&
        other.dispatchAddress == dispatchAddress &&
        other.dispatchDeliveryAddress == dispatchDeliveryAddress &&
        other.dispatchCountry == dispatchCountry &&
        other.dispatchState == dispatchState &&
        other.dispatchCity == dispatchCity &&
        other.dispatchZone == dispatchZone &&
        other.dispatchZipCode == dispatchZipCode &&
        other.dispatchShippingNotes == dispatchShippingNotes &&
        other.catalogEmails == catalogEmails &&
        other.customerCreatedAt == customerCreatedAt &&
        other.customerStatus == customerStatus &&
        other.custIdKor == custIdKor &&
        other.idKor == idKor &&
        other.assignCatalog == assignCatalog &&
        other.discount == discount &&
        other.modifiedAt == modifiedAt &&
        other.password == password &&
        other.balance == balance &&
        other.sales == sales &&
        other.deletedAt == deletedAt;
  }

  /// Hash code para la instancia
  @override
  int get hashCode {
    return Object.hashAll([
      customerId,
      languageId,
      companyId,
      userId,
      name,
      businessName,
      taxId,
      termId,
      groupId,
      email,
      phone,
      cellPhone,
      notes,
      commercialAddress,
      commercialDeliveryAddress,
      commercialCountry,
      commercialState,
      commercialCity,
      commercialZone,
      commercialZipCode,
      dispatchAddress,
      dispatchDeliveryAddress,
      dispatchCountry,
      dispatchState,
      dispatchCity,
      dispatchZone,
      dispatchZipCode,
      dispatchShippingNotes,
      catalogEmails,
      customerCreatedAt,
      customerStatus,
      custIdKor,
      idKor,
      assignCatalog,
      discount,
      modifiedAt,
      password,
      balance,
      sales,
      deletedAt,
    ]);
  }

  /// Getters de utilidad
  bool get isActive => customerStatus == 'active';
  bool get isDeleted => deletedAt != null;
  bool get hasEmail => email != null && email!.isNotEmpty;
  bool get hasPhone => phone != null && phone!.isNotEmpty;
  bool get hasCellPhone => cellPhone != null && cellPhone!.isNotEmpty;
  /// Teléfono útil para WhatsApp / contacto (phone o cell).
  bool get hasAnyPhone => hasPhone || hasCellPhone;
  /// Cliente marcado para recibir catálogos (`catalog_emails`).
  bool get allowsCatalogSend =>
      catalogEmails != null && catalogEmails! > 0;

  /// Acciones Send Catalog (Email / WhatsApp / SMS) solo si está marcado.
  bool get canSendCatalogActions => allowsCatalogSend;
  bool get hasBusinessName => businessName != null && businessName!.isNotEmpty;
  bool get hasTaxId => taxId != null && taxId!.isNotEmpty;
  bool get hasCommercialAddress =>
      commercialAddress != null && commercialAddress!.isNotEmpty;
  bool get hasDispatchAddress =>
      dispatchAddress != null && dispatchAddress!.isNotEmpty;
  bool get hasDiscount => discount != null && discount! > 0;
  bool get hasBalance => balance != null && balance! > 0;
  bool get hasSales => sales != null && sales! > 0;

  /// Obtiene el nombre del cliente o un valor por defecto
  String get displayName => name ?? 'Sin nombre';

  /// Obtiene el nombre del negocio o el nombre personal
  String get businessDisplayName => businessName ?? name ?? 'Sin nombre';

  /// Compañía para título de orden (AppBar productos); sin fallback "Sin nombre".
  String get companyTitleName {
    final b = (businessName ?? '').trim();
    if (b.isNotEmpty) return b;
    return (name ?? '').trim();
  }

  /// Nombre de contacto (persona).
  String get contactTitleName => (name ?? '').trim();

  /// Obtiene el email del cliente o un valor por defecto
  String get displayEmail => email ?? 'Sin email';

  /// Obtiene el teléfono principal del cliente
  String get primaryPhone => phone ?? cellPhone ?? 'Sin teléfono';

  /// Obtiene el balance como double
  double get balanceAsDouble => balance?.toDouble() ?? 0.0;

  /// Obtiene las ventas como double
  double get salesAsDouble => sales?.toDouble() ?? 0.0;

  /// Obtiene el descuento como porcentaje
  double get discountPercentage => discount?.toDouble() ?? 0.0;

  /// Verifica si el cliente pertenece a una empresa específica
  bool belongsToCompany(int companyId) => this.companyId == companyId;

  /// Verifica si el cliente está en un idioma específico
  bool isInLanguage(String languageId) => this.languageId == languageId;

  /// Verifica si el cliente pertenece a un grupo específico
  bool belongsToGroup(String groupId) => this.groupId == groupId;

  /// Verifica si el cliente pertenece a un término específico
  bool belongsToTerm(String termId) => this.termId == termId;

  /// Obtiene la dirección comercial completa
  String get fullCommercialAddress {
    final parts = <String>[
      if (commercialAddress?.trim().isNotEmpty == true)
        commercialAddress!.trim(),
      if (commercialCity?.trim().isNotEmpty == true) commercialCity!.trim(),
      if (commercialState?.trim().isNotEmpty == true) commercialState!.trim(),
      if (commercialZipCode?.trim().isNotEmpty == true)
        commercialZipCode!.trim(),
      if (commercialCountry?.trim().isNotEmpty == true)
        commercialCountry!.trim(),
    ];
    return parts.join(', ');
  }

  /// Obtiene la dirección de despacho completa
  String get fullDispatchAddress {
    final parts = <String>[
      if (dispatchAddress?.trim().isNotEmpty == true) dispatchAddress!.trim(),
      if (dispatchCity?.trim().isNotEmpty == true) dispatchCity!.trim(),
      if (dispatchState?.trim().isNotEmpty == true) dispatchState!.trim(),
      if (dispatchZipCode?.trim().isNotEmpty == true) dispatchZipCode!.trim(),
      if (dispatchCountry?.trim().isNotEmpty == true) dispatchCountry!.trim(),
    ];
    return parts.join(', ');
  }

  /// Obtiene la ubicación comercial como string
  String get commercialLocationDisplay {
    final parts = <String>[
      if (commercialCity?.trim().isNotEmpty == true) commercialCity!.trim(),
      if (commercialState?.trim().isNotEmpty == true) commercialState!.trim(),
      if (commercialCountry?.trim().isNotEmpty == true)
        commercialCountry!.trim(),
    ];
    return parts.join(', ');
  }

  /// Dirección para cards: calle + ciudad/estado/ZIP/país sin duplicar.
  String get cardAddressDisplay {
    final street = (commercialAddress ?? '').trim();
    final delivery = (commercialDeliveryAddress ?? '').trim();
    final city = (commercialCity ?? '').trim();
    final state = (commercialState ?? '').trim();
    final zone = (commercialZone ?? '').trim();
    final zip = (commercialZipCode ?? '').trim();
    final country = (commercialCountry ?? '').trim();

    final base = street.isNotEmpty
        ? street
        : (delivery.isNotEmpty ? delivery : '');

    final candidates = <String>[];
    if (base.isNotEmpty) {
      // La calle a veces ya trae ciudad/estado/ZIP concatenados.
      candidates.addAll(
        base
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty),
      );
    }
    if (city.isNotEmpty) candidates.add(city);
    final stateOrZone = state.isNotEmpty ? state : zone;
    if (stateOrZone.isNotEmpty) candidates.add(stateOrZone);
    if (zip.isNotEmpty) candidates.add(zip.split('-').first);
    if (country.isNotEmpty) candidates.add(country);

    return _dedupeAddressParts(candidates).join(', ').toUpperCase();
  }

  /// Evita "Illinois, IL, United States" / ZIP/país repetidos.
  static List<String> _dedupeAddressParts(List<String> parts) {
    final out = <String>[];
    for (final raw in parts) {
      final part = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
      if (part.isEmpty) continue;
      if (out.any((existing) => _addressPartsOverlap(existing, part))) {
        continue;
      }
      out.add(part);
    }
    return out;
  }

  static bool _addressPartsOverlap(String a, String b) {
    final x = a.trim().toLowerCase();
    final y = b.trim().toLowerCase();
    if (x.isEmpty || y.isEmpty) return false;
    if (x == y) return true;

    // "IL 60139" vs "60139" / "IL"
    final xTokens = x.split(RegExp(r'[\s,/]+')).where((t) => t.isNotEmpty);
    final yTokens = y.split(RegExp(r'[\s,/]+')).where((t) => t.isNotEmpty);
    if (xTokens.length == 1 && yTokens.contains(x)) return true;
    if (yTokens.length == 1 && xTokens.contains(y)) return true;

    // Contención solo con textos >= 4 chars (evita "CA" dentro de "Chicago")
    if (x.length >= 4 && y.length >= 4 && (x.contains(y) || y.contains(x))) {
      return true;
    }

    // Abreviatura vs nombre de estado (IL ↔ Illinois)
    final xn = _normalizeRegionToken(x);
    final yn = _normalizeRegionToken(y);
    if (xn != null && yn != null && xn == yn) return true;
    if (xn != null && (xn == y || yTokens.contains(xn))) return true;
    if (yn != null && (yn == x || xTokens.contains(yn))) return true;

    return false;
  }

  /// Normaliza abreviatura/nombre de estado US a un token canónico.
  static String? _normalizeRegionToken(String raw) {
    final t = raw.trim().toLowerCase().replaceAll('.', '');
    if (t.isEmpty) return null;
    const states = <String, String>{
      'al': 'alabama',
      'ak': 'alaska',
      'az': 'arizona',
      'ar': 'arkansas',
      'ca': 'california',
      'co': 'colorado',
      'ct': 'connecticut',
      'de': 'delaware',
      'fl': 'florida',
      'ga': 'georgia',
      'hi': 'hawaii',
      'id': 'idaho',
      'il': 'illinois',
      'in': 'indiana',
      'ia': 'iowa',
      'ks': 'kansas',
      'ky': 'kentucky',
      'la': 'louisiana',
      'me': 'maine',
      'md': 'maryland',
      'ma': 'massachusetts',
      'mi': 'michigan',
      'mn': 'minnesota',
      'ms': 'mississippi',
      'mo': 'missouri',
      'mt': 'montana',
      'ne': 'nebraska',
      'nv': 'nevada',
      'nh': 'new hampshire',
      'nj': 'new jersey',
      'nm': 'new mexico',
      'ny': 'new york',
      'nc': 'north carolina',
      'nd': 'north dakota',
      'oh': 'ohio',
      'ok': 'oklahoma',
      'or': 'oregon',
      'pa': 'pennsylvania',
      'ri': 'rhode island',
      'sc': 'south carolina',
      'sd': 'south dakota',
      'tn': 'tennessee',
      'tx': 'texas',
      'ut': 'utah',
      'vt': 'vermont',
      'va': 'virginia',
      'wa': 'washington',
      'wv': 'west virginia',
      'wi': 'wisconsin',
      'wy': 'wyoming',
      'dc': 'district of columbia',
      'usa': 'united states',
      'us': 'united states',
      'united states of america': 'united states',
      'united states': 'united states',
    };
    if (states.containsKey(t)) return states[t];
    if (states.containsValue(t)) return t;
    return null;
  }

  /// Obtiene los emails del catálogo como lista
  List<String> get catalogEmailsList =>
      catalogEmails?.toString().split(',') ?? [];

  /// Verifica si el cliente tiene catálogo asignado
  bool get hasCatalogAssigned => assignCatalog != null && assignCatalog! > 0;

  /// Obtiene el estado del cliente o un valor por defecto
  String get statusDisplay => customerStatus?.toString() ?? 'unknown';

  /// Convierte string a double de forma segura
  double _parseDouble(String? value) {
    if (value == null || value.isEmpty) return 0.0;
    return double.tryParse(value) ?? 0.0;
  }
}
