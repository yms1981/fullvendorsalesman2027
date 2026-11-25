import 'dart:async';
import 'dart:convert';
import '../utils/platform_info.dart';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:easy_localization/easy_localization.dart';

import '../Models/Products.dart';
import '../db/shared_pref.dart';
import '../database/DatabaseHelper.dart';
import '../Models/LoginDataModel.dart';
import '../Models/Categories.dart';
import '../Models/Customers.dart';
import '../Models/City_Model.dart';
import '../Models/State_Model.dart';
import '../Models/Country_Model.dart';
import '../Models/PostalCode_Model.dart';
import '../Models/CustomerGroup_Model.dart';
import '../Models/TermsOfSale_Model.dart';
import '../Models/Seller_Model.dart';
import '../Models/Order_Model.dart';
import '../Models/CompanyChat_Model.dart';
import '../Models/CatalogLink_Model.dart';
import '../Models/CompanyFormats_Model.dart';
import '../Models/json_parsers.dart';
import '../application/globalVariables.dart';
import '../database/SyncDatabase.dart';
import '../database/OrderStatusCatalog.dart';
import '../database/GeoDatabase.dart';
import '../database/LoginTracker.dart';
import '../database/LoginDataConverter.dart';
import '../utils/ConnectivityHelper.dart';
import '../utils/NumberFormatters.dart';

/// Reescribe hosts legacy (birdviewmall) al API actual antes de enviar.
class _ApiBaseUrlInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    // Mantener Dio alineado con el getter (debug XAMPP / release fullvendor)
    options.baseUrl = baseUrl;

    final raw = options.uri;
    if (_isLegacyApiHost(raw.host)) {
      final fixed = _rewriteLegacyApiUri(raw);
      print(
          '🔀 API host legacy bloqueado: ${raw.host} → ${fixed.host}${fixed.path}');
      options.path = fixed.toString();
      options.baseUrl = '';
      options.queryParameters = {};
    } else if (raw.hasScheme &&
        raw.host.isNotEmpty &&
        !_isLegacyApiHost(raw.host)) {
      // URL absoluta al host correcto: ok
    } else if (!options.path.startsWith('http')) {
      // Relativo: que use baseUrl
      options.baseUrl = baseUrl;
    }

    handler.next(options);
  }
}

/// Interceptor para manejar reautenticación automática
class AuthInterceptor extends Interceptor {
  bool _isRefreshing = false;
  final List<_PendingRequest> _pendingRequests = [];
  int _refreshAttempts = 0;
  static const int _maxRefreshAttempts = 2; // Máximo 2 intentos de refresh

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    // Verificar si es un error de autenticación
    if (err.response != null) {
      final responseData = err.response?.data;
      final statusCode = err.response?.statusCode;

      // Verificar si el mensaje indica que el usuario no está autenticado
      bool isUnauthenticated = false;
      String? errorMessage;

      if (responseData is Map<String, dynamic>) {
        errorMessage = responseData['message']?.toString() ??
            responseData['error']?.toString() ??
            responseData['msg']?.toString();
        if (errorMessage != null) {
          final lowerMessage = errorMessage.toLowerCase();
          isUnauthenticated = lowerMessage.contains('usuario no autenticado') ||
              lowerMessage.contains('no autenticado') ||
              lowerMessage.contains('unauthorized') ||
              lowerMessage.contains('unauthenticated') ||
              lowerMessage == 'forbidden' ||
              (lowerMessage.contains('token') &&
                  (lowerMessage.contains('invalid') ||
                      lowerMessage.contains('expired') ||
                      lowerMessage.contains('expirado')));
        }
      } else if (responseData is String) {
        errorMessage = responseData;
        final lowerMessage = errorMessage.toLowerCase();
        isUnauthenticated = lowerMessage.contains('usuario no autenticado') ||
            lowerMessage.contains('no autenticado') ||
            lowerMessage.contains('unauthorized') ||
            lowerMessage.contains('unauthenticated') ||
            lowerMessage == 'forbidden';
      }

      // También verificar por código de estado 401/403
      if (statusCode == 401 || statusCode == 403) {
        isUnauthenticated = true;
      }

      // Verificar que no sea una petición de login, token, crear cliente o app-salesman (X-Api-Key)
      final requestPath = err.requestOptions.path.toLowerCase();
      final isLoginRequest =
          requestPath.contains('login') || requestPath.endsWith('/login');
      final isTokenRequest = requestPath.contains('user/token');
      final isCreateCustomerRequest = requestPath.contains('customer') &&
          (err.requestOptions.method == 'POST' ||
              err.requestOptions.method == 'PUT');
      final isAppSalesmanApiKey = requestPath.contains('app-salesman') ||
          err.requestOptions.extra['skipAuthRefresh'] == true ||
          (errorMessage != null &&
              errorMessage.toLowerCase().contains('api key'));

      if (isUnauthenticated &&
          !isLoginRequest &&
          !isTokenRequest &&
          !isCreateCustomerRequest &&
          !isAppSalesmanApiKey) {
        // Verificar si hemos excedido el número máximo de intentos
        if (_refreshAttempts >= _maxRefreshAttempts) {
          print(
              '❌ Máximo número de intentos de reautenticación alcanzado. Rechazando petición.');
          _refreshAttempts = 0; // Resetear contador después de un tiempo
          handler.reject(err);
          return;
        }

        print('🔐 Error de autenticación detectado: $errorMessage');
        print(
            '🔄 Intentando reautenticación automática (intento ${_refreshAttempts + 1}/$_maxRefreshAttempts)...');

        // Si ya estamos refrescando, agregar esta petición a la cola
        if (_isRefreshing) {
          print('⏳ Ya hay una reautenticación en curso, esperando...');
          final completer = Completer<Response>();
          _pendingRequests.add(_PendingRequest(
            requestOptions: err.requestOptions,
            completer: completer,
          ));

          final response = await completer.future;
          handler.resolve(response);
          return;
        }

        _isRefreshing = true;
        _refreshAttempts++;

        try {
          // Intentar reautenticar
          final apis = Apis();
          final refreshSuccess = await apis.refreshLogin();

          if (refreshSuccess) {
            print('✅ Reautenticación exitosa, reintentando petición...');
            _refreshAttempts = 0; // Resetear contador en caso de éxito

            // Reintentar la petición original con el nuevo token
            final newToken = fullvendorsalesmanSharedPref.instance.token;
            err.requestOptions.headers['Authorization'] = 'Bearer $newToken';

            try {
              final response = await apis.dio.fetch(err.requestOptions);

              // Resolver todas las peticiones pendientes
              for (var pending in _pendingRequests) {
                pending.requestOptions.headers['Authorization'] =
                    'Bearer $newToken';
                try {
                  final pendingResponse =
                      await apis.dio.fetch(pending.requestOptions);
                  pending.completer.complete(pendingResponse);
                } catch (e) {
                  pending.completer.completeError(e);
                }
              }
              _pendingRequests.clear();

              handler.resolve(response);
              return;
            } catch (retryError) {
              print('❌ Error al reintentar petición: $retryError');
              _pendingRequests.clear();
              handler.reject(err);
              return;
            }
          } else {
            print('❌ No se pudo reautenticar, rechazando petición');
            _pendingRequests.clear();
            handler.reject(err);
            return;
          }
        } catch (refreshError) {
          print('❌ Error durante reautenticación: $refreshError');
          _pendingRequests.clear();
          handler.reject(err);
          return;
        } finally {
          _isRefreshing = false;
        }
      }
    }

    // Si no es un error de autenticación, continuar con el manejo normal
    handler.next(err);
  }
}

/// Clase auxiliar para manejar peticiones pendientes durante la reautenticación
class _PendingRequest {
  final RequestOptions requestOptions;
  final Completer<Response> completer;

  _PendingRequest({
    required this.requestOptions,
    required this.completer,
  });
}

/// Backend local (XAMPP): `H:\xampp\htdocs\mvc\` → `http://<host>/mvc/api/v2/`
/// Producción: `https://web.fullvendor.com/api/v2/`
///
/// - Release / perfil: siempre producción.
/// - Debug iOS/iPad: producción por defecto (en un iPad físico `127.0.0.1`
///   es el propio dispositivo y falla con "Failed host lookup"/dominio).
/// - Debug Android emulador: `10.0.2.2` → XAMPP del PC.
/// - XAMPP en LAN: `flutter run --dart-define=API_HOST=192.168.x.x`
/// - Forzar prod en debug: `--dart-define=USE_PROD_API=true`
String get _apiBaseUrl {
  const forceProd = bool.fromEnvironment('USE_PROD_API', defaultValue: false);
  if (!kDebugMode || forceProd) {
    return 'https://web.fullvendor.com/api/v2/';
  }

  const overrideHost = String.fromEnvironment('API_HOST');
  if (overrideHost.isNotEmpty) {
    return 'https://web.fullvendor.com/api/v2/'; //'http://$overrideHost/mvc/api/v2/';
  }

  // iPhone/iPad (incl. físico): no usar 127.0.0.1 — no resuelve al Mac.
  if (isIOSPlatform) {
    return 'https://web.fullvendor.com/api/v2/';
  }

  final host = isAndroidPlatform ? '10.0.2.2' : '127.0.0.1';
  return 'https://web.fullvendor.com/api/v2/'; //'http://$host/mvc/api/v2/';
}

String get baseUrl => _apiBaseUrl;
String get sbaseUrl => _apiBaseUrl;
String get ssbaseUrl => _apiBaseUrl;

/// MobileSync y resto de API móvil (`/api/v3/`).
String get baseUrlV3 =>
    _apiBaseUrl.replaceFirst(RegExp(r'/api/v2/?$'), '/api/v3/');

/// Hosts legacy que ya no se usan (redirigir / bloquear).
bool _isLegacyApiHost(String host) {
  final h = host.toLowerCase();
  return h.contains('birdviewmall.com') ||
      h == 'test.birdviewmall.com' ||
      h.endsWith('.birdviewmall.com');
}

/// Reescribe URLs absolutas legacy → base actual (path + query).
Uri _rewriteLegacyApiUri(Uri uri) {
  if (!_isLegacyApiHost(uri.host)) return uri;
  final current = Uri.parse(baseUrl);
  // uri.path suele ser /api/v2/company-chat/... ; base ya incluye /api/v2/
  var path = uri.path;
  const marker = '/api/v2/';
  if (path.contains(marker)) {
    path = path.substring(path.indexOf(marker) + marker.length);
  }
  if (path.startsWith('/')) path = path.substring(1);
  return current.replace(
    path: '${current.path}$path'.replaceAll('//', '/'),
    query: uri.hasQuery ? uri.query : null,
  );
}

String token = '';
String deviceDetails = '';
String versionName = '1.0.0';
String versionCode = '1';

// DatabaseHelper es estático, no necesita instancia

class Apis {
  static final Apis _instance = Apis._internal();

  static Apis get instance => _instance;

  Apis._internal() {
    dio.options.baseUrl = baseUrl;
    dio.options.sendTimeout = const Duration(seconds: 30);
    dio.options.connectTimeout = const Duration(seconds: 30);
//    dio.options.receiveTimeout = const Duration(seconds: 7);

    // Primero: forzar host actual (nunca birdviewmall)
    dio.interceptors.add(_ApiBaseUrlInterceptor());
    // Luego: reautenticación automática
    dio.interceptors.add(AuthInterceptor());
    print('🌐 Apis baseUrl=$baseUrl');
  }

  factory Apis() {
    return _instance;
  }

  final Dio dio = Dio(BaseOptions(
    baseUrl: _apiBaseUrl,
    connectTimeout:
        const Duration(seconds: 30), // Aumentado de 10 a 30 segundos
    receiveTimeout: const Duration(seconds: 60), // Mantenido en 60 segundos
    sendTimeout: const Duration(seconds: 30), // Aumentado de 10 a 30 segundos
    headers: const {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    },
    // Login y varias rutas del API pueden devolver 301/302 (slash / host).
    followRedirects: true,
    maxRedirects: 5,
    validateStatus: (status) => status != null && status < 500,
  ));

  String basehttp() {
    return ssbaseUrl;
  }

  /// UUID estándar (avatar /api/v2/images/{id}). No confundir con rutas tipo `foto.jpg`.
  static final RegExp _imageUuidRe = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  /// Placeholder 1x1 (~70 bytes) que el sync guardaba al fallar: se ve como cuadro verde.
  static bool isPlaceholderImageBytes(Uint8List? bytes) {
    if (bytes == null || bytes.isEmpty) return true;
    return bytes.length < 200;
  }

  static Uint8List? _coerceImageBytes(dynamic data) {
    // En web hay que COPIAR: el ArrayBuffer de XHR se puede detachar
    // y Image.memory falla en silencio → placeholder.
    if (data is Uint8List) return Uint8List.fromList(data);
    if (data is List<int>) return Uint8List.fromList(data);
    if (data is ByteBuffer) {
      return Uint8List.fromList(data.asUint8List());
    }
    return null;
  }

  /// Arma URL de imagen sin duplicar `/api/v2/` (baseUrl ya lo incluye).
  ///
  /// Por defecto usa **`public/images/{uuid}`** (sin token, CORS abierto) para
  /// Chrome/PWA/`Image.network`. Con [authenticated]=true usa `images/{uuid}`.
  static String resolveImageFullUrl(
    String imageUrl, {
    bool authenticated = false,
  }) {
    final trimmed = imageUrl.trim();
    if (trimmed.isEmpty) return trimmed;

    final base = baseUrl.endsWith('/') ? baseUrl : '$baseUrl/';
    final imagesPrefix = authenticated ? 'images' : 'public/images';

    String toPublicImagesPath(String rest) {
      // images/uuid(.ext) | public/images/uuid | uuid → {imagesPrefix}/uuid
      var p = rest;
      if (p.startsWith('/')) p = p.substring(1);
      if (p.startsWith('api/v2/')) p = p.substring('api/v2/'.length);
      if (p.startsWith('public/images/')) {
        p = p.substring('public/images/'.length);
      } else if (p.startsWith('images/')) {
        p = p.substring('images/'.length);
      }
      // uuid.webp → uuid
      final dot = p.lastIndexOf('.');
      if (dot > 0) {
        final maybeUuid = p.substring(0, dot);
        final ext = p.substring(dot + 1).toLowerCase();
        if (_imageUuidRe.hasMatch(maybeUuid) &&
            const ['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'avif']
                .contains(ext)) {
          p = maybeUuid;
        }
      }
      // uuid_90 (miniatura)
      final scaled = RegExp(
        r'^([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})_([0-9]+)$',
      ).firstMatch(p);
      if (scaled != null) {
        return '$imagesPrefix/${scaled.group(1)}_${scaled.group(2)}';
      }
      if (_imageUuidRe.hasMatch(p)) {
        return '$imagesPrefix/$p';
      }
      // logo / no-image / otras: seguir en images/ (ya públicas en API)
      if (!p.startsWith('images/') && !p.startsWith('public/images/')) {
        return 'images/$p';
      }
      return p;
    }

    // Endpoint por producto: no reescribir.
    if (trimmed.contains('public/products/') && trimmed.contains('/image')) {
      if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
        return trimmed;
      }
      final p = trimmed.startsWith('/') ? trimmed.substring(1) : trimmed;
      final rest = p.startsWith('api/v2/') ? p.substring('api/v2/'.length) : p;
      return '$base$rest';
    }

    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      try {
        final uri = Uri.parse(trimmed);
        var path = uri.path;
        const marker = '/api/v2/';
        String rest;
        if (path.contains(marker)) {
          rest = path.substring(path.indexOf(marker) + marker.length);
        } else if (path.contains('/images/')) {
          rest = path.substring(path.indexOf('/images/') + 1);
        } else {
          return trimmed;
        }
        final newPath = toPublicImagesPath(rest);
        final baseUri = Uri.parse(base);
        final basePath =
            baseUri.path.endsWith('/') ? baseUri.path : '${baseUri.path}/';
        return baseUri
            .replace(
              path: '$basePath$newPath',
              query: uri.hasQuery ? uri.query : null,
            )
            .toString();
      } catch (_) {
        return trimmed;
      }
    }

