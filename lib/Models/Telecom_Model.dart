/// Modelos para la API Telecom (https://telecom.birdviewmall.com)
/// Swagger: WhatsappApi v1 — Email / SMS / WhatsApp (sin Twilio).
library;

/// Body de POST /api/Email/SendEmail
class TelecomMail {
  final List<String> destinatary;
  final String subject;
  final String cuerpo;
  final bool isHtml;

  const TelecomMail({
    required this.destinatary,
    required this.subject,
    required this.cuerpo,
    this.isHtml = true,
  });

  Map<String, dynamic> toJson() => {
        'Destinatary': destinatary,
        'Subject': subject,
        'Cuerpo': cuerpo,
        'isHTML': isHtml,
      };
}

/// Body de SMS Send / WhatsApp Send
class TelecomMessage {
  final String to;
  final String message;

  const TelecomMessage({
    required this.to,
    required this.message,
  });

  Map<String, dynamic> toJson() => {
        'to': to,
        'message': message,
      };
}

/// Body de WhatsApp Check
class TelecomPhoneNumber {
  final String to;

  const TelecomPhoneNumber({required this.to});

  Map<String, dynamic> toJson() => {'to': to};
}

/// Body de WhatsApp SendDocument / SendImage
class TelecomMessageDocument {
  final String to;
  final String message;
  final String url;

  const TelecomMessageDocument({
    required this.to,
    required this.message,
    required this.url,
  });

  Map<String, dynamic> toJson() => {
        'to': to,
        'message': message,
        'url': url,
      };
}

/// Body de WhatsApp SendGlobals
class TelecomMessageGlobal {
  final List<String> to;
  final String message;

  const TelecomMessageGlobal({
    required this.to,
    required this.message,
  });

  Map<String, dynamic> toJson() => {
        'to': to,
        'message': message,
      };
}

/// Respuesta genérica de la API Telecom
class TelecomApiResult {
  final bool success;
  final int? statusCode;
  final dynamic data;
  final String? error;

  const TelecomApiResult({
    required this.success,
    this.statusCode,
    this.data,
    this.error,
  });

  factory TelecomApiResult.ok(dynamic data, {int? statusCode}) =>
      TelecomApiResult(success: true, data: data, statusCode: statusCode);

  factory TelecomApiResult.fail(String error, {int? statusCode, dynamic data}) =>
      TelecomApiResult(
        success: false,
        error: error,
        statusCode: statusCode,
        data: data,
      );

  @override
  String toString() =>
      'TelecomApiResult(success: $success, status: $statusCode, error: $error)';
}
