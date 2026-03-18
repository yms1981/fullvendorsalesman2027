import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:upgrader/upgrader.dart';

import 'application/application_global_keys.dart';
import 'application/router.dart';
import 'db/offline_saved_db.dart';
import 'db/shared_pref.dart';
import 'network/apis.dart';
import 'Pantallas/SplashScreen.dart';
import 'utils/notification/notifications.dart';
import 'theme/app_theme.dart';

void main() async {
  // App initialization
  // Initialize the Application
  WidgetsFlutterBinding.ensureInitialized();
  await EasyLocalization.ensureInitialized();

  /// set orientation to portrait only
  // await SystemChrome.setPreferredOrientations([
  //   DeviceOrientation.portraitUp,
  //   DeviceOrientation.portraitDown,
  // ]);
  /// DB initialization
  await fullvendorsalesmanSharedPref.instance.init();
  if (!kIsWeb) {
    //await FullVendorSQLDB().init();
    await OfflineSavedDB().open();
  }

  try {
    await NotificationHelper.initialize();
  } catch (e) {
    if (kDebugMode) {
      print(e);
    }
  }
  /* NotificationHelper.showProgressNotification(
    //progressNotifier: EtheriusSharedPref.instance.downloadProgress,
  );
  NotificationHelper.showProgressNotification(
    title: "Image Sync",
    //progressNotifier: EtheriusSharedPref.instance.imageSyncProgress,
    notificationId: 2,
  );*/
  // Connectivity listener
  // await connectivityListener();

  // Crash listener
  FlutterError.onError = (FlutterErrorDetails details) {
    print("FlutterError.onError");
    print(details);
  };
  // async error handler for unhandled errors
  FlutterError.presentError = (FlutterErrorDetails details) async {
    print("FlutterError.presentError");
    print(details);
  };
  PlatformDispatcher.instance.onError = (exception, stackTrace) {
    print("PlatformDispatcher.instance.onError");
    print(exception);
    print(stackTrace);

    return false;
  };
  //defaultCustomerNotifier.addListener(defaultCustomerChangeListener);

  var isIOS = Platform.isIOS;
  if (isIOS) {
    iosInfo = await deviceInfoPlugin.iosInfo;
    deviceDetails = iosInfo?.name ?? "";
    deviceDetails += ", ";
    deviceDetails += iosInfo?.identifierForVendor ?? "";
    versionName = iosInfo?.systemVersion ?? "";
    versionCode = iosInfo?.systemVersion ?? "";
  } else {
    androidInfo = await deviceInfoPlugin.androidInfo;
    deviceDetails = androidInfo?.brand ?? "";
    deviceDetails += ", ";
    deviceDetails += androidInfo?.model ?? "";
    deviceDetails += ", ";
    deviceDetails += androidInfo?.id ?? "";
  }
  var packageInfo = await PackageInfo.fromPlatform();
  versionName = packageInfo.version;
  versionCode = packageInfo.buildNumber;

  //await PermissionManager.requestPermissions();
  //Workmanager()
  //  .initialize(backgroundCallbackDispatcher, isInDebugMode: kDebugMode);

  /// Run app with multiple language support (Spanish, English, Italian, French, German, Chinese, Portuguese)
  runApp(
    EasyLocalization(
      supportedLocales: const [
        Locale('en', 'US'),
        Locale('es', 'ES'),
        Locale('it', 'IT'),
        Locale('fr', 'FR'),
        Locale('de', 'DE'),
        Locale('pt', 'BR'),
      ],
      path: 'assets/translations',
      fallbackLocale: const Locale('en', 'US'),
      startLocale: const Locale('en', 'US'),
      saveLocale: true,
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FullVendor Salesman',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme(),
      darkTheme: AppTheme.darkTheme(),
      themeMode: ThemeMode.light,
      localizationsDelegates: context.localizationDelegates,
      supportedLocales: context.supportedLocales,
      locale: context.locale,
      initialRoute: SplashScreen.routeName,
      scrollBehavior: const MaterialScrollBehavior().copyWith(
        physics: Platform.isIOS ? const BouncingScrollPhysics() : null,
      ),
      onGenerateRoute: (settings) {
        debugPrint("Route: ${settings.name}");
        Widget Function(BuildContext)? route = routesMap[settings.name];
        if (route != null) {
          return CupertinoPageRoute(
            builder: (context) {
              Widget child = route(context);
              if (settings.name != "/") {
                child = UpgradeAlert(
                  shouldPopScope: () => false,
                  dialogStyle: Platform.isIOS
                      ? UpgradeDialogStyle.cupertino
                      : UpgradeDialogStyle.material,
                  showIgnore: false,
                  showLater: false,
                  showReleaseNotes: false,
                  child: child,
                );
              }
              return child;
            },
            settings: settings,
          );
        }
        return CupertinoPageRoute(
          builder: (context) => Scaffold(
            body: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text("Route not found"),
                  TextButton(
                    onPressed: () async {
                      fullvendorsalesman.instance
                          .pushNamed(SplashScreen.routeName);
                    },
                    child: const Text("Ir al Inicio"),
                  ),
                ],
              ),
            ),
          ),
          settings: settings,
        );
      },
      navigatorKey: fullvendorsalesman().navigationKey,
      key: fullvendorsalesman().key,
      scaffoldMessengerKey: fullvendorsalesman().scaffoldMessengerKey,
      builder: (context, child) {
        return child!;
      },
    );
  }
}

Future<void> defaultCustomerChangeListener() async {
  //EtheriusSharedPref.instance.defaultCustomer =
//      defaultCustomerNotifier.value?.toJson() ?? {};
}

final deviceInfoPlugin = DeviceInfoPlugin();
AndroidDeviceInfo? androidInfo;
IosDeviceInfo? iosInfo;
