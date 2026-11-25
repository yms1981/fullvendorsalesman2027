import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import '../common_widgets/tablet_constrained_content.dart';
import '../theme/app_theme.dart';
import '../database/SyncHelper.dart';
import '../db/shared_pref.dart';
import '../network/apis.dart';
import '../utils/ImageSyncNotifier.dart';
import 'HomeScreen.dart';

class AutoSyncScreen extends StatefulWidget {
  static const String routeName = '/auto-sync';

  /// Si es true, navega al HomeScreen después de completar (comportamiento desde login)
  /// Si es false, simplemente hace pop para volver a la pantalla anterior (comportamiento desde Home)
  final bool returnToHome;

  const AutoSyncScreen({
    super.key,
    this.returnToHome = true,
  });

  @override
  State<AutoSyncScreen> createState() => _AutoSyncScreenState();
}

class _AutoSyncScreenState extends State<AutoSyncScreen>
    with TickerProviderStateMixin {
  late AnimationController _rotationController;
  late AnimationController _pulseController;
  late AnimationController _progressController;

  late Animation<double> _rotationAnimation;
  late Animation<double> _pulseAnimation;

  bool _isSyncing = true;
  bool _hasError = false;
  String _errorMessage = '';
  String _currentStep = '';
  double _progress = 0.0;
  int _totalSteps = 12; // MobileSync total/parcial (imágenes en segundo plano)
  int _currentStepNumber = 0;
  String _currentObject = '';
  int _currentObjectIndex = 0;
  int _totalObjects = 0;
  String _syncDetails = '';

  @override
  void initState() {
    super.initState();
    _setupAnimations();
    // Iniciar sincronización automáticamente
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startAutoSync();
    });
  }

  void _setupAnimations() {
    // Animación de rotación para el icono de sincronización
    _rotationController = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    );
    _rotationAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _rotationController,
      curve: Curves.linear,
    ));

    // Animación de pulso para el botón
    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 1000),
      vsync: this,
    );
    _pulseAnimation = Tween<double>(
      begin: 1.0,
      end: 1.1,
    ).animate(CurvedAnimation(
      parent: _pulseController,
      curve: Curves.easeInOut,
    ));

    // Animación de progreso
    _progressController = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );
  }

  @override
  void dispose() {
    _rotationController.dispose();
    _pulseController.dispose();
    _progressController.dispose();
    super.dispose();
  }

  Future<void> _startAutoSync() async {
    setState(() {
      _isSyncing = true;
      _hasError = false;
      _errorMessage = '';
      _progress = 0;
      _currentStepNumber = 0;
      _currentStep = '';
    });

    // Iniciar animaciones
    _rotationController.repeat();
    _pulseController.repeat(reverse: true);

    try {
      // Paso 0: renovar token (en web POST; si falla y ya hay token del login, continuar).
      await _updateStep('sync_authenticating'.tr(), 0);
      print('🔐 Renovando token antes de sincronizar...');

      final loginSuccess = await Apis.instance.refreshLogin();
      if (!loginSuccess) {
        final existing = token.trim().isNotEmpty
            ? token
            : fullvendorsalesmanSharedPref.instance.token.trim();
        if (existing.isEmpty) {
          throw Exception('invalid_credentials'.tr());
        }
        print(
            '⚠️ refreshLogin falló — se continúa con token actual (p. ej. post-login)');
        token = existing;
        Apis.instance.markTokenVerified();
      } else {
        print('✅ Token renovado. Iniciando MobileSync...');
      }

      await SyncHelper.runSmartSync(
        includeReferenceData: true,
        onStep: (label, stepIndex, totalSteps) async {
          await _updateStep(label, stepIndex, totalOverride: totalSteps);
        },
        onProgress: (object, index, total, details) {
          if (mounted) {
            setState(() {
              _currentObject = object;
              _currentObjectIndex = index;
              _totalObjects = total;
              _syncDetails = details;
            });
          }
        },
      );

      // Conteos rápidos (sin backfill pesado)
      try {
        await SyncHelper.updateGlobalStatistics(light: true);
      } catch (e) {
        print('⚠️ Stats post-sync: $e');
      }

      await _updateStep('sync_completed'.tr(), _totalSteps);

      // Imágenes en background solo en móvil (en web van por URL).
      if (!kIsWeb) {
        _startBackgroundImageSync();
      }

      // Navegar según el modo de uso
      if (mounted) {
        if (widget.returnToHome) {
          // Desde login: reemplazar la pantalla con HomeScreen
          Navigator.of(context).pushReplacementNamed(HomeScreen.routeName);
        } else {
          // Desde Home: simplemente volver atrás
          Navigator.of(context).pop();
        }
      }
    } catch (e) {
      print('❌ Error en sincronización automática: $e');

      // No entrar a Home con datos incompletos: mostrar error y permitir reintento
      if (mounted) {
        setState(() {
          _hasError = true;
          _errorMessage = e.toString();
          _isSyncing = false;
          _currentStep = 'sync_error'.tr();
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'sync_error'.tr()}: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } finally {
      // Detener animaciones
      _rotationController.stop();
      _pulseController.stop();

      if (mounted && !_hasError) {
        setState(() {
          _isSyncing = false;
        });
      }
    }
  }

  Future<void> _updateStep(
    String step,
    int stepNumber, {
    int? totalOverride,
  }) async {
    if (!mounted) return;
    setState(() {
      if (totalOverride != null && totalOverride > 0) {
        _totalSteps = totalOverride;
      }
      _currentStep = step;
      _currentStepNumber = stepNumber;
      _progress = stepNumber / (_totalSteps <= 0 ? 1 : _totalSteps);
      // Limpiar detalle del paso anterior (p.ej. "29321" de productos)
      // para no parecer que orders sigue procesando ese volumen.
      _currentObject = '';
      _currentObjectIndex = 0;
      _totalObjects = 0;
      _syncDetails = '';
    });
    // Sin delay artificial entre pasos: la UI solo refleja el avance real.
    _progressController.forward(from: 0);
  }

  /// Inicia la sincronización de imágenes en segundo plano
  /// No bloquea la UI y notifica al HomeScreen mediante ImageSyncNotifier
  void _startBackgroundImageSync() {
    // Notificar inicio de sincronización
    ImageSyncNotifier().startSync();
    
    // Ejecutar en segundo plano sin bloquear
    Future(() async {
      try {
        // Sincronizar imágenes con callback de progreso
        await SyncHelper.syncImages(
          onProgress: (object, index, total, details) {
            if (total > 0) {
              ImageSyncNotifier().updateStatus('${'processing_images'.tr()} ($index/$total)');
            }
          },
        );

        // Notificar finalización exitosa
        ImageSyncNotifier().updateStatus('image_sync_completed'.tr());
        
        // Esperar un momento antes de ocultar el indicador
        await Future.delayed(const Duration(seconds: 2));
        ImageSyncNotifier().stopSync();
      } catch (e) {
        print('❌ Error en sincronización de imágenes en segundo plano: $e');
        // Notificar error
        ImageSyncNotifier().updateStatus('image_sync_error'.tr());
        
        // Esperar un momento antes de ocultar el indicador
        await Future.delayed(const Duration(seconds: 3));
        ImageSyncNotifier().stopSync();
      }
    });
  }

  static const _syncHeroAsset = 'assets/images/sync_hero_salesman.jpg';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            _syncHeroAsset,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const ColoredBox(
              color: Color(0xFF8B0000),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.55),
                  Colors.black.withValues(alpha: 0.35),
                  Colors.black.withValues(alpha: 0.72),
                ],
              ),
            ),
          ),
          SafeArea(
            child: TabletConstrainedContent(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnimatedBuilder(
                      animation: Listenable.merge([
                        _rotationAnimation,
                        _progressController,
                      ]),
                      builder: (context, child) {
                        return SizedBox(
                          width: 132,
                          height: 132,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              SizedBox(
                                width: 132,
                                height: 132,
                                child: CircularProgressIndicator(
                                  value: _isSyncing && _progress <= 0
                                      ? null
                                      : _progress.clamp(0.0, 1.0),
                                  strokeWidth: 5,
                                  backgroundColor:
                                      Colors.white.withValues(alpha: 0.25),
                                  valueColor:
                                      const AlwaysStoppedAnimation<Color>(
                                    Colors.white,
                                  ),
                                ),
                              ),
                              Container(
                                width: 104,
                                height: 104,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.14),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.35),
                                  ),
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Transform.rotate(
                                      angle:
                                          _rotationAnimation.value * 2 * 3.14159,
                                      child: const Icon(
                                        Icons.sync,
                                        size: 34,
                                        color: AppTheme.primaryColor,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${(_progress * 100).toInt()}%',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 18,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 28),
                    Text(
                      'sync_preparing'.tr(),
                      style:
                          Theme.of(context).textTheme.headlineMedium?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'sync_auto_description'.tr(),
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            color: Colors.white.withValues(alpha: 0.92),
                          ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 28),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.42),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.18),
                        ),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: AppTheme.primaryColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _currentStep.isEmpty
                                      ? 'sync_preparing'.tr()
                                      : _currentStep,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              Text(
                                '$_currentStepNumber / $_totalSteps',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.85),
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: _progress <= 0 ? null : _progress,
                              minHeight: 5,
                              backgroundColor:
                                  Colors.white.withValues(alpha: 0.22),
                              valueColor: const AlwaysStoppedAnimation<Color>(
                                AppTheme.primaryColor,
                              ),
                            ),
                          ),
                          if (_currentObject.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Text(
                              _currentObject,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.9),
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            if (_syncDetails.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                _syncDetails,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.7),
                                  fontSize: 12,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 28),
                    if (_hasError) ...[
                      Text(
                        _errorMessage,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: Colors.white,
                            ),
                        textAlign: TextAlign.center,
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: _isSyncing ? null : _startAutoSync,
                        icon: const Icon(Icons.refresh),
                        label: Text('retry'.tr()),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: AppTheme.primaryColor,
                        ),
                      ),
                      if (!widget.returnToHome) ...[
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: Text(
                            'cancel'.tr(),
                            style: const TextStyle(color: Colors.white),
                          ),
                        ),
                      ],
                    ] else
                      AnimatedBuilder(
                        animation: _pulseAnimation,
                        builder: (context, child) {
                          return Transform.scale(
                            scale: _pulseAnimation.value,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(25),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.3),
                                ),
                              ),
                              child: Text(
                                'sync_please_wait'.tr(),
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w500,
                                    ),
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
