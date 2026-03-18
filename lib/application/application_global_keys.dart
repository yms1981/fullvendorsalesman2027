import 'dart:async';

import 'package:flutter/material.dart';

class fullvendorsalesman {
  static fullvendorsalesman? _instance;

  static fullvendorsalesman get instance =>
      _instance ??= fullvendorsalesman._();

  fullvendorsalesman._();

  factory fullvendorsalesman() => instance;

  GlobalKey<NavigatorState> navigationKey =
      GlobalKey(debugLabel: 'fvlogisticdriversfRouter');
  GlobalKey key = GlobalKey(debugLabel: 'fvlogisticdriversApp');
  GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey = GlobalKey();

  late BuildContext currentContext;

  BuildContext get context => navigationKey.currentContext ?? currentContext;

  void routeReplace(String route) {
    Navigator.of(context).pushReplacementNamed(route);
  }

  Future<dynamic> pushNamed(
    String path, {
    Object? parameters,
  }) async {
    return await navigationKey.currentState
        ?.pushNamed(path, arguments: parameters);
    // return await context.pushNamed(path, queryParameters: parameters);
  }

  void pushReplacement(String path) {
    Navigator.of(context).pushReplacementNamed(path);
  }

  void pushReplacementAll(String route) {
    Navigator.of(context)
        .pushNamedAndRemoveUntil(route, (Route<dynamic> route) => false);
  }

  ValueNotifier<double> downloadProgress = ValueNotifier<double>(0.0);
  ValueNotifier<double> imageSyncProgress = ValueNotifier<double>(0.0);
  ValueNotifier<String> dbUpdateLogMessage = ValueNotifier<String>('');
}
