import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../db/shared_pref.dart';
import '../application/permission_manager.dart';
import '../network/apis.dart';
import '../utils/AppForceUpdate.dart';
import '../utils/SessionRestore.dart';
import '../utils/platform_info.dart';
import 'HomeScreen.dart';
import 'LoginScreen.dart';
import 'PermissionsScreen.dart';

const appleId = kAppStoreId;
const playStoreId = kPlayStoreId;

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  static const String routeName = '/';

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  static const _heroAsset = 'assets/images/splash_hero_salesman.jpg';

  Timer? timer;
  late AnimationController _introController;
  late AnimationController _kenBurnsController;
  late AnimationController _pulseController;

  late Animation<double> _fadeIn;
  late Animation<double> _slideUp;
  late Animation<double> _brandScale;
  late Animation<double> _kenBurns;
  late Animation<double> _pulse;

  @override
  void initState() {
    super.initState();

    _introController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _kenBurnsController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    );
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );

    _fadeIn = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.0, 0.55, curve: Curves.easeOut),
    );
    _slideUp = Tween<double>(begin: 36, end: 0).animate(
      CurvedAnimation(
        parent: _introController,
        curve: const Interval(0.1, 0.7, curve: Curves.easeOutCubic),
      ),
    );
    _brandScale = Tween<double>(begin: 0.86, end: 1.0).animate(
      CurvedAnimation(
        parent: _introController,
        curve: const Interval(0.0, 0.65, curve: Curves.easeOutBack),
      ),
    );
    _kenBurns = Tween<double>(begin: 1.0, end: 1.12).animate(
      CurvedAnimation(parent: _kenBurnsController, curve: Curves.easeInOut),
    );
    _pulse = Tween<double>(begin: 0.92, end: 1.08).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _introController.forward();
    _kenBurnsController.repeat(reverse: true);
    _pulseController.repeat(reverse: true);

    WidgetsBinding.instance.addPostFrameCallback((_) => startTimer());
  }

  @override
  void dispose() {
    timer?.cancel();
    _introController.dispose();
    _kenBurnsController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: GestureDetector(
        onTap: startTimer,
        child: Stack(
          fit: StackFit.expand,
          children: [
            AnimatedBuilder(
              animation: _kenBurns,
              builder: (context, child) {
                return Transform.scale(
                  scale: _kenBurns.value,
                  child: child,
                );
              },
              child: Image.asset(
                _heroAsset,
                fit: BoxFit.cover,
                alignment: Alignment.center,
                errorBuilder: (_, __, ___) => const ColoredBox(
                  color: Color(0xFFE31E24),
                ),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    const Color(0xFFE31E24).withValues(alpha: 0.55),
                    Colors.black.withValues(alpha: 0.35),
                    Colors.black.withValues(alpha: 0.78),
                  ],
                  stops: const [0.0, 0.45, 1.0],
                ),
              ),
            ),
            SafeArea(
              child: AnimatedBuilder(
                animation: Listenable.merge([
                  _introController,
                  _pulseController,
                ]),
                builder: (context, _) {
                  return Opacity(
                    opacity: _fadeIn.value,
                    child: Transform.translate(
                      offset: Offset(0, _slideUp.value),
                      child: Transform.scale(
                        scale: _brandScale.value,
                        child: Column(
                          children: [
                            const Spacer(flex: 3),
                            Container(
                              width: 118,
                              height: 118,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white.withValues(alpha: 0.16),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.45),
                                  width: 1.5,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFFE31E24)
                                        .withValues(alpha: 0.35),
                                    blurRadius: 28,
                                    spreadRadius: 2,
                                  ),
                                ],
                              ),
                              child: Transform.scale(
                                scale: _pulse.value,
                                child: const Icon(
                                  Icons.storefront_rounded,
                                  color: Colors.white,
                                  size: 52,
                                ),
                              ),
                            ),
                            const SizedBox(height: 22),
                            const Text(
                              'FullVendor',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 34,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.4,
                                height: 1.05,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'SALESMAN',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.92),
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 4.2,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'Products, Customers and Sales',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.82),
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const Spacer(flex: 4),
                            _SplashLoader(pulse: _pulse.value),
                            const SizedBox(height: 16),
                            Text(
                              _appVersionLabel(),
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.72),
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.4,
                              ),
                            ),
                            const SizedBox(height: 20),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _appVersionLabel() {
    final name = versionName.trim();
    final code = versionCode.trim();
    if (name.isEmpty) return '';
    if (code.isEmpty || code == name) {
      return '${'version'.tr()} $name';
    }
    return '${'version'.tr()} $name ($code)';
  }

  void startTimer() {
    timer?.cancel();
    // Un poco más de tiempo para que se note la animación de entrada.
    timer = Timer(const Duration(milliseconds: 2400), nextScreenAction);
  }

  Future<void> nextScreenAction() async {
    try {
      // Pantalla de permisos solo en Android; en iOS se omiten al inicio.
      final showPermissionsGate = isAndroidPlatform;
      if (showPermissionsGate) {
        final allPermissionsGranted =
            await PermissionManager.areAllPermissionsGranted()
                .timeout(const Duration(seconds: 8), onTimeout: () => false);

        if (!allPermissionsGranted) {
          if (mounted) {
            Navigator.of(context)
                .pushReplacementNamed(PermissionsScreen.routeName);
          }
          return;
        }
      }

      final sessionOk = await SessionRestore.restore()
          .timeout(const Duration(seconds: 20), onTimeout: () {
        return SessionRestore.hasSavedSession;
      });

      if (!mounted) return;

      if (sessionOk || fullvendorsalesmanSharedPref.instance.isLoggedIn) {
        Navigator.of(context).pushReplacementNamed(HomeScreen.routeName);
      } else {
        Navigator.of(context).pushReplacementNamed(LoginScreen.routeName);
      }
    } catch (e) {
      print('Error en nextScreenAction: $e');
      if (!mounted) return;
      if (SessionRestore.hasSavedSession) {
        await SessionRestore.restore(tryRefreshToken: false);
        if (!mounted) return;
        Navigator.of(context).pushReplacementNamed(HomeScreen.routeName);
      } else {
        Navigator.of(context).pushReplacementNamed(LoginScreen.routeName);
      }
    }
  }
}

class _SplashLoader extends StatelessWidget {
  const _SplashLoader({required this.pulse});

  final double pulse;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          width: 42,
          height: 42,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Transform.scale(
                scale: pulse,
                child: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.22),
                      width: 2,
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 2.6,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    Colors.white.withValues(alpha: 0.95),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'loading'.tr(),
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.8),
            fontSize: 13,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
          ),
        ),
      ],
    );
  }
}
