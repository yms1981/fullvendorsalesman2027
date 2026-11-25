import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:upgrader/upgrader.dart';
import 'package:version/version.dart';

import 'platform_info.dart';

/// App Store ID de FullVendor Salesman (iOS).
const String kAppStoreId = '6753561761';

/// Package id Android publicado (debe coincidir con applicationId).
const String kPlayStoreId = 'com.fullvendorsalesmanv2';

/// Upgrader forzado: si la tienda tiene versión mayor, solo se puede actualizar.
class AppForceUpdate {
  AppForceUpdate._();

  static Upgrader? _instance;

  static Upgrader get instance {
    return _instance ??= Upgrader(
      debugLogging: kDebugMode,
      // Volver a avisar siempre (no “más tarde” ni “ignorar”).
      durationUntilAlertAgain: Duration.zero,
      storeController: UpgraderStoreController(
        onAndroid: () => UpgraderPlayStore(),
        oniOS: () => _UpgraderAppStoreById(kAppStoreId),
      ),
      willDisplayUpgrade: ({
        required bool display,
        String? installedVersion,
        UpgraderVersionInfo? versionInfo,
      }) {
        if (kDebugMode) {
          print(
            'upgrader: display=$display '
            'installed=$installedVersion '
            'store=${versionInfo?.appStoreVersion}',
          );
        }
      },
    );
  }

  /// Diálogo de actualización obligatoria sobre [child].
  static Widget wrap({
    required Widget child,
    GlobalKey<NavigatorState>? navigatorKey,
  }) {
    return UpgradeAlert(
      upgrader: instance,
      navigatorKey: navigatorKey,
      barrierDismissible: false,
      showIgnore: false,
      showLater: false,
      showReleaseNotes: false,
      shouldPopScope: () => false,
      dialogStyle: isIOSPlatform
          ? UpgradeDialogStyle.cupertino
          : UpgradeDialogStyle.material,
      child: child,
    );
  }
}

/// Busca la versión de iOS por App Store ID (más fiable que bundle id de ejemplo).
class _UpgraderAppStoreById extends UpgraderStore {
  _UpgraderAppStoreById(this.appStoreId);

  final String appStoreId;

  @override
  Future<UpgraderVersionInfo> getVersionInfo({
    required UpgraderState state,
    required Version installedVersion,
    required String? country,
    required String? language,
  }) async {
    final iTunes = ITunesSearchAPI();
    iTunes.debugLogging = state.debugLogging;
    iTunes.client = state.client;
    iTunes.clientHeaders = state.clientHeaders;

    final response = await iTunes.lookupById(
      appStoreId,
      country: country ?? 'US',
    );

    Version? appStoreVersion;
    String? appStoreListingURL;
    String? releaseNotes;
    Version? minAppVersion;

    if (response != null) {
      final version = iTunes.version(response);
      if (version != null) {
        try {
          appStoreVersion = Version.parse(version);
        } catch (_) {}
      }
      appStoreListingURL = iTunes.trackViewUrl(response);
      releaseNotes = iTunes.releaseNotes(response);
      minAppVersion = iTunes.minAppVersion(response);
    }

    return UpgraderVersionInfo(
      installedVersion: installedVersion,
      appStoreListingURL: appStoreListingURL,
      appStoreVersion: appStoreVersion,
      minAppVersion: minAppVersion,
      releaseNotes: releaseNotes,
    );
  }
}
