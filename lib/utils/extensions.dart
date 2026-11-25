import 'package:decimal/decimal.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../Models/LoginDataModel.dart';
import '../Pantallas/SplashScreen.dart';
import '/application/application_global_keys.dart';
import '/db/shared_pref.dart';
import '../network/apis.dart';
import 'app_documents.dart';

// extension function on BuildContext
extension MyCustomContextExtensions on BuildContext {
  void showSnackBar(String message) {
    ScaffoldMessenger.of(this).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

//   themedata
  ThemeData get theme => Theme.of(this);

//   media query
  MediaQueryData get mediaQuery => MediaQuery.of(this);

//   ModelRoute
  ModalRoute? get modalRoute => ModalRoute.of(this);

//   scaffold messenger
  ScaffoldMessengerState get scaffoldMessenger => ScaffoldMessenger.of(this);
}

extension NumberFormatting on num {
  String toStringWithoutRounding(int fractionDigits) {
    String formattedValue = toString();

    if (!formattedValue.contains('.')) {
      // If there is no decimal point, append ".0" to indicate zero decimal places
      if (fractionDigits > 0) {
        formattedValue += '.';
      }
      for (int i = 0; i < fractionDigits; i++) {
        formattedValue += '0';
      }
    } else {
      List<String> parts = formattedValue.split('.');
      // Keep only the specified fraction digits
      if (parts.length == 2 && parts[1].length > fractionDigits) {
        parts[1] = parts[1].substring(0, fractionDigits);
      } else if (parts.length == 2 && parts[1].length < fractionDigits) {
        for (int i = 0; i < fractionDigits - parts[1].length; i++) {
          parts[1] += '0';
        }
      }
      if (fractionDigits > 0) {
        formattedValue = parts.join('.');
      } else {
        formattedValue = parts[0];
      }
    }

    return formattedValue;
  }
}

extension DecimalFormatting on Decimal {
  String toDecimalFormat(
      {int fractionDigits = 2, bool removeTrailingZeros = false}) {
    String formattedValue = toString();

    if (!formattedValue.contains('.')) {
      // If there is no decimal point, append ".0" to indicate zero decimal places
      if (fractionDigits > 0) {
        formattedValue += '.';
      }
      for (int i = 0; i < fractionDigits; i++) {
        formattedValue += '0';
      }
    } else {
      List<String> parts = formattedValue.split('.');
      // Keep only the specified fraction digits
      if (parts.length == 2 && parts[1].length > fractionDigits) {
        parts[1] = parts[1].substring(0, fractionDigits);
      } else if (parts.length == 2 && parts[1].length < fractionDigits) {
        for (int i = 0; i < fractionDigits - parts[1].length; i++) {
          parts[1] += '0';
        }
      }
      if (fractionDigits > 0) {
        formattedValue = parts.join('.');
      } else {
        formattedValue = parts[0];
      }
    }

    if (removeTrailingZeros) {
      // Remove trailing zeros
      formattedValue = formattedValue.replaceAll(RegExp(r'0+$'), '');
      // Remove the decimal point if there are no decimal places
      formattedValue = formattedValue.replaceAll(RegExp(r'\.$'), '');
    }
    return formattedValue;
  }
}

extension MediaQueryExtension on BuildContext {
  // Extension method for app theme
  ThemeData get appTheme => Theme.of(this);

  // Extension method for app theme colors Scheme
  ColorScheme get appPrimaryColor => appTheme.colorScheme;

  // typography
  TextTheme get appTextTheme => appTheme.textTheme;

  // Extension method to easily access MediaQuery data
  MediaQueryData get mediaQueryData => MediaQuery.of(this);

  // Custom methods to access specific MediaQuery properties
  double get screenWidth => mediaQueryData.size.width;
  double get screenHeight => mediaQueryData.size.height;

  double get statusBarHeight => mediaQueryData.padding.top;
  double get navigationBarHeight => mediaQueryData.padding.bottom;
}

/// Root path seguro para datos de la app (BD, prefs, etc.).
/// En web retorna cadena vacía (IndexedDB / memoria).
Future<String> dbDirectory() async {
  if (kIsWeb) return '';
  return appDocumentsPath();
}

///function to validate the session if user is logged in when no network is available.
///If user is logged in, then it will return true else false.
///If user is not logged in, then it will return false.
///
Future<dynamic> validateOfflineStartedSession(BuildContext context) async {
  bool isLoggedIn = fullvendorsalesmanSharedPref.instance.isOfflineLogin;
  if (!isLoggedIn) {
    return false;
  }
  String username = fullvendorsalesmanSharedPref.instance.email;
  String password = fullvendorsalesmanSharedPref.instance.password;

  try {
    LoginDataModel? loginDataModel =
        await Apis().login(username: username, password: password);

    if (loginDataModel != null &&
        loginDataModel.user?.token != null &&
        loginDataModel.user!.token!.isNotEmpty) {
      fullvendorsalesmanSharedPref.instance.isLoggedIn = true;
      fullvendorsalesmanSharedPref.instance.isOfflineLogin = false;
      await loginDataModel.save();
      fullvendorsalesman.instance.pushReplacementAll(SplashScreen.routeName);
      if (!context.mounted) return;
      context.showSnackBar(tr('something_went_wrong'));
      return;
    } else {
      fullvendorsalesmanSharedPref.instance.isOfflineLogin = false;
      if (loginDataModel != null) {
        await loginDataModel.save();
      }
      return true;
    }
  } catch (_) {}
}

Future<List<String>> listFilesInDBDirectory() async {
  if (kIsWeb) return [];
  return [];
}