    var path = trimmed;
    if (path.startsWith('/')) path = path.substring(1);
    if (path.startsWith('api/v2/')) {
      path = path.substring('api/v2/'.length);
    }
    if (_imageUuidRe.hasMatch(path) ||
        path.startsWith('images/') ||
        path.startsWith('public/images/') ||
        RegExp(r'^[0-9a-fA-F-]{36}_[0-9]+').hasMatch(path)) {
      path = toPublicImagesPath(path);
    }
    return '$base$path';
  }

  /// Obtiene una imagen desde una URL relativa o absoluta
  /// Completa la URL con baseUrl y envía el token de autenticación.
  /// En web, si falla con auth (CORS), reintenta sin Authorization.
  Future<Uint8List?> getImage(String imageUrl) async {
    final fullUrl = resolveImageFullUrl(imageUrl);
    if (fullUrl.isEmpty) return null;

    print('🖼️ Obteniendo imagen desde: $fullUrl (raw=$imageUrl)');

    Future<Uint8List?> fetch({required bool withAuth}) async {
      final headers = <String, dynamic>{
        'Accept': 'image/*,*/*',
      };
      if (withAuth) {
        final t = fullvendorsalesmanSharedPref.instance.token;
        if (t.isNotEmpty) headers['Authorization'] = 'Bearer $t';
      }
      final response = await dio.get(
        fullUrl,
        options: Options(
          headers: headers,
          responseType: ResponseType.bytes,
          followRedirects: true,
          validateStatus: (s) => s != null && s < 500,
        ),
      );
      if (response.statusCode == 200 && response.data != null) {
        final imageBytes = _coerceImageBytes(response.data);
        if (imageBytes == null || isPlaceholderImageBytes(imageBytes)) {
          print(
              '⚠️ Imagen inválida/pequeña (${imageBytes?.length ?? 0} B), se ignora');
          return null;
        }
        print('✅ Imagen obtenida: ${imageBytes.length} bytes (auth=$withAuth)');
        return imageBytes;
      }
      print('❌ Imagen HTTP ${response.statusCode} (auth=$withAuth)');
      return null;
    }

    try {
      final withAuth = await fetch(withAuth: true);
      if (withAuth != null) return withAuth;
      // Chrome/CORS: a veces el header Authorization bloquea; reintentar público.
      if (kIsWeb) {
        print('🔄 Reintento imagen sin Authorization (web)...');
        return await fetch(withAuth: false);
      }
      return null;
    } on DioException catch (e) {
      print('❌ DioException imagen: $e');
      if (kIsWeb) {
        try {
          print('🔄 Reintento imagen sin Authorization tras error...');
          return await fetch(withAuth: false);
        } catch (e2) {
          print('❌ Reintento imagen falló: $e2');
        }
      }
      return null;
    } catch (e) {
      print('❌ Error inesperado al obtener imagen: $e');
      return null;
    }
  }

  /// Variable estática para evitar múltiples verificaciones simultáneas
  static bool _isVerifyingToken = false;
  static DateTime? _lastTokenVerification;
  static const Duration _tokenVerificationCache = Duration(minutes: 5);

  /// Durante sync masivo: no volver a pegarle a category/catalog entre cada GET.
  static bool skipTokenVerifyDuringSync = false;

  /// Marca el token como recien validado (p. ej. tras refreshLogin al inicio del sync).
  void markTokenVerified() {
    _lastTokenVerification = DateTime.now();
  }

  /// Verifica el token haciendo una petición GET a categorías
  /// Si el token es inválido, ejecuta el proceso de login completo
  Future<bool> _verifyTokenAndRefreshIfNeeded() async {
    if (skipTokenVerifyDuringSync &&
        fullvendorsalesmanSharedPref.instance.token.isNotEmpty) {
      return true;
    }

    // Evitar múltiples verificaciones simultáneas
    if (_isVerifyingToken) {
      // Esperar sin spamear logs (muchas peticiones en paralelo al abrir Home)
      int attempts = 0;
      while (_isVerifyingToken && attempts < 50) {
        await Future.delayed(const Duration(milliseconds: 100));
        attempts++;
      }
      return true;
    }

    // Verificar si ya se verificó recientemente (cache de 5 minutos)
    if (_lastTokenVerification != null) {
      final timeSinceLastVerification =
          DateTime.now().difference(_lastTokenVerification!);
      if (timeSinceLastVerification < _tokenVerificationCache) {
        print(
            '✅ Token verificado recientemente (${timeSinceLastVerification.inSeconds}s), omitiendo verificación');
        return true;
      }
    }

    _isVerifyingToken = true;
    try {
      print('🔍 Verificando validez del token...');

      // Hacer una petición GET a categorías para verificar el token
      // Usar dio.get directamente para evitar el interceptor y bucles infinitos
      final currentToken = fullvendorsalesmanSharedPref.instance.token;
      if (currentToken.isEmpty) {
        print('❌ No hay token disponible, ejecutando login...');
        final loginSuccess = await refreshLogin();
        _isVerifyingToken = false;
        return loginSuccess;
      }

      // Verificación de token con category/catalog
      final response = await dio.get(
        '${baseUrl}category/catalog',
        options: Options(
          headers: {
            "Authorization": "Bearer $currentToken",
            "Accept": "application/json",
          },
          contentType: 'application/json',
          followRedirects: true,
          responseType: ResponseType.json,
          validateStatus: (status) => status != null && status < 500,
        ),
      );

      dynamic responseData = response.data;
      bool isUnauthenticated = false;
      String? errorMessage;
      int? statusCode = response.statusCode;

      // 401/403 suelen indicar token inválido o sin sesión en APIs Laravel/Sanctum
      if (statusCode == 401 || statusCode == 403) {
        isUnauthenticated = true;
      }

      // Verificar si la respuesta indica que el usuario no está autenticado
      if (responseData is Map) {
        errorMessage = responseData['message']?.toString() ??
            responseData['error']?.toString() ??
            responseData['msg']?.toString();
        if (errorMessage != null) {
          final lowerMessage = errorMessage.toLowerCase();
          isUnauthenticated = isUnauthenticated ||
              lowerMessage.contains('usuario no autenticado') ||
              lowerMessage.contains('no autenticado') ||
              lowerMessage.contains('unauthorized') ||
              lowerMessage.contains('forbidden') ||
              lowerMessage.contains('unauthenticated');
        }
      } else if (responseData is String) {
        final lowerMessage = responseData.toLowerCase();
        isUnauthenticated = isUnauthenticated ||
            lowerMessage.contains('usuario no autenticado') ||
            lowerMessage.contains('no autenticado') ||
            lowerMessage.contains('unauthorized') ||
            lowerMessage.contains('forbidden') ||
            lowerMessage.contains('unauthenticated');
      }

      if (isUnauthenticated) {
        print('❌ Token inválido detectado (status=$statusCode): $errorMessage');
        print('🔄 Ejecutando proceso de login completo...');

        // Ejecutar el proceso de login completo
        final loginSuccess = await refreshLogin();

        if (loginSuccess) {
          print('✅ Login exitoso, token actualizado');
          _lastTokenVerification = DateTime.now();
          return true;
        } else {
          print('❌ No se pudo refrescar el login');
          return false;
        }
      } else {
        // Token válido (o endpoint respondió sin error de auth)
        print('✅ Token válido (status=$statusCode)');
        _lastTokenVerification = DateTime.now();
        return true;
      }
    } on DioException catch (e) {
      print('⚠️ Error al verificar token: $e');

      // Verificar si es un error de autenticación
      bool isUnauthenticated = false;
      if (e.response != null) {
        final statusCode = e.response?.statusCode;
        if (statusCode == 401 || statusCode == 403) {
          isUnauthenticated = true;
        }

        final responseData = e.response?.data;
        if (responseData is Map) {
          final errorMessage = responseData['message']?.toString() ??
              responseData['error']?.toString() ??
              responseData['msg']?.toString();
          if (errorMessage != null) {
            final lowerMessage = errorMessage.toLowerCase();
            isUnauthenticated = isUnauthenticated ||
                lowerMessage.contains('usuario no autenticado') ||
                lowerMessage.contains('no autenticado') ||
                lowerMessage.contains('unauthorized') ||
                lowerMessage.contains('forbidden') ||
                lowerMessage.contains('unauthenticated');
          }
        }
      }

      if (isUnauthenticated) {
        print('🔄 Error de autenticación detectado, ejecutando login...');
        try {
          final loginSuccess = await refreshLogin();
          if (loginSuccess) {
            _lastTokenVerification = DateTime.now();
            return true;
          }
        } catch (refreshError) {
          print('❌ Error al refrescar login: $refreshError');
        }
        return false;
      }

      // Errores de red / 404 / etc.: no invalidar el token; continuar
      print('⚠️ Verificación no concluyente, se reutiliza el token actual');
      return true;
    } catch (e) {
      print('⚠️ Error inesperado al verificar token: $e');
      // En caso de error de red u otro error, intentar refresh de login
      print('🔄 Intentando refresh de login por precaución...');
      try {
        final loginSuccess = await refreshLogin();
        if (loginSuccess) {
          _lastTokenVerification = DateTime.now();
          return true;
        }
      } catch (refreshError) {
        print('❌ Error al refrescar login: $refreshError');
      }
      return false;
    } finally {
      _isVerifyingToken = false;
    }
  }

  Future<dynamic> delete(
    String path, {
    Map<String, dynamic>? queryParameters,
    dynamic data,
  }) async {
    // Verificar token antes de hacer la petición (excepto para login)
    if (!path.toLowerCase().contains('login')) {
      await _verifyTokenAndRefreshIfNeeded();
    }

    //queryParameters?['language_id'] = LoginDataModel.instance.info?.languageId;
    print("Positing json data to server path :'$baseUrl$path");
    print(jsonEncode(data));
    try {
      final response = await dio.delete(
        '$baseUrl$path',
        //  queryParameters: queryParameters,
        options: Options(
          headers: {
            "Authorization":
                "Bearer ${fullvendorsalesmanSharedPref.instance.token}"
          },
          contentType: 'application/json',
          followRedirects: true,
          responseType: ResponseType.json,
        ),
        data: jsonEncode(data),
      );
      dynamic responseData = response.data;
      print(jsonEncode(responseData));
      return responseData;
    } on DioException catch (e) {
      if (e.response != null) {
        dynamic data = e.response?.data;
        print(jsonEncode(data));
        return data;
      } else {
        rethrow;
      }
    } on Exception catch (_) {
      rethrow;
    }
  }

  Future<dynamic> put(
    String path, {
    Map<String, dynamic>? queryParameters,
    dynamic data,
  }) async {
    // Verificar token antes de hacer la petición (excepto para login)
    if (!path.toLowerCase().contains('login')) {
      await _verifyTokenAndRefreshIfNeeded();
    }

    //queryParameters?['language_id'] = LoginDataModel.instance.info?.languageId;
    print("Positing json data to server path :'$baseUrl$path");
    print(jsonEncode(data));
    try {
      final response = await dio.put(
        '$baseUrl$path',
        //  queryParameters: queryParameters,
        options: Options(
          headers: {
            "Authorization":
                "Bearer ${fullvendorsalesmanSharedPref.instance.token}"
          },
          contentType: 'application/json',
          followRedirects: true,
          responseType: ResponseType.json,
        ),
        data: jsonEncode(data),
      );
      dynamic responseData = response.data;
      print(jsonEncode(responseData));
      return responseData;
    } on DioException catch (e) {
      if (e.response != null) {
        dynamic data = e.response?.data;
        print(jsonEncode(data));
        return data;
      } else {
        rethrow;
      }
    } on Exception catch (_) {
      rethrow;
    }
  }

  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    dynamic data,
    bool retried = false,
  }) async {
    // Verificar token antes de hacer la petición (excepto para login)
    if (!path.toLowerCase().contains('login')) {
      await _verifyTokenAndRefreshIfNeeded();
    }

    final authToken = fullvendorsalesmanSharedPref.instance.token;
    // Path absoluto o relativo; nunca dejar host legacy (birdviewmall)
    final requestUrl = path.startsWith('http://') || path.startsWith('https://')
        ? _rewriteLegacyApiUri(Uri.parse(path)).toString()
        : '$baseUrl$path';
    print("Getting json data from server path :'$requestUrl");
    print(
        '🔑 Token presente: ${authToken.isNotEmpty} (len=${authToken.length})');
    try {
      // Alinear baseUrl Dio en cada GET (por si el singleton quedó con host viejo)
      dio.options.baseUrl = baseUrl;
      final response = await dio.get(
        requestUrl,
        queryParameters: queryParameters,
        options: Options(
          headers: {
            "Authorization": "Bearer $authToken",
            "Accept": "application/json",
          },
          contentType: 'application/json',
          followRedirects: true,
          responseType: ResponseType.json,
        ),
        data: data != null ? jsonEncode(data) : null,
      );
      dynamic responseData = response.data;

      // Verificar si la respuesta contiene un error de autenticación
      if (responseData is Map) {
        final message = responseData['message']?.toString() ??
            responseData['error']?.toString() ??
            responseData['msg']?.toString();
        if (message != null) {
          final lowerMessage = message.toLowerCase();
          if (lowerMessage.contains('usuario no autenticado') ||
              lowerMessage.contains('no autenticado') ||
              lowerMessage.contains('unauthorized') ||
              lowerMessage.contains('unauthenticated') ||
              lowerMessage == 'forbidden') {
            if (!retried) {
              print('🔄 Auth error en GET ($message), refrescando token...');
              _lastTokenVerification = null;
              final ok = await refreshLogin();
              if (ok) {
                return get(path,
                    queryParameters: queryParameters,
                    data: data,
                    retried: true);
              }
            }
            throw DioException(
              requestOptions: response.requestOptions,
              response: Response(
                requestOptions: response.requestOptions,
                statusCode: 401,
                data: responseData,
              ),
              type: DioExceptionType.badResponse,
            );
          }
        }

        // Respuesta envoltorio { data: ... }
        if (responseData.containsKey('data')) {
          print(jsonEncode(responseData['data']));
          return responseData['data'];
        }
        // Algunos endpoints devuelven el payload directamente
        return responseData;
      }

      // Lista u otro tipo directo
      return responseData;
    } on DioException catch (e) {
      if (e.response != null) {
        dynamic errData = e.response?.data;
        print(jsonEncode(errData));

        final statusCode = e.response?.statusCode;
        final message = errData is Map
            ? (errData['message']?.toString() ??
                errData['error']?.toString() ??
                errData['msg']?.toString())
            : errData?.toString();
        final lowerMessage = message?.toLowerCase() ?? '';
        final isAuthError = statusCode == 401 ||
            statusCode == 403 ||
            lowerMessage.contains('usuario no autenticado') ||
            lowerMessage.contains('no autenticado') ||
            lowerMessage.contains('unauthorized') ||
            lowerMessage.contains('unauthenticated') ||
            lowerMessage == 'forbidden';

        if (isAuthError && !retried) {
          print('🔄 DioException auth en GET, refrescando token...');
          _lastTokenVerification = null;
          final ok = await refreshLogin();
          if (ok) {
            return get(path,
                queryParameters: queryParameters, data: data, retried: true);
          }
        }

        if (isAuthError) {
          rethrow;
        }

        // No devolver el mapa de error como si fuera data válida
        return null;
      } else {
        rethrow;
      }
    } on Exception catch (_) {
      rethrow;
    }
  }

  Future<dynamic> post(
    String path, {
    Map<String, dynamic>? queryParameters,
    dynamic data,
  }) async {
    // Verificar token antes de hacer la petición (excepto para login)
    if (!path.toLowerCase().contains('login')) {
      await _verifyTokenAndRefreshIfNeeded();
    }
    // Leer token DESPUÉS del refresh para no enviar uno viejo
    final token = fullvendorsalesmanSharedPref.instance.token;

    //queryParameters?['language_id'] = LoginDataModel.instance.info?.languageId;
    print("Positing json data to server path :'$baseUrl$path");
    print(jsonEncode(data));
    try {
      final response = await dio.post(
        '$baseUrl$path',
        queryParameters: queryParameters,
        options: Options(
          headers: {
            'Authorization': 'Bearer $token',
            'Accept': 'application/json',
          },
          contentType: 'application/json',
          followRedirects: true,
          responseType: ResponseType.json,
        ),
        data: jsonEncode(data),
      );
      dynamic responseData = response.data;

      // Verificar si la respuesta contiene un error de autenticación
      if (responseData is Map<String, dynamic>) {
        final message = responseData['message']?.toString() ??
            responseData['error']?.toString() ??
            responseData['msg']?.toString();
        if (message != null) {
          final lowerMessage = message.toLowerCase();
          if (lowerMessage.contains('usuario no autenticado') ||
              lowerMessage.contains('no autenticado') ||
              lowerMessage.contains('unauthorized')) {
            // Lanzar DioException para que el interceptor lo capture
            throw DioException(
              requestOptions: response.requestOptions,
              response: Response(
                requestOptions: response.requestOptions,
                statusCode: 401,
                data: responseData,
              ),
              type: DioExceptionType.badResponse,
            );
          }
        }
      }

      print(jsonEncode(responseData));
      return responseData;
    } on DioException catch (e) {
      if (e.response != null) {
        dynamic data = e.response?.data;
        print(jsonEncode(data));

        // Verificar si es un error de autenticación
        if (data is Map<String, dynamic>) {
          final message = data['message']?.toString() ??
              data['error']?.toString() ??
              data['msg']?.toString();
          if (message != null) {
            final lowerMessage = message.toLowerCase();
            if (lowerMessage.contains('usuario no autenticado') ||
                lowerMessage.contains('no autenticado') ||
                lowerMessage.contains('unauthorized')) {
              // Re-lanzar para que el interceptor lo maneje
              rethrow;
            }
          }
        }

        return data;
      } else {
        rethrow;
      }
    } on Exception catch (_) {
      rethrow;
    }
  }

  /// Envía una nueva orden al servidor (POST order/create).
  /// Usa el mismo dio y token que el resto de la app (refresh incluido).
  /// Lanza en 4xx/5xx para que el caller pueda mostrar el mensaje (ej. 403 Forbidden).
  Future<dynamic> createOrder(Map<String, dynamic> orderJson) async {
    await ensureFreshToken();
    final authToken = fullvendorsalesmanSharedPref.instance.token.isNotEmpty
        ? fullvendorsalesmanSharedPref.instance.token
        : token;
    if (authToken.isEmpty) {
      throw Exception('Error getting token');
    }

    final response = await dio.post(
      '${baseUrl}order/',
      options: Options(
        headers: {'Authorization': 'Bearer $authToken'},
        contentType: 'application/json',
        responseType: ResponseType.json,
        validateStatus: (status) =>
            status != null && status >= 200 && status < 300,
      ),
      data: orderJson,
    );

    if (response.statusCode == 200 || response.statusCode == 201) {
      clearOrdersCache();
      return response.data;
    }
    throw DioException(
      requestOptions: response.requestOptions,
      response: response,
      message: response.statusMessage ?? 'Order create failed',
    );
  }

  /// Obtiene un producto por ID (GET product/{id})
  Future<Products?> getProductById(int productId) async {
    try {
      await _verifyTokenAndRefreshIfNeeded();
      final authToken = fullvendorsalesmanSharedPref.instance.token;
      final response = await dio.get(
        '${baseUrl}product/$productId',
        options: Options(
          headers: {
            'Authorization': 'Bearer $authToken',
            'Accept': 'application/json',
          },
          contentType: 'application/json',
          responseType: ResponseType.json,
        ),
      );
      final data = response.data;
      Map<String, dynamic>? map;
      if (data is Map) {
        final raw = data['data'] ?? data['product'] ?? data;
        if (raw is Map) {
          map = Map<String, dynamic>.from(raw);
        }
      }
      if (map == null) return null;
      return Products.fromJson(map);
    } catch (e) {
      print('❌ Error getProductById($productId): $e');
      return null;
    }
  }

  /// Cache de orderListCompany (la API legacy no pagina).
  List<Order>? _cachedCompanyOrders;

  int _resolveUserId() {
    final fromProfile = GlobalVariables().profile?.id ?? 0;
    if (fromProfile > 0) return fromProfile;
    return fullvendorsalesmanSharedPref.instance.userId ?? 0;
  }

  int _resolveLanguageId() {
    final fromProfile = GlobalVariables().profile?.languageId ?? 0;
    if (fromProfile > 0) return fromProfile;
    return 1;
  }

  /// Rango del mes en curso (local): [inicio, fin).
  (DateTime, DateTime) _currentMonthRange() {
    final now = DateTime.now();
    final from = DateTime(now.year, now.month, 1);
    final to = DateTime(now.year, now.month + 1, 1);
    return (from, to);
  }

  /// Rango de últimos [days] días (local): [inicio, fin).
  (DateTime, DateTime) _lastDaysRange(int days) {
    final now = DateTime.now();
    final startToday = DateTime(now.year, now.month, now.day);
    final from = startToday.subtract(Duration(days: days));
    final to = startToday.add(const Duration(days: 1));
    return (from, to);
  }

  /// POST app-salesman/orderListSeller — seller + mes o últimos [days] días.
  Future<List<Order>> _fetchOrderListCompany({
    DateTime? fromDate,
    DateTime? toDate,
    int? days,
  }) async {
    final companyId = _resolveCompanyId();
    final userId = _resolveUserId();
    final languageId = _resolveLanguageId();
    final apiKey = fullvendorsalesmanSharedPref.instance.appSalesmanApiKey;
    final range = (days != null && days > 0)
        ? _lastDaysRange(days)
        : ((fromDate != null && toDate != null)
            ? (fromDate, toDate)
            : _currentMonthRange());

    if (companyId <= 0) {
      throw Exception('company_id required for orderListSeller');
    }
    if (userId <= 0) {
      throw Exception('user_id required for orderListSeller');
    }

    // Resolver seller_id antes del POST (validación local + body API)
    var sellerId = await getSellerIdByUserId(userId) ?? 0;

    final url = '${baseUrl}app-salesman/orderListSeller';
    print('📦 orderListSeller company=$companyId user=$userId seller=$sellerId '
        'from=${_ymd(range.$1)} to=${_ymd(range.$2)} '
        'days=${days ?? 0}');

    final headers = <String, dynamic>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    };
    if (apiKey.isNotEmpty) {
      headers['x-api-key'] = apiKey;
    }

    final body = <String, dynamic>{
      'language_id': languageId,
      'user_id': userId,
      'company_id': companyId,
      if (sellerId > 0) 'seller_id': sellerId,
      if (days != null && days > 0) 'days': days,
    };

    final response = await dio.post(
      url,
      data: body,
      options: Options(
        headers: headers,
        contentType: 'application/json',
        responseType: ResponseType.json,
        extra: {'skipAuthRefresh': true},
      ),
    );

    final responseData = response.data;
    print(
        '📦 orderListSeller status=${response.statusCode} type=${responseData.runtimeType}');

    if (responseData is! Map) {
      if (responseData is List) {
        final parsed = responseData
            .whereType<Map>()
            .map((e) => Order.fromJson(Map<String, dynamic>.from(e)))
            .where((o) => _orderMatchesFilters(
                  o,
                  sellerId: sellerId > 0 ? sellerId : null,
                  fromDate: range.$1,
                  toDate: range.$2,
                ))
            .toList();
        await saveOrdersToDatabase(
          parsed,
          replaceSellerId: sellerId > 0 ? sellerId : null,
          replaceMonthFrom: range.$1,
          replaceMonthTo: range.$2,
        );
        return parsed;
      }
      return [];
    }

    final map = Map<String, dynamic>.from(responseData);
    final status = '${map['status'] ?? ''}';
    if (status == '0' || map['success'] == false || map['error'] == true) {
      final msg = map['message']?.toString() ??
          map['error']?.toString() ??
          'orderListSeller failed';
      final lower = msg.toLowerCase();
      // Sin órdenes / sin seller → lista vacía (no tumbar Sales con excepción).
      if (lower.contains('no order') ||
          lower.contains('no se encontraron') ||
          lower.contains('seller_not_found') ||
          lower.contains('no se encontró vendedor') ||
          lower.contains('seller not found')) {
        print('ℹ️ orderListSeller vacío: $msg');
        // Limpiar cache del seller/rango para no mostrar órdenes viejas
        if (sellerId > 0) {
          await saveOrdersToDatabase(
            const [],
            replaceSellerId: sellerId,
            replaceMonthFrom: range.$1,
            replaceMonthTo: range.$2,
          );
        }
        return [];
      }
      print('❌ orderListSeller business error: $msg');
      throw DioException(
        requestOptions: response.requestOptions,
        response: response,
        message: msg,
        type: DioExceptionType.badResponse,
      );
    }

    final rawList = map['order_list'] ?? map['data'] ?? map['orders'];
    final responseSellerId = int.tryParse('${map['seller_id'] ?? ''}') ?? 0;
    if (responseSellerId > 0) {
      sellerId = responseSellerId;
    }
    if (sellerId <= 0) {
      sellerId = await getSellerIdByUserId(userId) ?? 0;
    }

    final orders = <Order>[];
    var skippedSeller = 0;
    var skippedDate = 0;
    if (rawList is List) {
      for (final item in rawList) {
        if (item is! Map) continue;
        final orderMap = Map<String, dynamic>.from(item);
        var rowSeller = int.tryParse('${orderMap['seller_id'] ?? ''}') ?? 0;
        // Solo aceptar órdenes del seller; no inventar seller_id en filas ajenas.
        if (sellerId > 0) {
          if (rowSeller <= 0) {
            orderMap['seller_id'] = sellerId;
            rowSeller = sellerId;
          } else if (rowSeller != sellerId) {
            skippedSeller++;
            continue;
          }
        }
        final order = Order.fromJson(orderMap);
        final created = order.created?.toLocal();
        if (created == null ||
            created.isBefore(range.$1) ||
            !created.isBefore(range.$2)) {
          skippedDate++;
          continue;
        }
        orders.add(order);
      }
    }
    print('✅ orderListSeller: ${orders.length} órdenes '
        '(seller=$sellerId skipSeller=$skippedSeller skipDate=$skippedDate)');
    try {
      await saveOrdersToDatabase(
        orders,
        replaceSellerId: sellerId > 0 ? sellerId : null,
        replaceMonthFrom: range.$1,
        replaceMonthTo: range.$2,
      );
    } catch (e) {
      print('⚠️ No se pudieron guardar órdenes en BD: $e');
    }
    return orders;
  }

  /// Guarda órdenes en SQLite. Si [replaceSellerId] + rango de mes, reemplaza
  /// solo las de ese vendedor en el mes (borra viejas / de otros meses del seller).
  /// En app salesman la tabla solo debe tener el seller logueado (mes actual).
  Future<void> saveOrdersToDatabase(
    List<Order> orders, {
    int? replaceSellerId,
    DateTime? replaceMonthFrom,
    DateTime? replaceMonthTo,
  }) async {
    await SyncDatabase.ensureCompanyOrdersTable();
    final db = await SyncDatabase.database;
    await db.transaction((txn) async {
      if (replaceSellerId != null && replaceSellerId > 0) {
        // App salesman = un seller: vaciar tabla y dejar solo el mes sincronizado.
        final pruned = await txn.delete('company_orders');
        print('🗑️ company_orders: vaciada ($pruned filas) antes de insertar '
            'seller=$replaceSellerId (mes)');
      } else if (replaceMonthFrom != null && replaceMonthTo != null) {
        await txn.delete(
          'company_orders',
          where: 'substr(created, 1, 10) >= ? AND substr(created, 1, 10) < ?',
          whereArgs: [_ymd(replaceMonthFrom), _ymd(replaceMonthTo)],
        );
      }

      final batch = txn.batch();
      for (final order in orders) {
        final id = order.orderId;
        if (id == null) continue;
        // Preferir Y-m-d H:i:s para filtros SQL por mes (substr 1..10).
        final createdSql =
            order.created == null ? null : _ymdHms(order.created!.toLocal());
        final updatedSql =
            order.updated == null ? null : _ymdHms(order.updated!.toLocal());
        batch.insert(
          'company_orders',
          {
            'order_id': id,
            'order_number': order.orderNumber,
            'customer_id': order.customerId,
            'seller_id': order.sellerId,
            'total': order.displayTotal,
            'status_id': order.statusId,
            'created': createdSql,
            'updated': updatedSql,
            'json': jsonEncode(order.toJson()),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
    print('💾 ${orders.length} órdenes guardadas en company_orders');
  }

  String _ymdHms(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} '
        '${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
  }

  /// Upsert de un producto sin borrar el resto (sync parcial MobileSync).
  Future<void> upsertProductLocal(Products product) async {
    final db = await SyncDatabase.database;
    final id = product.proId ?? 0;
    if (id <= 0) return;
    await db.insert(
      'products',
      {
        'pro_id': id,
        'product_id': product.productId ?? 0,
        'language_id': product.languageId ?? 0,
        'company_id': product.companyId ?? 0,
        'warehouse_user_id': product.warehouseUserId ?? 0,
        'sku': product.sku ?? '',
        'name': product.name ?? '',
        'sale_price': product.salePrice ?? '',
        'purchase_price': product.purchasePrice ?? '',
        'category_id': product.categoryId ?? '',
        'barcode': product.barcode ?? '',
        'barcode_images': product.barcodeImages ?? '',
        'tags': product.tags ?? '',
        'descriptions': product.descriptions ?? '',
        'unit_type': product.unitType ?? '',
        'stock': product.stock ?? 0.0,
        'minimum_stock': product.minimumStock ?? 0.0,
        'notify_minimum_stock': product.notifyMinimumStock ?? 0,
        'currency_type': product.currencyType ?? '',
        'fob_price': product.fobPrice ?? 0.0,
        'locations': product.locations ?? '',
        'created_by': product.createdBy ?? '',
        'created_on': product.createdOn?.toIso8601String() ?? '',
        'modified_on': product.modifiedOn?.toIso8601String() ?? '',
        'status': product.status ?? 1,
        // Guardar uuid en Img/imgURL (viene de default_image_id en fromJson).
        'Img': (product.img ?? product.imgURL ?? '').trim(),
        'imgURL': (product.imgURL ?? product.img ?? '').trim(),
        'simgURL': product.simgURL ?? '',
        'id_kor': product.idKor ?? '',
        'cat_id': product.catId ?? 0,
        'cats_id': product.catsId ?? '',
        'sell_with_inventory': product.sellWithInventory ?? '',
        'image_updated': product.imageUpdated ?? '',
        'price_reduced': product.priceReduced ?? 0.0,
        'sem_red_hasta': product.semRedHasta ?? '',
        'sem_amarillo_desde': product.semAmarilloDesde ?? '',
        'sem_amarillo_hasta': product.semAmarilloHasta ?? '',
        'sem_verde_desde': product.semVerdeDesde ?? '',
        'sem_verde_hasta': product.semVerdeHasta ?? '',
        'updated_at': product.updatedAt?.toIso8601String() ?? '',
        'deleted_at': product.deletedAt?.toIso8601String() ?? '',
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteProductLocal(int proId) async {
    if (proId <= 0) return;
    final db = await SyncDatabase.database;
    await db.delete('products', where: 'pro_id = ?', whereArgs: [proId]);
  }

  /// Aplica delta de producto (payload slim o GET product/{id}).
  Future<void> applyProductDelta({
    required int entityId,
    required bool deleted,
    Map<String, dynamic>? data,
  }) async {
    if (deleted) {
      await deleteProductLocal(entityId);
      return;
    }
    final full = await getProductById(entityId);
    if (full != null) {
      await upsertProductLocal(full);
      return;
    }
    if (data == null || data.isEmpty) return;
    final db = await SyncDatabase.database;
    final existing =
        await db.query('products', where: 'pro_id = ?', whereArgs: [entityId]);
    final patch = <String, Object?>{
      'pro_id': entityId,
      if (data['company_id'] != null)
        'company_id': int.tryParse('${data['company_id']}') ?? 0,
      if (data['sku'] != null) 'sku': '${data['sku']}',
      if (data['name'] != null) 'name': '${data['name']}',
      if (data['sale_price'] != null) 'sale_price': '${data['sale_price']}',
      if (data['status'] != null)
        'status': int.tryParse('${data['status']}') ?? 1,
      if (data['updated_at'] != null) 'updated_at': '${data['updated_at']}',
    };
    if (existing.isEmpty) {
      await db.insert(
          'products',
          {
            ...patch,
            'product_id': entityId,
            'status': patch['status'] ?? 1,
            'sku': patch['sku'] ?? '',
            'name': patch['name'] ?? '',
            'sale_price': patch['sale_price'] ?? '',
          },
          conflictAlgorithm: ConflictAlgorithm.replace);
    } else {
      await db.update('products', patch,
          where: 'pro_id = ?', whereArgs: [entityId]);
    }
  }

  Future<void> deleteCustomerLocal(int customerId) async {
    if (customerId <= 0) return;
    final db = await SyncDatabase.database;
    await db
        .delete('customers', where: 'customer_id = ?', whereArgs: [customerId]);
  }

  Future<void> applyCustomerDelta({
    required int entityId,
    required bool deleted,
    Map<String, dynamic>? data,
  }) async {
    if (deleted) {
      await deleteCustomerLocal(entityId);
      return;
    }
    if (data == null || data.isEmpty) return;
    final db = await SyncDatabase.database;
    final existing = await db
        .query('customers', where: 'customer_id = ?', whereArgs: [entityId]);
    final patch = <String, Object?>{
      'customer_id': entityId,
      if (data['company_id'] != null)
        'company_id': int.tryParse('${data['company_id']}') ?? 0,
      if (data['name'] != null) 'name': '${data['name']}',
      if (data['email'] != null) 'email': '${data['email']}',
      if (data['phone'] != null) 'phone': '${data['phone']}',
      if (data['status'] != null)
        'customer_status': int.tryParse('${data['status']}') ?? 0,
      if (data['updated_at'] != null) 'modified_at': '${data['updated_at']}',
    };
    if (existing.isEmpty) {
      await db.insert(
        'customers',
        {
          ...patch,
          'name': patch['name'] ?? '',
          'email': patch['email'] ?? '',
          'phone': patch['phone'] ?? '',
          'customer_status': patch['customer_status'] ?? 1,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } else {
      await db.update('customers', patch,
          where: 'customer_id = ?', whereArgs: [entityId]);
    }
  }

  Future<void> deleteCategoryLocal(int catId) async {
    if (catId <= 0) return;
    final db = await SyncDatabase.database;
    await db.delete('categories', where: 'cat_id = ?', whereArgs: [catId]);
  }

  Future<void> applyCategoryDelta({
    required int entityId,
    required bool deleted,
    Map<String, dynamic>? data,
  }) async {
    if (deleted) {
      await deleteCategoryLocal(entityId);
      return;
    }
    if (data == null || data.isEmpty) return;
    final db = await SyncDatabase.database;
    final existing = await db
        .query('categories', where: 'cat_id = ?', whereArgs: [entityId]);
    final patch = <String, Object?>{
      'cat_id': entityId,
      if (data['company_id'] != null)
        'company_id': int.tryParse('${data['company_id']}') ?? 0,
      if (data['category_name'] != null)
        'category_name': '${data['category_name']}',
      if (data['category_status'] != null)
        'category_status': '${data['category_status']}',
      if (data['category_default'] != null)
        'category_default': '${data['category_default']}',
      if (data['updated_at'] != null) 'updated_at': '${data['updated_at']}',
    };
    if (existing.isEmpty) {
      await db.insert(
        'categories',
        {
          ...patch,
          'category_name': patch['category_name'] ?? '',
          'category_status': patch['category_status'] ?? '1',
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } else {
      await db.update('categories', patch,
          where: 'cat_id = ?', whereArgs: [entityId]);
    }
  }

  Future<void> deleteOrderLocal(int orderId) async {
    if (orderId <= 0) return;
    await SyncDatabase.ensureCompanyOrdersTable();
    final db = await SyncDatabase.database;
    await db
        .delete('company_orders', where: 'order_id = ?', whereArgs: [orderId]);
  }

  Future<void> applyOrderDelta({
    required int entityId,
    required bool deleted,
    Map<String, dynamic>? data,
  }) async {
    if (deleted) {
      await deleteOrderLocal(entityId);
      return;
    }
    if (data == null || data.isEmpty) return;
    await SyncDatabase.ensureCompanyOrdersTable();
    final db = await SyncDatabase.database;
    await db.insert(
      'company_orders',
      {
        'order_id': entityId,
        'customer_id': int.tryParse('${data['customer_id']}') ?? 0,
        'total': double.tryParse('${data['total']}') ?? 0,
        'status_id': int.tryParse('${data['order_status']}') ??
            int.tryParse('${data['status']}') ??
            0,
        'created': data['created']?.toString(),
        'updated': data['updated_at']?.toString(),
        'json': jsonEncode(data),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  List<Map<String, dynamic>> _parseRequestedRows(
    dynamic rawList,
    int companyId,
  ) {
    final rows = <Map<String, dynamic>>[];
    if (rawList is! List) return rows;
    for (final item in rawList) {
      if (item is! Map) continue;
      final row = Map<String, dynamic>.from(item);
      final productId = int.tryParse('${row['product_id'] ?? ''}') ?? 0;
      final customerId = int.tryParse('${row['customer_id'] ?? ''}') ?? 0;
      final sku = row['sku']?.toString() ?? '';
      if (customerId <= 0) continue;
      if (productId <= 0 && sku.trim().isEmpty) continue;
      rows.add({
        'company_id':
            int.tryParse('${row['company_id'] ?? companyId}') ?? companyId,
        'customer_id': customerId,
        'product_id': productId,
        'sku': sku,
        'qty': double.tryParse('${row['qty'] ?? 0}') ?? 0.0,
      });
    }
    return rows;
  }

  /// Summary SOLO de un cliente (rápido). Nunca baja toda la compañía.
  Future<List<Map<String, dynamic>>> fetchRequestedSummaryForCustomer(
    int customerId, {
    bool saveLocal = true,
  }) async {
    if (customerId <= 0) return [];
    await SyncDatabase.ensureRequestedTable();

    final online = await ConnectivityHelper.hasInternetConnection();
    if (!online) {
      return await getRequestedFromDatabase(customerId: customerId);
    }

    final companyId = _resolveCompanyId();
    if (companyId <= 0) {
      throw Exception('company_id required for requestedSummary');
    }

    final apiKey = fullvendorsalesmanSharedPref.instance.appSalesmanApiKey;
    final url = '${baseUrl}app-salesman/requestedSummary';
    final headers = <String, dynamic>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    };
    if (apiKey.isNotEmpty) {
      headers['x-api-key'] = apiKey;
    }

    print(
        '📦 requestedSummary customer=$customerId company=$companyId (solo 1 cliente)');

    final response = await dio.post(
      url,
      data: {
        'company_id': companyId,
        'customer_id': customerId,
        'paginate': false,
      },
      options: Options(
        headers: headers,
        contentType: 'application/json',
        responseType: ResponseType.json,
        receiveTimeout: const Duration(seconds: 30),
        extra: {'skipAuthRefresh': true},
      ),
    );

    final responseData = response.data;
    if (responseData is! Map) {
      return await getRequestedFromDatabase(customerId: customerId);
    }
    final map = Map<String, dynamic>.from(responseData);
    final rows = _parseRequestedRows(map['requested'], companyId);
    if (saveLocal) {
      await saveRequestedToDatabase(
        rows,
        clearFirst: false,
        replaceCustomerId: customerId,
      );
    }
    print('✅ requestedSummary customer=$customerId → ${rows.length} SKUs');
    return rows;
  }

  /// @deprecated No usar dump de compañía — preferir [fetchRequestedSummaryForCustomer].
  Future<List<Map<String, dynamic>>> fetchAndSaveRequested({
    bool forceRefresh = false,
    int perPage = 500,
    Duration yieldBetweenPages = const Duration(milliseconds: 80),
  }) async {
    print(
        '⚠️ fetchAndSaveRequested (compañía completa) deshabilitado — use summary por customer');
    await SyncDatabase.ensureRequestedTable();
    return await getRequestedFromDatabase();
  }

  Future<void> saveRequestedToDatabase(
    List<Map<String, dynamic>> rows, {
    bool clearFirst = false,
    int? replaceCustomerId,
  }) async {
    await SyncDatabase.ensureRequestedTable();
    final db = await SyncDatabase.database;
    final now = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      if (replaceCustomerId != null && replaceCustomerId > 0) {
        await txn.delete(
          'requested',
          where: 'customer_id = ?',
          whereArgs: [replaceCustomerId],
        );
      } else if (clearFirst) {
        await txn.delete('requested');
      }
      if (rows.isEmpty) return;
      final batch = txn.batch();
      for (final row in rows) {
        batch.insert(
          'requested',
          {
            'company_id': row['company_id'],
            'customer_id': row['customer_id'],
            'product_id': row['product_id'] ?? 0,
            'sku': row['sku']?.toString() ?? '',
            'qty': row['qty'] ?? 0.0,
            'synced_at': now,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<List<Map<String, dynamic>>> getRequestedFromDatabase({
    int? customerId,
    int? productId,
  }) async {
    try {
      await SyncDatabase.ensureRequestedTable();
      final db = await SyncDatabase.database;
      final where = <String>[];
      final args = <Object?>[];
      if (customerId != null && customerId > 0) {
        where.add('customer_id = ?');
        args.add(customerId);
      }
      if (productId != null && productId > 0) {
        where.add('product_id = ?');
        args.add(productId);
      }
      return await db.query(
        'requested',
        where: where.isEmpty ? null : where.join(' AND '),
        whereArgs: args.isEmpty ? null : args,
      );
    } catch (e) {
      print('❌ getRequestedFromDatabase: $e');
      return [];
    }
  }

  /// Al seleccionar cliente (solo online): POST orderList últimos [months] meses
  /// → guarda líneas en `customer_purchase_history` para estrellas + modal.
  Future<Set<int>> fetchCustomerPurchaseHistory({
    required int customerId,
    int months = 12,
  }) async {
    if (customerId <= 0) return {};
    await SyncDatabase.ensureCustomerPurchaseHistoryTable();

    final online = await ConnectivityHelper.hasInternetConnection();
    if (!online) {
      print('📴 purchaseHistory: sin red → BD local customer=$customerId');
      return await getPurchasedProductIdsFromHistory(customerId);
    }

    final userId = _resolveUserId();
    final languageId = _resolveLanguageId();
    final apiKey = fullvendorsalesmanSharedPref.instance.appSalesmanApiKey;
    final url = '${baseUrl}app-salesman/orderList';
    final headers = <String, dynamic>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    };
    if (apiKey.isNotEmpty) {
      headers['x-api-key'] = apiKey;
    }

    print(
      '📦 orderList purchaseHistory customer=$customerId months=$months '
      'user=$userId',
    );

    try {
      final response = await dio.post(
        url,
        data: {
          'language_id': languageId,
          'user_id': userId > 0 ? userId : 1,
          'customer_id': customerId,
          'months': months,
        },
        options: Options(
          headers: headers,
          contentType: 'application/json',
          responseType: ResponseType.json,
          receiveTimeout: const Duration(seconds: 60),
          extra: {'skipAuthRefresh': true},
        ),
      );

      final responseData = response.data;
      if (responseData is! Map) {
        return await getPurchasedProductIdsFromHistory(customerId);
      }
      final map = Map<String, dynamic>.from(responseData);
      final status = '${map['status'] ?? ''}';
      final rawList = map['order_list'];
      if (status != '1' || rawList is! List) {
        print(
          'ℹ️ orderList purchaseHistory vacío/error: '
          '${map['error'] ?? status} — se conserva historial local',
        );
        // No borrar: offline / vacío API no limpia la tabla.
        return await getPurchasedProductIdsFromHistory(customerId);
      }

      final cutoff = DateTime.now().subtract(Duration(days: months * 31));
      final lines = <Map<String, dynamic>>[];
      for (final item in rawList) {
        if (item is! Map) continue;
        final orderMap = Map<String, dynamic>.from(item);
        final order = Order.fromJson(orderMap);
        final created = order.created?.toLocal();
        if (created != null && created.isBefore(cutoff)) continue;

        final orderId = order.orderId ?? 0;
        final orderNumber = order.orderNumber ?? '';
        final orderDate =
            created?.toIso8601String() ?? orderMap['created']?.toString() ?? '';

        for (final d in order.orderDetails) {
          final pid = d.productId ?? 0;
          if (pid <= 0) continue;
          final qty = (d.qty ?? 0).toDouble();
          if (qty <= 0) continue;
          final price = d.salePrice ?? d.salePriceApp ?? d.fobPrice ?? 0.0;
          lines.add({
            'customer_id': customerId,
            'product_id': pid,
            'order_id': orderId,
            'order_number': orderNumber,
            'qty': qty,
            'unit_price': price,
            'order_date': orderDate,
            'sku': d.sku ?? '',
            'product_name': d.productName ?? '',
          });
        }
      }

      await saveCustomerPurchaseHistory(lines, customerId: customerId);
      // Incluye historial previo (offline) + lo recién sincronizado.
      final ids = await getPurchasedProductIdsFromHistory(customerId);
      print(
        '✅ purchaseHistory customer=$customerId → '
        '+${lines.length} líneas sync / ${ids.length} productos totales',
      );
      return ids;
    } catch (e) {
      print('❌ fetchCustomerPurchaseHistory: $e');
      return await getPurchasedProductIdsFromHistory(customerId);
    }
  }

  /// Upsert acumulativo: no vacía el historial del cliente.
  /// Clave: (customer_id, order_id, product_id).
  Future<void> saveCustomerPurchaseHistory(
    List<Map<String, dynamic>> lines, {
    required int customerId,
  }) async {
    if (lines.isEmpty) return;
    await SyncDatabase.ensureCustomerPurchaseHistoryTable();
    final db = await SyncDatabase.database;
    final now = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final row in lines) {
        final productId = row['product_id'] is int
            ? row['product_id'] as int
            : int.tryParse('${row['product_id']}') ?? 0;
        final orderId = row['order_id'] is int
            ? row['order_id'] as int
            : int.tryParse('${row['order_id']}') ?? 0;
        if (productId <= 0 || orderId <= 0) continue;
        batch.insert(
          'customer_purchase_history',
          {
            'customer_id': customerId,
            'product_id': productId,
            'order_id': orderId,
            'order_number': row['order_number']?.toString() ?? '',
            'qty': row['qty'] ?? 0.0,
            'unit_price': row['unit_price'] ?? 0.0,
            'order_date': row['order_date']?.toString() ?? '',
            'sku': row['sku']?.toString() ?? '',
            'product_name': row['product_name']?.toString() ?? '',
            'synced_at': now,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<Set<int>> getPurchasedProductIdsFromHistory(int customerId) async {
    if (customerId <= 0) return {};
    try {
      await SyncDatabase.ensureCustomerPurchaseHistoryTable();
      final db = await SyncDatabase.database;
      final rows = await db.rawQuery(
        'SELECT DISTINCT product_id FROM customer_purchase_history '
        'WHERE customer_id = ? AND product_id > 0',
        [customerId],
      );
      final ids = <int>{};
      for (final r in rows) {
        final n = r['product_id'] is int
            ? r['product_id'] as int
            : int.tryParse('${r['product_id']}') ?? 0;
        if (n > 0) ids.add(n);
      }
      return ids;
    } catch (e) {
      print('❌ getPurchasedProductIdsFromHistory: $e');
      return {};
    }
  }

  /// Líneas de compra de un producto para el modal (orden / qty / precio / fecha).
  Future<List<Map<String, dynamic>>> getProductPurchaseHistoryLines({
    required int customerId,
    required int productId,
  }) async {
    if (customerId <= 0 || productId <= 0) return [];
    try {
      await SyncDatabase.ensureCustomerPurchaseHistoryTable();
      final db = await SyncDatabase.database;
      return await db.query(
        'customer_purchase_history',
        where: 'customer_id = ? AND product_id = ?',
        whereArgs: [customerId, productId],
        orderBy: 'order_date DESC, order_id DESC',
      );
    } catch (e) {
      print('❌ getProductPurchaseHistoryLines: $e');
      return [];
    }
  }

  bool _orderMatchesFilters(
    Order order, {
    int? sellerId,
    DateTime? fromDate,
    DateTime? toDate,
  }) {
    if (sellerId != null && sellerId > 0) {
      if (order.sellerId != sellerId) return false;
    }
    final created = order.created;
    if (fromDate != null || toDate != null) {
      if (created == null) return false;
      final local = created.toLocal();
      if (fromDate != null && local.isBefore(fromDate)) return false;
      if (toDate != null && !local.isBefore(toDate)) return false;
    }
    return true;
  }

  OrderListResult _paginateOrders(
    List<Order> all, {
    required int page,
    required int perPage,
  }) {
    final safePerPage = perPage <= 0 ? 30 : perPage;
    final total = all.length;
    final lastPage =
        total == 0 ? 1 : ((total + safePerPage - 1) ~/ safePerPage);
    final start = (page - 1) * safePerPage;
    final slice = start >= all.length
        ? <Order>[]
        : all.skip(start).take(safePerPage).toList();
    return OrderListResult(
      orders: slice,
      currentPage: page,
      lastPage: lastPage,
      total: total,
      perPage: safePerPage,
    );
  }

  String _ymd(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// Stats ligeras del mes (sin parsear JSON de productos).
  /// Loggea cada orden del conteo Home (id, número, cod_status, bucket).
  Future<({int orderCount, double income})> getSellerMonthOrderStats({
    required int sellerId,
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    try {
      await SyncDatabase.ensureCompanyOrdersTable();
      await OrderStatusCatalog.ensureTable();
      final db = await SyncDatabase.database;
      final now = DateTime.now();
      final from = fromDate ?? DateTime(now.year, now.month, 1);
      final to = toDate ?? DateTime(now.year, now.month + 1, 1);

      final whereParts = <String>[
        'substr(created, 1, 10) >= ?',
        'substr(created, 1, 10) < ?',
      ];
      final whereArgs = <Object?>[_ymd(from), _ymd(to)];
      if (sellerId > 0) {
        whereParts.insert(0, 'seller_id = ?');
        whereArgs.insert(0, sellerId);
      }

      final rows = await db.query(
        'company_orders',
        columns: [
          'order_id',
          'order_number',
          'seller_id',
          'status_id',
          'created',
          'total',
          'json',
        ],
        where: whereParts.join(' AND '),
        whereArgs: whereArgs,
        orderBy: 'created DESC, order_id DESC',
      );
      var income = 0.0;
      var pendingN = 0;
      var completedN = 0;
      var hiddenN = 0;

      print(
        '📋 Home Orders mes: seller=$sellerId '
        'rango=${_ymd(from)}..${_ymd(to)} count=${rows.length}',
      );
      for (var i = 0; i < rows.length; i++) {
        final row = rows[i];
        final t = row['total'];
        final total =
            t is num ? t.toDouble().abs() : (double.tryParse('$t')?.abs() ?? 0);
        income += total;

        // Resolver a cod_status (API suele mandar order_status = id_status).
        int? codStatus;
        int? rawOrderStatus;
        int? rawIdStatus;
        int? rawCodStatus;
        String? nameEn;
        String? nameEs;
        final rawJson = row['json']?.toString();
        if (rawJson != null && rawJson.isNotEmpty) {
          try {
            final map = jsonDecode(rawJson);
            if (map is Map) {
              rawOrderStatus = JsonParsers.asInt(map['order_status']);
              rawIdStatus = JsonParsers.asInt(map['id_status']);
              rawCodStatus = JsonParsers.asInt(map['cod_status']);
              nameEn = map['name_status_english']?.toString();
              nameEs = map['name_status_spanish']?.toString();
              codStatus = OrderStatusCatalog.resolveCodStatus(map);
            }
          } catch (_) {}
        }
        codStatus ??= () {
          final col = row['status_id'] is int
              ? row['status_id'] as int
              : int.tryParse('${row['status_id']}');
          // Columna vieja podía guardar id_status.
          return OrderStatusCatalog.codFromIdStatus(col) ?? col;
        }();

        String bucket;
        if (OrderStatusCatalog.isPending(codStatus)) {
          bucket = 'PENDING';
          pendingN++;
        } else if (OrderStatusCatalog.isCompleted(codStatus)) {
          bucket = 'COMPLETED';
          completedN++;
        } else {
          bucket = 'HIDDEN';
          hiddenN++;
        }

        final statusName = OrderStatusCatalog.labelFor(
          codStatus,
          spanish: true,
        );
        print(
          '  #${i + 1}/${rows.length} '
          'order_id=${row['order_id']} '
          'number=${row['order_number']} '
          'seller_id=${row['seller_id']} '
          'raw(order_status=$rawOrderStatus id_status=$rawIdStatus '
          'cod_status=$rawCodStatus name_en=$nameEn name_es=$nameEs) '
          '→ resolved_cod=$codStatus ($statusName) '
          'bucket=$bucket '
          'created=${row['created']} '
          'total=$total',
        );
      }
      print(
        '📋 Home Orders resumen: total=${rows.length} '
        'pending=$pendingN completed=$completedN '
        'hidden(no listables en Sales)=$hiddenN',
      );

      return (orderCount: rows.length, income: income);
    } catch (e) {
      print('❌ getSellerMonthOrderStats: $e');
      return (orderCount: 0, income: 0.0);
    }
  }

  /// Lee órdenes cacheadas localmente (paginado en SQL — no carga todo el JSON).
  /// [sellerId]: solo órdenes de ese vendedor.
  /// [fromDate]/[toDate]: rango inclusivo/exclusivo por `created` local.
  Future<OrderListResult?> getOrdersFromDatabase({
    int page = 1,
    int perPage = 30,
    int? sellerId,
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    try {
      return await SyncDatabase.withBusyRetry(() async {
        await SyncDatabase.ensureCompanyOrdersTable();
        final db = await SyncDatabase.database;

        final whereParts = <String>[];
        final whereArgs = <Object?>[];
        if (sellerId != null && sellerId > 0) {
          whereParts.add('seller_id = ?');
          whereArgs.add(sellerId);
        }
        if (fromDate != null) {
          whereParts.add('substr(created, 1, 10) >= ?');
          whereArgs.add(_ymd(fromDate));
        }
        if (toDate != null) {
          whereParts.add('substr(created, 1, 10) < ?');
          whereArgs.add(_ymd(toDate));
        }

        final whereSql =
            whereParts.isEmpty ? '' : ' WHERE ${whereParts.join(' AND ')}';
        final countRow = await db.rawQuery(
          'SELECT COUNT(*) AS c FROM company_orders$whereSql',
          whereArgs,
        );
        final total = (countRow.first['c'] as int?) ?? 0;
        final safePerPage = perPage <= 0 ? 30 : perPage;
        final lastPage =
            total == 0 ? 1 : ((total + safePerPage - 1) ~/ safePerPage);
        final offset = (page - 1) * safePerPage;

        final rows = await db.query(
          'company_orders',
          where: whereParts.isEmpty ? null : whereParts.join(' AND '),
          whereArgs: whereArgs.isEmpty ? null : whereArgs,
          orderBy: 'created DESC, order_id DESC',
          limit: safePerPage,
          offset: offset < 0 ? 0 : offset,
        );

        final orders = <Order>[];
        for (final row in rows) {
          final raw = row['json']?.toString();
          if (raw == null || raw.isEmpty) continue;
          try {
            final map = jsonDecode(raw);
            if (map is! Map) continue;
            final order = Order.fromJson(Map<String, dynamic>.from(map));
            if (!_orderMatchesFilters(
              order,
              sellerId: sellerId,
              fromDate: fromDate,
              toDate: toDate,
            )) {
              continue;
            }
            orders.add(order);
          } catch (e) {
            print('⚠️ Orden local corrupta ${row['order_id']}: $e');
          }
        }
        return OrderListResult(
          orders: orders,
          currentPage: page,
          lastPage: lastPage,
          total: total,
          perPage: safePerPage,
        );
      });
    } catch (e) {
      print('❌ getOrdersFromDatabase: $e');
      return null;
    }
  }

  /// Lista de órdenes vía POST app-salesman/orderListSeller (seller + mes).
  /// Con internet refresca y guarda; sin red usa BD local.
  /// Paginación en cliente (la API legacy devuelve todo el listado).
  Future<OrderListResult?> getOrders({
    int page = 1,
    int perPage = 30,
    bool forceRefresh = false,
    int? sellerId,
    DateTime? fromDate,
    DateTime? toDate,
    int? days,
  }) async {
    try {
      // Por defecto solo BD local. API solo con forceRefresh (Sync).
      if (!forceRefresh) {
        print('📦 Órdenes desde BD local (sin API)...');
        return await getOrdersFromDatabase(
          page: page,
          perPage: perPage,
          sellerId: sellerId,
          fromDate: fromDate,
          toDate: toDate,
        );
      }

      final online = await ConnectivityHelper.hasInternetConnection();
      if (!online) {
        print('📵 Sync órdenes sin red — BD local');
        return await getOrdersFromDatabase(
          page: page,
          perPage: perPage,
          sellerId: sellerId,
          fromDate: fromDate,
          toDate: toDate,
        );
      }

      try {
        _cachedCompanyOrders = await _fetchOrderListCompany(
          fromDate: fromDate,
          toDate: toDate,
          days: days,
        );
      } catch (e) {
        print('⚠️ orderListCompany falló, usando cache local: $e');
        return await getOrdersFromDatabase(
          page: page,
          perPage: perPage,
          sellerId: sellerId,
          fromDate: fromDate,
          toDate: toDate,
        );
      }

      final all = (_cachedCompanyOrders ?? [])
          .where(
            (o) => _orderMatchesFilters(
              o,
              sellerId: sellerId,
              fromDate: fromDate,
              toDate: toDate,
            ),
          )
          .toList();
      if (all.isEmpty) {
        return await getOrdersFromDatabase(
          page: page,
          perPage: perPage,
          sellerId: sellerId,
          fromDate: fromDate,
          toDate: toDate,
        );
      }
      return _paginateOrders(all, page: page, perPage: perPage);
    } on DioException catch (e) {
      print('❌ Error obteniendo órdenes: ${e.response?.data ?? e.message}');
      final local = await getOrdersFromDatabase(
        page: page,
        perPage: perPage,
        sellerId: sellerId,
        fromDate: fromDate,
        toDate: toDate,
      );
      if (local != null && local.orders.isNotEmpty) return local;
      rethrow;
    } catch (e) {
      print('❌ Excepción obteniendo órdenes: $e');
      final local = await getOrdersFromDatabase(
        page: page,
        perPage: perPage,
        sellerId: sellerId,
        fromDate: fromDate,
        toDate: toDate,
      );
      if (local != null && local.orders.isNotEmpty) return local;
      rethrow;
    }
  }

  /// Invalida el cache de órdenes (p.ej. tras crear una).
  void clearOrdersCache() {
    _cachedCompanyOrders = null;
  }

  Future<dynamic> post3(
    String path, {
    Map<String, dynamic>? queryParameters,
    dynamic data,
  }) async {
    // Verificar token antes de hacer la petición (excepto para login)

    //queryParameters?['language_id'] = LoginDataModel.instance.info?.languageId;
    print("Positing json data to server path :'$baseUrl$path");
    print(jsonEncode(data));
    try {
      final response = await dio.post(
        '$baseUrl$path',
        //  queryParameters: queryParameters,
        options: Options(
          headers: {},
          contentType: 'application/json',
          followRedirects: true,
          responseType: ResponseType.json,
        ),
        data: data,
      );
      dynamic responseData = response.data;

      // Verificar si la respuesta contiene un error de autenticación
      if (responseData is Map<String, dynamic>) {
        final message = responseData['message']?.toString() ??
            responseData['error']?.toString() ??
            responseData['msg']?.toString();
        if (message != null) {
          final lowerMessage = message.toLowerCase();
          if (lowerMessage.contains('usuario no autenticado') ||
              lowerMessage.contains('no autenticado') ||
              lowerMessage.contains('unauthorized')) {
            // Lanzar DioException para que el interceptor lo capture
            throw DioException(
              requestOptions: response.requestOptions,
              response: Response(
                requestOptions: response.requestOptions,
                statusCode: 401,
                data: responseData,
              ),
              type: DioExceptionType.badResponse,
            );
          }
        }
      }

      print(jsonEncode(responseData));
      return responseData;
    } on DioException catch (e) {
      if (e.response != null) {
        dynamic data = e.response?.data;
        print(jsonEncode(data));

        // Verificar si es un error de autenticación
        if (data is Map<String, dynamic>) {
          final message = data['message']?.toString() ??
              data['error']?.toString() ??
              data['msg']?.toString();
          if (message != null) {
            final lowerMessage = message.toLowerCase();
            if (lowerMessage.contains('usuario no autenticado') ||
                lowerMessage.contains('no autenticado') ||
                lowerMessage.contains('unauthorized')) {
              // Re-lanzar para que el interceptor lo maneje
              rethrow;
            }
          }
        }

        return data;
      } else {
        rethrow;
      }
    } on Exception catch (_) {
      rethrow;
    }
  }

  Future<dynamic> post2(
    String path, {
    Map<String, dynamic>? queryParameters,
    dynamic data,
  }) async {
    //queryParameters?['language_id'] = LoginDataModel.instance.info?.languageId;
    print("Positing json data to server path :'$baseUrl$path");
    print(jsonEncode(data));
    try {
      final response = await dio.post(
        '$baseUrl$path',
        //  queryParameters: queryParameters,
        options: Options(
          headers: const {
            'Accept': 'application/json',
            'Content-Type': 'application/json',
          },
          contentType: 'application/json',
          followRedirects: true,
          responseType: ResponseType.json,
          validateStatus: (s) => s != null && s < 500,
        ),
        data: jsonEncode(data),
      );
      dynamic responseData = response.data;
      print(jsonEncode(responseData));
      return responseData;
    } on DioException catch (e) {
      if (e.response != null) {
        dynamic data = e.response?.data;
        print(jsonEncode(data));
        return data;
      } else {
        rethrow;
      }
    } on Exception catch (_) {
      rethrow;
    }
  }

  /// Crea un nuevo cliente usando POST /api/v2/customer/add
  /// - 200/201: Retorna data + message
  /// - 422: CustomerValidationException
  /// - 401: CustomerAuthenticationException
  /// - 403: CustomerPermissionException
  Future<Map<String, dynamic>> createCustomer(
      Map<String, dynamic> customerData) async {
    try {
      await ensureFreshToken();
      final authToken = fullvendorsalesmanSharedPref.instance.token.isNotEmpty
          ? fullvendorsalesmanSharedPref.instance.token
          : token;
      if (authToken.isEmpty) {
        throw CustomerAuthenticationException(message: 'Unauthenticated');
      }

      final url = '${baseUrl}customer/add';
      print('📝 Creando nuevo cliente...');
      print("📤 Enviando datos a: '$url'");
      print('📋 Datos del cliente: ${jsonEncode(customerData)}');
      print(
          '🔑 Token presente: ${authToken.isNotEmpty} (len=${authToken.length})');

      final response = await dio.post(
        url,
        data: customerData,
        options: Options(
          method: 'POST',
          headers: {
            'Authorization': 'Bearer $authToken',
            'Accept': 'application/json',
            'Content-Type': 'application/json',
          },
          contentType: 'application/json',
          responseType: ResponseType.json,
          followRedirects: true,
          validateStatus: (s) => s != null && s < 500,
        ),
      );

      final statusCode = response.statusCode ?? 0;
      final responseData = response.data;
      print('📥 createCustomer status=$statusCode data=$responseData');

      if (statusCode >= 200 && statusCode < 300) {
        String message = 'customer_created_successfully';
        dynamic data = responseData;
        if (responseData is Map) {
          final map = Map<String, dynamic>.from(responseData);
          message = map['message']?.toString() ?? message;
          data = map.containsKey('data') ? map['data'] : map;
          final statusFlag = '${map['status'] ?? ''}';
          if (map['success'] == false || statusFlag == '0') {
            throw CustomerCreationException(
              message: map['message']?.toString() ??
                  map['error']?.toString() ??
                  'Error creando cliente',
              statusCode: statusCode,
            );
          }
        }
        return {
          'data': data,
          'statusCode': statusCode,
          'message': message,
          'ok': true,
        };
      }

      _throwCustomerCreateError(statusCode, responseData);
    } on DioException catch (e) {
      final statusCode = e.response?.statusCode;
      final errorData = e.response?.data;
      print('❌ Error creando cliente (Status: $statusCode)');
      print('📋 Datos de error: ${jsonEncode(errorData)}');
      _throwCustomerCreateError(statusCode, errorData);
    } on CustomerValidationException {
      rethrow;
    } on CustomerAuthenticationException {
      rethrow;
    } on CustomerPermissionException {
      rethrow;
    } on CustomerCreationException {
      rethrow;
    } on Exception catch (e) {
      print('❌ Excepción creando cliente: $e');
      rethrow;
    }
  }

  Never _throwCustomerCreateError(int? statusCode, dynamic errorData) {
    Map<String, dynamic> errorMap = {};
    Map<String, dynamic> errorsMap = {};

    if (errorData is Map<String, dynamic>) {
      errorMap = errorData;
      final errorsValue = errorMap['errors'];
      if (errorsValue is Map<String, dynamic>) {
        errorsMap = errorsValue;
      } else if (errorsValue is Map) {
        errorsMap = Map<String, dynamic>.from(errorsValue);
      }
    } else if (errorData != null) {
      errorMap = {'message': errorData.toString()};
    }

    if (statusCode == 422) {
      throw CustomerValidationException(
        message:
            errorMap['message']?.toString() ?? 'The given data was invalid.',
        errors: errorsMap,
      );
    }
    if (statusCode == 401) {
      throw CustomerAuthenticationException(
        message: errorMap['message']?.toString() ?? 'Unauthenticated',
      );
    }
    if (statusCode == 403) {
      throw CustomerPermissionException(
        message:
            errorMap['message']?.toString() ?? 'This action is unauthorized.',
      );
    }
    throw CustomerCreationException(
      message: errorMap['message']?.toString() ??
          errorMap['error']?.toString() ??
          'Error creando cliente',
      statusCode: statusCode,
      errors: errorsMap.isNotEmpty ? errorsMap : null,
    );
  }

  Future<bool> sendCustomerCatalog({required int customerId}) async {
    await ensureFreshToken();
    final authToken = fullvendorsalesmanSharedPref.instance.token.isNotEmpty
        ? fullvendorsalesmanSharedPref.instance.token
        : token;
    final response = await dio.post(
      '${baseUrl}customer/send-catalog',
      data: {'customer_id': customerId},
      options: Options(
        headers: {
          if (authToken.isNotEmpty) 'Authorization': 'Bearer $authToken',
          'Content-Type': 'application/json',
        },
        validateStatus: (s) => s != null && s < 500,
      ),
    );
    return response.statusCode != null &&
        response.statusCode! >= 200 &&
        response.statusCode! < 300;
  }

  /// POST app-salesman/companyFormats — moneda + separadores + fecha de la compañía.
  Future<CompanyFormats?> fetchCompanyFormats({int? companyId}) async {
    try {
      NumberFormatters.loadCached();
      final resolvedCompanyId = (companyId != null && companyId > 0)
          ? companyId
          : _resolveCompanyId();
      if (resolvedCompanyId <= 0) {
        print('⚠️ companyFormats: company_id vacío');
        return NumberFormatters.formats;
      }

      final apiKey = fullvendorsalesmanSharedPref.instance.appSalesmanApiKey;
      final url = '${baseUrl}app-salesman/companyFormats';
      final headers = <String, dynamic>{
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      };
      if (apiKey.isNotEmpty) {
        headers['x-api-key'] = apiKey;
      }

      final body = <String, dynamic>{
        'company_id': resolvedCompanyId,
        'language_id': _resolveLanguageId(),
        'user_id': _resolveUserId(),
      };

      print('💱 companyFormats company=$resolvedCompanyId');
      final response = await dio.post(
        url,
        data: body,
        options: Options(
          headers: headers,
          contentType: 'application/json',
          responseType: ResponseType.json,
          validateStatus: (s) => s != null && s < 500,
          extra: {'skipAuthRefresh': true},
        ),
      );

      final data = response.data;
      print('💱 companyFormats status=${response.statusCode} data=$data');
      if (data is! Map) return NumberFormatters.formats;

      final map = Map<String, dynamic>.from(data);
      final status = '${map['status'] ?? ''}';
      if (status != '1' && map['success'] != true) {
        print('⚠️ companyFormats error: ${map['error']}');
        return NumberFormatters.formats;
      }

      final formats = CompanyFormats.fromJson(map);
      NumberFormatters.apply(formats);
      print(
        '💱 formatos aplicados | ${formats.currencySymbol} '
        'group="${formats.groupSeparator}" radix="${formats.radixPoint}" '
        'digits=${formats.digits} date=${formats.dateFormatPhp} '
        'sample=${NumberFormatters.currency(20008)}',
      );
      return formats;
    } catch (e) {
      print('⚠️ fetchCompanyFormats: $e');
      NumberFormatters.loadCached();
      return NumberFormatters.formats;
    }
  }

  /// POST app-salesman/catalogLink
  /// Genera link de catálogo para un cliente (público; sin Bearer).
  /// [catalogId] opcional: si no se envía, usa el catálogo por defecto de la compañía.
  Future<CatalogLinkResult> generateCatalogLink({
    required int customerId,
    int? companyId,
    int? catalogId,
  }) async {
    try {
      final resolvedCompanyId = (companyId != null && companyId > 0)
          ? companyId
          : _resolveCompanyId();

      if (resolvedCompanyId <= 0) {
        return CatalogLinkResult.fail('company_id required for catalogLink');
      }
      if (customerId <= 0) {
        return CatalogLinkResult.fail('customer_id required for catalogLink');
      }

      final apiKey = fullvendorsalesmanSharedPref.instance.appSalesmanApiKey;
      final url = '${baseUrl}app-salesman/catalogLink';

      final body = <String, dynamic>{
        'company_id': resolvedCompanyId,
        'customer_id': customerId,
      };
      if (catalogId != null && catalogId > 0) {
        body['catalog_id'] = catalogId;
      }

      print(
          '🔗 catalogLink company=$resolvedCompanyId customer=$customerId catalog=${catalogId ?? 'default'}');

      final headers = <String, dynamic>{
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      };
      if (apiKey.isNotEmpty) {
        headers['x-api-key'] = apiKey;
      }

      final response = await dio.post(
        url,
        data: body,
        options: Options(
          headers: headers,
          contentType: 'application/json',
          responseType: ResponseType.json,
          validateStatus: (s) => s != null && s < 500,
          extra: {'skipAuthRefresh': true},
        ),
      );

      final data = response.data;
      print('🔗 catalogLink status=${response.statusCode} data=$data');

      if (data is! Map) {
        return CatalogLinkResult.fail(
          'Respuesta inválida del servidor (${response.statusCode})',
        );
      }

      final result =
          CatalogLinkResult.fromJson(Map<String, dynamic>.from(data));
      if (!result.success) {
        return CatalogLinkResult(
          success: false,
          companyId: result.companyId,
          customerId: result.customerId,
          catalogId: result.catalogId,
          link: result.link,
          token: result.token,
          expirationDate: result.expirationDate,
          created: result.created,
          error: result.error?.isNotEmpty == true
              ? result.error
              : 'No se pudo generar el link de catálogo',
        );
      }
      return result;
    } on DioException catch (e) {
      final msg = e.response?.data?.toString() ?? e.message ?? 'Error de red';
      print('❌ catalogLink DioException: $msg');
      return CatalogLinkResult.fail(msg);
    } catch (e) {
      print('❌ catalogLink error: $e');
      return CatalogLinkResult.fail(e.toString());
    }
  }

  // Nota: no se limpia el JSON de createCustomer para respetar los nulls en campos opcionales

  /// Obtiene un token nuevo desde /api/v2/user/token
  /// Envía los mismos parámetros del login: {email, password}
  ///
  /// En web/Chrome el body de GET se pierde: se usa POST. En móvil, GET.
  ///
  /// Retorna el token como String, o null si hay error
  Future<String?> getUserToken({
    required String email,
    required String password,
  }) async {
    try {
      final method = kIsWeb ? 'POST' : 'GET';
      print("🔑 Obteniendo token desde $method ${baseUrl}user/token...");
      print("📧 Email: $email");

      final options = Options(
        method: method,
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
        contentType: 'application/json',
        followRedirects: true,
        responseType: ResponseType.json,
        validateStatus: (status) => status != null && status < 500,
      );
      final body = {
        'email': email,
        'password': password,
      };

      final response = kIsWeb
          ? await dio.post(
              '${baseUrl}user/token',
              options: options,
              data: body,
            )
          : await dio.get(
              '${baseUrl}user/token',
              options: options,
              data: body,
            );

      final statusCode = response.statusCode;
      final responseData = response.data;
      print("🔑 Respuesta user/token (status=$statusCode): $responseData");

      if (statusCode == 200 || statusCode == 201) {
        final newToken = _extractTokenFromResponse(responseData);
        if (newToken != null && newToken.isNotEmpty) {
          print("✅ Token obtenido exitosamente");
          fullvendorsalesmanSharedPref.instance.token = newToken;
          token = newToken;
          return newToken;
        }
        print("❌ No se pudo extraer el token de la respuesta");
        return null;
      }

      print("❌ Error obteniendo token (Status: $statusCode)");
      return null;
    } on DioException catch (e) {
      final statusCode = e.response?.statusCode;
      dynamic errorData = e.response?.data;

      print("❌ Error obteniendo token (Status: $statusCode)");
      print("📋 Datos de error: ${jsonEncode(errorData)}");

      throw Exception(
        'Error obteniendo token: ${errorData is Map ? (errorData['message'] ?? errorData['error'] ?? 'Error desconocido') : (errorData ?? e.message)}',
      );
    } on Exception catch (e) {
      print("❌ Excepción obteniendo token: $e");
      rethrow;
    }
  }

  /// Extrae el token de distintas formas de respuesta del API
  String? _extractTokenFromResponse(dynamic responseData) {
    if (responseData == null) return null;

    // Respuesta directa: "5314|abc..." o entre comillas
    if (responseData is String) {
      final trimmed = responseData.trim().replaceAll('"', '');
      return trimmed.isNotEmpty ? trimmed : null;
    }

    if (responseData is Map) {
      // { "token": "..." }
      final direct = responseData['token']?.toString();
      if (direct != null && direct.isNotEmpty) return direct;

      // { "data": "..." } o { "data": { "token": "..." } }
      final data = responseData['data'];
      if (data is String && data.isNotEmpty) return data;
      if (data is Map) {
        final nested = data['token']?.toString();
        if (nested != null && nested.isNotEmpty) return nested;
      }

      // { "user": { "token": "..." } }
      final user = responseData['user'];
      if (user is Map) {
        final userToken = user['token']?.toString();
        if (userToken != null && userToken.isNotEmpty) return userToken;
      }

      // { "access_token": "..." }
      final accessToken = responseData['access_token']?.toString();
      if (accessToken != null && accessToken.isNotEmpty) return accessToken;
    }

    return null;
  }

  Future<LoginDataModel?> login(
      {required String username, required String password}) async {
    try {
      print("Logging in user: $username");
      print("Posting to: '$baseUrl'login");

      final response = await post2("login", data: {
        'email': username,
        'password': password,
      });

      dynamic responseData = response;
      print("Login response: ${jsonEncode(responseData)}");

      // Check if response is successful and contains data
      if (responseData != null && responseData is Map) {
        final normalized = responseData.map(
          (key, value) => MapEntry(key.toString(), value),
        );
        try {
          final loginData = LoginDataModel.fromJson(normalized);
          final userImage = (loginData.user?.image ?? '').trim();
          final companyLogo =
              (loginData.companies != null && loginData.companies!.isNotEmpty)
                  ? (loginData.companies!.first.logo ?? '').trim()
                  : '';
          print(
              "✅ Login parseado | userId=${loginData.user?.id} | token=${loginData.user?.token != null} | salesman=${loginData.appAccess?.salesman?.access}");
          print(
              "🖼️ Login images | user.image=${userImage.isEmpty ? '(vacío)' : userImage} | company.logo=${companyLogo.isEmpty ? '(vacío)' : companyLogo}");
          return loginData;
        } catch (parseError, stack) {
          print("❌ Error parseando LoginDataModel: $parseError");
          print(stack);
          rethrow;
        }
      }

      return null;
    } on DioException catch (e) {
      var data = e.response?.data;
      if (data == null) rethrow;
      print("Login error response: $data");
      print("Login error: ${e.response}");

      // If there's an error response but it contains login data structure, try to parse it
      if (data is Map<String, dynamic> &&
          (data.containsKey('user') ||
              data.containsKey('app_access') ||
              data.containsKey('companies'))) {
        final loginData = LoginDataModel.fromJson(data);
        return loginData;
      }

      return null;
    } on Exception catch (e) {
      print("Login exception: $e");
      rethrow;
    }
  }

  /// Asegura que se tenga un token fresco vía GET /user/token
  /// Debe llamarse al abrir formularios antes de hacer peticiones
  Future<bool> ensureFreshToken() async {
    print('🔄 Solicitando nuevo token (GET /user/token)...');
    _lastTokenVerification = null;
    return await refreshLogin();
  }

  /// Renueva el token después de estar logueado usando GET /user/token
  /// con los mismos parámetros del login (email, password).
  Future<bool> refreshLogin() async {
    try {
      print('🔄 Renovando token con GET /user/token...');

      final email = fullvendorsalesmanSharedPref.instance.email;
      final password = fullvendorsalesmanSharedPref.instance.password;

      if (email.isEmpty || password.isEmpty) {
        print('❌ No se encontraron credenciales guardadas');
        return false;
      }

      print('🔑 Credenciales para token: $email');

      final newToken = await getUserToken(email: email, password: password);

      if (newToken != null && newToken.isNotEmpty) {
        fullvendorsalesmanSharedPref.instance.token = newToken;
        fullvendorsalesmanSharedPref.instance.isLoggedIn = true;
        fullvendorsalesmanSharedPref.instance.isOfflineLogin = false;
        token = newToken;

        // Actualizar token dentro del LoginDataModel guardado, si existe
        try {
          final existing = await LoginDataModel.loadFromStorage();
          if (existing?.user != null) {
            final updated = existing!.copyWith(
              user: existing.user!.copyWith(token: newToken),
            );
            await updated.save();
            fullvendorsalesmanSharedPref.instance.logindatamodel =
                updated.toJson();
          }
        } catch (e) {
          print('⚠️ No se pudo actualizar LoginDataModel con nuevo token: $e');
        }

        markTokenVerified();
        print('✅ Token renovado exitosamente');
        print(
            '🔑 Token: ${newToken.substring(0, newToken.length > 20 ? 20 : newToken.length)}...');
        return true;
      }

      print('❌ No se obtuvo token desde /user/token');
      return false;
    } catch (e) {
      print('❌ Error al renovar token: $e');
      print('❌ Stack trace: ${StackTrace.current}');
      return false;
    }
  }

  /// Categorías: por defecto solo BD local.
  /// [forceRemote]=true únicamente desde Sync (descarga API → guarda local).
  Future<List<Categories>?> getCategories({
    Function(String, int, int, String)? onProgress,
    bool forceRemote = false,
  }) async {
    try {
      if (!forceRemote) {
        print('📦 Categorías desde BD local (sin API)...');
        return await _getCategoriesFromDatabase();
      }

      final hasConnection = await ConnectivityHelper.hasInternetConnection();
      if (!hasConnection) {
        print('📵 Sync categorías sin red — BD local');
        return await _getCategoriesFromDatabase();
      }

      print('🌐 Sync — categorías desde API...');
      return await _getCategoriesFromAPI(onProgress: onProgress);
    } catch (e) {
      print('❌ Error obteniendo categorías: $e');
      return await _getCategoriesFromDatabase();
    }
  }

  /// Extrae la lista de categorías preservando el orden del JSON.
  List<dynamic>? _extractCategoriesList(dynamic response) {
    if (response is List) return response;
    if (response is! Map) return null;
    final map = Map<String, dynamic>.from(response as Map);
    for (final key in ['data', 'categories', 'catalog', 'items', 'results']) {
      final value = map[key];
      if (value is List) return value;
      if (value is Map) {
        final nested = _extractCategoriesList(value);
        if (nested != null) return nested;
      }
    }
    return null;
  }

  /// Extrae lista de productos de respuestas con formas variables.
  List<dynamic>? _extractProductsList(dynamic response) {
    if (response is List) return response;
    if (response is! Map) return null;
    final map = Map<String, dynamic>.from(response as Map);
    for (final key in [
      'data',
      'products',
      'items',
      'results',
      'product_list',
      'list',
      'rows',
      'records',
    ]) {
      final value = map[key];
      if (value is List) return value;
      if (value is Map) {
        final nested = _extractProductsList(value);
        if (nested != null) return nested;
      }
    }
    return null;
  }

  /// true si la categoría no debe listarse (placeholder / sin categoría / test).
  bool _shouldSkipCatalogCategory(Categories category) {
    final name = (category.categoryName ?? '')
        .trim()
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u');
    if (name.isEmpty) return true;
    if (name == 'without category' ||
        name == 'sin categoria' ||
        name == 'sin category') {
      return true;
    }
    // Categoría de prueba / placeholder FullVendor
    if (name == 'timeoutcat' ||
        name == 'timeout cat' ||
        name.contains('timeoutcat')) {
      return true;
    }
    final status = (category.categoryStatus ?? '').trim().toLowerCase();
    if (status.isEmpty) return false;
    const active = {'active', 'enabled', 'enable', '1', 'true', 'on', 'yes'};
    // Omitir disabled / inactive / cualquier estado no activo
    return !active.contains(status);
  }

  /// Parsea category/catalog: el orden es la posición en el array (índice).
  List<Categories> _parseCategoriesInCatalogOrder(List<dynamic> raw) {
    final categories = <Categories>[];
    var orderIndex = 0;
    for (var i = 0; i < raw.length; i++) {
      final item = raw[i];
      if (item is! Map) continue;
      final json = Map<String, dynamic>.from(item);
      final parsed = Categories.fromJson(json);
      if (_shouldSkipCatalogCategory(parsed)) {
        print('⏭️ Omitiendo categoría: ${parsed.categoryName}');
        continue;
      }
      // Orden = posición en category/catalog (ignorar sort_order del JSON)
      categories.add(
        Categories(
          catId: parsed.catId,
          categoryId: parsed.categoryId,
          languageId: parsed.languageId,
          companyId: parsed.companyId,
          categoryName: parsed.categoryName,
          images: parsed.images,
          imageurl: parsed.imageurl,
          categoryStatus: parsed.categoryStatus,
          categoryCreatedAt: parsed.categoryCreatedAt,
          idKor: parsed.idKor,
          categoryDefault: parsed.categoryDefault,
          updatedAt: parsed.updatedAt,
          deletedAt: parsed.deletedAt,
          sortOrder: orderIndex,
        ),
      );
      orderIndex++;
    }
    return categories;
  }

  /// Obtiene categorías desde la API (orden del catálogo FullVendor).
  Future<List<Categories>?> _getCategoriesFromAPI({
    Function(String, int, int, String)? onProgress,
  }) async {
    try {
      print('🔄 Obteniendo categorías de category/catalog...');
      // Orden oficial del catálogo (no category/all)
      final response = await get('category/catalog');
      print('🔍 Respuesta de categorías: $response');

      final rawList = _extractCategoriesList(response);
      if (rawList == null) {
        print('⚠️ Formato de respuesta no reconocido: ${response.runtimeType}');
        return null;
      }

      print('📋 category/catalog: ${rawList.length} categorías (orden API)');
      final categories = _parseCategoriesInCatalogOrder(rawList);

      if (categories.isNotEmpty) {
        await saveCategoriesToDatabase(categories, onProgress: onProgress);
      }

      return categories;
    } on DioException catch (e) {
      var data = e.response?.data;
      if (data == null) rethrow;
      print('❌ Error obteniendo categorías: $data');
      print('❌ Response: ${e.response}');

      final rawList = _extractCategoriesList(data);
      if (rawList != null) {
        print(
            '🔄 Parseando categorías de respuesta de error (${rawList.length})');
        try {
          final categories = _parseCategoriesInCatalogOrder(rawList);
          if (categories.isNotEmpty) {
            await saveCategoriesToDatabase(categories, onProgress: onProgress);
          }
          return categories;
        } catch (parseError) {
          print('❌ Error parseando categorías de error: $parseError');
          return null;
        }
      }

      return null;
    } on Exception catch (e) {
      print('❌ Excepción general: $e');
      rethrow;
    }
  }

  /// Obtiene categorías desde la base de datos local
  Future<List<Categories>?> _getCategoriesFromDatabase() async {
    try {
      return await SyncDatabase.withBusyRetry(() async {
        print('📱 Obteniendo categorías desde base de datos local...');
        final db = await SyncDatabase.database;

        // Sin image_blob (OOM si hay fotos embebidas).
        final cols = await SyncDatabase.columnsExcludingBlob(
          db,
          'categories',
          fallback: const [
            'cat_id',
            'category_name',
            'images',
            'imageurl',
            'category_status',
            'sort_order',
          ],
        );
        final result = await db.query('categories', columns: cols);
        print(
            '📋 Encontradas ${result.length} categorías en base de datos local');

        if (result.isEmpty) {
          print('⚠️ No hay categorías en la base de datos local');
          return null;
        }

        final categories = result
            .map((row) {
              try {
                return Categories.fromJson(row);
              } catch (e) {
                print('❌ Error parseando categoría local: $e');
                return null;
              }
            })
            .where((category) => category != null)
            .cast<Categories>()
            .toList();

        print(
            '✅ ${categories.length} categorías obtenidas desde base de datos local');
        return categories;
      });
    } catch (e) {
      print('❌ Error obteniendo categorías desde base de datos local: $e');
      return null;
    }
  }

  /// Productos: por defecto solo BD local.
  /// [forceRemote]=true únicamente desde Sync (descarga API → guarda local).
  Future<List<Products>?> getProductos({
    Function(String, int, int, String)? onProgress,
    bool forceRemote = false,
  }) async {
    try {
      if (!forceRemote) {
        print('📦 Productos desde BD local (sin API)...');
        return await _getProductsFromDatabase();
      }

      final hasConnection = await ConnectivityHelper.hasInternetConnection();
      if (!hasConnection) {
        print('📵 Sync productos sin red — BD local');
        return await _getProductsFromDatabase();
      }

      print('🌐 Sync — productos desde API...');
      return await _getProductsFromAPI(onProgress: onProgress);
    } catch (e) {
      print('❌ Error obteniendo productos: $e');
      return await _getProductsFromDatabase();
    }
  }

  /// Una página de `GET product/all?page=&per_page=&lite=1`.
  Future<
      ({
        List<Products> products,
        int page,
        int lastPage,
        int total,
        int perPage,
      })> _fetchProductPage({
    required int page,
    int perPage = 200,
    bool lite = true,
  }) async {
    if (!skipTokenVerifyDuringSync) {
      await _verifyTokenAndRefreshIfNeeded();
    }
    final authToken = fullvendorsalesmanSharedPref.instance.token;
    final url = '${baseUrl}product/all';

    Future<Response<List<int>>> once() {
      return dio.get<List<int>>(
        url,
        queryParameters: {
          'page': page,
          'per_page': perPage,
          'paginate': 1,
          'active_only': 1, // nunca inactivos (status=0)
          if (lite) 'lite': 1,
        },
        options: Options(
          headers: {
            'Authorization': 'Bearer $authToken',
            'Accept': 'application/json',
            'Accept-Encoding': 'identity',
          },
          responseType: ResponseType.bytes,
          receiveTimeout: const Duration(minutes: 2),
          sendTimeout: const Duration(seconds: 30),
          followRedirects: true,
          validateStatus: (code) => code != null && code < 500,
        ),
      );
    }

    bool isHttpParseError(DioException e) {
      final msg = '${e.error ?? e.message ?? e}'.toLowerCase();
      return msg.contains('failed to parse http') ||
          msg.contains('does not match') ||
          msg.contains('httpexception');
    }

    Response<List<int>> response;
    try {
      response = await once();
    } on DioException catch (e) {
      if (!isHttpParseError(e)) rethrow;
      print('⚠️ product/all p$page HTTP parse roto — reintento...');
      await Future<void>.delayed(const Duration(milliseconds: 600));
      response = await once();
    }

    final status = response.statusCode ?? 0;
    final bytes = response.data;
    if (status == 401 || status == 403) {
      throw DioException(
        requestOptions: response.requestOptions,
        response: Response(
          requestOptions: response.requestOptions,
          statusCode: status,
          data: {'message': 'unauthorized'},
        ),
        type: DioExceptionType.badResponse,
      );
    }
    if (bytes == null || bytes.isEmpty) {
      return (
        products: <Products>[],
        page: page,
        lastPage: page,
        total: 0,
        perPage: perPage,
      );
    }

    print('📦 product/all page=$page bytes=${bytes.length} status=$status');
    final decoded = jsonDecode(utf8.decode(bytes, allowMalformed: true));
    if (decoded is! Map) {
      final list = _extractProductsList(decoded) ?? const [];
      final products = <Products>[];
      for (final item in list) {
        if (item is! Map) continue;
        try {
          products.add(Products.fromJson(Map<String, dynamic>.from(item)));
        } catch (_) {}
      }
      return (
        products: products,
        page: page,
        lastPage: page,
        total: products.length,
        perPage: perPage,
      );
    }

    final map = Map<String, dynamic>.from(decoded);
    final message = map['message']?.toString() ?? map['error']?.toString();
    if (message != null) {
      final lower = message.toLowerCase();
      if (lower.contains('unauthenticated') ||
          lower.contains('unauthorized') ||
          lower.contains('no autenticado')) {
        throw DioException(
          requestOptions: response.requestOptions,
          response: Response(
            requestOptions: response.requestOptions,
            statusCode: 401,
            data: map,
          ),
          type: DioExceptionType.badResponse,
        );
      }
    }

    final rawList = _extractProductsList(map) ?? const [];
    final products = <Products>[];
    for (final item in rawList) {
      if (item is! Map) continue;
      try {
        final product = Products.fromJson(Map<String, dynamic>.from(item));
        // Defensa: no sincronizar inactivos (status 0)
        if ((product.status ?? 1) == 0) continue;
        products.add(product);
      } catch (e) {
        print('⚠️ Producto omitido (parse): $e');
      }
    }

    final currentPage = int.tryParse('${map['current_page'] ?? page}') ?? page;
    final lastPage =
        int.tryParse('${map['last_page'] ?? currentPage}') ?? currentPage;
    final total =
        int.tryParse('${map['total'] ?? products.length}') ?? products.length;
    final pageSize = int.tryParse('${map['per_page'] ?? perPage}') ?? perPage;

    return (
      products: products,
      page: currentPage,
      lastPage: lastPage < 1 ? 1 : lastPage,
      total: total,
      perPage: pageSize,
    );
  }

  /// Sync productos página a página (evita JSON monolítico de 30k+ ítems).
  Future<List<Products>?> _getProductsFromAPI({
    Function(String, int, int, String)? onProgress,
  }) async {
    try {
      print('🔄 Sync productos paginado (product/all?page&per_page&lite)...');
      if (onProgress != null) {
        onProgress(
          'getting_products'.tr(),
          0,
          100,
          'connecting_to_server'.tr(),
        );
      }

      const perPage = 200;
      var page = 1;
      var lastPage = 1;
      var total = 0;
      final allProducts = <Products>[];
      final seenIds = <int>{};

      while (page <= lastPage) {
        final chunk = await _fetchProductPage(
          page: page,
          perPage: perPage,
          lite: true,
        );
        lastPage = chunk.lastPage;
        total = chunk.total;

        if (onProgress != null) {
          final done = allProducts.length + chunk.products.length;
          onProgress(
            'getting_products'.tr(),
            done > total && total > 0 ? total : done,
            total > 0 ? total : lastPage * perPage,
            '📄 $page/$lastPage',
          );
        }

        if (chunk.products.isNotEmpty) {
          for (final p in chunk.products) {
            final id = p.proId ?? 0;
            if (id > 0) seenIds.add(id);
          }
          // Upsert por página; borrar huérfanos solo al final
          await saveProductsToDatabase(
            chunk.products,
            onProgress: onProgress,
            removeMissing: false,
            progressOffset: allProducts.length,
            progressTotal: total > 0 ? total : null,
          );
          allProducts.addAll(chunk.products);
        }

        print(
            '📦 Página $page/$lastPage — +${chunk.products.length} (acum=${allProducts.length}/$total)');

        if (page >= lastPage) break;
        page++;
      }

      // Quitar productos locales que ya no vienen en la API
      if (seenIds.isNotEmpty) {
        await _deleteProductsNotIn(seenIds);
      }

      if (allProducts.isEmpty) {
        print('⚠️ product/all paginado sin productos');
        return null;
      }
      print(
          '✅ Sync productos paginado OK: ${allProducts.length} (total API=$total)');
      return allProducts;
    } on DioException catch (e) {
      print('❌ Error sync productos paginado: $e');
      print('📵 Fallback productos desde BD local');
      return await _getProductsFromDatabase();
    } on Exception catch (e) {
      print('❌ Excepción sync productos: $e');
      return await _getProductsFromDatabase();
    }
  }

  Future<void> _deleteProductsNotIn(Set<int> keepIds) async {
    try {
      final db = await SyncDatabase.database;
      final existing = await db.query('products', columns: ['pro_id']);
      final toDelete = <int>[];
      for (final row in existing) {
        final id = row['pro_id'];
        final n = id is int ? id : int.tryParse('$id') ?? 0;
        if (n > 0 && !keepIds.contains(n)) toDelete.add(n);
      }
      if (toDelete.isEmpty) return;
      print('🗑️ Eliminando ${toDelete.length} productos ausentes en API...');
      await db.transaction((txn) async {
        const chunk = 200;
        for (var i = 0; i < toDelete.length; i += chunk) {
          final slice = toDelete.skip(i).take(chunk).toList();
          final placeholders = List.filled(slice.length, '?').join(',');
          await txn.rawDelete(
            'DELETE FROM products WHERE pro_id IN ($placeholders)',
            slice,
          );
        }
      });
    } catch (e) {
      print('⚠️ _deleteProductsNotIn: $e');
    }
  }

  /// Obtiene productos desde la base de datos local
  Future<List<Products>?> _getProductsFromDatabase() async {
    try {
      print('📱 Obteniendo productos activos desde base de datos local...');
      final db = await SyncDatabase.database;
      final cols = await SyncDatabase.productColumnsExcludingBlob(db);

      // Solo ocultar disabled explícito (CAST AS INTEGER de texto ocultaba catálogo)
      // Nunca SELECT image_blob aquí (OOM vía platform channel).
      final result = await db.query(
        'products',
        columns: cols,
        where: "LOWER(TRIM(CAST(IFNULL(status, '1') AS TEXT))) NOT IN "
            "('0', 'false', 'disabled', 'disable', 'inactive', 'no', 'off')",
      );
      print(
          '📋 Encontrados ${result.length} productos activos en base de datos local');

      if (result.isEmpty) {
        print('⚠️ No hay productos activos en la base de datos local');
        return null;
      }

      final products = result
          .map((row) {
            try {
              return Products.fromJson(row);
            } catch (e) {
              print('❌ Error parseando producto local: $e');
              return null;
            }
          })
          .where((product) => product != null)
          .cast<Products>()
          .toList();

      print(
          '✅ ${products.length} productos activos obtenidos desde base de datos local');
      return products;
    } catch (e) {
      print('❌ Error obteniendo productos desde base de datos local: $e');
      return null;
    }
  }

  /// Guarda las categorías directamente en la base de datos de forma optimizada
  Future<void> saveCategoriesToDatabase(
    List<Categories> categories, {
    Function(String, int, int, String)? onProgress,
  }) async {
    try {
      print(
          '💾 Guardando ${categories.length} categorías en la base de datos...');

      final db = await SyncDatabase.database;

      // Arregla BDs con `name TEXT NOT NULL` (esquema viejo) que rompen el sync.
      await SyncDatabase.ensureCategoriesCompatibleSchema();

      // Verificar que la estructura de la tabla coincide con el JSON recibido
      print('🏗️ Verificando estructura de tabla categories...');
      if (categories.isNotEmpty) {
        final firstCategoryJson = categories.first.toJson();
        firstCategoryJson['imageurl'] = '';
        firstCategoryJson['sort_order'] = 0;
        final modelInstance = Categories(
          catId: 0,
          categoryId: '',
          languageId: '',
          companyId: 0,
          categoryName: '',
          images: '',
          imageurl: '',
          categoryStatus: '',
          categoryCreatedAt: DateTime.now(),
          idKor: '',
          categoryDefault: '',
          updatedAt: DateTime.now(),
          deletedAt: null,
          sortOrder: 0,
        );
        await SyncDatabase.verifyAndRecreateTableIfNeeded(
          'categories',
          firstCategoryJson,
          modelInstance,
          'cat_id',
          ['imageurl', 'image_blob', 'sort_order'],
        );
      }

      // Obtener IDs existentes en la base de datos
      final existingCategories =
          await db.query('categories', columns: ['cat_id']);
      final existingIds =
          existingCategories.map((row) => row['cat_id'] as int).toSet();
      print('📊 Categorías existentes en DB: ${existingIds.length}');

      // Obtener IDs de la API
      final apiIds =
          categories.map((c) => c.catId ?? 0).where((id) => id > 0).toSet();
      print('📊 Categorías recibidas de API: ${apiIds.length}');

      // Identificar categorías a eliminar (están en DB pero no en API)
      final idsToDelete = existingIds.difference(apiIds);
      print('🗑️ Categorías a eliminar: ${idsToDelete.length}');

      // NO cargar image_blob de todas las categorías (OOM). Las fotos viven
      // en tabla `imagenes` (tipo=2); categories.image_blob es legado.

      // Usar transacción para mejor rendimiento
      int successCount = 0;
      int failCount = 0;
      const int batchSize = 50; // Lotes más pequeños para categorías

      await db.transaction((txn) async {
        int batchCount = 0;
        Batch? currentBatch;

        for (int i = 0; i < categories.length; i++) {
          final category = categories[i];

          try {
            // Crear nuevo batch si es necesario
            if (currentBatch == null || batchCount >= batchSize) {
              if (currentBatch != null && batchCount > 0) {
                await currentBatch.commit(noResult: true);
                print(
                    '✅ Lote de $batchCount categorías guardado ($i/${categories.length})');
              }
              currentBatch = txn.batch();
              batchCount = 0;
            }

            // OPTIMIZACIÓN: No descargar imágenes durante la sincronización
            // Las imágenes se descargarán cuando se necesiten (al mostrar en el listado)
            // Esto hace que la sincronización sea mucho más rápida
            // image_blob se deja como null y se descargará bajo demanda usando getImage()

            // Orden estricto del array category/catalog
            final catalogOrder = category.sortOrder ?? i;
            final catId = category.catId ?? 0;

            final insertData = <String, dynamic>{
              'cat_id': catId,
              'category_id': category.categoryId ?? '',
              'language_id': category.languageId ?? '',
              'company_id': category.companyId ?? 0,
              'category_name': category.categoryName ?? '',
              'images': category.images ?? '',
              'imageurl': category.imageurl ?? category.images ?? '',
              'category_status': category.categoryStatus ?? '',
              'category_created_at':
                  category.categoryCreatedAt?.toIso8601String() ?? '',
              'id_kor': category.idKor ?? '',
              'category_default': category.categoryDefault ?? '',
              'updated_at': category.updatedAt?.toIso8601String() ?? '',
              'deleted_at': category.deletedAt?.toIso8601String() ?? '',
              'sort_order': catalogOrder,
              'image_blob': null,
            };

            currentBatch.insert(
              'categories',
              insertData,
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
            batchCount++;
            successCount++;

            // Notificar progreso cada 5 categorías
            if ((i + 1) % 5 == 0 || i == categories.length - 1) {
              if (onProgress != null) {
                onProgress(
                  category.categoryName ?? 'Categoría ${category.catId}',
                  i + 1,
                  categories.length,
                  '${'saving_categories'.tr()} ${i + 1}/${categories.length}',
                );
              }
            }
          } catch (e) {
            failCount++;
            print('❌ Error preparando categoría ${category.categoryName}: $e');
          }
        }

        // Ejecutar el batch final
        if (currentBatch != null && batchCount > 0) {
          await currentBatch.commit(noResult: true);
          print('✅ Lote final de $batchCount categorías guardado');
        }

        // Solo borrar huérfanas si hubo inserts OK (evita vaciar BD si falló el batch)
        if (successCount > 0 && idsToDelete.isNotEmpty) {
          print(
              '🗑️ Eliminando ${idsToDelete.length} categorías que no están en la API...');
          final deleteBatch = txn.batch();
          for (final id in idsToDelete) {
            deleteBatch
                .delete('categories', where: 'cat_id = ?', whereArgs: [id]);
          }
          await deleteBatch.commit(noResult: true);
          print('✅ Categorías eliminadas: ${idsToDelete.length}');
        } else if (successCount == 0 && categories.isNotEmpty) {
          print('⚠️ No se insertó ninguna categoría — se conserva la BD local');
        }
      });

      print('🎉 Sincronización de categorías completada:');
      print('  - Actualizadas/Agregadas: $successCount');
      print('  - Eliminadas: ${successCount > 0 ? idsToDelete.length : 0}');
      print('  - Fallidas: $failCount');

      final verifyResult =
          await db.rawQuery('SELECT COUNT(*) as count FROM categories');
      final savedCount = verifyResult.first['count'] as int;
      print(
          '🔍 Verificación: $savedCount categorías guardadas en la base de datos');
      if (savedCount == 0 && categories.isNotEmpty) {
        print('❌ BD vacía tras sync — reintentando inserts uno a uno...');
        for (var i = 0; i < categories.length; i++) {
          final category = categories[i];
          try {
            await db.insert(
              'categories',
              {
                'cat_id': category.catId ?? 0,
                'category_id': category.categoryId ?? '',
                'language_id': category.languageId ?? '',
                'company_id': category.companyId ?? 0,
                'category_name': category.categoryName ?? '',
                'images': category.images ?? '',
                'imageurl': category.imageurl ?? category.images ?? '',
                'category_status': category.categoryStatus ?? 'active',
                'category_created_at':
                    category.categoryCreatedAt?.toIso8601String() ?? '',
                'id_kor': category.idKor ?? '',
                'category_default': category.categoryDefault ?? '',
                'updated_at': category.updatedAt?.toIso8601String() ?? '',
                'deleted_at': category.deletedAt?.toIso8601String() ?? '',
                'sort_order': category.sortOrder ?? i,
              },
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          } catch (e) {
            print('❌ Retry insert ${category.categoryName}: $e');
          }
        }
        final retryCount =
            (await db.rawQuery('SELECT COUNT(*) as count FROM categories'))
                .first['count'] as int;
        print('🔍 Tras reintento: $retryCount categorías en BD');
      }
    } catch (e) {
      print('❌ Error guardando categorías en BD: $e');
      rethrow;
    }
  }

  /// Guarda los productos directamente en la base de datos de forma optimizada.
  /// [removeMissing]: si false (sync paginado), no borra huérfanos en esta pasada.
  Future<void> saveProductsToDatabase(
    List<Products> products, {
    Function(String, int, int, String)? onProgress,
    bool removeMissing = true,
    int progressOffset = 0,
    int? progressTotal,
  }) async {
    try {
      print('💾 Guardando ${products.length} productos en la base de datos...');

      final db = await SyncDatabase.database;

      // Verificar que la estructura de la tabla coincide con el JSON recibido
      print('🏗️ Verificando estructura de tabla products...');
      if (products.isNotEmpty) {
        final firstProductJson = products.first.toJson();
        final modelInstance = Products(
          proId: 0,
          productId: 0,
          languageId: 0,
          companyId: 0,
          warehouseUserId: 0,
          sku: '',
          name: '',
          salePrice: '',
          purchasePrice: 0.0,
          categoryId: '',
          barcode: '',
          barcodeImages: '',
          tags: '',
          descriptions: '',
          unitType: '',
          stock: 0.0,
          minimumStock: 1,
          notifyMinimumStock: 0,
          currencyType: '',
          fobPrice: 0.0,
          locations: '',
          createdBy: '',
          createdOn: DateTime.now(),
          modifiedOn: DateTime.now(),
          status: 0,
          img: '',
          imgURL: '',
          simgURL: '',
          idKor: '',
          catId: 0,
          catsId: '',
          sellWithInventory: '',
          imageUpdated: '',
          priceReduced: 0.0,
          semRedHasta: '',
          semAmarilloDesde: '',
          semAmarilloHasta: '',
          semVerdeDesde: '',
          semVerdeHasta: '',
          updatedAt: DateTime.now(),
          deletedAt: null,
        );
        await SyncDatabase.verifyAndRecreateTableIfNeeded(
          'products',
          firstProductJson,
          modelInstance,
          'pro_id',
          ['image_blob'],
        );
      }

      // Obtener IDs existentes en la base de datos
      final existingProducts = await db.query('products', columns: ['pro_id']);
      final existingIds = <int>{};
      for (final row in existingProducts) {
        final id = row['pro_id'];
        final n = id is int ? id : int.tryParse('$id') ?? 0;
        if (n > 0) existingIds.add(n);
      }
      print('📊 Productos existentes en DB: ${existingIds.length}');

      // Obtener IDs de la API
      final apiIds =
          products.map((p) => p.proId ?? 0).where((id) => id > 0).toSet();
      print('📊 Productos recibidos de API: ${apiIds.length}');

      // Identificar productos a eliminar (están en DB pero no en API)
      final idsToDelete =
          removeMissing ? existingIds.difference(apiIds) : <int>{};
      if (removeMissing) {
        print('🗑️ Productos a eliminar: ${idsToDelete.length}');
      }

      // Usar transacción para mejor rendimiento
      int successCount = 0;
      int failCount = 0;
      const int batchSize = 100; // Insertar en lotes de 100

      // Usar transacción para mejor rendimiento
      await db.transaction((txn) async {
        int batchCount = 0;
        Batch? currentBatch;

        for (int i = 0; i < products.length; i++) {
          final product = products[i];

          try {
            // Crear nuevo batch si es necesario
            if (currentBatch == null || batchCount >= batchSize) {
              if (currentBatch != null && batchCount > 0) {
                await currentBatch.commit(noResult: true);
                print(
                    '✅ Lote de $batchCount productos guardado ($i/${products.length})');
              }
              currentBatch = txn.batch();
              batchCount = 0;
            }

            final insertData = {
              'pro_id': product.proId ?? 0,
              'product_id': product.productId ?? 0,
              'language_id': product.languageId ?? 0,
              'company_id': product.companyId ?? 0,
              'warehouse_user_id': product.warehouseUserId ?? 0,
              'sku': product.sku ?? '',
              'name': product.name ?? '',
              'sale_price': product.salePrice ?? '',
              'purchase_price': product.purchasePrice ?? '',
              'category_id': product.categoryId ?? '',
              'barcode': product.barcode ?? '',
              'barcode_images': product.barcodeImages ?? '',
              'tags': product.tags ?? '',
              'descriptions': product.descriptions ?? '',
              'unit_type': product.unitType ?? '',
              'stock': product.stock ?? 0.0,
              'minimum_stock': product.minimumStock ?? 0.0,
              'notify_minimum_stock': product.notifyMinimumStock ?? 0,
              'currency_type': product.currencyType ?? '',
              'fob_price': product.fobPrice ?? 0.0,
              'locations': product.locations ?? '',
              'created_by': product.createdBy ?? '',
              'created_on': product.createdOn?.toIso8601String() ?? '',
              'modified_on': product.modifiedOn?.toIso8601String() ?? '',
              // 1 = enabled (web). Null → enabled; no guardar 0 por defecto
              'status': product.status ?? 1,
              'Img': (product.img ?? product.imgURL ?? '').trim(),
              'imgURL': (product.imgURL ?? product.img ?? '').trim(),
              'simgURL': product.simgURL ?? '',
              'id_kor': product.idKor ?? '',
              'cat_id': product.catId ?? 0,
              'cats_id': product.catsId ?? '',
              'sell_with_inventory': product.sellWithInventory ?? '',
              'image_updated': product.imageUpdated ?? '',
              'price_reduced': product.priceReduced ?? 0.0,
              'sem_red_hasta': product.semRedHasta ?? '',
              'sem_amarillo_desde': product.semAmarilloDesde ?? '',
              'sem_amarillo_hasta': product.semAmarilloHasta ?? '',
              'sem_verde_desde': product.semVerdeDesde ?? '',
              'sem_verde_hasta': product.semVerdeHasta ?? '',
              'updated_at': product.updatedAt?.toIso8601String() ?? '',
              'deleted_at': product.deletedAt?.toIso8601String() ?? '',
            };

            // Usar INSERT OR REPLACE para actualizar si existe, insertar si no
            currentBatch.insert(
              'products',
              insertData,
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
            batchCount++;
            successCount++;

            // Notificar progreso cada 10 productos
            if ((i + 1) % 10 == 0 || i == products.length - 1) {
              if (onProgress != null) {
                final done = progressOffset + i + 1;
                final totalHint =
                    progressTotal ?? (progressOffset + products.length);
                onProgress(
                  product.name ?? 'Producto ${product.proId}',
                  done,
                  totalHint,
                  '${'saving_products'.tr()} $done/$totalHint',
                );
              }
            }
          } catch (e) {
            failCount++;
            print('❌ Error preparando producto ${product.name}: $e');
          }
        }

        // Ejecutar el batch final si hay elementos pendientes
        if (currentBatch != null && batchCount > 0) {
          await currentBatch.commit(noResult: true);
          print('✅ Lote final de $batchCount productos guardado');
        }

        // Eliminar productos que están en DB pero no en la API
        if (idsToDelete.isNotEmpty) {
          print(
              '🗑️ Eliminando ${idsToDelete.length} productos que no están en la API...');
          final deleteBatch = txn.batch();
          for (final id in idsToDelete) {
            deleteBatch
                .delete('products', where: 'pro_id = ?', whereArgs: [id]);
          }
          await deleteBatch.commit(noResult: true);
          print('✅ Productos eliminados: ${idsToDelete.length}');
        }
      });

      print('🎉 Sincronización de productos completada:');
      print('  - Actualizados/Agregados: $successCount');
      print('  - Eliminados: ${idsToDelete.length}');
      print('  - Fallidos: $failCount');

      // Verificar que se guardaron
      final verifyResult =
          await db.rawQuery('SELECT COUNT(*) as count FROM products');
      final savedCount = verifyResult.first['count'] as int;
      print(
          '🔍 Verificación: $savedCount productos guardados en la base de datos');
    } catch (e) {
      print('❌ Error guardando productos en BD: $e');
      rethrow;
    }
  }

  /// Clientes: por defecto solo BD local.
  /// [forceRemote]=true únicamente desde Sync.
  Future<List<Customers>?> getCustomers({
    Function(String, int, int, String)? onProgress,
    bool forceRemote = false,
  }) async {
    try {
      if (!forceRemote) {
        print('📦 Clientes desde BD local (sin API)...');
        return await getCustomersFromDatabase();
      }

      final hasConnection = await ConnectivityHelper.hasInternetConnection();
      if (!hasConnection) {
        print('📵 Sync clientes sin red — BD local');
        return await getCustomersFromDatabase();
      }

      print('🌐 Sync — clientes desde API...');
      return await _getCustomersFromAPI(onProgress: onProgress);
    } catch (e) {
      print('❌ Error obteniendo clientes: $e');
      return await getCustomersFromDatabase();
    }
  }

  /// Obtiene clientes desde la API
  Future<List<Customers>?> _getCustomersFromAPI({
    Function(String, int, int, String)? onProgress,
  }) async {
    try {
      print('🔄 Obteniendo clientes de la API...');
      final response = await get('customer/all');
      print('🔍 Respuesta de clientes: $response');

      if (response == null) {
        print('❌ Respuesta nula de customer/all (posible Forbidden/auth)');
        return null;
      }

      List<Customers>? customers;

      // Verificar si la respuesta es exitosa y contiene datos
      // Si la respuesta es directamente un array de clientes
      if (response is List) {
        print('📋 Respuesta es List con ${response.length} elementos');
        try {
          customers = response.map((customerJson) {
            return Customers.fromJson(
              customerJson is Map
                  ? Map<String, dynamic>.from(customerJson)
                  : <String, dynamic>{},
            );
          }).toList();
        } catch (e) {
          print('❌ Error parseando clientes: $e');
          return null;
        }
      }
      // Si la respuesta contiene un array 'data' con los clientes
      else if (response is Map &&
          response.containsKey('data') &&
          response['data'] is List) {
        final List<dynamic> customersData = response['data'];
        print(
            '📋 Respuesta contiene data con ${customersData.length} clientes');
        try {
          customers = customersData.map((customerJson) {
            return Customers.fromJson(
              customerJson is Map
                  ? Map<String, dynamic>.from(customerJson)
                  : <String, dynamic>{},
            );
          }).toList();
        } catch (e) {
          print('❌ Error parseando clientes: $e');
          return null;
        }
      } else if (response is Map &&
          (response['message']?.toString().toLowerCase() == 'forbidden' ||
              response['message']
                      ?.toString()
                      .toLowerCase()
                      .contains('unauthorized') ==
                  true)) {
        print('🚫 Acceso denegado a customer/all: ${response['message']}');
        return null;
      } else {
        print(
            '⚠️ Formato de respuesta no reconocido: ${response.runtimeType} => $response');
        return null;
      }

      // Si tenemos clientes, guardarlos en la base de datos
      if (customers.isNotEmpty) {
        await saveCustomersToDatabase(customers);
      }

      return customers;
    } on DioException catch (e) {
      var data = e.response?.data;
      if (data == null) rethrow;
      print('❌ Error obteniendo clientes: $data');
      print('❌ Response: ${e.response}');

      // Si hay una respuesta de error pero contiene datos de clientes, intentar parsearlo
      if (data is Map<String, dynamic> &&
          data.containsKey('data') &&
          data['data'] is List) {
        final List<dynamic> customersData = data['data'];
        print(
            '🔄 Intentando parsear datos de error con ${customersData.length} clientes');
        try {
          final customers = customersData.map((customerJson) {
            print('🔍 Parseando cliente de error: $customerJson');
            return Customers.fromJson(customerJson);
          }).toList();

          // Guardar en base de datos incluso si hay error en la respuesta
          if (customers.isNotEmpty) {
            await saveCustomersToDatabase(customers);
          }

          return customers;
        } catch (e) {
          print('❌ Error parseando clientes de error: $e');
          return null;
        }
      }

      return null;
    } on Exception catch (e) {
      print('❌ Excepción general: $e');
      rethrow;
    }
  }

  /// Obtiene clientes desde la base de datos local
  Future<List<Customers>?> getCustomersFromDatabase() async {
    try {
      return await SyncDatabase.withBusyRetry(() async {
        print('📱 Obteniendo clientes desde base de datos local...');
        final db = await SyncDatabase.database;

        final result = await db.query('customers');
        print(
            '📋 Encontrados ${result.length} clientes en base de datos local');

        if (result.isEmpty) {
          print('⚠️ No hay clientes en la base de datos local');
          return null;
        }

        final customers = result
            .map((row) {
              try {
                return Customers.fromJson(row);
              } catch (e) {
                print('❌ Error parseando cliente local: $e');
                return null;
              }
            })
            .where((customer) => customer != null)
            .cast<Customers>()
            .toList();

        print(
            '✅ ${customers.length} clientes obtenidos desde base de datos local');
        return customers;
      });
    } catch (e) {
      print('❌ Error obteniendo clientes desde base de datos local: $e');
      return null;
    }
  }

  /// Guarda los clientes directamente en la base de datos
  Future<void> saveCustomersToDatabase(
    List<Customers> customers, {
    Function(String, int, int, String)? onProgress,
  }) async {
    try {
      print('💾 Guardando ${customers.length} clientes en la base de datos...');

      final db = await SyncDatabase.database;

      // La tabla ya se crea desde el modelo en SyncDatabase._onCreate
      // Solo verificar que existe, si no existe se creará automáticamente
      print('🏗️ Verificando tabla customers...');

      // Verificar que la estructura de la tabla coincide con el JSON recibido
      if (customers.isNotEmpty) {
        final firstCustomerJson = customers.first.toJson();
        final modelInstance = Customers(
          customerId: 0,
          languageId: 0,
          companyId: 0,
          userId: '',
          name: '',
          businessName: '',
          taxId: '',
          termId: 0,
          groupId: 0,
          email: '',
          phone: '',
          cellPhone: '',
          notes: '',
          commercialAddress: '',
          commercialDeliveryAddress: '',
          commercialCountry: '',
          commercialState: '',
          commercialCity: '',
          commercialZone: '',
          commercialZipCode: '',
          dispatchAddress: '',
          dispatchDeliveryAddress: '',
          dispatchCountry: '',
          dispatchState: '',
          dispatchCity: '',
          dispatchZone: '',
          dispatchZipCode: '',
          dispatchShippingNotes: '',
          catalogEmails: 0,
          customerCreatedAt: DateTime.now(),
          customerStatus: 0,
          custIdKor: '',
          idKor: 0,
          assignCatalog: 0,
          discount: 0,
          modifiedAt: DateTime.now(),
          password: '',
          balance: 0,
          sales: 0,
          deletedAt: null,
        );
        await SyncDatabase.verifyAndRecreateTableIfNeeded(
          'customers',
          firstCustomerJson,
          modelInstance,
          'customer_id',
          [],
        );
      }

      // Obtener IDs existentes en la base de datos
      final existingCustomers =
          await db.query('customers', columns: ['customer_id']);
      final existingIds =
          existingCustomers.map((row) => row['customer_id'] as int).toSet();
      print('📊 Clientes existentes en DB: ${existingIds.length}');

      // Obtener IDs de la API
      final apiIds =
          customers.map((c) => c.customerId ?? 0).where((id) => id > 0).toSet();
      print('📊 Clientes recibidos de API: ${apiIds.length}');

      // Identificar clientes a eliminar (están en DB pero no en API)
      final idsToDelete = existingIds.difference(apiIds);
      print('🗑️ Clientes a eliminar: ${idsToDelete.length}');

      // Usar transacción con batch inserts
      const int batchSize = 100;
      int successCount = 0;
      int failCount = 0;

      await db.transaction((txn) async {
        int batchCount = 0;
        Batch? currentBatch;

        for (int i = 0; i < customers.length; i++) {
          final customer = customers[i];

          try {
            // Crear nuevo batch si es necesario
            if (currentBatch == null || batchCount >= batchSize) {
              if (currentBatch != null && batchCount > 0) {
                await currentBatch.commit(noResult: true);
                print(
                    '✅ Lote de $batchCount clientes guardado ($i/${customers.length})');
              }
              currentBatch = txn.batch();
              batchCount = 0;
            }

            final insertData = {
              'customer_id': customer.customerId ?? 0,
              'language_id': customer.languageId ?? 0,
              'company_id': customer.companyId ?? 0,
              'user_id': customer.userId ?? '',
              'name': customer.name ?? '',
              'business_name': customer.businessName ?? '',
              'tax_id': customer.taxId ?? '',
              'term_id': customer.termId ?? 0,
              'group_id': customer.groupId ?? 0,
              'email': customer.email ?? '',
              'phone': customer.phone ?? '',
              'cell_phone': customer.cellPhone ?? '',
              'notes': customer.notes ?? '',
              'commercial_address': customer.commercialAddress ?? '',
              'commercial_delivery_address':
                  customer.commercialDeliveryAddress ?? '',
              'commercial_country': customer.commercialCountry ?? '',
              'commercial_state': customer.commercialState ?? '',
              'commercial_city': customer.commercialCity ?? '',
              'commercial_zone': customer.commercialZone ?? '',
              'commercial_zip_code': customer.commercialZipCode ?? '',
              'dispatch_address': customer.dispatchAddress ?? '',
              'dispatch_delivery_address':
                  customer.dispatchDeliveryAddress ?? '',
              'dispatch_country': customer.dispatchCountry ?? '',
              'dispatch_state': customer.dispatchState ?? '',
              'dispatch_city': customer.dispatchCity ?? '',
              'dispatch_zone': customer.dispatchZone ?? '',
              'dispatch_zip_code': customer.dispatchZipCode ?? '',
              'dispatch_shipping_notes': customer.dispatchShippingNotes ?? '',
              'catalog_emails': customer.catalogEmails ?? 0,
              'customer_created_at':
                  customer.customerCreatedAt?.toIso8601String() ?? '',
              'customer_status': customer.customerStatus ?? 0,
              'cust_id_kor': customer.custIdKor ?? '',
              'id_kor': customer.idKor ?? 0,
              'seller_assign_catalog': customer.assignCatalog ?? 0,
              'discount': customer.discount ?? 0,
              'modified_at': customer.modifiedAt?.toIso8601String() ?? '',
              'password': customer.password ?? '',
              'balance': customer.balance ?? 0,
              'sales': customer.sales ?? 0,
              'deleted_at': customer.deletedAt?.toIso8601String() ?? '',
            };

            // Usar INSERT OR REPLACE para actualizar si existe, insertar si no
            currentBatch.insert(
              'customers',
              insertData,
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
            batchCount++;
            successCount++;

            // Notificar progreso cada 10 clientes
            if ((i + 1) % 10 == 0 || i == customers.length - 1) {
              if (onProgress != null) {
                onProgress(
                  customer.name ?? 'Cliente ${customer.customerId}',
                  i + 1,
                  customers.length,
                  '${'saving_customers'.tr()} ${i + 1}/${customers.length}',
                );
              }
            }
          } catch (e) {
            failCount++;
            print('❌ Error preparando cliente ${customer.name}: $e');
          }
        }

        // Ejecutar el batch final
        if (currentBatch != null && batchCount > 0) {
          await currentBatch.commit(noResult: true);
          print('✅ Lote final de $batchCount clientes guardado');
        }

        // Eliminar clientes que están en DB pero no en la API
        if (idsToDelete.isNotEmpty) {
          print(
              '🗑️ Eliminando ${idsToDelete.length} clientes que no están en la API...');
          final deleteBatch = txn.batch();
          for (final id in idsToDelete) {
            deleteBatch
                .delete('customers', where: 'customer_id = ?', whereArgs: [id]);
          }
          await deleteBatch.commit(noResult: true);
          print('✅ Clientes eliminados: ${idsToDelete.length}');
        }
      });

      print('🎉 Sincronización de clientes completada:');
      print('  - Actualizados/Agregados: $successCount');
      print('  - Eliminados: ${idsToDelete.length}');
      print('  - Fallidos: $failCount');

      // Verificar que se guardaron correctamente
      final verifyResult =
          await db.rawQuery('SELECT COUNT(*) as count FROM customers');
      final savedCount = verifyResult.first['count'] as int;
      print(
          '🔍 Verificación: $savedCount clientes guardados en la base de datos');
    } catch (e) {
      print('❌ Error guardando clientes en BD: $e');
      rethrow;
    }
  }

  /// Obtiene la lista de sellers desde API o base de datos local según conectividad.
  /// [forceSave]: regenera BD local aunque el conteo coincida (lookup de seller_id).
  Future<List<Seller_Model>?> getSellers({
    Function(String, int, int, String)? onProgress,
    bool forceSave = false,
  }) async {
    try {
      // Verificar conectividad
      final hasConnection = await ConnectivityHelper.hasInternetConnection();

      if (hasConnection) {
        print('🌐 Con conexión - Obteniendo sellers de la API...');
        return await _getSellersFromAPI(
          onProgress: onProgress,
          forceSave: forceSave,
        );
      } else {
        print(
            '📵 Sin conexión - Obteniendo sellers de la base de datos local...');
        return await _getSellersFromDatabase();
      }
    } catch (e) {
      print('❌ Error obteniendo sellers: $e');
      // En caso de error, intentar desde base de datos local
      print('🔄 Intentando obtener sellers desde base de datos local...');
      return await _getSellersFromDatabase();
    }
  }

  /// Filtra por company_id activo.
  /// Si ningún ítem trae company_id (>0), no se puede aislar → lista vacía
  /// (mejor vacío que filtrar sellers de otras empresas).
  List<T> _filterByActiveCompany<T>(
    List<T> items,
    int? Function(T) companyOf, {
    bool requireCompanyId = false,
  }) {
    final companyId = _resolveCompanyId();
    if (companyId <= 0 || items.isEmpty) return items;
    final anyHasCompany = items.any((item) => (companyOf(item) ?? 0) > 0);
    if (!anyHasCompany) {
      if (requireCompanyId) {
        print(
            '⚠️ Ítems sin company_id con company=$companyId — se descarta lista');
        return <T>[];
      }
      print(
          '⚠️ Ítems sin company_id — se omitió filtro local (company=$companyId)');
      return items;
    }
    final filtered =
        items.where((item) => (companyOf(item) ?? 0) == companyId).toList();
    if (filtered.length != items.length) {
      print(
          '🏢 Filtro company_id=$companyId: ${filtered.length}/${items.length}');
    }
    return filtered;
  }

  List<Seller_Model> _parseSellerList(dynamic raw) {
    if (raw is! List) return [];
    final out = <Seller_Model>[];
    for (final item in raw) {
      try {
        if (item is Map<String, dynamic>) {
          out.add(Seller_Model.fromJson(item));
        } else if (item is Map) {
          out.add(Seller_Model.fromJson(Map<String, dynamic>.from(item)));
        }
      } catch (e) {
        print('⚠️ Seller omitido (parse): $e');
      }
    }
    return out;
  }

  /// Obtiene sellers desde la API
  Future<List<Seller_Model>?> _getSellersFromAPI({
    Function(String, int, int, String)? onProgress,
    bool forceSave = false,
  }) async {
    try {
      print('🔄 Obteniendo sellers de la API...');
      final companyId = _resolveCompanyId();
      final response = await get(
        'sellers',
        queryParameters: {
          if (companyId > 0) 'company_id': companyId,
        },
      );
      print('🔍 Respuesta de sellers: $response');

      List<Seller_Model>? sellers;

      // Verificar si la respuesta es exitosa y contiene datos
      if (response != null) {
        if (response is List) {
          print('📋 Respuesta es List con ${response.length} elementos');
          sellers = _parseSellerList(response);
        } else if (response is Map && response['data'] is List) {
          final List<dynamic> sellersData = response['data'] as List;
          print('📋 Respuesta contiene data con ${sellersData.length} sellers');
          sellers = _parseSellerList(sellersData);
        } else {
          print(
              '⚠️ Formato de respuesta no reconocido: ${response.runtimeType}');
          return null;
        }

        sellers = _filterByActiveCompany(
          sellers,
          (s) => s.companyId,
          requireCompanyId: true,
        );

        // Si tenemos sellers, guardarlos en la base de datos
        if (sellers.isNotEmpty) {
          await saveSellersToDatabase(
            sellers,
            onProgress: onProgress,
            force: forceSave,
          );
        }
      }

      return sellers;
    } on DioException catch (e) {
      var data = e.response?.data;
      print('❌ Error obteniendo sellers: $data');
      print('❌ Response: ${e.response}');

      // Si hay una respuesta de error pero contiene datos de sellers, intentar parsearlo
      if (data is Map && data['data'] is List) {
        final List<dynamic> sellersData = data['data'] as List;
        print(
            '🔄 Intentando parsear datos de error con ${sellersData.length} sellers');
        try {
          var sellers = _filterByActiveCompany(
            _parseSellerList(sellersData),
            (s) => s.companyId,
            requireCompanyId: true,
          );

          if (sellers.isNotEmpty) {
            await saveSellersToDatabase(
              sellers,
              onProgress: onProgress,
              force: forceSave,
            );
          }

          return sellers;
        } catch (e) {
          print('❌ Error parseando sellers de error: $e');
          return null;
        }
      }

      return null;
    } on Exception catch (e) {
      print('❌ Excepción general: $e');
      rethrow;
    }
  }

  /// Obtiene sellers desde la base de datos local
  Future<List<Seller_Model>?> _getSellersFromDatabase() async {
    try {
      print('📱 Obteniendo sellers desde base de datos local...');
      final db = await SyncDatabase.database;
      await SyncDatabase.ensureSellersTableOn(db);

      final companyId = _resolveCompanyId();
      final result = companyId > 0
          ? await db.query(
              'sellers',
              where: 'company_id = ?',
              whereArgs: [companyId],
            )
          : await db.query('sellers');
      print(
          '📋 Encontrados ${result.length} sellers en BD local (company=$companyId)');

      if (result.isEmpty) {
        print('⚠️ No hay sellers en la base de datos local');
        return null;
      }

      final sellers = result
          .map((row) {
            try {
              return Seller_Model.fromJson(row);
            } catch (e) {
              print('❌ Error parseando seller local: $e');
              return null;
            }
          })
          .where((seller) => seller != null)
          .cast<Seller_Model>()
          .toList();

      print('✅ ${sellers.length} sellers obtenidos desde base de datos local');
      return sellers;
    } catch (e) {
      print('❌ Error obteniendo sellers desde base de datos local: $e');
      return null;
    }
  }

  /// Obtiene el id del seller (tabla sellers) por user_id del usuario logueado.
  /// Tolera user_id guardado como int o texto en SQLite.
  Future<int?> getSellerIdByUserId(int userId) async {
    if (userId <= 0) return null;
    try {
      final db = await SyncDatabase.database;
      await SyncDatabase.ensureSellersTableOn(db);
      final companyId = _resolveCompanyId();
      // Preferir fila de la empresa activa si company_id está poblado.
      final result = companyId > 0
          ? await db.rawQuery(
              '''
              SELECT id FROM sellers
              WHERE (user_id = ? OR CAST(user_id AS TEXT) = ?)
                AND (company_id = ? OR company_id IS NULL OR company_id = 0)
              ORDER BY CASE WHEN company_id = ? THEN 0 ELSE 1 END
              LIMIT 1
              ''',
              [userId, '$userId', companyId, companyId],
            )
          : await db.rawQuery(
              '''
              SELECT id FROM sellers
              WHERE user_id = ?
                 OR CAST(user_id AS TEXT) = ?
                 OR TRIM(CAST(user_id AS TEXT)) = ?
              LIMIT 1
              ''',
              [userId, '$userId', '$userId'],
            );
      if (result.isNotEmpty) {
        final id = result.first['id'];
        if (id is int) return id;
        if (id is num) return id.toInt();
        return int.tryParse(id.toString());
      }
      return null;
    } catch (e) {
      print('❌ Error obteniendo seller por user_id: $e');
      return null;
    }
  }

  /// Busca seller_id en una lista (user_id o email del login).
  int? _sellerIdFromList(
    List<Seller_Model>? sellers, {
    required int userId,
    String email = '',
  }) {
    if (sellers == null || sellers.isEmpty) return null;
    final emailNorm = email.trim().toLowerCase();
    for (final s in sellers) {
      if ((s.id ?? 0) <= 0) continue;
      if ((s.userId ?? 0) == userId) return s.id;
    }
    if (emailNorm.isNotEmpty) {
      for (final s in sellers) {
        if ((s.id ?? 0) <= 0) continue;
        final se = (s.userEmail ?? '').trim().toLowerCase();
        if (se.isNotEmpty && se == emailNorm) return s.id;
      }
    }
    return null;
  }

  /// Seller del usuario logueado (id de tabla `sellers`, no userId).
  /// 1) cache  2) BD local  3) API + match user_id/email.
  /// Si no hay fila local, retorna 0: el API lo resuelve del token
  /// (`OrderController`: seller_id=0 → Vendor::where('user_id', auth()->id())).
  /// Nunca usa userId como seller_id (el API lo rechaza como inválido).
  Future<int> resolveLoggedInSellerId({bool tryApiRefresh = true}) async {
    final prefs = fullvendorsalesmanSharedPref.instance;
    final userId = GlobalVariables().profile?.id ?? prefs.userId ?? 0;
    if (userId <= 0) return 0;

    final email = (GlobalVariables().profile?.email ?? prefs.email).trim();

    final cached = prefs.sellerId;
    if (cached > 0) {
      // Confirmar que sigue existiendo en BD local
      try {
        final db = await SyncDatabase.database;
        await SyncDatabase.ensureSellersTableOn(db);
        final rows = await db.query(
          'sellers',
          columns: ['id'],
          where: 'id = ?',
          whereArgs: [cached],
          limit: 1,
        );
        if (rows.isNotEmpty) return cached;
      } catch (_) {}
    }

    var sellerId = await getSellerIdByUserId(userId) ?? 0;
    if (sellerId <= 0) {
      // Match por email en BD local
      try {
        final local = await _getSellersFromDatabase();
        sellerId = _sellerIdFromList(local, userId: userId, email: email) ?? 0;
      } catch (_) {}
    }
    if (sellerId > 0) {
      prefs.sellerId = sellerId;
      return sellerId;
    }

    if (tryApiRefresh) {
      try {
        final sellers = await getSellers(forceSave: true);
        sellerId =
            _sellerIdFromList(sellers, userId: userId, email: email) ?? 0;
        if (sellerId <= 0) {
          sellerId = await getSellerIdByUserId(userId) ?? 0;
        }
        if (sellerId > 0) {
          prefs.sellerId = sellerId;
          print('✅ seller_id=$sellerId resuelto para user=$userId');
          return sellerId;
        }
      } catch (e) {
        print('⚠️ resolveLoggedInSellerId refresh sellers: $e');
      }
    }

    print(
        '❌ Sin seller válido para user=$userId email=$email — no se usará userId');
    return 0;
  }

  /// Guarda los sellers directamente en la base de datos de forma optimizada
  Future<void> saveSellersToDatabase(
    List<Seller_Model> sellers, {
    Function(String, int, int, String)? onProgress,
    bool force = false,
  }) async {
    try {
      print('💾 Guardando ${sellers.length} sellers en la base de datos...');

      final db = await SyncDatabase.database;

      // BD antiguas pueden no tener sellers (solo se creaba en onCreate).
      await SyncDatabase.ensureSellersTableOn(db);

      // Verificar que la estructura de la tabla coincide con el JSON recibido
      print('🏗️ Verificando estructura de tabla sellers...');
      if (sellers.isNotEmpty) {
        final firstSellerJson = sellers.first.toJson();
        final modelInstance = Seller_Model(
          id: 0,
          userId: 0,
          companyId: 0,
          phoneNumber: '',
          cellNumber: '',
          fax: '',
          created: DateTime.now(),
          updatedAt: DateTime.now(),
          status: 0,
          allCustomers: 0,
          proforma: 0,
          emailOnSalesmanOrder: 0,
          deletedAt: null,
          isDefault: false,
          userName: '',
          userEmail: '',
          userPhone: '',
          userCellphone: '',
        );
        await SyncDatabase.verifyAndRecreateTableIfNeeded(
          'sellers',
          firstSellerJson,
          modelInstance,
          'id',
          [],
        );
      }

      final companyId = _resolveCompanyId();
      // Solo contar/reemplazar sellers de la empresa activa.
      final existingCount = companyId > 0
          ? await db.rawQuery(
              'SELECT COUNT(*) as count FROM sellers WHERE company_id = ?',
              [companyId],
            )
          : await db.rawQuery('SELECT COUNT(*) as count FROM sellers');
      final localCount = (existingCount.first['count'] as int?) ?? 0;

      if (!force && localCount == sellers.length && localCount > 0) {
        print(
            '⏭️ La tabla sellers tiene la misma cantidad de registros (${sellers.length}) que la API. Saltando sincronización.');
        return;
      }

      // Obtener IDs existentes en la base de datos (solo empresa activa)
      final existingSellers = companyId > 0
          ? await db.query(
              'sellers',
              columns: ['id'],
              where: 'company_id = ?',
              whereArgs: [companyId],
            )
          : await db.query('sellers', columns: ['id']);
      final existingIds =
          existingSellers.map((row) => row['id'] as int).toSet();
      print(
          '📊 Sellers existentes en DB (company=$companyId): ${existingIds.length}');

      // Obtener IDs de la API
      final apiIds =
          sellers.map((s) => s.id ?? 0).where((id) => id > 0).toSet();
      print('📊 Sellers recibidos de API: ${apiIds.length}');

      // Identificar sellers a eliminar (están en DB pero no en API)
      final idsToDelete = existingIds.difference(apiIds);
      print('🗑️ Sellers a eliminar: ${idsToDelete.length}');

      // Usar transacción con batch inserts
      const int batchSize = 100;
      int successCount = 0;
      int failCount = 0;

      await db.transaction((txn) async {
        int batchCount = 0;
        Batch? currentBatch;

        for (int i = 0; i < sellers.length; i++) {
          final seller = sellers[i];

          try {
            if (currentBatch == null || batchCount >= batchSize) {
              if (currentBatch != null && batchCount > 0) {
                await currentBatch.commit(noResult: true);
                print(
                    '✅ Lote de $batchCount sellers guardado ($i/${sellers.length})');
              }
              currentBatch = txn.batch();
              batchCount = 0;
            }

            final sellerJson = seller.toJson();
            currentBatch.insert(
              'sellers',
              sellerJson,
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
            batchCount++;
            successCount++;

            if ((i + 1) % 10 == 0 || i == sellers.length - 1) {
              if (onProgress != null) {
                onProgress(
                  seller.userName ?? 'Seller ${seller.id}',
                  i + 1,
                  sellers.length,
                  '${'saving_sellers'.tr()} ${i + 1}/${sellers.length}',
                );
              }
            }
          } catch (e) {
            failCount++;
            print('❌ Error preparando seller ${seller.userName}: $e');
          }
        }

        // Ejecutar el batch final
        if (currentBatch != null && batchCount > 0) {
          await currentBatch.commit(noResult: true);
          print('✅ Lote final de $batchCount sellers guardado');
        }

        // Eliminar sellers que están en DB pero no en la API
        if (idsToDelete.isNotEmpty) {
          print(
              '🗑️ Eliminando ${idsToDelete.length} sellers que no están en la API...');
          final deleteBatch = txn.batch();
          for (final id in idsToDelete) {
            deleteBatch.delete('sellers', where: 'id = ?', whereArgs: [id]);
          }
          await deleteBatch.commit(noResult: true);
          print('✅ Sellers eliminados: ${idsToDelete.length}');
        }
      });

      print('🎉 Sincronización de sellers completada:');
      print('  - Actualizados/Agregados: $successCount');
      print('  - Eliminados: ${idsToDelete.length}');
      print('  - Fallidos: $failCount');

      // Verificar que se guardaron correctamente
      final verifyResult =
          await db.rawQuery('SELECT COUNT(*) as count FROM sellers');
      final savedCount = verifyResult.first['count'] as int;
      print(
          '🔍 Verificación: $savedCount sellers guardados en la base de datos');
    } catch (e) {
      print('❌ Error guardando sellers en BD: $e');
      rethrow;
    }
  }

  /// Obtiene la lista de ciudades desde API o base de datos local según conectividad
  Future<List<City_Model>?> getCities({
    Function(String, int, int, String)? onProgress,
    bool forceRefresh = false,
  }) async {
    try {
      if (!forceRefresh) {
        final local = await getCitiesFromDatabase();
        if (local != null && local.isNotEmpty) {
          print('🌍 Ciudades desde GeoDatabase (${local.length}) — sin API');
          onProgress?.call(
            'cities'.tr(),
            local.length,
            local.length,
            'already_synced_once'.tr(),
          );
          return local;
        }
      }
      final hasConnection = await ConnectivityHelper.hasInternetConnection();
      if (hasConnection) {
        print('🌐 Obteniendo ciudades desde API');
        return await _getCitiesFromAPI(onProgress: onProgress);
      }
      return await getCitiesFromDatabase();
    } catch (e) {
      print('❌ Error obteniendo ciudades: $e');
      return await getCitiesFromDatabase();
    }
  }

  /// Obtiene ciudades desde la API
  Future<List<City_Model>?> _getCitiesFromAPI({
    Function(String, int, int, String)? onProgress,
  }) async {
    try {
      print('🔄 Obteniendo ciudades de la API...');
      if (onProgress != null) {
        onProgress('getting_cities'.tr(), 0, 100, 'connecting_to_server'.tr());
      }
      final response = await get('city/all');
      print('🔍 Respuesta de ciudades: $response');

      if (response != null && response is List) {
        print('📜 Respuesta es List con ${response.length} elementos');
        final cities = response.map((json) {
          return City_Model.fromJson(json);
        }).toList();

        // Guardar en base de datos local
        await _saveCitiesToDatabase(cities, onProgress: onProgress);
        return cities;
      } else {
        print('⚠️ Respuesta de ciudades no es una lista válida');
        return null;
      }
    } catch (e) {
      print('❌ Error parseando ciudades: $e');
      rethrow;
    }
  }

  /// Obtiene ciudades desde la base de datos local (método público)
  Future<List<City_Model>?> getCitiesFromDatabase() async {
    try {
      print('📱 Obteniendo ciudades desde GeoDatabase...');
      await GeoDatabase.ensureReady();
      final db = await GeoDatabase.database;

      final result = await db.query('cities');
      print('📋 Ciudades obtenidas de BD: ${result.length}');

      return result.map((json) => City_Model.fromJson(json)).toList();
    } catch (e) {
      print('❌ Error obteniendo ciudades de BD: $e');
      return null;
    }
  }

  /// Guarda ciudades en la base de datos local de forma optimizada
  Future<void> _saveCitiesToDatabase(
    List<City_Model> cities, {
    Function(String, int, int, String)? onProgress,
  }) async {
    try {
      await GeoDatabase.ensureReady();
      final db = await GeoDatabase.database;

      // Verificar cantidad de registros en la tabla local
      try {
        final countResult =
            await db.rawQuery('SELECT COUNT(*) as count FROM cities');
        final localCount = countResult.first['count'] as int;
        final apiCount = cities.length;

        if (localCount == apiCount && localCount > 0) {
          print(
              '✅ Ciudades ya sincronizadas: $localCount registros (igual a API)');
          onProgress?.call('Ciudades', apiCount, apiCount,
              'Ya sincronizadas ($apiCount registros)');
          return; // No sincronizar si tienen la misma cantidad
        }

        print(
            '📊 Ciudades: Local=$localCount, API=$apiCount - Sincronizando...');
      } catch (e) {
        // Si la tabla no existe o hay error, continuar con la sincronización
        print(
            '⚠️ Error verificando cantidad de ciudades: $e - Continuando sincronización...');
      }

      print('💾 Guardando ${cities.length} ciudades en la base de datos...');

      // Crear tabla si no existe
      await db.execute('''
        CREATE TABLE IF NOT EXISTS cities (
          id TEXT PRIMARY KEY,
          name TEXT,
          state_id INTEGER,
          created_at TEXT,
          updated_at TEXT,
          deleted_at TEXT
        )
      ''');

      // Obtener IDs existentes
      final existingCities = await db.query('cities', columns: ['id']);
      final existingIds =
          existingCities.map((row) => row['id'] as String).toSet();
      final apiIds =
          cities.map((c) => c.id ?? '').where((id) => id.isNotEmpty).toSet();
      final idsToDelete = existingIds.difference(apiIds);

      // Usar transacción con batch inserts
      const int batchSize = 100;
      int successCount = 0;
      int failCount = 0;

      await db.transaction((txn) async {
        int batchCount = 0;
        Batch? currentBatch;

        for (int i = 0; i < cities.length; i++) {
          final city = cities[i];

          try {
            if (currentBatch == null || batchCount >= batchSize) {
              if (currentBatch != null && batchCount > 0) {
                await currentBatch.commit(noResult: true);
              }
              currentBatch = txn.batch();
              batchCount = 0;
            }

            currentBatch.insert(
              'cities',
              {
                'id': city.id,
                'name': city.name,
                'state_id': city.stateId,
                'created_at': city.createdAt?.toIso8601String(),
                'updated_at': city.updatedAt?.toIso8601String(),
                'deleted_at': city.deletedAt?.toIso8601String(),
              },
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
            batchCount++;
            successCount++;

            if ((i + 1) % 10 == 0 || i == cities.length - 1) {
              onProgress?.call(
                city.name ?? 'Ciudad',
                i + 1,
                cities.length,
                '${'saving_cities'.tr()} ${i + 1}/${cities.length}',
              );
            }
          } catch (e) {
            failCount++;
            print('❌ Error preparando ciudad ${city.name}: $e');
          }
        }

        if (currentBatch != null && batchCount > 0) {
          await currentBatch.commit(noResult: true);
        }

        // Eliminar ciudades que no están en la API
        if (idsToDelete.isNotEmpty) {
          final deleteBatch = txn.batch();
          for (final id in idsToDelete) {
            deleteBatch.delete('cities', where: 'id = ?', whereArgs: [id]);
          }
          await deleteBatch.commit(noResult: true);
        }
      });

      print('🎉 Sincronización de ciudades completada:');
      print('  - Actualizadas/Agregadas: $successCount');
      print('  - Eliminadas: ${idsToDelete.length}');
      print('  - Fallidas: $failCount');
      if (successCount > 0) {
        await GeoDatabase.markTableSynced('cities', count: successCount);
      }
    } catch (e) {
      print('❌ Error guardando ciudades en BD: $e');
      rethrow;
    }
  }

  /// Obtiene la lista de estados desde API o base de datos local según conectividad
  Future<List<State_Model>?> getStates({
    Function(String, int, int, String)? onProgress,
    bool forceRefresh = false,
  }) async {
    try {
      if (!forceRefresh) {
        final local = await getStatesFromDatabase();
        if (local != null && local.isNotEmpty) {
          print('🌍 Estados desde GeoDatabase (${local.length}) — sin API');
          onProgress?.call(
            'states'.tr(),
            local.length,
            local.length,
            'already_synced_once'.tr(),
          );
          return local;
        }
      }
      final hasConnection = await ConnectivityHelper.hasInternetConnection();
      if (hasConnection) {
        print('🌐 Obteniendo estados desde API');
        return await _getStatesFromAPI(onProgress: onProgress);
      }
      return await getStatesFromDatabase();
    } catch (e) {
      print('❌ Error obteniendo estados: $e');
      return await getStatesFromDatabase();
    }
  }

  /// Obtiene estados desde la API
  Future<List<State_Model>?> _getStatesFromAPI({
    Function(String, int, int, String)? onProgress,
  }) async {
    try {
      print('🔄 Obteniendo estados de la API...');
      if (onProgress != null) {
        onProgress('getting_states'.tr(), 0, 100, 'connecting_to_server'.tr());
      }
      final response = await get('state/all');
      print('🔍 Respuesta de estados: $response');

      if (response != null && response is List) {
        print('📜 Respuesta es List con ${response.length} elementos');
        final states = response.map((json) {
          return State_Model.fromJson(json);
        }).toList();

        // Guardar en base de datos local
        await _saveStatesToDatabase(states, onProgress: onProgress);
        return states;
      } else {
        print('⚠️ Respuesta de estados no es una lista válida');
        return null;
      }
    } catch (e) {
      print('❌ Error parseando estados: $e');
      rethrow;
    }
  }

  /// Obtiene estados desde la base de datos local (método público)
  Future<List<State_Model>?> getStatesFromDatabase() async {
    try {
      print('📱 Obteniendo estados desde GeoDatabase...');
      await GeoDatabase.ensureReady();
      final db = await GeoDatabase.database;

      final result = await db.query('states');
      print('📋 Estados obtenidos de BD: ${result.length}');

      return result.map((json) => State_Model.fromJson(json)).toList();
    } catch (e) {
      print('❌ Error obteniendo estados de BD: $e');
      return null;
    }
  }

  /// Guarda estados en la base de datos local de forma optimizada
  Future<void> _saveStatesToDatabase(
    List<State_Model> states, {
    Function(String, int, int, String)? onProgress,
  }) async {
    try {
      await GeoDatabase.ensureReady();
      final db = await GeoDatabase.database;

      // Verificar cantidad de registros en la tabla local
      try {
        final countResult =
            await db.rawQuery('SELECT COUNT(*) as count FROM states');
        final localCount = countResult.first['count'] as int;
        final apiCount = states.length;

        if (localCount == apiCount && localCount > 0) {
          print(
              '✅ Estados ya sincronizados: $localCount registros (igual a API)');
          onProgress?.call('Estados', apiCount, apiCount,
              'Ya sincronizados ($apiCount registros)');
          return; // No sincronizar si tienen la misma cantidad
        }

        print(
            '📊 Estados: Local=$localCount, API=$apiCount - Sincronizando...');
      } catch (e) {
        // Si la tabla no existe o hay error, continuar con la sincronización
        print(
            '⚠️ Error verificando cantidad de estados: $e - Continuando sincronización...');
      }

      print('💾 Guardando ${states.length} estados en la base de datos...');

      // Crear tabla si no existe
      await db.execute('''
        CREATE TABLE IF NOT EXISTS states (
          id INTEGER PRIMARY KEY,
          name TEXT,
          country_id INTEGER,
          created_on TEXT,
          updated_at TEXT,
          deleted_at TEXT
        )
      ''');

      // Obtener IDs existentes
      final existingStates = await db.query('states', columns: ['id']);
      final existingIds = existingStates.map((row) => row['id'] as int).toSet();
      final apiIds = states.map((s) => s.id ?? 0).where((id) => id > 0).toSet();
      final idsToDelete = existingIds.difference(apiIds);

      // Usar transacción con batch inserts
      const int batchSize = 100;
      int successCount = 0;
      int failCount = 0;

      await db.transaction((txn) async {
        int batchCount = 0;
        Batch? currentBatch;

        for (int i = 0; i < states.length; i++) {
          final state = states[i];

          try {
            if (currentBatch == null || batchCount >= batchSize) {
              if (currentBatch != null && batchCount > 0) {
                await currentBatch.commit(noResult: true);
              }
              currentBatch = txn.batch();
              batchCount = 0;
            }

            currentBatch.insert(
              'states',
              {
                'id': state.id,
                'name': state.name,
                'country_id': state.countryId,
                'created_on': state.createdOn?.toIso8601String(),
                'updated_at': state.updatedAt?.toIso8601String(),
                'deleted_at': state.deletedAt?.toIso8601String(),
              },
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
            batchCount++;
            successCount++;

            if ((i + 1) % 10 == 0 || i == states.length - 1) {
              onProgress?.call(
                state.name ?? 'Estado',
                i + 1,
                states.length,
                '${'saving_states'.tr()} ${i + 1}/${states.length}',
              );
            }
          } catch (e) {
            failCount++;
            print('❌ Error preparando estado ${state.name}: $e');
          }
        }

        if (currentBatch != null && batchCount > 0) {
          await currentBatch.commit(noResult: true);
        }

        // Eliminar estados que no están en la API
        if (idsToDelete.isNotEmpty) {
          final deleteBatch = txn.batch();
          for (final id in idsToDelete) {
            deleteBatch.delete('states', where: 'id = ?', whereArgs: [id]);
          }
          await deleteBatch.commit(noResult: true);
        }
      });

      print('🎉 Sincronización de estados completada:');
      print('  - Actualizados/Agregados: $successCount');
      print('  - Eliminados: ${idsToDelete.length}');
      print('  - Fallidos: $failCount');
      if (successCount > 0) {
        await GeoDatabase.markTableSynced('states', count: successCount);
      }
    } catch (e) {
      print('❌ Error guardando estados en BD: $e');
      rethrow;
    }
  }

  /// Obtiene la lista de países desde API o base de datos local según conectividad
  Future<List<Country_Model>?> getCountries({
    Function(String, int, int, String)? onProgress,
    bool forceRefresh = false,
  }) async {
    try {
      if (!forceRefresh) {
        final local = await getCountriesFromDatabase();
        if (local != null && local.isNotEmpty) {
          print('🌍 Países desde GeoDatabase (${local.length}) — sin API');
          onProgress?.call(
            'countries'.tr(),
            local.length,
            local.length,
            'already_synced_once'.tr(),
          );
          return local;
        }
      }
      final hasConnection = await ConnectivityHelper.hasInternetConnection();
      if (hasConnection) {
        print('🌐 Obteniendo países desde API');
        return await _getCountriesFromAPI(onProgress: onProgress);
      }
      return await getCountriesFromDatabase();
    } catch (e) {
      print('❌ Error obteniendo países: $e');
      return await getCountriesFromDatabase();
    }
  }

  /// Obtiene países desde la API
  Future<List<Country_Model>?> _getCountriesFromAPI({
    Function(String, int, int, String)? onProgress,
  }) async {
    try {
      print('🔄 Obteniendo países de la API...');
      if (onProgress != null) {
        onProgress(
            'getting_countries'.tr(), 0, 100, 'connecting_to_server'.tr());
      }
      final response = await get('country/all');
      print('🔍 Respuesta de países: $response');

      if (response != null && response is List) {
        print('📜 Respuesta es List con ${response.length} elementos');
        final countries = response.map((json) {
          return Country_Model.fromJson(json);
        }).toList();

        // Guardar en base de datos local
        await _saveCountriesToDatabase(countries, onProgress: onProgress);
        return countries;
      } else {
        print('⚠️ Respuesta de países no es una lista válida');
        return null;
      }
    } catch (e) {
      print('❌ Error parseando países: $e');
      rethrow;
    }
  }

  /// Obtiene países desde la base de datos local (método público)
  Future<List<Country_Model>?> getCountriesFromDatabase() async {
    try {
      print('📱 Obteniendo países desde GeoDatabase...');
      await GeoDatabase.ensureReady();
      final db = await GeoDatabase.database;

      final result = await db.query('countries');
      print('📋 Países obtenidos de BD: ${result.length}');

      return result.map((json) => Country_Model.fromJson(json)).toList();
    } catch (e) {
      print('❌ Error obteniendo países de BD: $e');
      return null;
    }
  }

  /// Guarda países en la base de datos local de forma optimizada
  Future<void> _saveCountriesToDatabase(
    List<Country_Model> countries, {
    Function(String, int, int, String)? onProgress,
  }) async {
    try {
      await GeoDatabase.ensureReady();
      final db = await GeoDatabase.database;

      // Verificar cantidad de registros en la tabla local
      try {
        final countResult =
            await db.rawQuery('SELECT COUNT(*) as count FROM countries');
        final localCount = countResult.first['count'] as int;
        final apiCount = countries.length;

        if (localCount == apiCount && localCount > 0) {
          print(
              '✅ Países ya sincronizados: $localCount registros (igual a API)');
          onProgress?.call('Países', apiCount, apiCount,
              'Ya sincronizados ($apiCount registros)');
          return; // No sincronizar si tienen la misma cantidad
        }

        print('📊 Países: Local=$localCount, API=$apiCount - Sincronizando...');
      } catch (e) {
        // Si la tabla no existe o hay error, continuar con la sincronización
        print(
            '⚠️ Error verificando cantidad de países: $e - Continuando sincronización...');
      }

      print('💾 Guardando ${countries.length} países en la base de datos...');

      // Crear tabla si no existe
      await db.execute('''
        CREATE TABLE IF NOT EXISTS countries (
          id INTEGER PRIMARY KEY,
          sortname TEXT,
          name TEXT,
          phonecode TEXT,
          phonemask TEXT,
          time_zone TEXT,
          created_at TEXT,
          updated_at TEXT,
          deleted_at TEXT
        )
      ''');

      // Agregar columna phonemask si no existe (para migración)
      try {
        await db.execute('ALTER TABLE countries ADD COLUMN phonemask TEXT');
      } catch (e) {
        // La columna ya existe, ignorar error
      }

      // Obtener IDs existentes
      final existingCountries = await db.query('countries', columns: ['id']);
      final existingIds =
          existingCountries.map((row) => row['id'] as int).toSet();
      final apiIds =
          countries.map((c) => c.id ?? 0).where((id) => id > 0).toSet();
      final idsToDelete = existingIds.difference(apiIds);

      // Usar transacción con batch inserts
      const int batchSize = 100;
      int successCount = 0;
      int failCount = 0;

      await db.transaction((txn) async {
        int batchCount = 0;
        Batch? currentBatch;

        for (int i = 0; i < countries.length; i++) {
          final country = countries[i];

          try {
            if (currentBatch == null || batchCount >= batchSize) {
              if (currentBatch != null && batchCount > 0) {
                await currentBatch.commit(noResult: true);
              }
              currentBatch = txn.batch();
              batchCount = 0;
            }

            currentBatch.insert(
              'countries',
              {
                'id': country.id,
                'sortname': country.sortname,
                'name': country.name,
                'phonecode': country.phonecode,
                'phonemask': country.phonemask,
                'time_zone': country.timeZone,
                'created_at': country.createdAt?.toIso8601String(),
                'updated_at': country.updatedAt?.toIso8601String(),
                'deleted_at': country.deletedAt?.toIso8601String(),
              },
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
            batchCount++;
            successCount++;

            if ((i + 1) % 10 == 0 || i == countries.length - 1) {
              onProgress?.call(
                country.name ?? 'País',
                i + 1,
                countries.length,
                '${'saving_countries'.tr()} ${i + 1}/${countries.length}',
              );
            }
          } catch (e) {
            failCount++;
            print('❌ Error preparando país ${country.name}: $e');
          }
        }

        if (currentBatch != null && batchCount > 0) {
          await currentBatch.commit(noResult: true);
        }

        // Eliminar países que no están en la API
        if (idsToDelete.isNotEmpty) {
          final deleteBatch = txn.batch();
          for (final id in idsToDelete) {
            deleteBatch.delete('countries', where: 'id = ?', whereArgs: [id]);
          }
          await deleteBatch.commit(noResult: true);
        }
      });

      print('🎉 Sincronización de países completada:');
      print('  - Actualizados/Agregados: $successCount');
      print('  - Eliminados: ${idsToDelete.length}');
      print('  - Fallidos: $failCount');
      if (successCount > 0) {
        await GeoDatabase.markTableSynced('countries', count: successCount);
      }
    } catch (e) {
      print('❌ Error guardando países en BD: $e');
      rethrow;
    }
  }

  /// Sincroniza `postal_codes` del país (paginado) hacia GeoDatabase.
  Future<int> syncPostalCodesForCountry(
    int countryId, {
    String? countryIso2,
    bool forceRefresh = false,
    Function(String, int, int, String)? onProgress,
  }) async {
    if (countryId <= 0 && (countryIso2 == null || countryIso2.isEmpty)) {
      print('⚠️ syncPostalCodes: sin country_id/iso2');
      return 0;
    }

    await GeoDatabase.ensurePostalCodesTable();
    if (!forceRefresh &&
        countryId > 0 &&
        await GeoDatabase.isPostalSyncedForCountry(countryId)) {
      final n = await GeoDatabase.count('postal_codes');
      print('⏭️ postal_codes ya sync country=$countryId (geo total=$n)');
      onProgress?.call('zip_code'.tr(), 1, 1, 'already_synced_once'.tr());
      return n;
    }

    final hasConnection = await ConnectivityHelper.hasInternetConnection();
    if (!hasConnection) {
      print('📵 Sin red — no se sincronizan postal_codes');
      return await GeoDatabase.count('postal_codes');
    }

    print(
        '🌍 Sync postal_codes country=$countryId iso2=${countryIso2 ?? ""}...');
    onProgress?.call('zip_code'.tr(), 0, 1, 'connecting_to_server'.tr());

    final db = await GeoDatabase.database;
    var page = 1;
    var lastPage = 1;
    var totalSaved = 0;
    const perPage = 2000;

    // Reemplazar filas del país al re-sync forzado.
    if (forceRefresh && countryId > 0) {
      await db.delete(
        'postal_codes',
        where: 'country_id = ?',
        whereArgs: [countryId],
      );
    }

    // Usar dio directo: Apis.get() unwrappea `data` y pierde `meta` de paginación.
    await ensureFreshToken();
    final authToken = fullvendorsalesmanSharedPref.instance.token;

    do {
      final http = await dio.get(
        '${baseUrl}postal-codes/sync',
        queryParameters: {
          if (countryId > 0) 'country_id': countryId,
          if (countryIso2 != null && countryIso2.isNotEmpty)
            'country_iso2': countryIso2,
          'page': page,
          'per_page': perPage,
        },
        options: Options(
          headers: {
            if (authToken.isNotEmpty) 'Authorization': 'Bearer $authToken',
            'Accept': 'application/json',
          },
          responseType: ResponseType.json,
          validateStatus: (s) => s != null && s < 500,
        ),
      );

      if ((http.statusCode ?? 0) >= 400) {
        print('⚠️ postal-codes/sync HTTP ${http.statusCode}: ${http.data}');
        break;
      }

      final response = http.data;
      List<dynamic> rows = const [];
      if (response is List) {
        rows = response;
        lastPage = page;
      } else if (response is Map) {
        final data = response['data'];
        if (data is List) rows = data;
        final meta = response['meta'];
        if (meta is Map) {
          lastPage = int.tryParse('${meta['last_page']}') ?? page;
        } else {
          lastPage = page;
        }
      } else {
        print('⚠️ postal-codes/sync formato inesperado: $response');
        break;
      }

      if (rows.isEmpty) break;

      final batch = db.batch();
      for (final raw in rows) {
        if (raw is! Map) continue;
        final map = Map<String, dynamic>.from(raw);
        final model = PostalCode_Model.fromJson(map);
        if ((model.postalCode ?? '').isEmpty) continue;
        batch.insert(
          'postal_codes',
          {
            'id': model.id,
            'country_iso2': model.countryIso2,
            'postal_code': model.postalCode,
            'place_name': model.placeName,
            'admin_name1': model.adminName1,
            'admin_code1': model.adminCode1,
            'country_id': model.countryId ?? countryId,
            'state_id': model.stateId,
            'city_id': model.cityId,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        totalSaved++;
      }
      await batch.commit(noResult: true);

      onProgress?.call(
        'zip_code'.tr(),
        page,
        lastPage,
        'ZIP $page/$lastPage ($totalSaved)',
      );
      print('📦 postal_codes page $page/$lastPage (+${rows.length})');
      page++;
    } while (page <= lastPage);

    if (countryId > 0) {
      await GeoDatabase.markPostalSyncedForCountry(countryId,
          count: totalSaved);
    }
    print('✅ postal_codes sync listo: $totalSaved filas');
    return totalSaved;
  }

  /// Consulta local de ZIP (filtrado por city → state → country).
  Future<List<PostalCode_Model>> getPostalCodesFromDatabase({
    int? countryId,
    int? stateId,
    String? cityId,
    String? query,
    int limit = 500,
  }) async {
    try {
      await GeoDatabase.ensurePostalCodesTable();
      final db = await GeoDatabase.database;
      final where = <String>[];
      final args = <dynamic>[];

      if (cityId != null && cityId.trim().isNotEmpty) {
        final asInt = int.tryParse(cityId.trim());
        if (asInt != null) {
          where.add('city_id = ?');
          args.add(asInt);
        }
      } else if (stateId != null && stateId > 0) {
        where.add('state_id = ?');
        args.add(stateId);
      } else if (countryId != null && countryId > 0) {
        where.add('country_id = ?');
        args.add(countryId);
      }

      final q = (query ?? '').trim();
      if (q.isNotEmpty) {
        where.add('(postal_code LIKE ? OR place_name LIKE ?)');
        args.add('$q%');
        args.add('%$q%');
      }

      final rows = await db.query(
        'postal_codes',
        where: where.isEmpty ? null : where.join(' AND '),
        whereArgs: where.isEmpty ? null : args,
        orderBy: 'postal_code ASC',
        limit: limit,
      );

      final seen = <String>{};
      final out = <PostalCode_Model>[];
      for (final row in rows) {
        final m = PostalCode_Model.fromJson(row);
        final code = (m.postalCode ?? '').trim();
        if (code.isEmpty || seen.contains(code)) continue;
        seen.add(code);
        out.add(m);
      }
      return out;
    } catch (e) {
      print('❌ getPostalCodesFromDatabase: $e');
      return [];
    }
  }

  /// Búsqueda ZIP en API (online) y cachea resultado local.
  Future<List<PostalCode_Model>> searchPostalCodes({
    int? countryId,
    int? stateId,
    String? cityId,
    String? term,
  }) async {
    final local = await getPostalCodesFromDatabase(
      countryId: countryId,
      stateId: stateId,
      cityId: cityId,
      query: term,
    );
    if (local.isNotEmpty) return local;

    final hasConnection = await ConnectivityHelper.hasInternetConnection();
    if (!hasConnection) return local;

    try {
      final response = await get(
        'postal-codes/search',
        queryParameters: {
          if (countryId != null && countryId > 0) 'country_id': countryId,
          if (stateId != null && stateId > 0) 'state_id': stateId,
          if (cityId != null && cityId.trim().isNotEmpty)
            'city_id': int.tryParse(cityId.trim()) ?? cityId,
          if (term != null && term.trim().isNotEmpty) 'q': term.trim(),
        },
      );

      List<dynamic> rows = const [];
      if (response is List) {
        rows = response;
      } else if (response is Map && response['data'] is List) {
        rows = response['data'] as List;
      }

      final out = <PostalCode_Model>[];
      final db = await GeoDatabase.database;
      await GeoDatabase.ensurePostalCodesTable();
      final batch = db.batch();
      for (final raw in rows) {
        if (raw is! Map) continue;
        final m = PostalCode_Model.fromJson(Map<String, dynamic>.from(raw));
        if ((m.postalCode ?? '').isEmpty) continue;
        out.add(m);
        // Cache ligero (id puede venir como zip string → generar id estable)
        final id = m.id ?? (m.postalCode!.hashCode.abs() % 2000000000);
        batch.insert(
          'postal_codes',
          {
            'id': id,
            'country_iso2': m.countryIso2,
            'postal_code': m.postalCode,
            'place_name': m.placeName,
            'admin_name1': m.adminName1,
            'admin_code1': m.adminCode1,
            'country_id': m.countryId ?? countryId,
            'state_id': m.stateId ?? stateId,
            'city_id': m.cityId ?? int.tryParse(cityId ?? ''),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
      return out;
    } catch (e) {
      print('⚠️ searchPostalCodes API: $e');
      return local;
    }
  }

  /// Obtiene la lista de grupos de clientes desde API o base de datos local según conectividad
  Future<List<CustomerGroup>?> getCustomerGroups({
    Function(String, int, int, String)? onProgress,
  }) async {
    try {
      // Verificar conectividad
      final hasConnection = await ConnectivityHelper.hasInternetConnection();

      if (hasConnection) {
        print(
            '🌐 Conectividad disponible - obteniendo grupos de clientes desde API');
        return await _getCustomerGroupsFromAPI(onProgress: onProgress);
      } else {
        print(
            '📱 Sin conectividad - obteniendo grupos de clientes desde base de datos local');
        return await getCustomerGroupsFromDatabase();
      }
    } catch (e) {
      print('❌ Error obteniendo grupos de clientes: $e');
      // En caso de error, intentar desde base de datos local
      return await getCustomerGroupsFromDatabase();
    }
  }

  List<CustomerGroup> _parseCustomerGroupList(dynamic raw) {
    List<dynamic> list;
    if (raw is List) {
      list = raw;
    } else if (raw is Map && raw['data'] is List) {
      list = raw['data'] as List;
    } else {
      return [];
    }
    final out = <CustomerGroup>[];
    for (final item in list) {
      try {
        if (item is Map<String, dynamic>) {
          out.add(CustomerGroup.fromJson(item));
        } else if (item is Map) {
          out.add(CustomerGroup.fromJson(Map<String, dynamic>.from(item)));
        }
      } catch (e) {
        print('⚠️ Grupo omitido (parse): $e');
      }
    }
    return out;
  }

  /// Obtiene grupos de clientes desde la API
  Future<List<CustomerGroup>?> _getCustomerGroupsFromAPI({
    Function(String, int, int, String)? onProgress,
  }) async {
    try {
      print('🔄 Obteniendo grupos de clientes de la API...');
      if (onProgress != null) {
        onProgress('getting_customer_groups'.tr(), 0, 100,
            'connecting_to_server'.tr());
      }
      final companyId = _resolveCompanyId();
      final response = await get(
        'customergroup/all',
        queryParameters: {
          if (companyId > 0) 'company_id': companyId,
        },
      );
      print('🔍 Respuesta de grupos de clientes: $response');

      var customerGroups = _parseCustomerGroupList(response);
      customerGroups =
          _filterByActiveCompany(customerGroups, (g) => g.companyId);
      if (customerGroups.isEmpty) {
        print('⚠️ Respuesta de grupos de clientes vacía o no válida');
        return null;
      }

      print('📜 ${customerGroups.length} grupos de clientes parseados');
      await _saveCustomerGroupsToDatabase(customerGroups,
          onProgress: onProgress);
      return customerGroups;
    } catch (e) {
      print('❌ Error parseando grupos de clientes: $e');
      rethrow;
    }
  }

  /// Obtiene grupos de clientes desde la base de datos local (método público)
  Future<List<CustomerGroup>?> getCustomerGroupsFromDatabase() async {
    try {
      print('📱 Obteniendo grupos de clientes desde base de datos local...');
      final db = await SyncDatabase.database;
      await SyncDatabase.ensureCustomerGroupsTableOn(db);

      final companyId = _resolveCompanyId();
      final result = companyId > 0
          ? await db.query(
              'customer_groups',
              where: 'company_id = ?',
              whereArgs: [companyId],
            )
          : await db.query('customer_groups');
      print(
          '📋 Grupos de clientes obtenidos de BD: ${result.length} (company=$companyId)');

      return result.map((row) {
        final json = Map<String, dynamic>.from(row);
        if (json.containsKey('default_group')) {
          json['default'] = json['default_group'];
          json.remove('default_group');
        }
        return CustomerGroup.fromJson(json);
      }).toList();
    } catch (e) {
      print('❌ Error obteniendo grupos de clientes de BD: $e');
      return null;
    }
  }

  /// Guarda grupos de clientes en la base de datos local de forma optimizada
  Future<void> _saveCustomerGroupsToDatabase(
    List<CustomerGroup> customerGroups, {
    Function(String, int, int, String)? onProgress,
  }) async {
    try {
      print(
          '💾 Guardando ${customerGroups.length} grupos de clientes en la base de datos...');
      final db = await SyncDatabase.database;
      await SyncDatabase.ensureCustomerGroupsTableOn(db);

      final companyId = _resolveCompanyId();
      // Obtener IDs existentes (solo empresa activa)
      final existingGroups = companyId > 0
          ? await db.query(
              'customer_groups',
              columns: ['group_id'],
              where: 'company_id = ?',
              whereArgs: [companyId],
            )
          : await db.query('customer_groups', columns: ['group_id']);
      final existingIds =
          existingGroups.map((row) => row['group_id'] as int).toSet();
      print(
          '📊 Grupos existentes en DB (company=$companyId): ${existingIds.length}');

      // Obtener IDs de la API
      final apiIds = customerGroups
          .map((g) => g.groupId ?? 0)
          .where((id) => id > 0)
          .toSet();
      print('📊 Grupos recibidos de API: ${apiIds.length}');

      // Identificar grupos a eliminar
      final idsToDelete = existingIds.difference(apiIds);
      print('🗑️ Grupos a eliminar: ${idsToDelete.length}');

      // Usar transacción con batch inserts
      const int batchSize = 100;
      int successCount = 0;
      int failCount = 0;

      await db.transaction((txn) async {
        int batchCount = 0;
        Batch? currentBatch;

        for (int i = 0; i < customerGroups.length; i++) {
          final group = customerGroups[i];

          try {
            if (currentBatch == null || batchCount >= batchSize) {
              if (currentBatch != null && batchCount > 0) {
                await currentBatch.commit(noResult: true);
                print(
                    '✅ Lote de $batchCount grupos guardado ($i/${customerGroups.length})');
              }
              currentBatch = txn.batch();
              batchCount = 0;
            }

            final groupData = group.toJson();
            groupData['default_group'] = groupData[
                'default']; // Mapear 'default' a 'default_group' para la BD
            groupData.remove(
                'default'); // Remover 'default' ya que es palabra reservada en SQL

            currentBatch.insert(
              'customer_groups',
              groupData,
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
            batchCount++;
            successCount++;

            if ((i + 1) % 10 == 0 || i == customerGroups.length - 1) {
              onProgress?.call(
                group.name ?? 'Grupo ${group.groupId}',
                i + 1,
                customerGroups.length,
                '${'saving_customer_groups'.tr()} ${i + 1}/${customerGroups.length}',
              );
            }
          } catch (e) {
            failCount++;
            print('❌ Error preparando grupo ${group.name}: $e');
          }
        }

        if (currentBatch != null && batchCount > 0) {
          await currentBatch.commit(noResult: true);
        }

        // Eliminar grupos que no están en la API
        if (idsToDelete.isNotEmpty) {
          final deleteBatch = txn.batch();
          for (final id in idsToDelete) {
            deleteBatch.delete('customer_groups',
                where: 'group_id = ?', whereArgs: [id]);
          }
          await deleteBatch.commit(noResult: true);
        }
      });

      print('🎉 Sincronización de grupos de clientes completada:');
      print('  - Actualizados/Agregados: $successCount');
      print('  - Eliminados: ${idsToDelete.length}');
      print('  - Fallidos: $failCount');
    } catch (e) {
      print('❌ Error guardando grupos de clientes en BD: $e');
      rethrow;
    }
  }

  /// Obtiene la lista de términos de venta desde API o base de datos local según conectividad
  Future<List<TermsOfSale>?> getTermsOfSale({
    Function(String, int, int, String)? onProgress,
  }) async {
    try {
      // Verificar conectividad
      final hasConnection = await ConnectivityHelper.hasInternetConnection();

      if (hasConnection) {
        print(
            '🌐 Conectividad disponible - obteniendo términos de venta desde API');
        return await _getTermsOfSaleFromAPI(onProgress: onProgress);
      } else {
        print(
            '📱 Sin conectividad - obteniendo términos de venta desde base de datos local');
        return await getTermsOfSaleFromDatabase();
      }
    } catch (e) {
      print('❌ Error obteniendo términos de venta: $e');
      // En caso de error, intentar desde base de datos local
      return await getTermsOfSaleFromDatabase();
    }
  }

  List<TermsOfSale> _parseTermsOfSaleList(dynamic raw) {
    List<dynamic> list;
    if (raw is List) {
      list = raw;
    } else if (raw is Map && raw['data'] is List) {
      list = raw['data'] as List;
    } else {
      return [];
    }
    final out = <TermsOfSale>[];
    for (final item in list) {
      try {
        if (item is Map<String, dynamic>) {
          out.add(TermsOfSale.fromJson(item));
        } else if (item is Map) {
          out.add(TermsOfSale.fromJson(Map<String, dynamic>.from(item)));
        }
      } catch (e) {
        print('⚠️ Término omitido (parse): $e');
      }
    }
    return out;
  }

  /// Obtiene términos de venta desde la API
  Future<List<TermsOfSale>?> _getTermsOfSaleFromAPI({
    Function(String, int, int, String)? onProgress,
  }) async {
    try {
      print('🔄 Obteniendo términos de venta de la API...');
      if (onProgress != null) {
        onProgress(
            'getting_terms_of_sale'.tr(), 0, 100, 'connecting_to_server'.tr());
      }
      final companyId = _resolveCompanyId();
      final response = await get(
        'termsofsale/all',
        queryParameters: {
          if (companyId > 0) 'company_id': companyId,
        },
      );
      print('🔍 Respuesta de términos de venta: $response');

      var termsOfSale = _parseTermsOfSaleList(response);
      termsOfSale = _filterByActiveCompany(termsOfSale, (t) => t.companyId);
      if (termsOfSale.isEmpty) {
        print('⚠️ Respuesta de términos de venta vacía o no válida');
        return null;
      }

      print('📜 ${termsOfSale.length} términos de venta parseados');
      await _saveTermsOfSaleToDatabase(termsOfSale, onProgress: onProgress);
      return termsOfSale;
    } catch (e) {
      print('❌ Error parseando términos de venta: $e');
      rethrow;
    }
  }

  /// Obtiene términos de venta desde la base de datos local (método público)
  Future<List<TermsOfSale>?> getTermsOfSaleFromDatabase() async {
    try {
      print('📱 Obteniendo términos de venta desde base de datos local...');
      final db = await SyncDatabase.database;
      await SyncDatabase.ensureTermsOfSaleTableOn(db);

      final companyId = _resolveCompanyId();
      final result = companyId > 0
          ? await db.query(
              'terms_of_sale',
              where: 'company_id = ?',
              whereArgs: [companyId],
            )
          : await db.query('terms_of_sale');
      print(
          '📋 Términos de venta obtenidos de BD: ${result.length} (company=$companyId)');

      return result.map((row) {
        final json = Map<String, dynamic>.from(row);
        if (json.containsKey('default_term')) {
          json['default'] = json['default_term'];
          json.remove('default_term');
        }
        return TermsOfSale.fromJson(json);
      }).toList();
    } catch (e) {
      print('❌ Error obteniendo términos de venta de BD: $e');
      return null;
    }
  }

  /// Guarda términos de venta en la base de datos local de forma optimizada
  Future<void> _saveTermsOfSaleToDatabase(
    List<TermsOfSale> termsOfSale, {
    Function(String, int, int, String)? onProgress,
  }) async {
    try {
      print(
          '💾 Guardando ${termsOfSale.length} términos de venta en la base de datos...');
      final db = await SyncDatabase.database;
      await SyncDatabase.ensureTermsOfSaleTableOn(db);

      print('🏗️ Verificando tabla terms_of_sale...');

      final companyId = _resolveCompanyId();
      final existingTerms = companyId > 0
          ? await db.query(
              'terms_of_sale',
              columns: ['term_id'],
              where: 'company_id = ?',
              whereArgs: [companyId],
            )
          : await db.query('terms_of_sale', columns: ['term_id']);
      final existingIds =
          existingTerms.map((row) => row['term_id'] as int).toSet();
      print(
          '📊 Términos existentes en DB (company=$companyId): ${existingIds.length}');

      // Obtener IDs de la API
      final apiIds =
          termsOfSale.map((t) => t.termId ?? 0).where((id) => id > 0).toSet();
      print('📊 Términos recibidos de API: ${apiIds.length}');

      // Identificar términos a eliminar
      final idsToDelete = existingIds.difference(apiIds);
      print('🗑️ Términos a eliminar: ${idsToDelete.length}');

      // Usar transacción con batch inserts
      const int batchSize = 100;
      int successCount = 0;
      int failCount = 0;

      await db.transaction((txn) async {
        int batchCount = 0;
        Batch? currentBatch;

        for (int i = 0; i < termsOfSale.length; i++) {
          final term = termsOfSale[i];

          try {
            if (currentBatch == null || batchCount >= batchSize) {
              if (currentBatch != null && batchCount > 0) {
                await currentBatch.commit(noResult: true);
                print(
                    '✅ Lote de $batchCount términos guardado ($i/${termsOfSale.length})');
              }
              currentBatch = txn.batch();
              batchCount = 0;
            }

            final termData = term.toJson();
            termData['default_term'] = termData[
                'default']; // Mapear 'default' a 'default_term' para la BD
            termData.remove(
                'default'); // Remover 'default' ya que es palabra reservada en SQL

            currentBatch.insert(
              'terms_of_sale',
              termData,
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
            batchCount++;
            successCount++;

            if ((i + 1) % 10 == 0 || i == termsOfSale.length - 1) {
              onProgress?.call(
                term.name ?? 'Término ${term.termId}',
                i + 1,
                termsOfSale.length,
                '${'saving_terms_of_sale'.tr()} ${i + 1}/${termsOfSale.length}',
              );
            }
          } catch (e) {
            failCount++;
            print('❌ Error preparando término ${term.name}: $e');
          }
        }

        if (currentBatch != null && batchCount > 0) {
          await currentBatch.commit(noResult: true);
        }

        // Eliminar términos que no están en la API
        if (idsToDelete.isNotEmpty) {
          final deleteBatch = txn.batch();
          for (final id in idsToDelete) {
            deleteBatch
                .delete('terms_of_sale', where: 'term_id = ?', whereArgs: [id]);
          }
          await deleteBatch.commit(noResult: true);
        }
      });

      print('🎉 Sincronización de términos de venta completada:');
      print('  - Actualizados/Agregados: $successCount');
      print('  - Eliminados: ${idsToDelete.length}');
      print('  - Fallidos: $failCount');
    } catch (e) {
      print('❌ Error guardando términos de venta en BD: $e');
      rethrow;
    }
  }

  /// Verifica si una URL contiene "no-img" (no debe descargarse)
  bool _isNoImageUrl(String? url) {
    if (url == null || url.isEmpty) return true;
    final lowerUrl = url.toLowerCase();
    return lowerUrl.contains('no-img') ||
        lowerUrl.contains('noimg') ||
        lowerUrl.contains('no_image') ||
        lowerUrl.contains('placeholder');
  }

  /// Sincroniza todas las imágenes de productos y categorías
  /// Solo descarga las imágenes que no existen en la tabla imagenes
  /// Optimizado: no descarga URLs con "no-img", usa imagen por defecto
  /// Procesa en paralelo usando lotes para mejor rendimiento
  Future<void> syncImages({
    Function(String, int, int, String)? onProgress,
  }) async {
    // Chrome/PWA: no descargar; Image.network lee la URL de origen.
    if (kIsWeb) {
      print('🌐 Web/PWA: syncImages omitido');
      onProgress?.call('Imágenes', 1, 1, 'Omitido en web');
      return;
    }
    try {
      print('🖼️ Iniciando sincronización de imágenes...');

      await SyncDatabase.ensureImagenesTable();
      final db = await SyncDatabase.database;

      // Solo claves (sin BLOB): cargar `imagen` entero OOM (~cientos de MB).
      final existingImages = await db.query(
        'imagenes',
        columns: ['tipo', 'idobj'],
      );
      final existingKeys = <String>{};
      for (var img in existingImages) {
        final tipo = img['tipo'] as int?;
        final idobj = img['idobj'] as int?;
        if (tipo == null || idobj == null) continue;
        existingKeys.add('$tipo-$idobj');
      }
      print('📊 Imágenes existentes: ${existingKeys.length}');

      // Limpiar placeholders 1x1 (cuadros verdes) de syncs anteriores
      await purgePlaceholderImages();

      int totalImages = 0;
      int downloadedImages = 0;
      int skippedImages = 0;
      int failedImages = 0;

      // Lotes chicos: cada imagen puede ser varios MB en el heap.
      const int parallelBatchSize = 2;

      // Sincronizar imágenes de categorías (tipo = 2)
      print('🖼️ Sincronizando imágenes de categorías...');
      final categories = await db.query(
        'categories',
        columns: ['cat_id', 'imageurl'],
        where: 'imageurl IS NOT NULL AND imageurl != ?',
        whereArgs: [''],
      );

      // Filtrar categorías que necesitan procesamiento
      final categoriesToProcess = <Map<String, dynamic>>[];
      for (var category in categories) {
        final catId = category['cat_id'] as int;
        final imageUrl = category['imageurl'] as String?;
        if (imageUrl == null || imageUrl.isEmpty) continue;

        final key = '2-$catId';
        if (!existingKeys.contains(key)) {
          categoriesToProcess.add({
            'cat_id': catId,
            'imageurl': imageUrl,
            'key': key,
          });
          totalImages++;
        } else {
          skippedImages++;
        }
      }

      // Procesar categorías en lotes paralelos
      for (int i = 0; i < categoriesToProcess.length; i += parallelBatchSize) {
        final batch =
            categoriesToProcess.skip(i).take(parallelBatchSize).toList();

        // Procesar este lote en paralelo
        final results = await Future.wait(
          batch.map((category) => _processImageItem(
                tipo: 2,
                idobj: category['cat_id'] as int,
                imageUrl: category['imageurl'] as String,
                key: category['key'] as String,
              )),
        );

        // Guardar resultados en batch a la BD
        await db.transaction((txn) async {
          final batch = txn.batch();
          int dbBatchCount = 0;

          for (var result in results) {
            if (result != null) {
              batch.insert(
                'imagenes',
                {
                  'tipo': 2,
                  'idobj': result['idobj'] as int,
                  'imagen': result['imageBytes'] as Uint8List,
                },
                conflictAlgorithm: ConflictAlgorithm.replace,
              );
              dbBatchCount++;
              existingKeys.add(result['key'] as String);
              downloadedImages++;
            } else {
              failedImages++;
            }
          }

          if (dbBatchCount > 0) {
            await batch.commit(noResult: true);
          }
        });

        // Notificar progreso
        if (onProgress != null) {
          final processed = i + batch.length;
          onProgress(
            'categories'.tr(),
            processed,
            categoriesToProcess.length,
            'processing_images'.tr(),
          );
        }
        // Ceder el event loop + liberar SQLite para lecturas de UI.
        await Future<void>.delayed(const Duration(milliseconds: 24));
      }

      // Sincronizar imágenes de productos (tipo = 1)
      print('🖼️ Sincronizando imágenes de productos...');
      final products = await db.query(
        'products',
        columns: ['pro_id', 'Img', 'imgURL', 'simgURL'],
      );

      // Filtrar productos que necesitan procesamiento
      final productsToProcess = <Map<String, dynamic>>[];
      for (var product in products) {
        final proId = product['pro_id'] as int;
        // Preferir URL completa (como web): imgURL → Img → simgURL
        String? imageUrl;
        for (final key in ['imgURL', 'Img', 'simgURL']) {
          final v = product[key]?.toString().trim() ?? '';
          if (v.isNotEmpty && v.toLowerCase() != 'null') {
            imageUrl = v;
            break;
          }
        }
        if (imageUrl == null || imageUrl.isEmpty) continue;

        final key = '1-$proId';
        if (!existingKeys.contains(key)) {
          productsToProcess.add({
            'pro_id': proId,
            'Img': imageUrl,
            'key': key,
          });
          totalImages++;
        } else {
          skippedImages++;
        }
      }

      // Procesar productos en lotes paralelos
      for (int i = 0; i < productsToProcess.length; i += parallelBatchSize) {
        final batch =
            productsToProcess.skip(i).take(parallelBatchSize).toList();

        // Procesar este lote en paralelo
        final results = await Future.wait(
          batch.map((product) => _processImageItem(
                tipo: 1,
                idobj: product['pro_id'] as int,
                imageUrl: product['Img'] as String,
                key: product['key'] as String,
              )),
        );

        // Guardar resultados en batch a la BD
        await db.transaction((txn) async {
          final batch = txn.batch();
          int dbBatchCount = 0;

          for (var result in results) {
            if (result != null) {
              batch.insert(
                'imagenes',
                {
                  'tipo': 1,
                  'idobj': result['idobj'] as int,
                  'imagen': result['imageBytes'] as Uint8List,
                },
                conflictAlgorithm: ConflictAlgorithm.replace,
              );
              dbBatchCount++;
              existingKeys.add(result['key'] as String);
              downloadedImages++;
            } else {
              failedImages++;
            }
          }

          if (dbBatchCount > 0) {
            await batch.commit(noResult: true);
          }
        });

        // Notificar progreso
        if (onProgress != null) {
          final processed = i + batch.length;
          onProgress(
            'products'.tr(),
            processed,
            productsToProcess.length,
            'processing_images'.tr(),
          );
        }
        await Future<void>.delayed(const Duration(milliseconds: 24));
      }

      print('🎉 Sincronización de imágenes completada:');
      print('  - Total de imágenes: $totalImages');
      print('  - Descargadas: $downloadedImages');
      print('  - Omitidas (ya existían): $skippedImages');
      print('  - Fallidas: $failedImages');
    } catch (e) {
      print('❌ Error sincronizando imágenes: $e');
      rethrow;
    }
  }

  /// Procesa un item de imagen. No guarda placeholders 1x1 (envenenan el cache).
  /// Retorna un mapa con los datos o null si falla / no-img.
  Future<Map<String, dynamic>?> _processImageItem({
    required int tipo,
    required int idobj,
    required String imageUrl,
    required String key,
  }) async {
    try {
      // no-img / placeholder: no cachear basura
      if (_isNoImageUrl(imageUrl)) {
        return null;
      }

      final downloaded = await getImage(imageUrl);
      if (downloaded == null || isPlaceholderImageBytes(downloaded)) {
        // Fallo de descarga: no guardar default (permite reintento en próximo sync)
        return null;
      }

      return {
        'tipo': tipo,
        'idobj': idobj,
        'imageBytes': downloaded,
        'key': key,
        'isDownloaded': true,
      };
    } catch (e) {
      print('❌ Error procesando imagen (tipo: $tipo, idobj: $idobj): $e');
      return null;
    }
  }

  /// Obtiene una imagen de la tabla imagenes (ignora placeholders 1x1 verdes).
  Future<Uint8List?> getImageFromDatabase(int tipo, int idobj) async {
    try {
      await SyncDatabase.ensureImagenesTable();
      final db = await SyncDatabase.database;
      final result = await db.query(
        'imagenes',
        columns: ['imagen'],
        where: 'tipo = ? AND idobj = ?',
        whereArgs: [tipo, idobj],
        limit: 1,
      );

      if (result.isNotEmpty && result.first['imagen'] != null) {
        final raw = result.first['imagen'];
        Uint8List? bytes;
        if (raw is Uint8List && raw.isNotEmpty) {
          bytes = raw;
        } else if (raw is List<int> && raw.isNotEmpty) {
          bytes = Uint8List.fromList(raw);
        }
        if (bytes != null && !isPlaceholderImageBytes(bytes)) {
          return bytes;
        }
        // Placeholder basura: borrar para que el próximo sync reintente
        if (bytes != null && isPlaceholderImageBytes(bytes)) {
          await db.delete(
            'imagenes',
            where: 'tipo = ? AND idobj = ?',
            whereArgs: [tipo, idobj],
          );
        }
      }
      return null;
    } catch (e) {
      print('❌ Error obteniendo imagen de BD: $e');
      return null;
    }
  }

  /// Elimina placeholders 1x1 de la tabla imagenes (cuadros verdes).
  /// Usa SQL (no carga BLOBs en memoria — eso bloqueaba la UI).
  Future<int> purgePlaceholderImages() async {
    try {
      await SyncDatabase.ensureImagenesTable();
      final db = await SyncDatabase.database;
      final purged = await db.rawDelete(
        'DELETE FROM imagenes WHERE imagen IS NULL OR length(imagen) < 200',
      );
      if (purged > 0) {
        print('🧹 Placeholders de imagen eliminados: $purged');
      }
      return purged;
    } catch (e) {
      print('⚠️ purgePlaceholderImages: $e');
      return 0;
    }
  }

  // ---------------------------------------------------------------------------
  // Company Chat (chat empresarial)
  // ---------------------------------------------------------------------------

  /// Resuelve el company_id activo (globals → prefs → userInfo).
  int _resolveCompanyId() {
    final globals = GlobalVariables();
    if (globals.companyId > 0) return globals.companyId;

    final prefId = fullvendorsalesmanSharedPref.instance.companyId ?? 0;
    if (prefId > 0) {
      globals.companyId = prefId;
      return prefId;
    }

    try {
      final raw = fullvendorsalesmanSharedPref.instance.userInfo;
      if (raw.isNotEmpty) {
        final login = LoginDataModel.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
        final fromLogin =
            (login.companies != null && login.companies!.isNotEmpty)
                ? (login.companies!.first.companyId ?? 0)
                : 0;
        if (fromLogin > 0) {
          globals.companyId = fromLogin;
          fullvendorsalesmanSharedPref.instance.companyId = fromLogin;
          return fromLogin;
        }
      }
    } catch (e) {
      print('⚠️ No se pudo resolver company_id desde userInfo: $e');
    }

    if (globals.Companies != null && globals.Companies!.isNotEmpty) {
      final id = globals.Companies!.first.companyId ?? 0;
      if (id > 0) {
        globals.companyId = id;
        fullvendorsalesmanSharedPref.instance.companyId = id;
        return id;
      }
    }
    return 0;
  }

  Map<String, dynamic> _chatCompanyQuery([Map<String, dynamic>? extra]) {
    final companyId = _resolveCompanyId();
    return {
      if (companyId > 0) 'company_id': companyId,
      ...?extra,
    };
  }

  dynamic _unwrapChatPayload(dynamic raw) {
    if (raw == null) return null;
    if (raw is Map) {
      final map = JsonParsers.asMap(raw)!;
      if (map.containsKey('data')) return map['data'];
    }
    return raw;
  }

  List<Map<String, dynamic>> _asMapList(dynamic raw) {
    final unwrapped = _unwrapChatPayload(raw);
    if (unwrapped is List) {
      return unwrapped
          .map((e) => JsonParsers.asMap(e))
          .whereType<Map<String, dynamic>>()
          .toList();
    }
    if (unwrapped is Map) {
      final map = JsonParsers.asMap(unwrapped)!;
      for (final key in [
        'items',
        'conversations',
        'contacts',
        'messages',
        'data'
      ]) {
        final nested = map[key];
        if (nested is List) {
          return nested
              .map((e) => JsonParsers.asMap(e))
              .whereType<Map<String, dynamic>>()
              .toList();
        }
      }
    }
    return [];
  }

  /// GET company-chat/contacts
  Future<List<CompanyChatContact>> getCompanyChatContacts() async {
    final raw = await get(
      'company-chat/contacts',
      queryParameters: _chatCompanyQuery(),
    );
    return _asMapList(raw)
        .map(CompanyChatContact.fromJson)
        .where((c) => c.id > 0)
        .toList();
  }

  /// GET company-chat/conversations
  Future<List<CompanyChatConversation>> getCompanyChatConversations({
    int? currentUserId,
  }) async {
    final raw = await get(
      'company-chat/conversations',
      queryParameters: _chatCompanyQuery(),
    );
    return _asMapList(raw)
        .map((m) => CompanyChatConversation.fromJson(
              m,
              currentUserId: currentUserId,
            ))
        .where((c) => c.id > 0)
        .toList();
  }

  /// POST company-chat/conversations — crea o reutiliza DM 1:1
  Future<CompanyChatConversation?> createCompanyChatConversation({
    required int userId,
    int? currentUserId,
  }) async {
    final companyId = _resolveCompanyId();
    final raw = await post(
      'company-chat/conversations',
      queryParameters: _chatCompanyQuery(),
      data: {
        'user_id': userId,
        if (companyId > 0) 'company_id': companyId,
      },
    );
    final data = _unwrapChatPayload(raw);
    final map = JsonParsers.asMap(data) ??
        (data is Map ? JsonParsers.asMap(data['conversation']) : null);
    if (map == null) return null;
    return CompanyChatConversation.fromJson(map, currentUserId: currentUserId);
  }

  /// GET company-chat/conversations/{id}/messages
  Future<CompanyChatMessagesPage> getCompanyChatMessages(
    int conversationId, {
    int page = 1,
    int? currentUserId,
    String? currentUserName,
    String? currentUserEmail,
  }) async {
    final raw = await get(
      'company-chat/conversations/$conversationId/messages',
      queryParameters: _chatCompanyQuery({'page': page}),
    );

    final unwrapped = _unwrapChatPayload(raw);
    List<Map<String, dynamic>> items = [];
    int? currentPage = page;
    int? lastPage;
    bool hasMore = false;

    if (unwrapped is List) {
      items = unwrapped
          .map((e) => JsonParsers.asMap(e))
          .whereType<Map<String, dynamic>>()
          .toList();
    } else if (unwrapped is Map) {
      final map = JsonParsers.asMap(unwrapped)!;
      items = _asMapList(map);
      currentPage = JsonParsers.asInt(map['current_page']) ??
          JsonParsers.asInt(JsonParsers.asMap(map['meta'])?['current_page']) ??
          page;
      lastPage = JsonParsers.asInt(map['last_page']) ??
          JsonParsers.asInt(JsonParsers.asMap(map['meta'])?['last_page']);
      final next =
          map['next_page_url'] ?? JsonParsers.asMap(map['links'])?['next'];
      hasMore = lastPage != null
          ? currentPage < lastPage
          : next != null && next.toString().isNotEmpty;
    }

    final messages = items
        .map((m) => CompanyChatMessage.fromJson(
              m,
              currentUserId: currentUserId,
              currentUserName: currentUserName,
              currentUserEmail: currentUserEmail,
            ))
        .where((m) => m.id > 0)
        .toList();

    return CompanyChatMessagesPage(
      messages: messages,
      currentPage: currentPage,
      lastPage: lastPage,
      hasMore: hasMore || (lastPage != null && currentPage < lastPage),
    );
  }

  /// POST company-chat/conversations/{id}/messages — texto, foto o audio
  Future<CompanyChatMessage?> sendCompanyChatMessage(
    int conversationId, {
    required String type,
    String? body,
    String? filePath,
    String? fileName,
    int? currentUserId,
    String? currentUserName,
    String? currentUserEmail,
  }) async {
    await _verifyTokenAndRefreshIfNeeded();
    final token = fullvendorsalesmanSharedPref.instance.token;
    final companyId = _resolveCompanyId();
    final path = 'company-chat/conversations/$conversationId/messages';
    final query = _chatCompanyQuery();

    dynamic raw;
    if (filePath != null && filePath.isNotEmpty) {
      final form = FormData.fromMap({
        'type': type,
        if (body != null && body.isNotEmpty) 'body': body,
        if (body != null && body.isNotEmpty) 'message': body,
        if (companyId > 0) 'company_id': companyId,
        'file': await MultipartFile.fromFile(
          filePath,
          filename: fileName ?? filePath.split(RegExp(r'[\\/]')).last,
        ),
      });
      print('Positing multipart to server path :\'$baseUrl$path\' type=$type');
      final response = await dio.post(
        '$baseUrl$path',
        queryParameters: query,
        data: form,
        options: Options(
          headers: {
            'Authorization': 'Bearer $token',
            'Accept': 'application/json',
          },
          contentType: 'multipart/form-data',
          followRedirects: true,
          responseType: ResponseType.json,
        ),
      );
      raw = response.data;
    } else {
      raw = await post(
        path,
        queryParameters: query,
        data: {
          'type': type,
          'body': body ?? '',
          'message': body ?? '',
          if (companyId > 0) 'company_id': companyId,
        },
      );
    }

    final data = _unwrapChatPayload(raw);
    final map = JsonParsers.asMap(data) ??
        (data is Map ? JsonParsers.asMap(data['message']) : null);
    if (map == null) return null;
    final msg = CompanyChatMessage.fromJson(
      map,
      currentUserId: currentUserId,
      currentUserName: currentUserName,
      currentUserEmail: currentUserEmail,
    );
    // Lo que yo acabo de enviar siempre va a la derecha
    return msg.isMine ? msg : msg.copyWith(isMine: true);
  }

  /// POST company-chat/conversations/{id}/read
  Future<bool> markCompanyChatConversationRead(int conversationId) async {
    try {
      final companyId = _resolveCompanyId();
      await post(
        'company-chat/conversations/$conversationId/read',
        queryParameters: _chatCompanyQuery(),
        data: {
          if (companyId > 0) 'company_id': companyId,
        },
      );
      return true;
    } catch (e) {
      print('❌ Error marcando chat como leído: $e');
      return false;
    }
  }

  /// POST company-gps/points — registra 1 o varios puntos GPS del seller.
  /// Acepta un punto suelto o un batch en `points` (máx. 200).
  Future<bool> postCompanyGpsPoints({
    required List<Map<String, dynamic>> points,
  }) async {
    if (points.isEmpty) return true;
    try {
      final companyId = _resolveCompanyId();
      final chunkSize = 200;
      for (var i = 0; i < points.length; i += chunkSize) {
        final end =
            (i + chunkSize < points.length) ? i + chunkSize : points.length;
        final chunk = points.sublist(i, end);
        final first = chunk.first;
        final body = <String, dynamic>{
          if (companyId > 0) 'company_id': companyId,
        };
        if (chunk.length == 1) {
          body.addAll({
            'latitude': first['latitude'],
            'longitude': first['longitude'],
            'address': first['address'] ?? '',
            'deviceinfo': first['deviceinfo'] ?? deviceDetails,
            'login': first['login'] ?? 0,
            'created': first['created'],
          });
        } else {
          body['points'] = chunk;
        }
        print('📍 Enviando ${chunk.length} punto(s) GPS...');
        await post(
          'company-gps/points',
          queryParameters: {
            if (companyId > 0) 'company_id': companyId,
          },
          data: body,
        );
      }
      return true;
    } catch (e) {
      print('❌ Error enviando puntos GPS: $e');
      return false;
    }
  }

  /// GET company-chat/unread-count
  Future<CompanyChatUnreadCount> getCompanyChatUnreadCount() async {
    try {
      final raw = await get(
        'company-chat/unread-count',
        queryParameters: _chatCompanyQuery(),
      );
      return CompanyChatUnreadCount.fromJson(_unwrapChatPayload(raw) ?? raw);
    } catch (e) {
      print('❌ Error obteniendo unread chat: $e');
      return const CompanyChatUnreadCount();
    }
  }

  /// GET company-chat/attachments/{attachmentId} — bytes del adjunto
  Future<Uint8List?> getCompanyChatAttachment(int attachmentId) async {
    try {
      await _verifyTokenAndRefreshIfNeeded();
      final token = fullvendorsalesmanSharedPref.instance.token;
      final response = await dio.get(
        '${baseUrl}company-chat/attachments/$attachmentId',
        queryParameters: _chatCompanyQuery(),
        options: Options(
          headers: {
            'Authorization': 'Bearer $token',
            'Accept': '*/*',
          },
          responseType: ResponseType.bytes,
          followRedirects: true,
        ),
      );
      if (response.statusCode == 200 && response.data != null) {
        if (response.data is Uint8List) return response.data as Uint8List;
        if (response.data is List<int>) {
          return Uint8List.fromList(response.data as List<int>);
        }
      }
      return null;
    } catch (e) {
      print('❌ Error descargando adjunto chat $attachmentId: $e');
      return null;
    }
  }
}

/// Excepción para errores de validación al crear cliente (422)
class CustomerValidationException implements Exception {
  final String message;
  final Map<String, dynamic> errors;

  CustomerValidationException({
    required this.message,
    required this.errors,
  });

  @override
  String toString() {
    return 'CustomerValidationException: $message\nErrors: ${errors.toString()}';
  }
}

/// Excepción para errores de autenticación al crear cliente (401)
class CustomerAuthenticationException implements Exception {
  final String message;

  CustomerAuthenticationException({required this.message});

  @override
  String toString() {
    return 'CustomerAuthenticationException: $message';
  }
}

/// Excepción para errores de permisos al crear cliente (403)
class CustomerPermissionException implements Exception {
  final String message;

  CustomerPermissionException({required this.message});

  @override
  String toString() {
    return 'CustomerPermissionException: $message';
  }
}

/// Excepción genérica para otros errores al crear cliente
class CustomerCreationException implements Exception {
  final String message;
  final int? statusCode;
  final dynamic errors;

  CustomerCreationException({
    required this.message,
    this.statusCode,
    this.errors,
  });

  @override
  String toString() {
    return 'CustomerCreationException: $message (Status: $statusCode)';
  }
}
