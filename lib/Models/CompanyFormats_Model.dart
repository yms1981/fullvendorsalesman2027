import 'dart:convert';

/// Formatos de moneda/fecha de la compañía (POST app-salesman/companyFormats).
class CompanyFormats {
  final int companyId;
  final String currencyCode;
  final String currencySymbol;
  final String currencyName;
  final int digits;
  final String radixPoint;
  final String groupSeparator;
  final String numericFormat;
  final String codeRegional;
  final String dateFormatPhp;
  final String dateFormatJs;
  final String monthYear;

  const CompanyFormats({
    this.companyId = 0,
    this.currencyCode = 'USD',
    this.currencySymbol = '\$',
    this.currencyName = '',
    this.digits = 2,
    this.radixPoint = '.',
    this.groupSeparator = ',',
    this.numericFormat = '',
    this.codeRegional = 'en_US',
    this.dateFormatPhp = 'm/d/Y',
    this.dateFormatJs = 'mm/dd/yy',
    this.monthYear = 'M-Y',
  });

  static const CompanyFormats defaults = CompanyFormats();

  factory CompanyFormats.fromJson(Map<String, dynamic> json) {
    final currency = json['currency'];
    final numeric = json['numeric'];
    final date = json['date'];
    final c = currency is Map ? Map<String, dynamic>.from(currency) : const {};
    final n = numeric is Map ? Map<String, dynamic>.from(numeric) : const {};
    final d = date is Map ? Map<String, dynamic>.from(date) : const {};

    int asInt(dynamic v, [int fallback = 0]) {
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse('$v') ?? fallback;
    }

    String asStr(dynamic v, [String fallback = '']) {
      final s = (v ?? '').toString().trim();
      return s.isEmpty ? fallback : s;
    }

    return CompanyFormats(
      companyId: asInt(json['company_id']),
      currencyCode: asStr(c['code'], 'USD'),
      currencySymbol: asStr(c['symbol'], '\$'),
      currencyName: asStr(c['name']),
      digits: asInt(n['digits'], 2),
      radixPoint: asStr(n['radix_point'], '.'),
      groupSeparator: asStr(n['group_separator'], ','),
      numericFormat: asStr(n['numeric_format']),
      codeRegional: asStr(n['code_regional'], 'en_US'),
      dateFormatPhp: asStr(d['format_php'], 'm/d/Y'),
      dateFormatJs: asStr(d['format_js'], 'mm/dd/yy'),
      monthYear: asStr(d['month_year'], 'M-Y'),
    );
  }

  Map<String, dynamic> toJson() => {
        'company_id': companyId,
        'currency': {
          'code': currencyCode,
          'symbol': currencySymbol,
          'name': currencyName,
        },
        'numeric': {
          'digits': digits,
          'radix_point': radixPoint,
          'group_separator': groupSeparator,
          'numeric_format': numericFormat,
          'code_regional': codeRegional,
        },
        'date': {
          'format_php': dateFormatPhp,
          'format_js': dateFormatJs,
          'month_year': monthYear,
        },
      };

  String encode() => jsonEncode(toJson());

  static CompanyFormats? tryDecode(String raw) {
    if (raw.trim().isEmpty) return null;
    try {
      final map = jsonDecode(raw);
      if (map is Map<String, dynamic>) return CompanyFormats.fromJson(map);
      if (map is Map) {
        return CompanyFormats.fromJson(Map<String, dynamic>.from(map));
      }
    } catch (_) {}
    return null;
  }
}
