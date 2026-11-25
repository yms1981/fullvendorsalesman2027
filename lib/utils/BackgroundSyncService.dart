import 'package:flutter/foundation.dart';
import 'package:easy_localization/easy_localization.dart';

import '../database/SyncHelper.dart';
import '../network/apis.dart';
import 'ImageSyncNotifier.dart';

/// Sincronización post-login / desde Home.
///
/// - Decide **total** vs **parcial** vía MobileSync (`runSmartSync`).
/// - Mientras `_isSyncing` es true, Home muestra overlay bloqueante (solo datos).
/// - Las **imágenes NUNCA** mantienen `_isSyncing`: van después, en background,
///   con aviso no bloqueante (`ImageSyncNotifier`).
class BackgroundSyncService extends ChangeNotifier {
  static final BackgroundSyncService instance = BackgroundSyncService._();
  BackgroundSyncService._();

  bool _isSyncing = false;
  bool _lastSucceeded = false;
  String _status = '';
  String? _syncMode; // 'total' | 'partial'
  String? _lastError;
  DateTime? _startedAt;
  DateTime? _finishedAt;

  bool get isSyncing => _isSyncing;
  bool get lastSucceeded => _lastSucceeded;
  String get status => _status;
  String? get syncMode => _syncMode;
  String? get lastError => _lastError;
  DateTime? get startedAt => _startedAt;
  DateTime? get finishedAt => _finishedAt;

  bool get isTotal => _syncMode == 'total';
  bool get isPartial => _syncMode == 'partial';

  String get modeLabel {
    if (_syncMode == 'partial') return 'sync_mode_partial'.tr();
    if (_syncMode == 'total') return 'sync_mode_total'.tr();
    return 'sync_in_progress'.tr();
  }

  /// Arranca sync **parcial** en fire-and-forget (overlay en Home).
  /// Si el modo es **total**, no arranca: el caller debe abrir [AutoSyncScreen].
  /// Devuelve `true` si arrancó parcial; `false` si hace falta sync full o ya hay uno.
  Future<bool> start({
    bool includeReferenceData = true,
    bool refreshToken = true,
    bool syncImagesAfter = true,
    bool assumePartial = false,
  }) async {
    if (_isSyncing) {
      print('⏭️ BackgroundSync ya en curso — se ignora nueva solicitud');
      return false;
    }

    if (!assumePartial) {
      final needsTotal = await SyncHelper.willNeedTotalSync(softTimeouts: true);
      if (needsTotal) {
        print(
            '🧭 Sync TOTAL → no usar overlay; abrir AutoSyncScreen');
        return false;
      }
    }

    _isSyncing = true;
    _lastSucceeded = false;
    _lastError = null;
    _syncMode = 'partial';
    _status = 'sync_preparing'.tr();
    _startedAt = DateTime.now();
    _finishedAt = null;
    notifyListeners();

    // No await externo: el caller no se bloquea.
    // ignore: unawaited_futures
    _run(
      includeReferenceData: includeReferenceData,
      refreshToken: refreshToken,
      syncImagesAfter: syncImagesAfter,
    );
    return true;
  }

  Future<void> _run({
    required bool includeReferenceData,
    required bool refreshToken,
    required bool syncImagesAfter,
  }) async {
    try {
      if (refreshToken) {
        _setStatus('sync_authenticating'.tr());
        try {
          await Apis.instance.refreshLogin().timeout(
            const Duration(seconds: 12),
            onTimeout: () {
              print('⚠️ refreshLogin timeout 12s — se continúa con token actual');
              return false;
            },
          );
        } catch (e) {
          print('⚠️ refreshLogin en background: $e');
        }
      }

      _setStatus('sync_in_progress'.tr());

      final decision = await SyncHelper.runSmartSync(
        includeReferenceData: includeReferenceData,
        softTimeouts: true,
        onMode: (isTotal, d) {
          _syncMode = isTotal ? 'total' : 'partial';
          _setStatus(isTotal
              ? 'sync_mode_total'.tr()
              : 'sync_mode_partial'.tr());
          print(
              '🧭 BackgroundSync mode=${_syncMode} changes=${d?.changesCount}');
        },
        onStep: (label, stepIndex, totalSteps) async {
          _setStatus(label);
        },
      );

      if (_syncMode == null && decision != null) {
        _syncMode = decision.isTotal ? 'total' : 'partial';
      }

      _lastSucceeded = true;
      _status = 'sync_successful'.tr();
      print('✅ BackgroundSync OK mode=$_syncMode');
    } catch (e) {
      _lastSucceeded = false;
      _lastError = e.toString();
      _status = 'sync_error'.tr();
      print('❌ BackgroundSync error: $e');
    } finally {
      // Liberar UI / overlay ANTES de imágenes.
      _isSyncing = false;
      _finishedAt = DateTime.now();
      notifyListeners();
    }

    if (syncImagesAfter && _lastSucceeded) {
      // Imágenes en background: no bloquean ni mantienen "Syncing...".
      // ignore: unawaited_futures
      _startImageSync();
    }
  }

  void _setStatus(String s) {
    if (_status == s) return;
    _status = s;
    notifyListeners();
  }

  Future<void> _startImageSync() async {
    final imageNotifier = ImageSyncNotifier();
    // Evitar dejar el flag trabado si ya estaba a medias.
    if (imageNotifier.isSyncing) {
      imageNotifier.stopSync();
    }
    imageNotifier.startSync();
    try {
      await SyncHelper.syncImages(
        onProgress: (object, index, total, details) {
          if (total > 0) {
            imageNotifier.updateStatus(
              '${'processing_images'.tr()} ($index/$total)',
            );
          }
        },
      ).timeout(
        const Duration(minutes: 2),
        onTimeout: () {
          print('⚠️ Image sync timeout 2m — se libera UI');
        },
      );
      imageNotifier.updateStatus('image_sync_completed'.tr());
    } catch (e) {
      print('⚠️ Image sync background: $e');
      imageNotifier.updateStatus('image_sync_error'.tr());
    } finally {
      imageNotifier.stopSync();
    }
  }
}
