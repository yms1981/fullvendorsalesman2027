import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

/// Helper para manejar la detección de conectividad (connectivity_plus v6+).
/// Sin `dart:io` para funcionar también en Chrome/web.
class ConnectivityHelper {
  static final Connectivity _connectivity = Connectivity();

  static bool _hasLink(List<ConnectivityResult> results) {
    if (results.isEmpty) return false;
    return results.any((r) => r != ConnectivityResult.none);
  }

  /// Verifica si hay conexión a internet.
  /// Optimista: timeout/error → true (Dio confirma al llamar al API).
  static Future<bool> hasInternetConnection() async {
    try {
      final connectivityResult = await _connectivity
          .checkConnectivity()
          .timeout(const Duration(seconds: 2), onTimeout: () {
        // No asumir offline: en iOS el check a veces tarda/falla.
        if (kDebugMode) {
          debugPrint('Connectivity timeout — se intentará API');
        }
        return const [ConnectivityResult.other];
      });

      if (!_hasLink(connectivityResult)) {
        if (kDebugMode) debugPrint('Sin conectividad de red');
        return false;
      }

      // En web no hay InternetAddress.lookup; con link basta.
      if (kIsWeb) {
        if (kDebugMode) debugPrint('Web: link activo — se intentará API');
        return true;
      }

      // En móvil/desktop: DNS rápido (vía import condicional no disponible aquí).
      // Optimista si hay link: Dio decide.
      if (kDebugMode) {
        debugPrint('Link activo — se intentará API');
      }
      return true;
    } catch (e) {
      if (kDebugMode) debugPrint('Error verificando conectividad: $e');
      return true;
    }
  }

  /// Verifica si hay conexión WiFi
  static Future<bool> isWifiConnected() async {
    try {
      final connectivityResult = await _connectivity.checkConnectivity();
      return connectivityResult.contains(ConnectivityResult.wifi);
    } catch (e) {
      if (kDebugMode) debugPrint('Error verificando WiFi: $e');
      return false;
    }
  }

  /// Verifica si hay conexión móvil
  static Future<bool> isMobileConnected() async {
    try {
      final connectivityResult = await _connectivity.checkConnectivity();
      return connectivityResult.contains(ConnectivityResult.mobile);
    } catch (e) {
      if (kDebugMode) debugPrint('Error verificando conexión móvil: $e');
      return false;
    }
  }

  /// Stream de cambios de conectividad (wifi/móvil/none).
  static Stream<List<ConnectivityResult>> get onConnectivityChanged =>
      _connectivity.onConnectivityChanged;

  /// Obtiene el tipo de conexión actual
  static Future<String> getConnectionType() async {
    try {
      final connectivityResult = await _connectivity.checkConnectivity();
      if (connectivityResult.contains(ConnectivityResult.wifi)) {
        return 'WiFi';
      }
      if (connectivityResult.contains(ConnectivityResult.mobile)) {
        return 'Mobile';
      }
      if (connectivityResult.contains(ConnectivityResult.ethernet)) {
        return 'Ethernet';
      }
      if (connectivityResult.contains(ConnectivityResult.vpn)) {
        return 'VPN';
      }
      if (connectivityResult.contains(ConnectivityResult.bluetooth)) {
        return 'Bluetooth';
      }
      if (connectivityResult.contains(ConnectivityResult.other)) {
        return 'Other';
      }
      return 'None';
    } catch (e) {
      if (kDebugMode) debugPrint('Error obteniendo tipo de conexión: $e');
      return 'Unknown';
    }
  }
}
