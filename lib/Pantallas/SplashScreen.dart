import 'dart:async';
import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import '../db/shared_pref.dart';
import '../generated/assets.dart';
import '../network/apis.dart';
import '../application/permission_manager.dart';
import 'HomeScreen.dart';
import 'LoginScreen.dart';
import 'PermissionsScreen.dart';

const appleId = '6753561761';
const playStoreId = 'com.application.fullvendorsalesman';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  static const String routeName = '/';

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  Timer? timer;
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );

    _scaleAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 1.2),
        weight: 1,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.2, end: 1.0),
        weight: 1,
      ),
    ]).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeInOut,
      ),
    );

    _controller.repeat();
    WidgetsBinding.instance.addPostFrameCallback((timeStamp) => startTimer());
  }

  @override
  void dispose() {
    _controller.dispose();
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Color bg1 = const Color.fromARGB(255, 245, 5, 37);
    final Color bg2 = const Color.fromARGB(255, 78, 1, 21);
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [bg1, bg2],
          ),
        ),
        child: Center(
          child: GestureDetector(
            onTap: startTimer,
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, child) {
                return Transform.scale(
                  scale: _scaleAnimation.value,
                  child: child,
                );
              },
              child: Container(
                width: 240,
                height: 240,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x33000000),
                      blurRadius: 24,
                      offset: Offset(0, 8),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: Image.asset(
                  Assets.iconNew,
                  width: 240,
                  height: 240,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void startTimer() {
    timer?.cancel();
    timer = Timer(const Duration(seconds: 1), nextScreenAction);
  }

  Future<void> nextScreenAction() async {
    try {
      // Esperar 3 segundos para mostrar el splash
      await Future.delayed(const Duration(seconds: 3));

      // Verificar permisos primero
      final allPermissionsGranted = await PermissionManager.areAllPermissionsGranted();
      
      if (!allPermissionsGranted) {
        // Si no todos los permisos están otorgados, ir a la pantalla de permisos
        if (mounted) {
          Navigator.of(context).pushReplacementNamed(PermissionsScreen.routeName);
        }
        return;
      }

      // Verificar si el usuario está logueado
      bool isLoggedIn = fullvendorsalesmanSharedPref.instance.isLoggedIn;

      // Navegar según el estado de login
      if (isLoggedIn) {
        // Usuario logueado - configurar idioma y ir al home
        //await _configurarIdiomaDesdePerfil();
        if (mounted) {
          Navigator.of(context).pushReplacementNamed(HomeScreen.routeName);
        }
      } else {
        // Usuario no logueado - ir al login
        if (mounted) {
          Navigator.of(context).pushReplacementNamed(LoginScreen.routeName);
        }
      }
    } catch (e) {
      print('Error en nextScreenAction: $e');
      // En caso de error, verificar permisos y navegar
      final allPermissionsGranted = await PermissionManager.areAllPermissionsGranted();
      if (mounted) {
        if (!allPermissionsGranted) {
          Navigator.of(context).pushReplacementNamed(PermissionsScreen.routeName);
        } else {
          Navigator.of(context).pushReplacementNamed(LoginScreen.routeName);
        }
      }
    }
  }
}

// Eliminados `WavePainter` y `SpeedLinesPainter` para un diseño más limpio
