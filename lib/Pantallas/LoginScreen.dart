import 'package:flutter/material.dart';
import 'package:email_validator/email_validator.dart';
import 'package:easy_localization/easy_localization.dart';
import '../generated/assets.dart';
import '../theme/app_theme.dart';
import '../common_widgets/language_selector.dart';
import '../network/apis.dart';
import '../db/shared_pref.dart';
import '../application/globalVariables.dart';
import '../database/UserDatabase.dart';
import '../database/DatabaseHelper.dart';
import '../database/LoginDataConverter.dart';
import '../database/UsersDatabaseHelper.dart';
import '../database/UsersDataConverter.dart';
import '../database/SyncHelper.dart';
import 'AutoSyncScreen.dart';

class LoginScreen extends StatefulWidget {
  static const String routeName = '/login';

  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isPasswordVisible = false;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
    });

    try {
      // Llamar al API de login
      final loginData = await Apis().login(
        username: _emailController.text.trim(),
        password: _passwordController.text,
      );

      if (mounted) {
        setState(() {
          _isLoading = false;
        });

        if (loginData != null &&
            loginData.user?.token != null &&
            loginData.user!.token!.isNotEmpty) {
          // Asignar valores a variables globales
          final globals = GlobalVariables();
          globals.profile = loginData.user;
          globals.Acceso = loginData.appAccess;
          globals.Companies = loginData.companies;

          // Asignar companyId si hay empresas disponibles
          if (loginData.companies != null && loginData.companies!.isNotEmpty) {
            globals.companyId = loginData.companies!.first.companyId ?? 0;
          }

          // Verificar acceso al módulo salesman
          if (loginData.appAccess?.salesman?.access != true) {
            // Mostrar mensaje de error de acceso
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('access_denied_salesman'.tr()),
                  backgroundColor: Colors.red,
                  duration: const Duration(seconds: 3),
                ),
              );
            }
            return; // Salir sin continuar el login
          }

          // Inicializar variables de estadísticas
          globals.salesCount = 0;
          globals.productsCount = 0;
          globals.customersCount = 0;
          globals.ordersCount = 0;
          globals.invoicesCount = 0;
          globals.paymentsCount = 0;
          globals.quotesCount = 0;
          globals.returnsCount = 0;
          globals.totalSales = 0.0;

          // Crear base de datos del usuario
          try {
            globals.userDatabase =
                await UserDatabase.createUserDatabase(loginData.user!.id!);
            print('Base de datos creada para usuario: ${loginData.user!.id}');

            // Guardar datos de login en la base de datos
            final loginDataMap = LoginDataConverter.toDatabaseMap(loginData);
            await DatabaseHelper.saveLoginData(loginDataMap);
            print('Datos de login guardados en la base de datos');
          } catch (e) {
            print('Error creando base de datos: $e');
          }

          // Guardar usuario en la base de datos de usuarios logueados
          try {
            // Convertir datos para la base de datos de usuarios
            final loggedUserMap = UsersDataConverter.toLoggedUserMap(loginData);
            await UsersDatabaseHelper.saveLoggedUser(loggedUserMap);
            print('Usuario guardado en base de datos de usuarios logueados');

            // Registrar login en el historial
            await UsersDatabaseHelper.logLogin(
              loginData.user!.id!,
              loginIp: UsersDataConverter.getLoginIp(),
              deviceInfo: UsersDataConverter.getDeviceInfo(),
              success: true,
            );
            print('Login registrado en historial');

            // Crear sesión activa
            final sessionToken = UsersDataConverter.generateSessionToken();
            await UsersDatabaseHelper.createActiveSession(
              loginData.user!.id!,
              sessionToken,
              deviceInfo: UsersDataConverter.getDeviceInfo(),
            );
            print('Sesión activa creada');

            // Guardar configuraciones de usuario
            final userSettingsMap =
                UsersDataConverter.toUserSettingsMap(loginData);
            await UsersDatabaseHelper.saveUserSettings(
              loginData.user!.id!,
              userSettingsMap,
            );
            print('Configuraciones de usuario guardadas');
          } catch (e) {
            print('Error guardando usuario en base de datos de usuarios: $e');
          }

          // Guardar datos del usuario
          await loginData.save();

          // Guardar credenciales para futuros logins
          fullvendorsalesmanSharedPref.instance.email =
              _emailController.text.trim();
          fullvendorsalesmanSharedPref.instance.token = loginData.user!.token!;
          fullvendorsalesmanSharedPref.instance.password =
              _passwordController.text;
          fullvendorsalesmanSharedPref.instance.isLoggedIn = true;
          fullvendorsalesmanSharedPref.instance.isOfflineLogin = false;

          // Mostrar mensaje de éxito
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('login_successful'.tr()),
                backgroundColor: Colors.green,
                duration: const Duration(seconds: 2),
              ),
            );
          }

          // Navegar a la pantalla de sincronización automática
          if (mounted) {
            print('✅ Login exitoso, navegando a AutoSyncScreen...');
            Navigator.of(context).pushReplacement(
              MaterialPageRoute(
                builder: (context) => const AutoSyncScreen(returnToHome: true),
              ),
            );
          }
        } else {
          // Mostrar error de login
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('invalid_credentials'.tr()),
                backgroundColor: Colors.red,
                duration: const Duration(seconds: 3),
              ),
            );
          }
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });

        // Mostrar error de conexión
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('connection_error'.tr()),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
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
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Logo y título
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.1),
                          blurRadius: 20,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        // Icono de la app
                        Container(
                          width: 120,
                          height: 120,
                          decoration: BoxDecoration(
                            color: const Color.fromARGB(19, 247, 242, 242),
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [
                              BoxShadow(
                                color: AppTheme.primaryColor.withOpacity(0.3),
                                blurRadius: 20,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                          child: Image.asset(
                            Assets.assetsIconLogo1,
                            width: 240,
                            height: 240,
                          ),
                        ),
                        const SizedBox(height: 16),
                        /* Text(
                          'FullVendor',
                          style: Theme.of(context)
                              .textTheme
                              .headlineMedium
                              ?.copyWith(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.secondaryColor,
                              ),
                        ),
                        Text(
                          'SalesMan',
                          style:
                              Theme.of(context).textTheme.titleLarge?.copyWith(
                                    color: AppTheme.primaryColor,
                                    fontWeight: FontWeight.w600,
                                  ),
                        ),*/
                        const SizedBox(height: 8),
                        Text(
                          'welcome_back'.tr(),
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: Colors.grey[600],
                                  ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Selector de idioma
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.05),
                          blurRadius: 10,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.language,
                          color: AppTheme.primaryColor,
                          size: 20,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: LanguageSelector(
                            onLanguageChanged: (locale) {
                              setState(() {});
                            },
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Formulario de login
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.1),
                          blurRadius: 20,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'login'.tr(),
                            style: Theme.of(context)
                                .textTheme
                                .headlineSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.secondaryColor,
                                ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 24),

                          // Campo de email
                          TextFormField(
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            decoration: InputDecoration(
                              labelText: 'email'.tr(),
                              hintText: 'enter_email'.tr(),
                              prefixIcon: const Icon(Icons.email_outlined),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                  color: AppTheme.primaryColor,
                                  width: 2,
                                ),
                              ),
                            ),
                            validator: (value) {
                              if (value == null || value.isEmpty) {
                                return 'please_enter_email'.tr();
                              }
                              if (!EmailValidator.validate(value)) {
                                return 'enter_valid_email'.tr();
                              }
                              return null;
                            },
                          ),

                          const SizedBox(height: 16),

                          // Campo de contraseña
                          TextFormField(
                            controller: _passwordController,
                            obscureText: !_isPasswordVisible,
                            decoration: InputDecoration(
                              labelText: 'password'.tr(),
                              hintText: 'enter_password'.tr(),
                              prefixIcon: const Icon(Icons.lock_outlined),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _isPasswordVisible
                                      ? Icons.visibility_off
                                      : Icons.visibility,
                                ),
                                onPressed: () {
                                  setState(() {
                                    _isPasswordVisible = !_isPasswordVisible;
                                  });
                                },
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                  color: AppTheme.primaryColor,
                                  width: 2,
                                ),
                              ),
                            ),
                            validator: (value) {
                              if (value == null || value.isEmpty) {
                                return 'password_required'.tr();
                              }
                              if (value.length < 6) {
                                return 'password_min_length'.tr();
                              }
                              return null;
                            },
                          ),

                          const SizedBox(height: 8),

                          // Olvidé mi contraseña
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: () {
                                // TODO: Implementar recuperación de contraseña
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('feature_in_development'.tr()),
                                  ),
                                );
                              },
                              child: Text(
                                'forgot_password'.tr(),
                                style: TextStyle(
                                  color: AppTheme.primaryColor,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),

                          const SizedBox(height: 24),

                          // Botón de login
                          ElevatedButton(
                            onPressed: _isLoading ? null : _handleLogin,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.primaryColor,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              elevation: 0,
                            ),
                            child: _isLoading
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                          Colors.white),
                                    ),
                                  )
                                : Text(
                                    'login'.tr(),
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Footer
                  Text(
                    'Home Value © 2025 FullVendor SalesMan',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.8),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Ejecuta la sincronización automática después del login
  Future<void> _executeAutoSync() async {
    try {
      print('🔄 Ejecutando sincronización automática después del login...');

      // Mostrar mensaje de inicio de sincronización
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('sync_preparing'.tr()),
            backgroundColor: Colors.blue,
            duration: const Duration(seconds: 2),
          ),
        );
      }

      // Paso 1: Sincronizar categorías
      print('📂 Sincronizando categorías...');
      await SyncHelper.syncCategories();
      print('✅ Categorías sincronizadas automáticamente');

      // Paso 2: Sincronizar productos
      print('📦 Sincronizando productos...');
      await SyncHelper.syncProducts();
      print('✅ Productos sincronizados automáticamente');

      // Paso 3: Sincronizar clientes
      print('👥 Sincronizando clientes...');
      await SyncHelper.syncCustomers();
      print('✅ Clientes sincronizados automáticamente');

      // Paso 4: Sincronizar ciudades
      print('🏙️ Sincronizando ciudades...');
      await SyncHelper.syncCities();
      print('✅ Ciudades sincronizadas automáticamente');

      // Paso 5: Sincronizar estados
      print('🗺️ Sincronizando estados...');
      await SyncHelper.syncStates();
      print('✅ Estados sincronizados automáticamente');

      // Paso 6: Sincronizar países
      print('🌍 Sincronizando países...');
      await SyncHelper.syncCountries();
      print('✅ Países sincronizados automáticamente');

      // Paso 7: Verificar integridad de datos
      print('🔍 Verificando integridad de datos...');
      await SyncHelper.verifyDataIntegrity();
      print('✅ Integridad verificada automáticamente');

      // Paso 8: Actualizar estadísticas globales
      print('📊 Actualizando estadísticas...');
      await SyncHelper.updateGlobalStatistics();
      print('✅ Estadísticas actualizadas automáticamente');

      // Mostrar mensaje de éxito
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('sync_successful'.tr()),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 2),
          ),
        );
      }

      print('🎉 Sincronización automática completada exitosamente');
    } catch (e) {
      print('❌ Error en sincronización automática: $e');

      // Mostrar mensaje de error (pero no bloquear el login)
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'sync_error'.tr()}: $e'),
            backgroundColor: Colors.orange,
            duration: const Duration(seconds: 3),
          ),
        );
      }

      // Continuar con el login aunque haya error en la sincronización
      print('⚠️ Continuando con el login a pesar del error de sincronización');
    }
  }
}
