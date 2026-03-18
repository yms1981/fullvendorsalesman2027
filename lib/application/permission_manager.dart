import 'dart:io';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:permission_handler/permission_handler.dart' as permission_handler;
import 'package:easy_localization/easy_localization.dart';

class PermissionManager {
  /// Solicita todos los permisos necesarios para la aplicación
  static Future<Map<permission_handler.Permission, permission_handler.PermissionStatus>> requestAllPermissions() async {
    if (Platform.isIOS) {
      return await _requestIOSPermissions();
    } else if (Platform.isAndroid) {
      return await _requestAndroidPermissions();
    }
    return {};
  }

  /// Verifica el estado de todos los permisos
  static Future<Map<permission_handler.Permission, permission_handler.PermissionStatus>> checkAllPermissions() async {
    if (Platform.isIOS) {
      return await _checkIOSPermissions();
    } else if (Platform.isAndroid) {
      return await _checkAndroidPermissions();
    }
    return {};
  }

  /// Verifica si todos los permisos están otorgados
  static Future<bool> areAllPermissionsGranted() async {
    final statuses = await checkAllPermissions();
    return statuses.values.every((status) => status.isGranted);
  }

  static Future<Map<permission_handler.Permission, permission_handler.PermissionStatus>> _requestIOSPermissions() async {
    final permissions = [
      permission_handler.Permission.notification,
      permission_handler.Permission.camera,
      permission_handler.Permission.microphone,
      permission_handler.Permission.location,
      permission_handler.Permission.photos,
    ];
    
    final statuses = await permissions.request();
    _handlePermissionStatuses(statuses);
    return statuses;
  }

  static Future<Map<permission_handler.Permission, permission_handler.PermissionStatus>> _requestAndroidPermissions() async {
    final deviceInfo = DeviceInfoPlugin();
    final androidInfo = await deviceInfo.androidInfo;
    final sdkInt = androidInfo.version.sdkInt;
    
    final permissions = <permission_handler.Permission>[
      permission_handler.Permission.notification,
      permission_handler.Permission.camera,
      permission_handler.Permission.microphone,
      permission_handler.Permission.location,
    ];
    
    // Para Android 13+ (API 33+), usar permisos de medios granulares
    if (sdkInt >= 33) {
      permissions.addAll([
        permission_handler.Permission.photos,
        permission_handler.Permission.videos,
        permission_handler.Permission.audio,
      ]);
    } else {
      // Para versiones anteriores, usar storage
      permissions.add(permission_handler.Permission.storage);
    }
    
    final statuses = await permissions.request();
    _handlePermissionStatuses(statuses);
    return statuses;
  }

  static Future<Map<permission_handler.Permission, permission_handler.PermissionStatus>> _checkIOSPermissions() async {
    final permissions = [
      permission_handler.Permission.notification,
      permission_handler.Permission.camera,
      permission_handler.Permission.microphone,
      permission_handler.Permission.location,
      permission_handler.Permission.photos,
    ];
    
    final statuses = <permission_handler.Permission, permission_handler.PermissionStatus>{};
    for (var permission in permissions) {
      statuses[permission] = await permission.status;
    }
    
    // El permiso de internet siempre está otorgado (es un permiso normal)
    // No se puede verificar con permission_handler, pero lo agregamos como otorgado
    return statuses;
  }

  static Future<Map<permission_handler.Permission, permission_handler.PermissionStatus>> _checkAndroidPermissions() async {
    final deviceInfo = DeviceInfoPlugin();
    final androidInfo = await deviceInfo.androidInfo;
    final sdkInt = androidInfo.version.sdkInt;
    
    final permissions = <permission_handler.Permission>[
      permission_handler.Permission.notification,
      permission_handler.Permission.camera,
      permission_handler.Permission.microphone,
      permission_handler.Permission.location,
    ];
    
    // Para Android 13+ (API 33+), usar permisos de medios granulares
    if (sdkInt >= 33) {
      permissions.addAll([
        permission_handler.Permission.photos,
        permission_handler.Permission.videos,
        permission_handler.Permission.audio,
      ]);
    } else {
      // Para versiones anteriores, usar storage
      permissions.add(permission_handler.Permission.storage);
    }
    
    final statuses = <permission_handler.Permission, permission_handler.PermissionStatus>{};
    for (var permission in permissions) {
      statuses[permission] = await permission.status;
    }
    
    // El permiso de internet siempre está otorgado (es un permiso normal que se otorga automáticamente)
    // No se puede verificar con permission_handler, pero lo agregamos como otorgado
    return statuses;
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
