class PostalCode_Model {
  final int? id;
  final String? countryIso2;
  final String? postalCode;
  final String? placeName;
  final String? adminName1;
  final String? adminCode1;
  final int? countryId;
  final int? stateId;
  final int? cityId;

  PostalCode_Model({
    this.id,
    this.countryIso2,
    this.postalCode,
    this.placeName,
    this.adminName1,
    this.adminCode1,
    this.countryId,
    this.stateId,
    this.cityId,
  });

  factory PostalCode_Model.fromJson(Map<String, dynamic> json) {
    return PostalCode_Model(
      id: _parseInt(json['id']),
      countryIso2: _parseString(json['country_iso2']),
      postalCode: _parseString(json['postal_code'] ?? json['zipcode'] ?? json['id']),
      placeName: _parseString(json['place_name'] ?? json['name']),
      adminName1: _parseString(json['admin_name1']),
      adminCode1: _parseString(json['admin_code1']),
      countryId: _parseInt(json['country_id']),
      stateId: _parseInt(json['state_id']),
      cityId: _parseInt(json['city_id']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'country_iso2': countryIso2,
      'postal_code': postalCode,
      'place_name': placeName,
      'admin_name1': adminName1,
      'admin_code1': adminCode1,
      'country_id': countryId,
      'state_id': stateId,
      'city_id': cityId,
    };
  }

  /// Etiqueta UI: `58103 - FARGO`
  String get displayLabel {
    final zip = (postalCode ?? '').trim();
    final place = (placeName ?? '').trim();
    if (zip.isEmpty) return place;
    if (place.isEmpty) return zip;
    return '$zip - $place';
  }

  static String? _parseString(dynamic value) {
    if (value == null) return null;
    final s = value.toString().trim();
    return s.isEmpty ? null : s;
  }

  static int? _parseInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is double) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PostalCode_Model &&
        other.postalCode == postalCode &&
        other.cityId == cityId &&
        other.stateId == stateId;
  }

  @override
  int get hashCode => Object.hash(postalCode, cityId, stateId);
}
