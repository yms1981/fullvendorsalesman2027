import 'package:dio/dio.dart';

import '../Models/Telecom_Model.dart';

/// Cliente adicional para la API Telecom / WhatsappApi
/// Base: https://telecom.birdviewmall.com
///
/// Incluye Email, SMS y WhatsApp.
/// No incluye Twilio (excluido a propósito).
/// No modifica [Apis] existente.
class TelecomApis {
  static final TelecomApis _instance = TelecomApis._internal();

  static TelecomApis get instance => _instance;

  static const String baseUrl = 'https://telecom.birdviewmall.com';

  /// API key opcional (Swagger UI expone campo api_key).
  String? apiKey;

  late final Dio _dio;

  TelecomApis._internal() {
    _dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 60),
        sendTimeout: const Duration(seconds: 30),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );
  }

  factory TelecomApis() => _instance;

  Options _options() {
    final headers = <String, dynamic>{};
    if (apiKey != null && apiKey!.isNotEmpty) {
      headers['api_key'] = apiKey;
    }
    return Options(headers: headers.isEmpty ? null : headers);
  }

  Future<TelecomApiResult> _post(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      print('📡 Telecom POST $path');
      final response = await _dio.post(
        path,
        data: data,
        queryParameters: queryParameters,
        options: _options(),
      );
      print('✅ Telecom $path → ${response.statusCode}');
      return TelecomApiResult.ok(response.data, statusCode: response.statusCode);
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      final msg = e.response?.data?.toString() ?? e.message ?? 'Error de red';
      print('❌ Telecom $path: $msg');
      return TelecomApiResult.fail(msg, statusCode: status, data: e.response?.data);
    } catch (e) {
      print('❌ Telecom $path inesperado: $e');
      return TelecomApiResult.fail(e.toString());
    }
  }

  // ---------------------------------------------------------------------------
  // Email
  // ---------------------------------------------------------------------------

  /// POST /api/Email/SendEmail
  Future<TelecomApiResult> sendEmail(TelecomMail mail) {
    return _post('/api/Email/SendEmail', data: mail.toJson());
  }

  /// Atajo: envía un correo a uno o varios destinatarios.
  Future<TelecomApiResult> sendEmailSimple({
    required List<String> to,
    required String subject,
    required String body,
    bool isHtml = true,
  }) {
    return sendEmail(TelecomMail(
      destinatary: to,
      subject: subject,
      cuerpo: body,
      isHtml: isHtml,
    ));
  }

  // ---------------------------------------------------------------------------
  // SMS
  // ---------------------------------------------------------------------------

  /// POST /api/SMS/Send
  Future<TelecomApiResult> sendSms(TelecomMessage message) {
    return _post('/api/SMS/Send', data: message.toJson());
  }

  /// Atajo SMS
  Future<TelecomApiResult> sendSmsSimple({
    required String to,
    required String message,
  }) {
    return sendSms(TelecomMessage(to: to, message: message));
  }

  // ---------------------------------------------------------------------------
  // WhatsApp
  // ---------------------------------------------------------------------------

  /// POST /api/WhatsApp/Check — verifica número (body PhoneNumber)
  Future<TelecomApiResult> whatsAppCheck(TelecomPhoneNumber phone) {
    return _post('/api/WhatsApp/Check', data: phone.toJson());
  }

  Future<TelecomApiResult> whatsAppCheckSimple(String to) {
    return whatsAppCheck(TelecomPhoneNumber(to: to));
  }

  /// Interpreta la respuesta de Check / CheckNumber.
  /// true = número registrado en WhatsApp.
  bool isWhatsAppNumberRegistered(TelecomApiResult result) {
    if (!result.success) return false;
    final data = result.data;
    if (data == null) return false;

    bool asBool(dynamic v) {
      if (v == true || v == 1 || v == '1') return true;
      if (v == false || v == 0 || v == '0') return false;
      final s = v.toString().trim().toLowerCase();
      if (s == 'true' || s == 'yes' || s == 'ok' || s == 'registered') {
        return true;
      }
      if (s == 'false' || s == 'no' || s == 'invalid' || s == 'not registered') {
        return false;
      }
      return false;
    }

    if (data is bool) return data;
    if (data is num) return data != 0;
    if (data is String) {
      final s = data.trim().toLowerCase();
      if (s.isEmpty) return false;
      if (s.contains('not') && s.contains('regist')) return false;
      if (s.contains('invalid') || s.contains('no existe')) return false;
      if (s == 'true' ||
          s == '1' ||
          s == 'ok' ||
          s == 'yes' ||
          s.contains('registered') ||
          s.contains('existe') ||
          s.contains('valid')) {
        return true;
      }
      // Algunas APIs devuelven el número limpio si es válido
      final digits = s.replaceAll(RegExp(r'\D'), '');
      if (digits.length >= 8 && digits == s.replaceAll(RegExp(r'\D'), '')) {
        return true;
      }
      return asBool(s);
    }

    if (data is Map) {
      final map = Map<String, dynamic>.from(data);
      for (final key in [
        'registered',
        'exists',
        'exist',
        'isRegistered',
        'is_registered',
        'whatsapp',
        'valid',
        'status',
        'success',
        'result',
        'data',
      ]) {
        if (!map.containsKey(key)) continue;
        final v = map[key];
        if (v is Map || v is List) continue;
        if (key == 'status') {
          final s = '${v ?? ''}'.toLowerCase();
          if (s == '1' || s == 'ok' || s == 'true' || s == 'success') {
            return true;
          }
          if (s == '0' || s == 'false' || s == 'error' || s == 'fail') {
            return false;
          }
        }
        if (asBool(v)) return true;
        // Si el campo explícito es false, no registrado
        if (v == false || v == 0 || v == '0' || v == 'false') return false;
      }
      // error presente ⇒ no registrado
      final err = map['error']?.toString() ?? map['message']?.toString() ?? '';
      if (err.toLowerCase().contains('not') ||
          err.toLowerCase().contains('invalid') ||
          err.toLowerCase().contains('no regist')) {
        return false;
      }
    }

    return false;
  }

  /// Check + interpretación en un solo paso.
  Future<bool> isWhatsAppRegistered(String phone) async {
    final result = await whatsAppCheckSimple(phone);
    final ok = isWhatsAppNumberRegistered(result);
    print('📱 WhatsApp Check ($phone) → registered=$ok data=${result.data}');
    return ok;
  }

  /// POST /api/WhatsApp?telefono=... — CheckNumber por query
  Future<TelecomApiResult> whatsAppCheckNumber(String telefono) {
    return _post(
      '/api/WhatsApp',
      queryParameters: {'telefono': telefono},
    );
  }

  /// POST /api/WhatsApp/Send
  Future<TelecomApiResult> whatsAppSend(TelecomMessage message) {
    return _post('/api/WhatsApp/Send', data: message.toJson());
  }

  Future<TelecomApiResult> whatsAppSendSimple({
    required String to,
    required String message,
  }) {
    return whatsAppSend(TelecomMessage(to: to, message: message));
  }

  /// POST /api/WhatsApp/SendDocument
  Future<TelecomApiResult> whatsAppSendDocument(TelecomMessageDocument doc) {
    return _post('/api/WhatsApp/SendDocument', data: doc.toJson());
  }

  Future<TelecomApiResult> whatsAppSendDocumentSimple({
    required String to,
    required String message,
    required String url,
  }) {
    return whatsAppSendDocument(TelecomMessageDocument(
      to: to,
      message: message,
      url: url,
    ));
  }

  /// POST /api/WhatsApp/SendImage
  Future<TelecomApiResult> whatsAppSendImage(TelecomMessageDocument doc) {
    return _post('/api/WhatsApp/SendImage', data: doc.toJson());
  }

  Future<TelecomApiResult> whatsAppSendImageSimple({
    required String to,
    required String message,
    required String url,
  }) {
    return whatsAppSendImage(TelecomMessageDocument(
      to: to,
      message: message,
      url: url,
    ));
  }

  /// POST /api/WhatsApp/SendList — lista de mensajes
  Future<TelecomApiResult> whatsAppSendList(List<TelecomMessage> messages) {
    return _post(
      '/api/WhatsApp/SendList',
      data: messages.map((m) => m.toJson()).toList(),
    );
  }

  /// POST /api/WhatsApp/SendGlobals — mensaje a varios destinos
  Future<TelecomApiResult> whatsAppSendGlobals(TelecomMessageGlobal message) {
    return _post('/api/WhatsApp/SendGlobals', data: message.toJson());
  }

  Future<TelecomApiResult> whatsAppSendGlobalsSimple({
    required List<String> to,
    required String message,
  }) {
    return whatsAppSendGlobals(TelecomMessageGlobal(to: to, message: message));
  }
}
