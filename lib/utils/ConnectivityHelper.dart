import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';

/// Helper para manejar la detección de conectividad
class ConnectivityHelper {
  static final Connectivity _connectivity = Connectivity();

  /// Verifica si hay conexión a internet
  static Future<bool> hasInternetConnection() async {
    try {
      // Verificar conectividad del dispositivo
      final connectivityResult = await _connectivity.checkConnectivity();
      
      if (connectivityResult == ConnectivityResult.none) {
        print('📵 Sin conectividad de red');
        return false;
      }

      // Verificar conectividad real a internet
      final result = await InternetAddress.lookup('google.com');
      final hasConnection = result.isNotEmpty && result[0].rawAddress.isNotEmpty;
      
      print(hasConnection ? '🌐 Conexión a internet disponible' : '📵 Sin conexión a internet');
      return hasConnection;
    } catch (e) {
      print('❌ Error verificando conectividad: $e');
      return false;
    }
  }

  /// Verifica si hay conexión WiFi
  static Future<bool> isWifiConnected() async {
    try {
      final connectivityResult = await _connectivity.checkConnectivity();
      return connectivityResult == ConnectivityResult.wifi;
    } catch (e) {
      print('❌ Error verificando WiFi: $e');
      return false;
    }
  }

  /// Verifica si hay conexión móvil
  static Future<bool> isMobileConnected() async {
    try {
      final connectivityResult = await _connectivity.checkConnectivity();
      return connectivityResult == ConnectivityResult.mobile;
    } catch (e) {
      print('❌ Error verificando conexión móvil: $e');
      return false;
    }
  }

  /// Obtiene el tipo de conexión actual
  static Future<String> getConnectionType() async {
    try {
      final connectivityResult = await _connectivity.checkConnectivity();
      switch (connectivityResult) {
        case ConnectivityResult.wifi:
          return 'WiFi';
        case ConnectivityResult.mobile:
          return 'Mobile';
        case ConnectivityResult.ethernet:
          return 'Ethernet';
        case ConnectivityResult.bluetooth:
          return 'Bluetooth';
        case ConnectivityResult.vpn:
          return 'VPN';
        case ConnectivityResult.other:
          return 'Other';
        case ConnectivityResult.none:
        default:
          return 'None';
      }
    } catch (e) {
      print('❌ Error obteniendo tipo de conexión: $e');
      return 'Unknown';
    }
  }
}
