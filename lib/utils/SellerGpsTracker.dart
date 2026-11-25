import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../db/offline_saved_db.dart';
import '../network/apis.dart';
import 'ConnectivityHelper.dart';
import 'platform_info.dart';

/// Envía la ubicación del seller cada [interval].
/// - Si no hay movimiento respecto al último punto registrado → no envía ni guarda.
/// - Sin conexión → encola offline (sin diálogos ni pedir activar Location).
/// - Al recuperar red → flushea la cola al backend (batch).
class SellerGpsTracker with WidgetsBindingObserver {
  SellerGpsTracker._();
  static final SellerGpsTracker instance = SellerGpsTracker._();

  static const Duration interval = Duration(minutes: 20);
  /// Distancia mínima (metros) para considerar que el seller se movió.
  static const double moveThresholdMeters = 25;

  static const _prefLat = 'seller_gps_last_lat';
  static const _prefLng = 'seller_gps_last_lng';
  static const _prefLoginSent = 'seller_gps_login_sent';

  Timer? _timer;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  bool _running = false;
  bool _observerAttached = false;
  bool _busy = false;
  bool _flushing = false;

  bool get isRunning => _running;

  void start({bool immediate = true}) {
    if (!_observerAttached) {
      WidgetsBinding.instance.addObserver(this);
      _observerAttached = true;
    }
    _listenConnectivity();
    if (_running) {
      if (immediate) unawaited(tick(forceLoginFlag: false));
      return;
    }
    _running = true;
    _schedule();
    if (immediate) {
      unawaited(tick(forceLoginFlag: true));
    }
    if (kDebugMode) {
      print('📍 SellerGpsTracker iniciado (cada ${interval.inMinutes} min)');
    }
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _connectivitySub?.cancel();
    _connectivitySub = null;
    _running = false;
    if (_observerAttached) {
      WidgetsBinding.instance.removeObserver(this);
      _observerAttached = false;
    }
    if (kDebugMode) print('📍 SellerGpsTracker detenido');
  }

  void _schedule() {
    _timer?.cancel();
    if (!_running) return;
    _timer = Timer.periodic(interval, (_) => tick());
  }

  void _listenConnectivity() {
    _connectivitySub?.cancel();
    _connectivitySub = Connectivity().onConnectivityChanged.listen((results) {
      final online = results.any((r) => r != ConnectivityResult.none);
      if (online) {
        unawaited(flushPending());
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_running) return;
    switch (state) {
      case AppLifecycleState.resumed:
        _schedule();
        unawaited(tick());
        break;
      case AppLifecycleState.paused:
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        _timer?.cancel();
        _timer = null;
        break;
    }
  }

  /// Ciclo principal: captura ubicación y envía o encola.
  Future<void> tick({bool forceLoginFlag = false}) async {
    if (_busy) return;
    _busy = true;
    try {
      await flushPending();

      final online = await ConnectivityHelper.hasInternetConnection();
      final position = await _getCurrentPositionSilent(online: online);
      if (position == null) return;

      final prefs = await SharedPreferences.getInstance();
      final lastLat = prefs.getDouble(_prefLat);
      final lastLng = prefs.getDouble(_prefLng);

      if (lastLat != null && lastLng != null) {
        final distance = Geolocator.distanceBetween(
          lastLat,
          lastLng,
          position.latitude,
          position.longitude,
        );
        if (distance < moveThresholdMeters) {
          if (kDebugMode) {
            print(
              '📍 GPS sin movimiento (${distance.toStringAsFixed(1)} m) — no se envía',
            );
          }
          return;
        }
      }

      final loginSent = prefs.getBool(_prefLoginSent) ?? false;
      final loginFlag = (forceLoginFlag && !loginSent) ? 1 : 0;
      final created = DateTime.now().toUtc().toIso8601String();
      final point = <String, dynamic>{
        'latitude': position.latitude,
        'longitude': position.longitude,
        'address': '',
        'deviceinfo': deviceDetails,
        'login': loginFlag,
        'created': created,
      };

      if (online) {
        final ok = await Apis.instance.postCompanyGpsPoints(points: [point]);
        if (ok) {
          await _rememberLast(position.latitude, position.longitude);
          if (loginFlag == 1) {
            await prefs.setBool(_prefLoginSent, true);
          }
          if (kDebugMode) {
            print(
              '📍 GPS enviado lat=${position.latitude} lng=${position.longitude}',
            );
          }
        } else {
          await _enqueueOffline(
            position: position,
            loginFlag: loginFlag,
            created: created,
          );
          if (kDebugMode) print('📍 GPS falló envío → guardado offline');
        }
      } else {
        await _enqueueOffline(
          position: position,
          loginFlag: loginFlag,
          created: created,
        );
        if (loginFlag == 1) {
          await prefs.setBool(_prefLoginSent, true);
        }
        if (kDebugMode) print('📍 Sin red → GPS guardado offline');
      }
    } catch (e) {
      if (kDebugMode) print('📍 Error en tick GPS: $e');
    } finally {
      _busy = false;
    }
  }

  Future<void> _enqueueOffline({
    required Position position,
    required int loginFlag,
    required String created,
  }) async {
    await OfflineSavedDB.instance.enqueueGpsPoint(
      latitude: position.latitude,
      longitude: position.longitude,
      address: '',
      deviceinfo: deviceDetails,
      login: loginFlag,
      created: created,
    );
    await _rememberLast(position.latitude, position.longitude);
  }

  /// Envía puntos pendientes en batches de hasta 200.
  Future<void> flushPending() async {
    if (_flushing) return;
    _flushing = true;
    try {
      final online = await ConnectivityHelper.hasInternetConnection();
      if (!online) return;

      while (true) {
        final pending =
            await OfflineSavedDB.instance.getPendingGpsPoints(limit: 200);
        if (pending.isEmpty) break;

        final payload = pending
            .map((row) => <String, dynamic>{
                  'latitude': row['latitude'],
                  'longitude': row['longitude'],
                  'address': row['address'] ?? '',
                  'deviceinfo':
                      (row['deviceinfo'] as String?)?.isNotEmpty == true
                          ? row['deviceinfo']
                          : deviceDetails,
                  'login': row['login'] ?? 0,
                  'created': row['created'],
                })
            .toList();

        final ok = await Apis.instance.postCompanyGpsPoints(points: payload);
        if (!ok) break;

        final ids =
            pending.map((e) => e['id']).whereType<int>().toList();
        await OfflineSavedDB.instance.markGpsPointsSynced(ids);
        if (kDebugMode) {
          print('📍 Flush offline: ${ids.length} punto(s) GPS enviados');
        }
      }
    } catch (e) {
      if (kDebugMode) print('📍 Error flush GPS: $e');
    } finally {
      _flushing = false;
    }
  }

  Future<void> _rememberLast(double lat, double lng) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_prefLat, lat);
    await prefs.setDouble(_prefLng, lng);
  }

