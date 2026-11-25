/// Respuesta de POST app-salesman/catalogLink
class CatalogLinkResult {
  final bool success;
  final int? companyId;
  final int? customerId;
  final int? catalogId;
  final String? link;
  final String? token;
  final String? expirationDate;
  final String? created;
  final String? error;

  const CatalogLinkResult({
    required this.success,
    this.companyId,
    this.customerId,
    this.catalogId,
    this.link,
    this.token,
    this.expirationDate,
    this.created,
    this.error,
  });

  factory CatalogLinkResult.fromJson(Map<String, dynamic> json) {
    final statusRaw = json['status'];
    final statusOk = statusRaw == 1 ||
        statusRaw == '1' ||
        statusRaw == true ||
        '${statusRaw ?? ''}'.toLowerCase() == 'ok';

    int? asInt(dynamic v) {
      if (v == null) return null;
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse(v.toString());
    }

    return CatalogLinkResult(
      success: statusOk && (json['link']?.toString().isNotEmpty ?? false),
      companyId: asInt(json['company_id']),
      customerId: asInt(json['customer_id']),
      catalogId: asInt(json['catalog_id']),
      link: json['link']?.toString(),
      token: json['token']?.toString(),
      expirationDate: json['expiration_date']?.toString(),
      created: json['created']?.toString(),
      error: json['error']?.toString() ?? json['message']?.toString(),
    );
  }

  factory CatalogLinkResult.fail(String message) => CatalogLinkResult(
        success: false,
        error: message,
      );
}
