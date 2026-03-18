import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../Pantallas/SplashScreen.dart';
import '../Pantallas/LoginScreen.dart';
import '../Pantallas/HomeScreen.dart';
import '../Pantallas/AutoSyncScreen.dart';
import '../Pantallas/PermissionsScreen.dart';

final routesMap = <String, WidgetBuilder>{
  SplashScreen.routeName: (context) => const SplashScreen(),
  PermissionsScreen.routeName: (context) => const PermissionsScreen(),
  LoginScreen.routeName: (context) => const LoginScreen(),
  HomeScreen.routeName: (context) => const HomeScreen(),
  AutoSyncScreen.routeName: (context) => const AutoSyncScreen(),
  // DetalleVentaPage se navega directamente desde VentasPage con Navigator.push
};
