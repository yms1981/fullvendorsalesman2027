import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:permission_handler/permission_handler.dart' as permission_handler;
import '../application/permission_manager.dart';
import '../theme/app_theme.dart';
import '../utils/SessionRestore.dart';
import 'HomeScreen.dart';
import 'LoginScreen.dart';

class PermissionsScreen extends StatefulWidget {
  const PermissionsScreen({super.key});

  static const String routeName = '/permissions';

  @override
  State<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends State<PermissionsScreen> {
  Map<permission_handler.Permission, permission_handler.PermissionStatus> _permissionStatuses = {};
  bool _isRequesting = false;
  bool _allGranted = false;

  @override
  void initState() {
    super.initState();
    _checkPermissions();
  }

  Future<void> _checkPermissions() async {
    final statuses = await PermissionManager.checkAllPermissions();
    final allGranted = await PermissionManager.areAllPermissionsGranted();
    if (mounted) {
      setState(() {
        _permissionStatuses = statuses;
        _allGranted = allGranted;
      });
    }
  }

  Future<void> _requestPermissions() async {
    setState(() {
      _isRequesting = true;
    });

    try {
      final statuses = await PermissionManager.requestAllPermissions();
      final allGranted = await PermissionManager.areAllPermissionsGranted();
      if (mounted) {
        setState(() {
          _permissionStatuses = statuses;
          _allGranted = allGranted;
          _isRequesting = false;
        });
      }

      // Si todos los permisos están otorgados, continuar (Home si hay sesión)
      if (_allGranted) {
        await _navigateAfterPermissions();
      } else {
        // Verificar si hay permisos permanentemente denegados
        final permanentlyDenied = _permissionStatuses.values
            .any((status) => status.isPermanentlyDenied);
        
        if (permanentlyDenied && mounted) {
          _showSettingsDialog();
        }
      }
    } catch (e) {
      print('❌ Error solicitando permisos: $e');
      setState(() {
        _isRequesting = false;
      });
    }
  }

  Future<void> _navigateAfterPermissions() async {
    if (!mounted) return;
    // Si ya hay sesión guardada, no pedir login otra vez
    final sessionOk = await SessionRestore.restore();
    if (!mounted) return;
    if (sessionOk || SessionRestore.hasSavedSession) {
      Navigator.of(context).pushReplacementNamed(HomeScreen.routeName);
    } else {
      Navigator.of(context).pushReplacementNamed(LoginScreen.routeName);
    }
  }

  void _showSettingsDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('permissions_required'.tr()),
        content: Text('permissions_permanently_denied'.tr()),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('cancel'.tr()),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.of(context).pop();
              await PermissionManager.openAppSettings();
            },
            child: Text('open_settings'.tr()),
          ),
        ],
      ),
    );
  }

  Widget _buildInternetPermissionItem() {
    return ListTile(
      leading: const Icon(Icons.check_circle, color: Colors.green),
      title: Text('permission_internet'.tr()),
      subtitle: Text('granted_automatically'.tr()),
    );
  }

  Widget _buildPermissionItem(permission_handler.Permission permission, permission_handler.PermissionStatus status) {
    final name = PermissionManager.getPermissionName(permission);
    IconData icon;
    Color color;

    if (status.isGranted || status.isLimited) {
      icon = Icons.check_circle;
      color = Colors.green;
    } else if (status.isPermanentlyDenied) {
      icon = Icons.cancel;
      color = Colors.red;
    } else {
      icon = Icons.pending;
      color = Colors.orange;
    }

    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(name),
      subtitle: Text(_getStatusText(status)),
      trailing: status.isPermanentlyDenied
          ? TextButton(
              onPressed: () => PermissionManager.openAppSettings(),
              child: Text('settings'.tr()),
            )
          : null,
    );
  }

  String _getStatusText(permission_handler.PermissionStatus status) {
    if (status.isGranted) return 'granted'.tr();
    if (status.isPermanentlyDenied) return 'permanently_denied'.tr();
    if (status.isDenied) return 'denied'.tr();
    if (status.isLimited) return 'limited'.tr();
    return 'unknown'.tr();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: AppTheme.primaryGradient,
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 600;
              final maxContentWidth = isWide ? 420.0 : constraints.maxWidth;
              final horizontalPad = isWide ? 48.0 : 24.0;

              return Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(
                    horizontal: horizontalPad,
                    vertical: 24.0,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxContentWidth),
                    child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                // Icono
                Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(60),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.2),
                        blurRadius: 20,
                        spreadRadius: 5,
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.security,
                    size: 60,
                    color: AppTheme.primaryColor,
                  ),
                ),
                const SizedBox(height: 32),
                
                // Título
                Text(
                  'permissions_required'.tr(),
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                
                // Descripción
                Text(
                  'permissions_description'.tr(),
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: Colors.white.withValues(alpha: 0.9),
                      ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 32),
                
                // Lista de permisos
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.1),
                        blurRadius: 10,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: Column(
                    children: _permissionStatuses.entries
                        .map((entry) => _buildPermissionItem(entry.key, entry.value))
                        .toList(),
                  ),
                ),
                const SizedBox(height: 32),
                
                // Botón de solicitar permisos
                if (!_allGranted)
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _isRequesting ? null : _requestPermissions,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppTheme.primaryColor,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _isRequesting
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              'request_permissions'.tr(),
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                    ),
                  ),
                
                // Botón de continuar (si todos están otorgados)
                if (_allGranted)
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _navigateAfterPermissions,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppTheme.primaryColor,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        'continue'.tr(),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                
                const SizedBox(height: 16),
                
                // Botón de saltar (opcional)
                TextButton(
                  onPressed: _navigateAfterPermissions,
                  child: Text(
                    'skip'.tr(),
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.8),
                      fontSize: 14,
                    ),
                  ),
                ),
                ],
              ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

