import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart' as permission_handler;
import 'package:easy_localization/easy_localization.dart';

import '../utils/platform_info.dart';

class PermissionManager {
  /// Permisos imprescindibles para usar la app (pedido / GPS / notificaciones).
  /// Fotos/vídeos/audio NO bloquean el onboarding: la galería se pide al usar chat.
  static List<permission_handler.Permission> _corePermissions() {
    return [
      permission_handler.Permission.notification,
      permission_handler.Permission.camera,
      permission_handler.Permission.location,
    ];
  }

  /// Solicita todos los permisos necesarios para la aplicación
  static Future<Map<permission_handler.Permission, permission_handler.PermissionStatus>> requestAllPermissions() async {
    if (kIsWeb) return {};
    if (isIOSPlatform) {
      return await _requestIOSPermissions();
    } else if (isAndroidPlatform) {
      return await _requestAndroidPermissions();
    }
    return {};
  }

  /// Verifica el estado de todos los permisos
  static Future<Map<permission_handler.Permission, permission_handler.PermissionStatus>> checkAllPermissions() async {
    if (kIsWeb) return {};
    if (isIOSPlatform) {
      return await _checkIOSPermissions();
    } else if (isAndroidPlatform) {
      return await _checkAndroidPermissions();
    }
    return {};
  }

  /// Verifica si los permisos core están otorgados (media opcional).
  static Future<bool> areAllPermissionsGranted() async {
    final statuses = await checkAllPermissions();
    return statuses.entries.every((e) => _isUsable(e.key, e.value));
  }

  static bool _isUsable(
    permission_handler.Permission permission,
    permission_handler.PermissionStatus status,
  ) {
    if (status.isGranted) return true;
    // Acceso parcial a galería (Android 14+ / iOS limited)
    if (status.isLimited &&
        (permission == permission_handler.Permission.photos ||
            permission == permission_handler.Permission.videos)) {
      return true;
    }
    return false;
  }

  static Future<Map<permission_handler.Permission, permission_handler.PermissionStatus>> _requestIOSPermissions() async {
    final permissions = _corePermissions();
    final statuses = await permissions.request();
    _handlePermissionStatuses(statuses);
    return statuses;
  }

  static Future<Map<permission_handler.Permission, permission_handler.PermissionStatus>> _requestAndroidPermissions() async {
    final permissions = _corePermissions();
    final statuses = await permissions.request();
    _handlePermissionStatuses(statuses);
    return statuses;
  }

  static Future<Map<permission_handler.Permission, permission_handler.PermissionStatus>> _checkIOSPermissions() async {
    final permissions = _corePermissions();
    final statuses = <permission_handler.Permission, permission_handler.PermissionStatus>{};
    for (var permission in permissions) {
      statuses[permission] = await permission.status;
    }
    return statuses;
  }

  static Future<Map<permission_handler.Permission, permission_handler.PermissionStatus>> _checkAndroidPermissions() async {
    final permissions = _corePermissions();
    final statuses = <permission_handler.Permission, permission_handler.PermissionStatus>{};
    for (var permission in permissions) {
      statuses[permission] = await permission.status;
    }
    return statuses;
  }

  /// Pide acceso a fotos solo cuando hace falta (p. ej. adjuntar en chat).
  /// En Android 13+ el Photo Picker del sistema suele bastar; si falla, pedir aquí.
  static Future<bool> ensurePhotosAccess() async {
    if (kIsWeb) return true;
    if (isIOSPlatform) {
      final status = await permission_handler.Permission.photos.request();
      return status.isGranted || status.isLimited;
    }
    if (!isAndroidPlatform) return true;

    final deviceInfo = DeviceInfoPlugin();
    final sdkInt = (await deviceInfo.androidInfo).version.sdkInt;
    if (sdkInt < 33) {
      final status = await permission_handler.Permission.storage.request();
      return status.isGranted;
    }

    final status = await permission_handler.Permission.photos.request();
    return status.isGranted || status.isLimited;
  }

  static void _handlePermissionStatuses(
      Map<permission_handler.Permission, permission_handler.PermissionStatus> statuses) {
    statuses.forEach((permission, status) {
      if (status.isDenied) {
        print('⚠️ El permiso $permission fue denegado.');
      } else if (status.isPermanentlyDenied) {
        print('❌ El permiso $permission fue denegado permanentemente.');
      } else if (status.isGranted) {
        print('✅ El permiso $permission fue otorgado.');
      } else if (status.isLimited) {
        print('⚠️ El permiso $permission tiene acceso limitado.');
      }
    });
  }

  /// Abre la configuración de la aplicación para que el usuario pueda otorgar permisos manualmente
  static Future<bool> openAppSettings() async {
    return await permission_handler.openAppSettings();
  }

  /// Obtiene un nombre legible del permiso (traducido)
  static String getPermissionName(permission_handler.Permission permission) {
    if (permission == permission_handler.Permission.notification) return 'permission_notifications'.tr();
    if (permission == permission_handler.Permission.camera) return 'permission_camera'.tr();
    if (permission == permission_handler.Permission.microphone) return 'permission_microphone'.tr();
    if (permission == permission_handler.Permission.location) return 'permission_location'.tr();
    if (permission == permission_handler.Permission.photos) return 'permission_photos'.tr();
    if (permission == permission_handler.Permission.videos) return 'permission_videos'.tr();
    if (permission == permission_handler.Permission.audio) return 'permission_audio'.tr();
    if (permission == permission_handler.Permission.storage) return 'permission_storage'.tr();
    return permission.toString();
  }
}