  /// Reinicia el flag de login (llamar al iniciar sesión).
  Future<void> resetLoginFlag() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefLoginSent, false);
  }

  /// Obtiene posición en silencio: nunca abre ajustes ni muestra diálogos
  /// para "activar Location". Offline → LocationManager / lastKnown.
  Future<Position?> _getCurrentPositionSilent({required bool online}) async {
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        // Solo una petición de permiso (nativa); si niega, no insistir.
        final asked = await Geolocator.requestPermission();
        if (asked == LocationPermission.denied ||
            asked == LocationPermission.deniedForever) {
          return Geolocator.getLastKnownPosition();
        }
      } else if (permission == LocationPermission.deniedForever) {
        return Geolocator.getLastKnownPosition();
      }

      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        // Sin diálogo de "activar ubicación": usar última conocida si existe.
        if (kDebugMode) {
          print('📍 GPS apagado — se usa última posición conocida (si hay)');
        }
        return Geolocator.getLastKnownPosition();
      }

      try {
        return await Geolocator.getCurrentPosition(
          locationSettings: _locationSettings(online: online),
        );
      } catch (e) {
        if (kDebugMode) {
          print('📍 getCurrentPosition falló ($e) — lastKnown');
        }
        return Geolocator.getLastKnownPosition();
      }
    } catch (e) {
      if (kDebugMode) print('📍 No se pudo obtener posición: $e');
      try {
        return await Geolocator.getLastKnownPosition();
      } catch (_) {
        return null;
      }
    }
  }

  LocationSettings _locationSettings({required bool online}) {
    // Offline: LocationManager nativo (Android) evita diálogos de
    // "mejorar ubicación / activar" del Fused Provider con red.
    if (isAndroidPlatform) {
      return AndroidSettings(
        accuracy:
            online ? LocationAccuracy.high : LocationAccuracy.medium,
        forceLocationManager: !online,
        timeLimit: Duration(seconds: online ? 20 : 12),
      );
    }
    if (isIOSPlatform) {
      return AppleSettings(
        accuracy:
            online ? LocationAccuracy.high : LocationAccuracy.medium,
        timeLimit: Duration(seconds: online ? 20 : 12),
      );
    }
    return LocationSettings(
      accuracy: online ? LocationAccuracy.high : LocationAccuracy.medium,
      timeLimit: Duration(seconds: online ? 20 : 12),
    );
  }
}
