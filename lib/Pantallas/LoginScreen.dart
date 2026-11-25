import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:email_validator/email_validator.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:google_fonts/google_fonts.dart';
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
import '../utils/SellerGpsTracker.dart';
import '../utils/SessionRestore.dart';
import '../utils/SessionCleanup.dart';
import '../utils/BrandImageCache.dart';
import '../database/SavedAccountsHelper.dart';
import 'HomeScreen.dart';
import 'AutoSyncScreen.dart';
import '../utils/BackgroundSyncService.dart';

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
  final _emailFocus = FocusNode();
  bool _isPasswordVisible = false;
  bool _isLoading = false;
  bool _showAccountPicker = false;
  List<SavedAccount> _savedAccounts = const [];

  @override
  void initState() {
    super.initState();
    _emailFocus.addListener(() {
      if (_emailFocus.hasFocus && _savedAccounts.isNotEmpty) {
        setState(() => _showAccountPicker = true);
      }
    });
    // Prefill solo si hay sesión activa (auto-login); si no, usar cuentas guardadas.
    final prefs = fullvendorsalesmanSharedPref.instance;
    if (prefs.isLoggedIn) {
      if (prefs.email.isNotEmpty) {
        _emailController.text = prefs.email;
      }
      if (prefs.password.isNotEmpty) {
        _passwordController.text = prefs.password;
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadSavedAccounts();
      _tryAutoEnterIfLoggedIn();
    });
  }

  Future<void> _loadSavedAccounts() async {
    final accounts = await SavedAccountsHelper.listAccounts();
    if (!mounted) return;
    setState(() => _savedAccounts = accounts);
  }

  Future<void> _selectSavedAccount(SavedAccount account) async {
    final pwd = await SavedAccountsHelper.getPassword(account.email) ?? '';
    if (!mounted) return;
    setState(() {
      _emailController.text = account.email;
      _passwordController.text = pwd;
      _showAccountPicker = false;
      _isPasswordVisible = false;
    });
    _emailFocus.unfocus();
  }

  Future<void> _tryAutoEnterIfLoggedIn() async {
    if (!SessionRestore.hasSavedSession) return;
    final ok = await SessionRestore.restore();
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pushReplacementNamed(HomeScreen.routeName);
    }
  }

  @override
  void dispose() {
    _emailFocus.dispose();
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

          // Compañías: raíz o app_access.salesman.companies (login salesman)
          var companies = loginData.companies;
          if (companies == null || companies.isEmpty) {
            companies = loginData.appAccess?.salesman?.companies ??
                loginData.appAccess?.company?.companies;
          }
          globals.Companies = companies;

          // Asignar companyId + URLs de foto usuario / logo compañía
          final prefs = fullvendorsalesmanSharedPref.instance;
          final previousUserId = prefs.userId ?? 0;
          final previousCompanyId = prefs.companyId ?? 0;
          final userImage = (loginData.user?.image ?? '').trim();
          prefs.imagen = userImage;

          String companyLogo = '';
          String companyName = '';
          if (companies != null && companies.isNotEmpty) {
            final company = companies.first;
            globals.companyId = company.companyId ?? 0;
            prefs.companyId = globals.companyId;
            companyName = (company.name ?? '').trim();
            companyLogo = (company.logo ?? '').trim();
            // Si el modelo no trajo logo, buscar en salesman por company_id
            if (companyLogo.isEmpty) {
              final salesmanCos =
                  loginData.appAccess?.salesman?.companies ?? const [];
              for (final c in salesmanCos) {
                final logo = (c.logo ?? '').trim();
                if ((c.companyId ?? 0) == (company.companyId ?? 0) &&
                    logo.isNotEmpty) {
                  companyLogo = logo;
                  break;
                }
                if (companyLogo.isEmpty && logo.isNotEmpty) {
                  companyLogo = logo;
                }
              }
            }
          }
          prefs.companyLogo = companyLogo;

          final newUserId = loginData.user?.id ?? 0;
          final newCompanyId = globals.companyId;
          prefs.userId = newUserId;
          await SessionCleanup.onLoginUserChanged(
            previousUserId: previousUserId,
            newUserId: newUserId,
            previousCompanyId: previousCompanyId,
            newCompanyId: newCompanyId,
          );
          print(
              '🖼️ Guardadas URLs login | user.image=${userImage.isEmpty ? "(vacío)" : userImage} | company.logo=${companyLogo.isEmpty ? "(vacío)" : companyLogo}');
          // Descargar y guardar avatar/logo en BD+disco para offline
          // ignore: unawaited_futures
          BrandImageCache.refreshFromSession(forceNetwork: true);
          // Formatos moneda/fecha de la compañía
          // ignore: unawaited_futures
          Apis.instance.fetchCompanyFormats();

          // Verificar acceso al módulo salesman
          final hasSalesmanAccess =
              loginData.appAccess?.salesman?.access == true;
          print(
              '🔐 Acceso salesman: $hasSalesmanAccess | app_access=${loginData.appAccess}');
          if (!hasSalesmanAccess) {
            // Mostrar mensaje de error de acceso
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('access_denied_salesman'.tr()),
                  backgroundColor: Colors.red,
                  duration: const Duration(seconds: 4),
                ),
              );
            }
            return; // Salir sin continuar el login
          }

          // Inicializar variables de estadísticas (sync las rellena después)
          globals.salesCount = 0;
          globals.productsCount = 0;
          globals.customersCount = 0;
          globals.categoriesCount = 0;
          globals.ordersCount = 0;
          globals.invoicesCount = 0;
          globals.paymentsCount = 0;
          globals.quotesCount = 0;
          globals.returnsCount = 0;
          globals.totalSales = 0.0;
          globals.notifyStatsChanged();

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
          final emailTrim = _emailController.text.trim();
          fullvendorsalesmanSharedPref.instance.email = emailTrim;
          fullvendorsalesmanSharedPref.instance.token = loginData.user!.token!;
          fullvendorsalesmanSharedPref.instance.password =
              _passwordController.text;
          fullvendorsalesmanSharedPref.instance.isLoggedIn = true;
          fullvendorsalesmanSharedPref.instance.isOfflineLogin = false;
          token = loginData.user!.token!; // token global en apis.dart

          // Guardar este login (se conservan todos los usuarios que se han logueado).
          await SavedAccountsHelper.saveAccount(
            email: emailTrim,
            password: _passwordController.text,
            displayName: loginData.user?.name,
            companyName: companyName,
            userId: newUserId,
          );
          await _loadSavedAccounts();

          await SellerGpsTracker.instance.resetLoginFlag();
          // Resolver seller_id real (tabla sellers) en background.
          // ignore: unawaited_futures
          Apis.instance.resolveLoggedInSellerId(tryApiRefresh: true);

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

          // Siempre sync TOTAL tras login.
          if (mounted) {
            fullvendorsalesmanSharedPref.instance.forceTotalSync = true;
            print('✅ Login exitoso → AutoSyncScreen (sync TOTAL forzado)');
            Apis.instance.markTokenVerified();
            Navigator.of(context).pushReplacement(
              MaterialPageRoute(
                builder: (_) => const AutoSyncScreen(returnToHome: true),
              ),
            );
          }
        } else {
          print(
              '⚠️ Login fallido: loginData=${loginData != null} token=${loginData?.user?.token}');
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
    } catch (e, stack) {
      print('❌ Error en _handleLogin: $e');
      print(stack);
      if (mounted) {
        setState(() {
          _isLoading = false;
        });

        final host = Uri.parse(baseUrl).host;
        final msg = _loginNetworkErrorMessage(e, host);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 8),
          ),
        );
      }
    }
  }

  String _loginNetworkErrorMessage(Object e, String host) {
    final err = e.toString();
    if (e is DioException) {
      switch (e.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
          return '${'connection_error'.tr()}: tiempo agotado al conectar con $host';
        case DioExceptionType.badCertificate:
          return '${'connection_error'.tr()}: certificado SSL no confiable en $host. Revisa la cadena del servidor (Let’s Encrypt fullchain).';
        case DioExceptionType.connectionError:
        case DioExceptionType.unknown:
          if (err.contains('Failed host lookup') ||
              err.contains('nodename nor servname') ||
              err.contains('Name or service not known')) {
            return '${'connection_error'.tr()}: el iPad no resuelve el DNS de $host. Prueba abrir https://$host en Safari del mismo iPad (Wi‑Fi/DNS).';
          }
          if (err.toLowerCase().contains('certificate') ||
              err.toLowerCase().contains('handshake') ||
              err.toLowerCase().contains('ssl') ||
              err.toLowerCase().contains('tls')) {
            return '${'connection_error'.tr()}: fallo TLS/SSL con $host';
          }
          break;
        default:
          break;
      }
    }
    if (err.contains('Failed host lookup') ||
        err.contains('nodename nor servname')) {
      return '${'connection_error'.tr()}: el iPad no resuelve el DNS de $host. Prueba Safari → https://$host';
    }
    return '${'connection_error'.tr()}: $e\nServidor: $baseUrl';
  }

  static const _warehouseBg = 'assets/images/login_hero_warehouse.jpg';
  static const _fallbackBg = 'assets/images/login_warehouse_bg.jpg';
  static const _brandRed = Color(0xFFC62828);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final h = constraints.maxHeight;
          final isWide = w >= 700;

          if (isWide) {
            // Misma composición del mock: panel rojo diagonal + card flotante
            final leftW = w * 0.46;
            return Stack(
              children: [
                // Fondo derecho gris claro
                const Positioned.fill(
                  child: ColoredBox(color: Color(0xFFF5F5F5)),
                ),
                // Panel izquierdo con corte diagonal
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: leftW + 48,
                  child: ClipPath(
                    clipper: _LoginDiagonalClipper(),
                    child: _buildBrandPanel(compact: false),
                  ),
                ),
                // Card flotante a la derecha
                Positioned.fill(
                  child: SafeArea(
                    child: Align(
                      alignment: const Alignment(0.55, 0),
                      child: SingleChildScrollView(
                        padding: EdgeInsets.symmetric(
                          horizontal: w * 0.04,
                          vertical: 24,
                        ),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 420),
                          child: _buildLoginCard(),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          }

          // Celular: hero con diagonal + card encima
          return Stack(
            children: [
              const Positioned.fill(
                child: ColoredBox(color: Color(0xFFF5F5F5)),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: h * 0.42,
                child: ClipPath(
                  clipper: _LoginMobileDiagonalClipper(),
                  child: _buildBrandPanel(compact: true),
                ),
              ),
              SafeArea(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
                  child: Column(
                    children: [
                      SizedBox(height: h * 0.22),
                      _buildLoginCard(),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildBrandPanel({required bool compact}) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          _warehouseBg,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Image.asset(
            _fallbackBg,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) =>
                const ColoredBox(color: _brandRed),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                _brandRed.withValues(alpha: 0.92),
                const Color(0xFF8B0000).withValues(alpha: 0.88),
                Colors.black.withValues(alpha: 0.65),
              ],
            ),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              compact ? 22 : 36,
              compact ? 18 : 36,
              compact ? 28 : 56,
              compact ? 28 : 40,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.shopping_cart,
                        color: Colors.white, size: 26),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'FullVendor',
                          style: GoogleFonts.inter(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: compact ? 22 : 28,
                            height: 1.05,
                          ),
                        ),
                        Text(
                          'SALES',
                          style: GoogleFonts.inter(
                            color: Colors.white.withValues(alpha: 0.95),
                            fontWeight: FontWeight.w600,
                            fontSize: 11,
                            letterSpacing: 2.2,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                SizedBox(height: compact ? 14 : 28),
                Container(
                  width: 36,
                  height: 3,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE31E24),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'login_tagline'.tr(),
                  style: GoogleFonts.inter(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: compact ? 15 : 22,
                    height: 1.35,
                  ),
                ),
                if (!compact) ...[
                  const Spacer(),
                  _brandFeature(
                      Icons.inventory_2_outlined, 'manage_products'.tr()),
                  const SizedBox(height: 16),
                  _brandFeature(
                      Icons.groups_outlined, 'serve_your_customers'.tr()),
                  const SizedBox(height: 16),
                  _brandFeature(
                      Icons.bar_chart_rounded, 'increase_your_sales'.tr()),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _brandFeature(IconData icon, String label) {
    return Row(
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: const Color(0xFFE31E24),
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Icon(icon, color: Colors.white, size: 22),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            label,
            style: GoogleFonts.inter(
              color: Colors.white,
              fontWeight: FontWeight.w600,
              fontSize: 15,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLoginCard() {
    return Material(
      color: Colors.white,
      elevation: 10,
      shadowColor: Colors.black.withValues(alpha: 0.18),
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(26, 28, 26, 22),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Column(
                  children: [
                    Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.black,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.18),
                            blurRadius: 14,
                            offset: const Offset(0, 5),
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      alignment: Alignment.center,
                      // logo1.png es 202x237: contain evita aplastarlo
                      padding: const EdgeInsets.all(10),
                      child: Image.asset(
                        Assets.assetsIconLogo1,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.high,
                        errorBuilder: (_, __, ___) => Text(
                          'F',
                          style: GoogleFonts.inter(
                            color: const Color(0xFFE31E24),
                            fontWeight: FontWeight.w900,
                            fontSize: 34,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'FULLVENDOR',
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                        color: const Color(0xFF111827),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '—  S A L E S  —',
                      style: GoogleFonts.inter(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.8,
                        color: const Color(0xFF6B7280),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'welcome_back'.tr(),
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontWeight: FontWeight.w800,
                  fontSize: 24,
                  color: const Color(0xFF111827),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'sign_in_continue'.tr(),
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: const Color(0xFF6B7280),
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 18),
              LanguageSelector(
                onLanguageChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _emailController,
                focusNode: _emailFocus,
                keyboardType: TextInputType.emailAddress,
                style: GoogleFonts.inter(fontSize: 15),
                onTap: () {
                  if (_savedAccounts.isNotEmpty) {
                    setState(() => _showAccountPicker = true);
                  }
                },
                onChanged: (_) {
                  if (_showAccountPicker) {
                    setState(() {});
                  }
                },
                decoration: _fieldDecoration(
                  hint: 'email_address'.tr(),
                  icon: Icons.mail_outline,
                  suffix: _savedAccounts.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'saved_accounts'.tr(),
                          icon: Icon(
                            _showAccountPicker
                                ? Icons.keyboard_arrow_up
                                : Icons.keyboard_arrow_down,
                            color: Colors.grey[600],
                          ),
                          onPressed: () {
                            setState(() =>
                                _showAccountPicker = !_showAccountPicker);
                          },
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
              if (_showAccountPicker && _filteredSavedAccounts.isNotEmpty) ...[
                const SizedBox(height: 8),
                _buildSavedAccountsList(),
              ],
              const SizedBox(height: 12),
              TextFormField(
                controller: _passwordController,
                obscureText: !_isPasswordVisible,
                style: GoogleFonts.inter(fontSize: 15),
                decoration: _fieldDecoration(
                  hint: 'password'.tr(),
                  icon: Icons.lock_outline,
                  suffix: IconButton(
                    icon: Icon(
                      _isPasswordVisible
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      color: Colors.grey[600],
                    ),
                    onPressed: () {
                      setState(
                          () => _isPasswordVisible = !_isPasswordVisible);
                    },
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
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                          content: Text('feature_in_development'.tr())),
                    );
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: _brandRed,
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    'forgot_password'.tr(),
                    style: GoogleFonts.inter(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 52,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _handleLogin,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _brandRed,
                    foregroundColor: Colors.white,
                    elevation: 6,
                    shadowColor: _brandRed.withValues(alpha: 0.45),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            valueColor:
                                AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              'log_in'.tr(),
                              style: GoogleFonts.inter(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Icon(Icons.arrow_forward_rounded, size: 20),
                          ],
                        ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Home Value © 2025 FullVendor SalesMan',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  color: const Color(0xFF9CA3AF),
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<SavedAccount> get _filteredSavedAccounts {
    final q = _emailController.text.trim().toLowerCase();
    if (q.isEmpty) return _savedAccounts;
    return _savedAccounts
        .where((a) =>
            a.email.contains(q) ||
            a.displayName.toLowerCase().contains(q) ||
            a.companyName.toLowerCase().contains(q))
        .toList();
  }

  Widget _buildSavedAccountsList() {
    final accounts = _filteredSavedAccounts;
    return Material(
      color: const Color(0xFFF9FAFB),
      borderRadius: BorderRadius.circular(10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 180),
        child: ListView.separated(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 4),
          itemCount: accounts.length,
          separatorBuilder: (_, __) =>
              const Divider(height: 1, color: Color(0xFFE5E7EB)),
          itemBuilder: (context, index) {
            final account = accounts[index];
            return ListTile(
              dense: true,
              leading: CircleAvatar(
                radius: 16,
                backgroundColor: _brandRed.withValues(alpha: 0.12),
                child: Text(
                  account.email.isNotEmpty
                      ? account.email[0].toUpperCase()
                      : '?',
                  style: GoogleFonts.inter(
                    color: _brandRed,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
              title: Text(
                account.email,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF111827),
                ),
              ),
              subtitle: Text(
                account.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 11,
                  color: const Color(0xFF6B7280),
                ),
              ),
              trailing: IconButton(
                icon: const Icon(Icons.close, size: 18),
                tooltip: 'remove'.tr(),
                onPressed: () async {
                  await SavedAccountsHelper.deleteAccount(account.email);
                  await _loadSavedAccounts();
                  if (_savedAccounts.isEmpty && mounted) {
                    setState(() => _showAccountPicker = false);
                  }
                },
              ),
              onTap: () => _selectSavedAccount(account),
            );
          },
        ),
      ),
    );
  }

  InputDecoration _fieldDecoration({
    required String hint,
    required IconData icon,
    Widget? suffix,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: GoogleFonts.inter(color: const Color(0xFF9CA3AF), fontSize: 14),
      prefixIcon: Icon(icon, color: const Color(0xFF6B7280), size: 22),
      suffixIcon: suffix,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _brandRed, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Colors.redAccent),
      ),
    );
  }

  /// Sync post-login en segundo plano (parcial/total vía MobileSync).
  Future<void> _executeAutoSync() async {
    try {
      print('🔄 Sync background post-login...');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('sync_in_background'.tr()),
            backgroundColor: Colors.blue,
            duration: const Duration(seconds: 2),
          ),
        );
      }
      await BackgroundSyncService.instance.start(
        includeReferenceData: true,
        refreshToken: false,
        syncImagesAfter: true,
      );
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

/// Corte diagonal del panel rojo (tablet), como el mock.
class _LoginDiagonalClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final path = Path();
    path.lineTo(0, 0);
    path.lineTo(size.width * 0.88, 0);
    path.lineTo(size.width * 0.72, size.height);
    path.lineTo(0, size.height);
    path.close();
    return path;
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

/// Corte diagonal inferior en móvil.
class _LoginMobileDiagonalClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final path = Path();
    path.lineTo(0, 0);
    path.lineTo(size.width, 0);
    path.lineTo(size.width, size.height * 0.78);
    path.lineTo(0, size.height);
    path.close();
    return path;
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}
