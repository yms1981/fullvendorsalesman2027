import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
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
import '../Models/CustomerGroup_Model.dart';
import '../Models/TermsOfSale_Model.dart';
import '../Models/Seller_Model.dart';
import '../database/SyncDatabase.dart';
import '../database/LoginTracker.dart';
import '../database/LoginDataConverter.dart';
import '../utils/ConnectivityHelper.dart';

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
            lowerMessage.contains('unauthorized');
      }

      // También verificar por código de estado 401
      if (statusCode == 401) {
        isUnauthenticated = true;
      }

      // Verificar que no sea una petición de login o crear cliente
      final requestPath = err.requestOptions.path.toLowerCase();
      final isLoginRequest =
          requestPath.contains('login') || requestPath.endsWith('/login');
      final isCreateCustomerRequest = requestPath.contains('customer') &&
          (err.requestOptions.method == 'POST' ||
              err.requestOptions.method == 'PUT');

      if (isUnauthenticated && !isLoginRequest && !isCreateCustomerRequest) {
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

/*const String baseUrl = 'https://test.fullvendor.com/api/v2/';
const String sbaseUrl = 'https://test.fullvendor.com/';
const String ssbaseUrl = 'https://test.fullvendor.com';*/

const String baseUrl = 'http://192.168.18.106/api/v2/';
const String sbaseUrl = 'http://192.168.18.106/';
const String ssbaseUrl = 'http://192.168.18.106';
String token = '';
String deviceDetails = '';
String versionName = '1.0.0';
String versionCode = '1';

// DatabaseHelper es estático, no necesita instancia

class Apis {
  static final Apis _instance = Apis._internal();

  static Apis get instance => _instance;

  Apis._internal() {
    dio.options.sendTimeout = const Duration(seconds: 30);
    dio.options.connectTimeout = const Duration(seconds: 30);
//    dio.options.receiveTimeout = const Duration(seconds: 7);

    // Agregar interceptor para manejar reautenticación automática
    dio.interceptors.add(AuthInterceptor());
  }

  factory Apis() {
    return _instance;
  }

  final Dio dio = Dio(BaseOptions(
      connectTimeout:
          const Duration(seconds: 30), // Aumentado de 10 a 30 segundos
      receiveTimeout: const Duration(seconds: 60), // Mantenido en 60 segundos
      sendTimeout: const Duration(seconds: 30) // Aumentado de 10 a 30 segundos
      ));

  String basehttp() {
    return ssbaseUrl;
  }

  /// Obtiene una imagen desde una URL relativa
  /// Completa la URL con ssbaseUrl y envía el token de autenticación
  /// Retorna los bytes de la imagen como Uint8List
  Future<Uint8List?> getImage(String imageUrl) async {
    try {
      // Verificar token antes de hacer la petición
      await _verifyTokenAndRefreshIfNeeded();

      // Construir la URL completa
      String fullUrl;
      if (imageUrl.startsWith('http://') || imageUrl.startsWith('https://')) {
        // Si ya es una URL completa, usarla tal cual
        fullUrl = imageUrl;
      } else {
        // Si es relativa, completarla con ssbaseUrl
        // Asegurar que la URL relativa comience con /
        final cleanUrl = imageUrl.startsWith('/') ? imageUrl : '/$imageUrl';
        fullUrl = '$baseUrl$cleanUrl';
      }

      print('🖼️ Obteniendo imagen desde: $fullUrl');

      // Realizar petición GET con responseType.bytes para obtener la imagen
      final response = await dio.get(
        fullUrl,
        options: Options(
          headers: {
            "Authorization":
                "Bearer ${fullvendorsalesmanSharedPref.instance.token}"
          },
          responseType: ResponseType.bytes, // Importante: obtener bytes
          followRedirects: true,
        ),
      );

      // Verificar que la respuesta sea exitosa
      if (response.statusCode == 200 && response.data != null) {
        final imageBytes = response.data as Uint8List;
        print('✅ Imagen obtenida exitosamente: ${imageBytes.length} bytes');
        return imageBytes;
      } else {
        print('❌ Error obteniendo imagen: Status ${response.statusCode}');
        return null;
      }
    } on DioException catch (e) {
      print('❌ Error DioException al obtener imagen: $e');
      if (e.response != null) {
        print('   Status: ${e.response?.statusCode}');
        print('   Data: ${e.response?.data}');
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

  /// Verifica el token haciendo una petición GET a categorías
  /// Si el token es inválido, ejecuta el proceso de login completo
  Future<bool> _verifyTokenAndRefreshIfNeeded() async {
    // Evitar múltiples verificaciones simultáneas
    if (_isVerifyingToken) {
      print('⏳ Verificación de token ya en curso, esperando...');
      // Esperar hasta que termine la verificación actual
      int attempts = 0;
      while (_isVerifyingToken && attempts < 50) {
        await Future.delayed(const Duration(milliseconds: 100));
        attempts++;
      }
      return true; // Asumir que la verificación concurrente fue exitosa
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

      final response = await dio.get(
        '${baseUrl}categories',
        options: Options(
          headers: {
            "Authorization": "Bearer $currentToken",
          },
          contentType: 'application/json',
          followRedirects: true,
          responseType: ResponseType.json,
        ),
      );

      dynamic responseData = response.data;
      bool isUnauthenticated = false;
      String? errorMessage;
      int? statusCode = response.statusCode;

      // Verificar código de estado 401
      if (statusCode == 401) {
        isUnauthenticated = true;
      }

      // Verificar si la respuesta indica que el usuario no está autenticado
      if (responseData is Map<String, dynamic>) {
        errorMessage = responseData['message']?.toString() ??
            responseData['error']?.toString() ??
            responseData['msg']?.toString();
        if (errorMessage != null) {
          final lowerMessage = errorMessage.toLowerCase();
          isUnauthenticated = isUnauthenticated ||
              lowerMessage.contains('usuario no autenticado') ||
              lowerMessage.contains('no autenticado') ||
              lowerMessage.contains('unauthorized');
        }
      } else if (responseData is String) {
        final lowerMessage = responseData.toLowerCase();
        isUnauthenticated = isUnauthenticated ||
            lowerMessage.contains('usuario no autenticado') ||
            lowerMessage.contains('no autenticado') ||
            lowerMessage.contains('unauthorized');
      }

      if (isUnauthenticated) {
        print('❌ Token inválido detectado: $errorMessage');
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
        // Token válido
        print('✅ Token válido');
        _lastTokenVerification = DateTime.now();
        return true;
      }
    } on DioException catch (e) {
      print('⚠️ Error al verificar token: $e');

      // Verificar si es un error de autenticación
      bool isUnauthenticated = false;
      if (e.response != null) {
        final statusCode = e.response?.statusCode;
        if (statusCode == 401) {
          isUnauthenticated = true;
        }

        final responseData = e.response?.data;
        if (responseData is Map<String, dynamic>) {
          final errorMessage = responseData['message']?.toString() ??
              responseData['error']?.toString() ??
              responseData['msg']?.toString();
          if (errorMessage != null) {
            final lowerMessage = errorMessage.toLowerCase();
            isUnauthenticated = isUnauthenticated ||
                lowerMessage.contains('usuario no autenticado') ||
                lowerMessage.contains('no autenticado') ||
                lowerMessage.contains('unauthorized');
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
      }

      return false;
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
  }) async {
    // Verificar token antes de hacer la petición (excepto para login)
    if (!path.toLowerCase().contains('login')) {
      await _verifyTokenAndRefreshIfNeeded();
    }

    //queryParameters?['language_id'] = LoginDataModel.instance.info?.languageId;
    print("Positing json data to server path :'$baseUrl$path");
    print(jsonEncode(data));
    try {
      final response = await dio.get(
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

      print(jsonEncode(responseData['data']));
      return responseData['data'];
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

  Future<dynamic> post(
    String path, {
    Map<String, dynamic>? queryParameters,
    dynamic data,
  }) async {
    // Verificar token antes de hacer la petición (excepto para login)
    String? token = fullvendorsalesmanSharedPref.instance.token;
    if (!path.toLowerCase().contains('login')) {
      await _verifyTokenAndRefreshIfNeeded();
    }

    //queryParameters?['language_id'] = LoginDataModel.instance.info?.languageId;
    print("Positing json data to server path :'$baseUrl$path");
    print(jsonEncode(data));
    try {
      final response = await dio.post(
        '$baseUrl$path',
        //  queryParameters: queryParameters,
        options: Options(
          headers: {'Authorization': 'Bearer $token'},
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
    //await _verifyTokenAndRefreshIfNeeded();
    String token = await getUserToken(
            email: fullvendorsalesmanSharedPref.instance.email,
            password: fullvendorsalesmanSharedPref.instance.password) ??
        '';
    if (token == '') {
      throw Exception('Error getting token');
    }
    /*final response = await dio.post(
      '$baseUrl/order/create',
      options: Options(
        headers: {'Authorization': 'Bearer $token'},
        contentType: 'application/json',
        responseType: ResponseType.json,
        validateStatus: (status) =>
            status != null && status >= 200 && status < 300,
      ),
      data: jsonEncode(orderJson),
    );
    return response.data;*/

    var headers = {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json'
    };
    var data = json.encode(orderJson);
    debugPrint("Data: $data");
    var dio = Dio();
    debugPrint("URL: $baseUrl/order/");
    debugPrint("Headers: $headers");
    debugPrint("Data: $data");
    var response = await dio.request(
      '$baseUrl/order/',
      options: Options(
        method: 'POST',
        headers: headers,
      ),
      data: data,
    );

    if (response.statusCode == 200 || response.statusCode == 201) {
      print(json.encode(response.data));
      return response.data;
    } else {
      print(response.statusMessage);
    }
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

  /// Crea un nuevo cliente en el servidor
  /// El token se incluye automáticamente en el header Authorization
  /// Crea un nuevo cliente usando POST /api/v2/customer
  /// Maneja todas las respuestas según la especificación de la API:
  /// - 200 OK: Retorna el objeto con data y message
  /// - 422: Errores de validación
  /// - 401: Error de autenticación
  /// - 403: Error de permisos
  ///
  /// No hace reverificación del token y no activa el interceptor de autenticación
  Future<Map<String, dynamic>> createCustomer(
      Map<String, dynamic> customerData) async {
    try {
      print("📝 Creando nuevo cliente...");
      print("📤 Enviando datos a: '$baseUrl/customer'");
      print("📋 Datos del cliente: ${jsonEncode(customerData)}");

      var data1 = json.encode(customerData);
      var headers = {'Content-Type': 'application/json'};
      print("📋 Datos del cliente: $data1");
      //final responseData = await post3('customer/add', data: customerData);
      var responseData = await dio.request(
        '$baseUrl/customer/add',
        options: Options(
          method: 'POST',
          headers: headers,
        ),
        data: data1,
      );
      // Enviar el JSON tal como viene desde la pantalla
      // Si un campo opcional no tiene valor, se envía como null
      //final responseData =
      //  await post3('customer/add', data: jsonEncode(customerData));

      // Verificar que la respuesta sea un Map
      if (responseData.statusCode == 201) {
        return {
          "data": responseData.data,
          "statusCode": responseData.statusCode,
          "message": "Customer created successfully"
        };
      } else {
        return {
          "data": responseData.data,
          "statusCode": responseData.statusCode,
          "message": "Error creating customer"
        };
      }
    } on DioException catch (e) {
      final statusCode = e.response?.statusCode;
      dynamic errorData = e.response?.data;

      print("❌ Error creando cliente (Status: $statusCode)");
      print("📋 Datos de error: ${jsonEncode(errorData)}");

      // Convertir errorData a Map si es necesario
      Map<String, dynamic> errorMap = {};
      Map<String, dynamic> errorsMap = {};

      if (errorData is Map<String, dynamic>) {
        errorMap = errorData;
        // Asegurarse de que errors sea un Map
        final errorsValue = errorMap['errors'];
        if (errorsValue is Map<String, dynamic>) {
          errorsMap = errorsValue;
        } else if (errorsValue is Map) {
          errorsMap = Map<String, dynamic>.from(errorsValue);
        }
      } else if (errorData != null) {
        // Si errorData no es un Map, crear un Map con el mensaje
        errorMap = {'message': errorData.toString()};
      }

      // Manejar diferentes tipos de errores según la especificación
      if (statusCode == 422) {
        // Error de validación (422 Unprocessable Entity)
        throw CustomerValidationException(
          message:
              errorMap['message']?.toString() ?? 'The given data was invalid.',
          errors: errorsMap,
        );
      } else if (statusCode == 401) {
        // Error de autenticación (401 Unauthorized)
        throw CustomerAuthenticationException(
          message: errorMap['message']?.toString() ?? 'Unauthenticated',
        );
      } else if (statusCode == 403) {
        // Error de permisos (403 Forbidden)
        throw CustomerPermissionException(
          message:
              errorMap['message']?.toString() ?? 'This action is unauthorized.',
        );
      } else {
        // Otro tipo de error
        throw CustomerCreationException(
          message: errorMap['message']?.toString() ?? 'Error creando cliente',
          statusCode: statusCode,
          errors: errorsMap.isNotEmpty ? errorsMap : null,
        );
      }
    } on Exception catch (e) {
      print("❌ Excepción creando cliente: $e");
      rethrow;
    }
  }

  // Nota: no se limpia el JSON de createCustomer para respetar los nulls en campos opcionales

  /// Obtiene un token de autenticación desde /api/v2/user/token
  /// Envía un JSON con {email, password} y devuelve el token como String
  ///
  /// [email] - Email del usuario
  /// [password] - Contraseña del usuario
  ///
  /// Retorna el token como String, o null si hay error
  Future<String?> getUserToken({
    required String email,
    required String password,
  }) async {
    try {
      print("🔑 Obteniendo token desde /api/v2/user/token...");
      print("📧 Email: $email");

      final response = await dio.get(
        '$baseUrl/user/token',
        options: Options(
          contentType: 'application/json',
          followRedirects: true,
          responseType: ResponseType.json,
        ),
        data: {
          'email': email,
          'password': password,
        },
      );

      if (response.statusCode == 200) {
        // Extraer el token de la respuesta
        String? token = response.data;
        if (token != null && token.isNotEmpty) {
          print("✅ Token obtenido exitosamente");
          fullvendorsalesmanSharedPref.instance.token = token;
          return token;
        } else {
          print("❌ No se pudo extraer el token de la respuesta");
          return "";
        }
      } else {
        print("❌ No se pudo extraer el token de la respuesta");
        return "";
      }
    } on DioException catch (e) {
      final statusCode = e.response?.statusCode;
      dynamic errorData = e.response?.data;

      print("❌ Error obteniendo token (Status: $statusCode)");
      print("📋 Datos de error: ${jsonEncode(errorData)}");

      // Re-lanzar con información más detallada
      throw Exception(
        'Error obteniendo token: ${errorData?['message'] ?? errorData?['error'] ?? 'Error desconocido'}',
      );
    } on Exception catch (e) {
      print("❌ Excepción obteniendo token: $e");
      rethrow;
    }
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
      if (responseData != null && responseData is Map<String, dynamic>) {
        final loginData = LoginDataModel.fromJson(responseData);
        return loginData;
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

  /// Asegura que se tenga un token fresco (siempre renueva, sin caché)
  /// Este método debe llamarse al abrir cualquier formulario antes de hacer peticiones
  Future<bool> ensureFreshToken() async {
    print('🔄 Solicitando nuevo token antes de abrir formulario...');
    // Limpiar el caché de verificación para forzar renovación
    _lastTokenVerification = null;
    // Llamar a refreshLogin que siempre renueva el token
    return await refreshLogin();
  }

  /// Refresca el login y actualiza el token y datos del usuario
  Future<bool> refreshLogin() async {
    try {
      print('🔄 Refrescando login...');

      // Obtener credenciales guardadas directamente desde SharedPreferences
      final email = fullvendorsalesmanSharedPref.instance.email;
      final password = fullvendorsalesmanSharedPref.instance.password;

      if (email.isEmpty || password.isEmpty) {
        print('❌ No se encontraron credenciales guardadas');
        return false;
      }

      print('🔑 Usando credenciales guardadas para refresh: $email');

      // Realizar nuevo login con las credenciales guardadas
      // IMPORTANTE: Usar post2 en lugar de login() para evitar el interceptor
      final response = await post2("login", data: {
        'email': email,
        'password': password,
      });

      dynamic responseData = response;
      print("Refresh login response: ${jsonEncode(responseData)}");

      // Parsear la respuesta
      LoginDataModel? newLoginData;
      if (responseData != null && responseData is Map<String, dynamic>) {
        newLoginData = LoginDataModel.fromJson(responseData);
      } else {
        print('❌ Respuesta de login inválida');
        return false;
      }

      if (newLoginData != null && newLoginData.user?.token != null) {
        // Guardar los nuevos datos de login COMPLETOS
        final newToken = newLoginData.user!.token!;

        // 1. Actualizar token en SharedPreferences
        fullvendorsalesmanSharedPref.instance.token = newToken;
        fullvendorsalesmanSharedPref.instance.isLoggedIn = true;
        fullvendorsalesmanSharedPref.instance.isOfflineLogin = false;

        // 2. Guardar el modelo completo de login en SharedPreferences
        fullvendorsalesmanSharedPref.instance.logindatamodel =
            newLoginData.toJson();

        // 3. Guardar usando el método save() del modelo (esto guarda userInfo)
        await newLoginData.save();

        // 4. Actualizar el token global
        token = newToken;

        // 5. Actualizar LoginTracker
        try {
          await LoginTracker.recordLogin(newLoginData);
          print('✅ Login registrado en LoginTracker');
        } catch (e) {
          print('⚠️ No se pudo actualizar LoginTracker: $e');
          // No es crítico, continuar
        }

        // 6. Guardar datos en DatabaseHelper usando LoginDataConverter
        try {
          final loginDataMap = LoginDataConverter.toDatabaseMap(newLoginData);
          await DatabaseHelper.saveLoginData(loginDataMap);
          print('✅ Login guardado en DatabaseHelper');
        } catch (e) {
          print('⚠️ No se pudo actualizar DatabaseHelper: $e');
          // No es crítico, continuar
        }

        print('✅ Login refrescado exitosamente');
        print(
            '🔑 Token actualizado: ${token.substring(0, token.length > 20 ? 20 : token.length)}...');
        print('👤 Usuario: ${newLoginData.user?.email ?? "N/A"}');
        print('🆔 ID Usuario: ${newLoginData.user?.id ?? "N/A"}');

        return true;
      } else {
        print(
            '❌ No se pudo refrescar el login - token no encontrado en respuesta');
        return false;
      }
    } catch (e) {
      print('❌ Error al refrescar login: $e');
      print('❌ Stack trace: ${StackTrace.current}');
      return false;
    }
  }

  /// Obtiene la lista de categorías desde API o base de datos local según conectividad
  Future<List<Categories>?> getCategories({
    Function(String, int, int, String)? onProgress,
  }) async {
    try {
      // Verificar conectividad
      final hasConnection = await ConnectivityHelper.hasInternetConnection();

      if (hasConnection) {
        print('🌐 Con conexión - Obteniendo categorías de la API...');
        return await _getCategoriesFromAPI(onProgress: onProgress);
      } else {
        print(
            '📵 Sin conexión - Obteniendo categorías de la base de datos local...');
        return await _getCategoriesFromDatabase();
      }
    } catch (e) {
      print('❌ Error obteniendo categorías: $e');
      // En caso de error, intentar desde base de datos local
      print('🔄 Intentando obtener categorías desde base de datos local...');
      return await _getCategoriesFromDatabase();
    }
  }

  /// Obtiene categorías desde la API
  Future<List<Categories>?> _getCategoriesFromAPI({
    Function(String, int, int, String)? onProgress,
  }) async {
    try {
      print('🔄 Obteniendo categorías de la API...');
      final response = await get('category/all');
      print('🔍 Respuesta de categorías: $response');

      List<Categories>? categories;

      // Verificar si la respuesta es exitosa y contiene datos
      if (response != null) {
        // Si la respuesta es directamente un array de categorías
        if (response is List) {
          print('📋 Respuesta es List con ${response.length} elementos');
          try {
            categories = response.map((categoryJson) {
              print('🔍 Parseando categoría: $categoryJson');
              return Categories.fromJson(categoryJson);
            }).toList();
          } catch (e) {
            print('❌ Error parseando categorías: $e');
            return null;
          }
        }
        // Si la respuesta contiene un array 'data' con las categorías
        else if (response is Map<String, dynamic> &&
            response.containsKey('data') &&
            response['data'] is List) {
          final List<dynamic> categoriesData = response['data'];
          print(
              '📋 Respuesta contiene data con ${categoriesData.length} categorías');
          try {
            categories = categoriesData.map((categoryJson) {
              print('🔍 Parseando categoría: $categoryJson');
              return Categories.fromJson(categoryJson);
            }).toList();
          } catch (e) {
            print('❌ Error parseando categorías: $e');
            return null;
          }
        } else {
          print(
              '⚠️ Formato de respuesta no reconocido: ${response.runtimeType}');
          return null;
        }

        // Si tenemos categorías, guardarlas en la base de datos
        if (categories != null && categories.isNotEmpty) {
          await saveCategoriesToDatabase(categories, onProgress: onProgress);
        }
      }

      return categories;
    } on DioException catch (e) {
      var data = e.response?.data;
      if (data == null) rethrow;
      print('❌ Error obteniendo categorías: $data');
      print('❌ Response: ${e.response}');

      // Si hay una respuesta de error pero contiene datos de categorías, intentar parsearlo
      if (data is Map<String, dynamic> &&
          data.containsKey('data') &&
          data['data'] is List) {
        final List<dynamic> categoriesData = data['data'];
        print(
            '🔄 Intentando parsear datos de error con ${categoriesData.length} categorías');
        try {
          final categories = categoriesData.map((categoryJson) {
            print('🔍 Parseando categoría de error: $categoryJson');
            return Categories.fromJson(categoryJson);
          }).toList();

          // Guardar en base de datos incluso si hay error en la respuesta
          if (categories.isNotEmpty) {
            await saveCategoriesToDatabase(categories, onProgress: onProgress);
          }

          return categories;
        } catch (e) {
          print('❌ Error parseando categorías de error: $e');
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
      print('📱 Obteniendo categorías desde base de datos local...');
      final db = await SyncDatabase.database;

      final result = await db.query('categories');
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
    } catch (e) {
      print('❌ Error obteniendo categorías desde base de datos local: $e');
      return null;
    }
  }

  /// Obtiene la lista de productos desde API o base de datos local según conectividad
  Future<List<Products>?> getProductos({
    Function(String, int, int, String)? onProgress,
  }) async {
    try {
      // Verificar conectividad
      final hasConnection = await ConnectivityHelper.hasInternetConnection();

      if (hasConnection) {
        print('🌐 Con conexión - Obteniendo productos de la API...');
        return await _getProductsFromAPI(onProgress: onProgress);
      } else {
        print(
            '📵 Sin conexión - Obteniendo productos de la base de datos local...');
        return await _getProductsFromDatabase();
      }
    } catch (e) {
      print('❌ Error obteniendo productos: $e');
      // En caso de error, intentar desde base de datos local
      print('🔄 Intentando obtener productos desde base de datos local...');
      return await _getProductsFromDatabase();
    }
  }

  /// Obtiene productos desde la API
  Future<List<Products>?> _getProductsFromAPI({
    Function(String, int, int, String)? onProgress,
  }) async {
    try {
      print('🔄 Obteniendo productos de la API...');
      final response = await get('product/all');
      print('🔍 Respuesta de productos: $response');

      List<Products>? products;

      // Verificar si la respuesta es exitosa y contiene datos
      if (response != null) {
        // Si la respuesta es directamente un array de productos
        print('🔍 Respuesta de productos: ${response}');
        if (response is List) {
          print('📦 Respuesta es List con ${response.length} elementos');
          try {
            if (onProgress != null) {
              onProgress('Parseando productos...', 0, response.length,
                  'Procesando respuesta...');
            }
            products = response.map((productJson) {
              return Products.fromJson(productJson);
            }).toList();
          } catch (e) {
            print('❌ Error parseando productos: $e');
            return null;
          }
        }
        // Si la respuesta contiene un array 'data' con los productos
        else if (response is Map<String, dynamic> &&
            response.containsKey('data') &&
            response['data'] is List) {
          final List<dynamic> productsData = response['data'];
          print(
              '📦 Respuesta contiene data con ${productsData.length} productos');
          try {
            if (onProgress != null) {
              onProgress('Parseando productos...', 0, productsData.length,
                  'Procesando respuesta...');
            }
            products = productsData.map((productJson) {
              return Products.fromJson(productJson);
            }).toList();
          } catch (e) {
            print('❌ Error parseando productos: $e');
            return null;
          }
        } else {
          print(
              '⚠️ Formato de respuesta no reconocido: ${response.runtimeType}');
          return null;
        }

        // Si tenemos productos, guardarlos en la base de datos con progreso
        if (products != null && products.isNotEmpty) {
          await saveProductsToDatabase(products, onProgress: onProgress);
        }
      }

      return products;
    } on DioException catch (e) {
      var data = e.response?.data;
      if (data == null) rethrow;
      print('❌ Error obteniendo productos: $data');
      print('❌ Response: ${e.response}');

      // Si hay una respuesta de error pero contiene datos de productos, intentar parsearlo
      if (data is Map<String, dynamic> &&
          data.containsKey('data') &&
          data['data'] is List) {
        final List<dynamic> productsData = data['data'];
        print(
            '🔄 Intentando parsear datos de error con ${productsData.length} productos');
        try {
          final products = productsData.map((productJson) {
            print('🔍 Parseando producto de error: $productJson');
            return Products.fromJson(productJson);
          }).toList();

          // Guardar en base de datos incluso si hay error en la respuesta
          if (products.isNotEmpty) {
            await saveProductsToDatabase(products);
          }

          return products;
        } catch (e) {
          print('❌ Error parseando productos de error: $e');
          return null;
        }
      }

      return null;
    } on Exception catch (e) {
      print('❌ Excepción general: $e');
      rethrow;
    }
  }

  /// Obtiene productos desde la base de datos local
  Future<List<Products>?> _getProductsFromDatabase() async {
    try {
      print('📱 Obteniendo productos desde base de datos local...');
      final db = await SyncDatabase.database;

      final result = await db.query('products');
      print('📋 Encontrados ${result.length} productos en base de datos local');

      if (result.isEmpty) {
        print('⚠️ No hay productos en la base de datos local');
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
          '✅ ${products.length} productos obtenidos desde base de datos local');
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

      // Verificar que la estructura de la tabla coincide con el JSON recibido
      print('🏗️ Verificando estructura de tabla categories...');
      if (categories.isNotEmpty) {
        final firstCategoryJson = categories.first.toJson();
        firstCategoryJson['imageurl'] =
            ''; // Agregar imageurl que no está en el modelo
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
        );
        await SyncDatabase.verifyAndRecreateTableIfNeeded(
          'categories',
          firstCategoryJson,
          modelInstance,
          'cat_id',
          ['imageurl', 'image_blob'],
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

      // Usar transacción para mejor rendimiento
      int successCount = 0;
      int failCount = 0;
      const int batchSize =
          50; // Lotes más pequeños para categorías (tienen imágenes)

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
                    '✅ Lote de $batchCount categorías guardado (${i}/${categories.length})');
              }
              currentBatch = txn.batch();
              batchCount = 0;
            }

            // OPTIMIZACIÓN: No descargar imágenes durante la sincronización
            // Las imágenes se descargarán cuando se necesiten (al mostrar en el listado)
            // Esto hace que la sincronización sea mucho más rápida
            // image_blob se deja como null y se descargará bajo demanda usando getImage()

            final insertData = {
              'cat_id': category.catId ?? 0,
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
            };

            // Usar INSERT OR REPLACE para actualizar si existe, insertar si no
            currentBatch!.insert(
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

        // Eliminar categorías que están en DB pero no en la API
        if (idsToDelete.isNotEmpty) {
          print(
              '🗑️ Eliminando ${idsToDelete.length} categorías que no están en la API...');
          final deleteBatch = txn.batch();
          for (final id in idsToDelete) {
            deleteBatch
                .delete('categories', where: 'cat_id = ?', whereArgs: [id]);
          }
          await deleteBatch.commit(noResult: true);
          print('✅ Categorías eliminadas: ${idsToDelete.length}');
        }
      });

      print('🎉 Sincronización de categorías completada:');
      print('  - Actualizadas/Agregadas: $successCount');
      print('  - Eliminadas: ${idsToDelete.length}');
      print('  - Fallidas: $failCount');

      // Verificar que se guardaron
      final verifyResult =
          await db.rawQuery('SELECT COUNT(*) as count FROM categories');
      final savedCount = verifyResult.first['count'] as int;
      print(
          '🔍 Verificación: $savedCount categorías guardadas en la base de datos');
    } catch (e) {
      print('❌ Error guardando categorías en BD: $e');
      rethrow;
    }
  }

  /// Guarda los productos directamente en la base de datos de forma optimizada
  Future<void> saveProductsToDatabase(
    List<Products> products, {
    Function(String, int, int, String)? onProgress,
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
      final existingIds =
          existingProducts.map((row) => row['pro_id'] as int).toSet();
      print('📊 Productos existentes en DB: ${existingIds.length}');

      // Obtener IDs de la API
      final apiIds =
          products.map((p) => p.proId ?? 0).where((id) => id > 0).toSet();
      print('📊 Productos recibidos de API: ${apiIds.length}');

      // Identificar productos a eliminar (están en DB pero no en API)
      final idsToDelete = existingIds.difference(apiIds);
      print('🗑️ Productos a eliminar: ${idsToDelete.length}');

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
                    '✅ Lote de $batchCount productos guardado (${i}/${products.length})');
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
              'status': product.status ?? 0,
              'Img': product.img ?? '',
              'imgURL': product.imgURL ?? '',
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
            currentBatch!.insert(
              'products',
              insertData,
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
            batchCount++;
            successCount++;

            // Notificar progreso cada 10 productos
            if ((i + 1) % 10 == 0 || i == products.length - 1) {
              if (onProgress != null) {
                onProgress(
                  product.name ?? 'Producto ${product.proId}',
                  i + 1,
                  products.length,
                  '${'saving_products'.tr()} ${i + 1}/${products.length}',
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

  /// Obtiene la lista de clientes desde API o base de datos local según conectividad
  Future<List<Customers>?> getCustomers({
    Function(String, int, int, String)? onProgress,
  }) async {
    try {
      // Verificar conectividad
      final hasConnection = await ConnectivityHelper.hasInternetConnection();

      if (hasConnection) {
        print('🌐 Con conexión - Obteniendo clientes de la API...');
        return await _getCustomersFromAPI(onProgress: onProgress);
      } else {
        print(
            '📵 Sin conexión - Obteniendo clientes de la base de datos local...');
        return await getCustomersFromDatabase();
      }
    } catch (e) {
      print('❌ Error obteniendo clientes: $e');
      // En caso de error, intentar desde base de datos local
      print('🔄 Intentando obtener clientes desde base de datos local...');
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

      List<Customers>? customers;

      // Verificar si la respuesta es exitosa y contiene datos
      if (response != null) {
        // Si la respuesta es directamente un array de clientes
        if (response is List) {
          print('📋 Respuesta es List con ${response.length} elementos');
          try {
            customers = response.map((customerJson) {
              print('🔍 Parseando cliente: $customerJson');
              return Customers.fromJson(customerJson);
            }).toList();
          } catch (e) {
            print('❌ Error parseando clientes: $e');
            return null;
          }
        }
        // Si la respuesta contiene un array 'data' con los clientes
        else if (response is Map<String, dynamic> &&
            response.containsKey('data') &&
            response['data'] is List) {
          final List<dynamic> customersData = response['data'];
          print(
              '📋 Respuesta contiene data con ${customersData.length} clientes');
          try {
            customers = customersData.map((customerJson) {
              print('🔍 Parseando cliente: $customerJson');
              return Customers.fromJson(customerJson);
            }).toList();
          } catch (e) {
            print('❌ Error parseando clientes: $e');
            return null;
          }
        } else {
          print(
              '⚠️ Formato de respuesta no reconocido: ${response.runtimeType}');
          return null;
        }

        // Si tenemos clientes, guardarlos en la base de datos
        if (customers != null && customers.isNotEmpty) {
          await saveCustomersToDatabase(customers);
        }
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
      print('📱 Obteniendo clientes desde base de datos local...');
      final db = await SyncDatabase.database;

      final result = await db.query('customers');
      print('📋 Encontrados ${result.length} clientes en base de datos local');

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
                    '✅ Lote de $batchCount clientes guardado (${i}/${customers.length})');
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
            currentBatch!.insert(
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

  /// Obtiene la lista de sellers desde API o base de datos local según conectividad
  Future<List<Seller_Model>?> getSellers({
    Function(String, int, int, String)? onProgress,
  }) async {
    try {
      // Verificar conectividad
      final hasConnection = await ConnectivityHelper.hasInternetConnection();

      if (hasConnection) {
        print('🌐 Con conexión - Obteniendo sellers de la API...');
        return await _getSellersFromAPI(onProgress: onProgress);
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

  /// Obtiene sellers desde la API
  Future<List<Seller_Model>?> _getSellersFromAPI({
    Function(String, int, int, String)? onProgress,
  }) async {
    try {
      print('🔄 Obteniendo sellers de la API...');
      final response = await get('sellers');
      print('🔍 Respuesta de sellers: $response');

      List<Seller_Model>? sellers;

      // Verificar si la respuesta es exitosa y contiene datos
      if (response != null) {
        // Si la respuesta es directamente un array de sellers
        if (response is List) {
          print('📋 Respuesta es List con ${response.length} elementos');
          try {
            sellers = response.map((sellerJson) {
              print('🔍 Parseando seller: $sellerJson');
              return Seller_Model.fromJson(sellerJson);
            }).toList();
          } catch (e) {
            print('❌ Error parseando sellers: $e');
            return null;
          }
        }
        // Si la respuesta contiene un array 'data' con los sellers
        else if (response is Map<String, dynamic> &&
            response.containsKey('data') &&
            response['data'] is List) {
          final List<dynamic> sellersData = response['data'];
          print('📋 Respuesta contiene data con ${sellersData.length} sellers');
          try {
            sellers = sellersData.map((sellerJson) {
              print('🔍 Parseando seller: $sellerJson');
              return Seller_Model.fromJson(sellerJson);
            }).toList();
          } catch (e) {
            print('❌ Error parseando sellers: $e');
            return null;
          }
        } else {
          print(
              '⚠️ Formato de respuesta no reconocido: ${response.runtimeType}');
          return null;
        }

        // Si tenemos sellers, guardarlos en la base de datos
        if (sellers != null && sellers.isNotEmpty) {
          await saveSellersToDatabase(sellers, onProgress: onProgress);
        }
      }

      return sellers;
    } on DioException catch (e) {
      var data = e.response?.data;
      print('❌ Error obteniendo sellers: $data');
      print('❌ Response: ${e.response}');

      // Si hay una respuesta de error pero contiene datos de sellers, intentar parsearlo
      if (data is Map<String, dynamic> &&
          data.containsKey('data') &&
          data['data'] is List) {
        final List<dynamic> sellersData = data['data'];
        print(
            '🔄 Intentando parsear datos de error con ${sellersData.length} sellers');
        try {
          final sellers = sellersData.map((sellerJson) {
            print('🔍 Parseando seller de error: $sellerJson');
            return Seller_Model.fromJson(sellerJson);
          }).toList();

          // Guardar en base de datos incluso si hay error en la respuesta
          if (sellers.isNotEmpty) {
            await saveSellersToDatabase(sellers, onProgress: onProgress);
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

      final result = await db.query('sellers');
      print('📋 Encontrados ${result.length} sellers en base de datos local');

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

  /// Obtiene el id del seller (tabla sellers) por user_id.
  /// Si existe un registro en sellers con ese user_id, retorna su id; si no, retorna null.
  Future<int?> getSellerIdByUserId(int userId) async {
    if (userId <= 0) return null;
    try {
      final db = await SyncDatabase.database;
      final result = await db.query(
        'sellers',
        columns: ['id'],
        where: 'user_id = ?',
        whereArgs: [userId],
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

  /// Guarda los sellers directamente en la base de datos de forma optimizada
  Future<void> saveSellersToDatabase(
    List<Seller_Model> sellers, {
    Function(String, int, int, String)? onProgress,
  }) async {
    try {
      print('💾 Guardando ${sellers.length} sellers en la base de datos...');

      final db = await SyncDatabase.database;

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

      // Verificar si hay la misma cantidad de registros en la BD y en la API
      final existingCount =
          await db.rawQuery('SELECT COUNT(*) as count FROM sellers');
      final localCount = (existingCount.first['count'] as int?) ?? 0;

      if (localCount == sellers.length && localCount > 0) {
        print(
            '⏭️ La tabla sellers tiene la misma cantidad de registros (${sellers.length}) que la API. Saltando sincronización.');
        return;
      }

      // Obtener IDs existentes en la base de datos
      final existingSellers = await db.query('sellers', columns: ['id']);
      final existingIds =
          existingSellers.map((row) => row['id'] as int).toSet();
      print('📊 Sellers existentes en DB: ${existingIds.length}');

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
                    '✅ Lote de $batchCount sellers guardado (${i}/${sellers.length})');
              }
              currentBatch = txn.batch();
              batchCount = 0;
            }

            final sellerJson = seller.toJson();
            currentBatch!.insert(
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
  }) async {
    try {
      // Verificar conectividad
      final hasConnection = await ConnectivityHelper.hasInternetConnection();

      if (hasConnection) {
        print('🌐 Conectividad disponible - obteniendo ciudades desde API');
        return await _getCitiesFromAPI(onProgress: onProgress);
      } else {
        print(
            '📱 Sin conectividad - obteniendo ciudades desde base de datos local');
        return await getCitiesFromDatabase();
      }
    } catch (e) {
      print('❌ Error obteniendo ciudades: $e');
      // En caso de error, intentar desde base de datos local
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
      print('📱 Obteniendo ciudades desde base de datos local...');
      final db = await SyncDatabase.database;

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
      final db = await SyncDatabase.database;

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

            currentBatch!.insert(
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
    } catch (e) {
      print('❌ Error guardando ciudades en BD: $e');
      rethrow;
    }
  }

  /// Obtiene la lista de estados desde API o base de datos local según conectividad
  Future<List<State_Model>?> getStates({
    Function(String, int, int, String)? onProgress,
  }) async {
    try {
      // Verificar conectividad
      final hasConnection = await ConnectivityHelper.hasInternetConnection();

      if (hasConnection) {
        print('🌐 Conectividad disponible - obteniendo estados desde API');
        return await _getStatesFromAPI(onProgress: onProgress);
      } else {
        print(
            '📱 Sin conectividad - obteniendo estados desde base de datos local');
        return await getStatesFromDatabase();
      }
    } catch (e) {
      print('❌ Error obteniendo estados: $e');
      // En caso de error, intentar desde base de datos local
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
      print('📱 Obteniendo estados desde base de datos local...');
      final db = await SyncDatabase.database;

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
      final db = await SyncDatabase.database;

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

            currentBatch!.insert(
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
    } catch (e) {
      print('❌ Error guardando estados en BD: $e');
      rethrow;
    }
  }

  /// Obtiene la lista de países desde API o base de datos local según conectividad
  Future<List<Country_Model>?> getCountries({
    Function(String, int, int, String)? onProgress,
  }) async {
    try {
      // Verificar conectividad
      final hasConnection = await ConnectivityHelper.hasInternetConnection();

      if (hasConnection) {
        print('🌐 Conectividad disponible - obteniendo países desde API');
        return await _getCountriesFromAPI(onProgress: onProgress);
      } else {
        print(
            '📱 Sin conectividad - obteniendo países desde base de datos local');
        return await getCountriesFromDatabase();
      }
    } catch (e) {
      print('❌ Error obteniendo países: $e');
      // En caso de error, intentar desde base de datos local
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
      print('📱 Obteniendo países desde base de datos local...');
      final db = await SyncDatabase.database;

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
      final db = await SyncDatabase.database;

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

            currentBatch!.insert(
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
    } catch (e) {
      print('❌ Error guardando países en BD: $e');
      rethrow;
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
      final response = await get('customergroup/all');
      print('🔍 Respuesta de grupos de clientes: $response');

      if (response != null && response is List) {
        print('📜 Respuesta es List con ${response.length} elementos');
        final customerGroups = response.map((json) {
          return CustomerGroup.fromJson(json);
        }).toList();

        // Guardar en base de datos local
        await _saveCustomerGroupsToDatabase(customerGroups,
            onProgress: onProgress);
        return customerGroups;
      } else {
        print('⚠️ Respuesta de grupos de clientes no es una lista válida');
        return null;
      }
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

      final result = await db.query('customer_groups');
      print('📋 Grupos de clientes obtenidos de BD: ${result.length}');

      // Mapear los datos de la BD al formato JSON esperado por el modelo
      return result.map((row) {
        final json = Map<String, dynamic>.from(row);
        // Mapear 'default_group' de la BD a 'default' para el modelo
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

      // Crear tabla si no existe
      // Obtener IDs existentes
      final existingGroups =
          await db.query('customer_groups', columns: ['group_id']);
      final existingIds =
          existingGroups.map((row) => row['group_id'] as int).toSet();
      print('📊 Grupos existentes en DB: ${existingIds.length}');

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
                    '✅ Lote de $batchCount grupos guardado (${i}/${customerGroups.length})');
              }
              currentBatch = txn.batch();
              batchCount = 0;
            }

            final groupData = group.toJson();
            groupData['default_group'] = groupData[
                'default']; // Mapear 'default' a 'default_group' para la BD
            groupData.remove(
                'default'); // Remover 'default' ya que es palabra reservada en SQL

            currentBatch!.insert(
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
      final response = await get('termsofsale/all');
      print('🔍 Respuesta de términos de venta: $response');

      if (response != null && response is List) {
        print('📜 Respuesta es List con ${response.length} elementos');
        final termsOfSale = response.map((json) {
          return TermsOfSale.fromJson(json);
        }).toList();

        // Guardar en base de datos local
        await _saveTermsOfSaleToDatabase(termsOfSale, onProgress: onProgress);
        return termsOfSale;
      } else {
        print('⚠️ Respuesta de términos de venta no es una lista válida');
        return null;
      }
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

      final result = await db.query('terms_of_sale');
      print('📋 Términos de venta obtenidos de BD: ${result.length}');

      // Mapear los datos de la BD al formato JSON esperado por el modelo
      return result.map((row) {
        final json = Map<String, dynamic>.from(row);
        // Mapear 'default_term' de la BD a 'default' para el modelo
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

      // La tabla ya se crea desde el modelo en SyncDatabase._onCreate
      // Solo verificar que existe, si no existe se creará automáticamente
      print('🏗️ Verificando tabla terms_of_sale...');

      // Obtener IDs existentes
      final existingTerms =
          await db.query('terms_of_sale', columns: ['term_id']);
      final existingIds =
          existingTerms.map((row) => row['term_id'] as int).toSet();
      print('📊 Términos existentes en DB: ${existingIds.length}');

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
                    '✅ Lote de $batchCount términos guardado (${i}/${termsOfSale.length})');
              }
              currentBatch = txn.batch();
              batchCount = 0;
            }

            final termData = term.toJson();
            termData['default_term'] = termData[
                'default']; // Mapear 'default' a 'default_term' para la BD
            termData.remove(
                'default'); // Remover 'default' ya que es palabra reservada en SQL

            currentBatch!.insert(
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

  /// Genera una imagen por defecto (placeholder) como bytes
  /// Retorna una imagen PNG simple de 100x100 con un icono de imagen
  Future<Uint8List> _generateDefaultImage() async {
    // Imagen PNG simple de 1x1 pixel transparente codificada en base64
    // Esta es una imagen PNG mínima válida que representa "sin imagen"
    final defaultImageBase64 =
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

    try {
      // Decodificar desde base64
      return base64Decode(defaultImageBase64);
    } catch (e) {
      print('⚠️ Error generando imagen por defecto: $e');
      // Retornar un array de bytes mínimo si falla
      return Uint8List.fromList(
          [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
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
    try {
      print('🖼️ Iniciando sincronización de imágenes...');

      final db = await SyncDatabase.database;

      // Obtener todas las imágenes que ya existen en la tabla imagenes
      final existingImages = await db.query('imagenes');
      final existingKeys = <String>{};
      for (var img in existingImages) {
        final tipo = img['tipo'] as int;
        final idobj = img['idobj'] as int;
        existingKeys.add('$tipo-$idobj');
      }
      print('📊 Imágenes existentes: ${existingKeys.length}');

      // Generar imagen por defecto una sola vez
      final defaultImageBytes = await _generateDefaultImage();

      int totalImages = 0;
      int downloadedImages = 0;
      int skippedImages = 0;
      int failedImages = 0;
      int defaultImages = 0;

      // Procesar imágenes en lotes paralelos
      const int parallelBatchSize = 10; // Procesar 10 imágenes en paralelo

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
                defaultImageBytes: defaultImageBytes,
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

              if (result['isDownloaded'] as bool) {
                downloadedImages++;
              } else {
                defaultImages++;
              }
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
      }

      // Sincronizar imágenes de productos (tipo = 1)
      print('🖼️ Sincronizando imágenes de productos...');
      final products = await db.query(
        'products',
        columns: ['pro_id', 'Img'],
        where: 'Img IS NOT NULL AND Img != ?',
        whereArgs: [''],
      );

      // Filtrar productos que necesitan procesamiento
      final productsToProcess = <Map<String, dynamic>>[];
      for (var product in products) {
        final proId = product['pro_id'] as int;
        final imageUrl = product['Img'] as String?;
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
                defaultImageBytes: defaultImageBytes,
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

              if (result['isDownloaded'] as bool) {
                downloadedImages++;
              } else {
                defaultImages++;
              }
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
      }

      print('🎉 Sincronización de imágenes completada:');
      print('  - Total de imágenes: $totalImages');
      print('  - Descargadas: $downloadedImages');
      print('  - Imágenes por defecto: $defaultImages');
      print('  - Omitidas (ya existían): $skippedImages');
      print('  - Fallidas: $failedImages');
    } catch (e) {
      print('❌ Error sincronizando imágenes: $e');
      rethrow;
    }
  }

  /// Procesa un item de imagen (descarga o usa por defecto)
  /// Retorna un mapa con los datos o null si falla
  Future<Map<String, dynamic>?> _processImageItem({
    required int tipo,
    required int idobj,
    required String imageUrl,
    required Uint8List defaultImageBytes,
    required String key,
  }) async {
    try {
      Uint8List imageBytes;
      bool isDownloaded = false;

      // Verificar si la URL contiene "no-img"
      if (_isNoImageUrl(imageUrl)) {
        // Usar imagen por defecto
        imageBytes = defaultImageBytes;
      } else {
        // Descargar imagen
        final downloaded = await getImage(imageUrl);
        if (downloaded != null) {
          imageBytes = downloaded;
          isDownloaded = true;
        } else {
          // Si falla la descarga, usar imagen por defecto
          imageBytes = defaultImageBytes;
        }
      }

      return {
        'tipo': tipo,
        'idobj': idobj,
        'imageBytes': imageBytes,
        'key': key,
        'isDownloaded': isDownloaded,
      };
    } catch (e) {
      print('❌ Error procesando imagen (tipo: $tipo, idobj: $idobj): $e');
      return null;
    }
  }

  /// Obtiene una imagen de la tabla imagenes
  Future<Uint8List?> getImageFromDatabase(int tipo, int idobj) async {
    try {
      final db = await SyncDatabase.database;
      final result = await db.query(
        'imagenes',
        columns: ['imagen'],
        where: 'tipo = ? AND idobj = ?',
        whereArgs: [tipo, idobj],
        limit: 1,
      );

      if (result.isNotEmpty && result.first['imagen'] != null) {
        return result.first['imagen'] as Uint8List;
      }
      return null;
    } catch (e) {
      print('❌ Error obteniendo imagen de BD: $e');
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
