import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import '../theme/app_theme.dart';
import '../utils/AppBrandAppBar.dart';
import '../database/SyncDatabase.dart';
import '../database/SyncHelper.dart';

class SyncScreen extends StatefulWidget {
  static const String routeName = '/sync';

  const SyncScreen({super.key});

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> with TickerProviderStateMixin {
  late AnimationController _rotationController;
  late AnimationController _pulseController;
  late AnimationController _progressController;

  late Animation<double> _rotationAnimation;
  late Animation<double> _pulseAnimation;
  late Animation<double> _progressAnimation;

  bool _isSyncing = false;
  String _currentStep = '';
  double _progress = 0.0;
  int _totalSteps = 0;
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
      _startSync();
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
    _progressAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _progressController,
      curve: Curves.easeInOut,
    ));
  }

  @override
  void dispose() {
    _rotationController.dispose();
    _pulseController.dispose();
    _progressController.dispose();
    super.dispose();
  }

  Future<void> _startSync() async {
    if (_isSyncing) return;

    setState(() {
      _isSyncing = true;
        _currentStep = 'sync_preparing'.tr();
      _progress = 0.0;
      _currentStepNumber = 0;
      _totalSteps = 13; // Total de pasos de sincronización (incluye imágenes)
      _currentObject = '';
      _currentObjectIndex = 0;
      _totalObjects = 0;
      _syncDetails = '';
    });

    // Iniciar animaciones
    _rotationController.repeat();
    _pulseController.repeat(reverse: true);

    try {
      // Paso 1: Preparar base de datos
      await _updateStep('sync_preparing_db'.tr(), 1);
      await SyncDatabase.prepareDatabase();

      // Paso 2: Sincronizar categorías
      await _updateStep('sync_categories'.tr(), 2);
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

      // Paso 3: Sincronizar productos
      await _updateStep('sync_products'.tr(), 3);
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

      // Paso 4: Sincronizar clientes
      await _updateStep('sync_customers'.tr(), 4);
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

      // Paso 5: Sincronizar ciudades
      await _updateStep('sync_cities'.tr(), 5);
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

      // Paso 6: Sincronizar estados
      await _updateStep('sync_states'.tr(), 6);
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

      // Paso 7: Sincronizar países
      await _updateStep('sync_countries'.tr(), 7);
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

      // Paso 7b: ZIP codes del país de la compañía
      await _updateStep('zip_code'.tr(), 7);
      await SyncHelper.syncPostalCodes(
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

      // Paso 8: Sincronizar grupos de clientes
      await _updateStep('sync_customer_groups'.tr(), 8);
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

      // Paso 9: Sincronizar términos de venta
      await _updateStep('sync_terms_of_sale'.tr(), 9);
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

      // Paso 10: Sincronizar sellers
      await _updateStep('sync_sellers'.tr(), 10);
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

      // Paso 11: Verificar integridad
      await _updateStep('sync_verifying'.tr(), 11);
      await SyncHelper.verifyDataIntegrity();

      // Paso 12: Actualizar estadísticas
      await _updateStep('sync_updating_stats'.tr(), 12);
      await SyncHelper.updateGlobalStatistics();

      // Paso 13: Sincronizar imágenes
      await _updateStep('sync_images'.tr(), 13);
      await SyncHelper.syncImages(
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

      // Paso 13: Finalizar
      await _updateStep('sync_completed'.tr(), 13);

      // Mostrar SweetAlert2 de éxito y navegar a HomeScreen
      if (mounted) {
        await _showSuccessDialog();
      }
    } catch (e) {
      // Mostrar mensaje de error
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'sync_error'.tr()}: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } finally {
      // Detener animaciones
      _rotationController.stop();
      _pulseController.stop();

      if (mounted) {
        setState(() {
          _isSyncing = false;
          _currentStep = 'sync_ready'.tr();
        });
      }
    }
  }

  Future<void> _updateStep(String step, int stepNumber,
      {String? object,
      int? objectIndex,
      int? totalObjects,
      String? details}) async {
    if (mounted) {
      setState(() {
        _currentStep = step;
        _currentStepNumber = stepNumber;
        _progress = stepNumber / _totalSteps;
        if (object != null) _currentObject = object;
        if (objectIndex != null) _currentObjectIndex = objectIndex;
        if (totalObjects != null) _totalObjects = totalObjects;
        if (details != null) _syncDetails = details;
      });

      // Animar progreso
      _progressController.forward(from: 0.0);

      // Pequeña pausa para mostrar el paso
      await Future.delayed(const Duration(milliseconds: 500));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBrandAppBar(
        titleText: 'sync_title'.tr(),
        actions: [
          if (_isSyncing)
            IconButton(
              icon: const Icon(Icons.stop),
              onPressed: () {
                _rotationController.stop();
                _pulseController.stop();
                setState(() {
                  _isSyncing = false;
                  _currentStep = 'sync_cancelled'.tr();
                });
              },
              tooltip: 'sync_cancel'.tr(),
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header con descripción
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: AppTheme.primaryGradient,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'sync_title'.tr(),
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'sync_description'.tr(),
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: Colors.white.withValues(alpha: 0.9),
                        ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // Estado de sincronización
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.grey.withValues(alpha: 0.1),
                    spreadRadius: 1,
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                children: [
                  // Icono de sincronización animado
                  AnimatedBuilder(
                    animation: _rotationAnimation,
                    builder: (context, child) {
                      return Transform.rotate(
                        angle: _rotationAnimation.value * 2 * 3.14159,
                        child: Icon(
                          Icons.sync,
                          size: 64,
                          color: _isSyncing
                              ? AppTheme.primaryColor
                              : Colors.grey[400],
                        ),
                      );
                    },
                  ),

                  const SizedBox(height: 16),

                  // Texto del paso actual
                  Text(
                    _currentStep,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: _isSyncing
                              ? AppTheme.primaryColor
                              : Colors.grey[600],
                        ),
                    textAlign: TextAlign.center,
                  ),

                  // Información del objeto actual
                  if (_currentObject.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                            color: AppTheme.primaryColor.withValues(alpha: 0.3)),
                      ),
                      child: Column(
                        children: [
                          Text(
                            _currentObject,
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.primaryColor,
                                ),
                          ),
                          if (_totalObjects > 0) ...[
                            const SizedBox(height: 4),
                            Text(
                              '${_currentObjectIndex + 1} / $_totalObjects',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: AppTheme.primaryColor,
                                  ),
                            ),
                          ],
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
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 16),

                  // Barra de progreso
                  Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'sync_progress'.tr(),
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                                  color: Colors.grey[600],
                                ),
                          ),
                          Text(
                            '${(_progress * 100).toInt()}%',
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                                  color: AppTheme.primaryColor,
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      AnimatedBuilder(
                        animation: _progressAnimation,
                        builder: (context, child) {
                          return LinearProgressIndicator(
                            value: _progress * _progressAnimation.value,
                            backgroundColor: Colors.grey[300],
                            valueColor: AlwaysStoppedAnimation<Color>(
                              _isSyncing
                                  ? AppTheme.primaryColor
                                  : Colors.grey[400]!,
                            ),
                          );
                        },
                      ),

                      // Barra de progreso del objeto actual
                      if (_totalObjects > 0) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: LinearProgressIndicator(
                                value: _totalObjects > 0
                                    ? (_currentObjectIndex + 1) / _totalObjects
                                    : 0.0,
                                backgroundColor: Colors.grey[200],
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  AppTheme.accentColor,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${_currentObjectIndex + 1}/$_totalObjects',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: AppTheme.accentColor,
                                    fontWeight: FontWeight.bold,
                                  ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 8),
                      Text(
                        '$_currentStepNumber / $_totalSteps',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Colors.grey[500],
                            ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // Botón de sincronización
            AnimatedBuilder(
              animation: _pulseAnimation,
              builder: (context, child) {
                return Transform.scale(
                  scale: _isSyncing ? _pulseAnimation.value : 1.0,
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _isSyncing ? null : _startSync,
                      icon: Icon(_isSyncing ? Icons.sync : Icons.sync_alt),
                      label: Text(_isSyncing
                          ? 'sync_in_progress'.tr()
                          : 'sync_start'.tr()),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _isSyncing
                            ? Colors.grey[400]
                            : AppTheme.primaryColor,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),

            const SizedBox(height: 24),

            // Información de sincronización
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.blue[50],
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.blue[200]!),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.info_outline,
                          color: Colors.blue[700], size: 20),
                      const SizedBox(width: 8),
                      Text(
                        'sync_info_title'.tr(),
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              color: Colors.blue[700],
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'sync_info_description'.tr(),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Colors.blue[600],
                        ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Muestra un diálogo de éxito estilo SweetAlert2
  Future<void> _showSuccessDialog() async {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.green,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.check,
                  color: Colors.white,
                  size: 24,
                ),
              ),
              SizedBox(width: 16),
              Expanded(
                child: Text(
                  'sync_successful'.tr(),
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.green[700],
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'sync_completed_successfully'.tr(),
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.grey[600],
                ),
                textAlign: TextAlign.center,
              ),
              SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).pop(); // Cerrar diálogo
                    Navigator.of(context)
                        .pushReplacementNamed('/home'); // Ir a HomeScreen
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryColor,
                    foregroundColor: Colors.white,
                    padding: EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    'continue'.tr(),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
