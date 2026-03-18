import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import '../theme/app_theme.dart';
import '../database/SyncHelper.dart';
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
  String _currentStep = '';
  double _progress = 0.0;
  int _totalSteps = 11; // Incluye login y sincronización de datos (imágenes en segundo plano)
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
    if (!_isSyncing) return;

    // Iniciar animaciones
    _rotationController.repeat();
    _pulseController.repeat(reverse: true);

    try {
      // Paso 0: Realizar login para obtener un nuevo token
      await _updateStep('sync_authenticating'.tr(), 0);
      print('🔐 Iniciando proceso de login para obtener nuevo token...');
      
      final loginSuccess = await Apis.instance.refreshLogin();
      
      if (!loginSuccess) {
        throw Exception('invalid_credentials'.tr());
      }
      
      print('✅ Login exitoso, token actualizado. Iniciando sincronización...');
      await Future.delayed(const Duration(milliseconds: 500));

      // Paso 1: Sincronizar categorías
      await _updateStep('sync_categories'.tr(), 1);
      await SyncHelper.syncCategories(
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

      // Paso 2: Sincronizar productos
      await _updateStep('sync_products'.tr(), 2);
      await SyncHelper.syncProducts(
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

      // Paso 3: Sincronizar clientes
      await _updateStep('sync_customers'.tr(), 3);
      await SyncHelper.syncCustomers(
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

      // Paso 4: Sincronizar ciudades
      await _updateStep('sync_cities'.tr(), 4);
      await SyncHelper.syncCities(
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

      // Paso 5: Sincronizar estados
      await _updateStep('sync_states'.tr(), 5);
      await SyncHelper.syncStates(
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

      // Paso 6: Sincronizar países
      await _updateStep('sync_countries'.tr(), 6);
      await SyncHelper.syncCountries(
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

      // Paso 7: Sincronizar grupos de clientes
      await _updateStep('sync_customer_groups'.tr(), 7);
      await SyncHelper.syncCustomerGroups(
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

      // Paso 8: Sincronizar términos de venta
      await _updateStep('sync_terms_of_sale'.tr(), 8);
      await SyncHelper.syncTermsOfSale(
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

      // Paso 9: Sincronizar sellers
      await _updateStep('sync_sellers'.tr(), 9);
      await SyncHelper.syncSellers(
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

      // Paso 10: Verificar integridad
      await _updateStep('sync_verifying'.tr(), 10);
      await SyncHelper.verifyDataIntegrity();

      // Paso 11: Actualizar estadísticas
      await _updateStep('sync_updating_stats'.tr(), 11);
      await SyncHelper.updateGlobalStatistics();

      // Finalizar sincronización principal
      await _updateStep('sync_completed'.tr(), 12);

      // Iniciar sincronización de imágenes en segundo plano (no bloquea)
      _startBackgroundImageSync();

      // Navegar según el modo de uso
      if (mounted) {
        await Future.delayed(const Duration(seconds: 1));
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

      // Mostrar mensaje de error pero continuar al home
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'sync_error'.tr()}: $e'),
            backgroundColor: Colors.orange,
            duration: const Duration(seconds: 3),
          ),
        );

        // Navegar según el modo de uso incluso si hay error
        await Future.delayed(const Duration(seconds: 2));
        if (widget.returnToHome) {
          // Desde login: reemplazar la pantalla con HomeScreen
          Navigator.of(context).pushReplacementNamed(HomeScreen.routeName);
        } else {
          // Desde Home: simplemente volver atrás
          Navigator.of(context).pop();
        }
      }
    } finally {
      // Detener animaciones
      _rotationController.stop();
      _pulseController.stop();

      if (mounted) {
        setState(() {
          _isSyncing = false;
        });
      }
    }
  }

  Future<void> _updateStep(String step, int stepNumber) async {
    if (mounted) {
      setState(() {
        _currentStep = step;
        _currentStepNumber = stepNumber;
        _progress = stepNumber / _totalSteps;
      });

      await _progressController.forward();
      await Future.delayed(const Duration(milliseconds: 500));
    }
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: AppTheme.primaryGradient,
        ),
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Icono de sincronización animado
                  AnimatedBuilder(
                    animation: _rotationAnimation,
                    builder: (context, child) {
                      return Transform.rotate(
                        angle: _rotationAnimation.value * 2 * 3.14159,
                        child: Container(
                          width: 120,
                          height: 120,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(60),
                            boxShadow: [
                              BoxShadow(
                                color: AppTheme.primaryColor.withOpacity(0.3),
                                blurRadius: 20,
                                spreadRadius: 5,
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.sync,
                            size: 60,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                      );
                    },
                  ),

                  const SizedBox(height: 32),

                  // Título
                  Text(
                    'sync_preparing'.tr(),
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                    textAlign: TextAlign.center,
                  ),

                  const SizedBox(height: 16),

                  // Descripción
                  Text(
                    'sync_auto_description'.tr(),
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: Colors.white.withOpacity(0.9),
                        ),
                    textAlign: TextAlign.center,
                  ),

                  const SizedBox(height: 32),

                  // Barra de progreso
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.1),
                          blurRadius: 10,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        // Paso actual
                        Text(
                          _currentStep,
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    color: AppTheme.primaryColor,
                                    fontWeight: FontWeight.w600,
                                  ),
                          textAlign: TextAlign.center,
                        ),

                        const SizedBox(height: 16),

                        // Barra de progreso
                        LinearProgressIndicator(
                          value: _progress,
                          backgroundColor: Colors.grey[300],
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            AppTheme.primaryColor,
                          ),
                          minHeight: 8,
                        ),

                        const SizedBox(height: 12),

                        // Porcentaje
                        Text(
                          '${(_progress * 100).toInt()}%',
                          style:
                              Theme.of(context).textTheme.titleSmall?.copyWith(
                                    color: AppTheme.primaryColor,
                                    fontWeight: FontWeight.bold,
                                  ),
                        ),

                        const SizedBox(height: 8),

                        // Progreso numérico
                        Text(
                          '$_currentStepNumber / $_totalSteps',
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: Colors.grey[600],
                                  ),
                        ),

                        // Detalles del objeto actual
                        if (_currentObject.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppTheme.primaryColor.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  _currentObject,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(
                                        color: AppTheme.primaryColor,
                                        fontWeight: FontWeight.w500,
                                      ),
                                  textAlign: TextAlign.center,
                                ),
                                if (_syncDetails.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    _syncDetails,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                          color: Colors.grey[600],
                                        ),
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                                if (_totalObjects > 0) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    '$_currentObjectIndex / $_totalObjects',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                          color: AppTheme.primaryColor,
                                          fontWeight: FontWeight.w500,
                                        ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(height: 32),

                  // Mensaje de espera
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
                            color: Colors.white.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(25),
                            border: Border.all(
                              color: Colors.white.withOpacity(0.3),
                              width: 1,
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
      ),
    );
  }
}
