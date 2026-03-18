import 'package:flutter/foundation.dart';
import 'package:easy_localization/easy_localization.dart';

/// Notificador global para el estado de sincronización de imágenes
class ImageSyncNotifier extends ChangeNotifier {
  static final ImageSyncNotifier _instance = ImageSyncNotifier._internal();
  factory ImageSyncNotifier() => _instance;
  ImageSyncNotifier._internal();

  bool _isSyncing = false;
  String _status = '';

  bool get isSyncing => _isSyncing;
  String get status => _status;

  /// Inicia la sincronización de imágenes
  void startSync() {
    _isSyncing = true;
    _status = 'sync_images'.tr();
    notifyListeners();
  }

  /// Actualiza el estado de la sincronización
  void updateStatus(String status) {
    _status = status;
    notifyListeners();
  }

  /// Finaliza la sincronización de imágenes
  void stopSync() {
    _isSyncing = false;
    _status = '';
    notifyListeners();
  }
}

