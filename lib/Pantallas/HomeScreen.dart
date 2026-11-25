import 'dart:async';
import 'dart:convert';
import 'dart:ui';
import 'dart:typed_data';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/app_theme.dart';
import '../application/globalVariables.dart';
import '../database/SyncHelper.dart';
import '../database/ImageDatabaseHelper.dart';
import '../database/SyncDatabase.dart';
import '../network/apis.dart';
import '../db/shared_pref.dart';
import '../db/offline_saved_db.dart';
import '../utils/ConnectivityHelper.dart';
import '../utils/ImageSyncNotifier.dart';
import '../utils/BackgroundSyncService.dart';
import '../utils/GlobalChatFab.dart';
import '../utils/AppBrandAppBar.dart';
import '../utils/BrandImageCache.dart';
import '../utils/NumberFormatters.dart';
import '../utils/PwaInstallBanner.dart';
import '../utils/web_online_mode.dart';
import '../Models/Products.dart';
import '../Models/Customers.dart';
import '../Models/CustomerGroup_Model.dart';
import '../Models/Country_Model.dart';
import '../Models/LoginDataModel.dart';
import '../Models/Company.dart';
import '../Models/User.dart';
import '../database/CartHelper.dart';
import '../utils/PhoneFormatter.dart';
import 'LoginScreen.dart';
import 'AutoSyncScreen.dart';
import 'CustomersTab.dart';
import 'CartFormScreen.dart';
import 'SalesTab.dart';
import 'SelectCustomerForOrderScreen.dart';
import 'PendingOrdersScreen.dart';
import 'chat/CompanyChatInboxScreen.dart';
import '../utils/CompanyChatPoller.dart';
import '../utils/SellerGpsTracker.dart';
import '../utils/SessionCleanup.dart';
import 'BarcodeScannerScreen.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:sqflite/sqflite.dart';

class HomeScreen extends StatefulWidget {
  static const String routeName = '/home';

  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  int _selectedIndex = 0;
  late AnimationController _syncIconController;
  late Animation<double> _syncIconAnimation;
  bool _isImageSyncing = false;
  int _cartCount = 0;
  int _pendingOrdersCount = 0;
  int _homeChatUnread = 0;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  bool _flushingPendingOrders = false;
  final GlobalKey<SalesTabState> _salesTabKey = GlobalKey<SalesTabState>();

  final int _tabCount = 5;

  /// Carga el conteo del carrito para mostrar en AppBar (tab Productos) y en bottom nav
  Future<void> _loadCartCountForAppBar() async {
    final count = await CartHelper.getCartCount();
    if (mounted) {
      setState(() {
        _cartCount = count;
      });
    }
  }

  void _onCartCountChanged() {
    if (mounted) {
      setState(() {
        _cartCount = CartHelper.cartCountNotifier.value;
      });
    }
  }

  /// Envía órdenes offline pendientes. [showFeedback] muestra SnackBar.
  Future<int> _flushOfflineOrders({bool showFeedback = false}) async {
    if (_flushingPendingOrders) return 0;
    _flushingPendingOrders = true;
    try {
      final pending = await OfflineSavedDB.instance.pendingOrderCount();
      if (pending <= 0) return 0;

      final online = await ConnectivityHelper.hasInternetConnection();
      if (!online) return 0;

      final count = await OfflineSavedDB.instance.flushPendingOrders(
        (order) => Apis.instance.createOrder(order),
      );
      if (count > 0) {
        CartHelper.orderCreatedNotifier.value++;
        if (showFeedback && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('orders_sent_count'.tr(args: ['$count'])),
              backgroundColor: Colors.green,
              duration: const Duration(seconds: 2),
            ),
          );
        }
      }
      await _loadPendingOrdersCountForAppBar();
      return count;
    } catch (_) {
      return 0;
    } finally {
      _flushingPendingOrders = false;
    }
  }

  void _listenConnectivityForPendingOrders() {
    _connectivitySub?.cancel();
    _connectivitySub =
        ConnectivityHelper.onConnectivityChanged.listen((results) async {
      final hasLink =
          results.any((r) => r != ConnectivityResult.none);
      if (!hasLink) return;
      // Al recuperar red: enviar pendientes automáticamente
      await _flushOfflineOrders(showFeedback: true);
    });
  }

  Future<void> _loadPendingOrdersCountForAppBar() async {
    try {
      final count = await OfflineSavedDB.instance.pendingOrderCount();
      if (mounted) setState(() => _pendingOrdersCount = count);
    } catch (_) {}
  }

  void _onHomeChatUnreadChanged() {
    if (!mounted) return;
    setState(() => _homeChatUnread = CompanyChatPoller.instance.unreadCount);
  }

  Future<void> _openPendingOrdersFromAppBar() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const PendingOrdersScreen()),
    );
    if (mounted) await _loadPendingOrdersCountForAppBar();
  }

  Future<void> _openCompanyChatFromAppBar() async {
    CompanyChatPoller.instance.markLocallySeen();
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const CompanyChatInboxScreen()),
    );
    await CompanyChatPoller.instance.checkNow(silent: true);
  }

  /// Abre siempre la pantalla del carrito (nunca Sales/Orders).
  Future<void> _openCartScreen() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => const CartFormScreen()),
    );
    if (mounted) await _loadCartCountForAppBar();
  }

  /// Sync: 1) enviar órdenes offline pendientes 2) luego MobileSync.
  /// Los ítems del carrito NO bloquean el sync.
  Future<void> _openSyncFromAppBar() async {
    await _runSyncFlow(includeReferenceData: false);
  }

  Future<void> _runSyncFlow({required bool includeReferenceData}) async {
    if (!mounted) return;

    if (BackgroundSyncService.instance.isSyncing) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(BackgroundSyncService.instance.modeLabel),
          backgroundColor: AppTheme.primaryColor,
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }

    final pending = await OfflineSavedDB.instance.pendingOrderCount();
    if (pending > 0) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('sending_pending_orders_before_sync'.tr()),
          backgroundColor: AppTheme.primaryColor,
          duration: const Duration(seconds: 2),
        ),
      );
      final sent = await _flushOfflineOrders(showFeedback: true);
      final stillPending = await OfflineSavedDB.instance.pendingOrderCount();
      if (stillPending > 0) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              sent == 0
                  ? 'no_internet_connection'.tr()
                  : 'pending_orders_must_send_before_sync'.tr(),
            ),
            backgroundColor: Colors.orange,
            duration: const Duration(seconds: 4),
          ),
        );
        // No continuar sync si aún hay órdenes por enviar
        return;
      }
    }

    if (!mounted) return;

    // Sync total → pantalla completa (móvil y Chrome). Parcial → overlay.
    final needsTotal = await SyncHelper.willNeedTotalSync(softTimeouts: true);
    if (!mounted) return;
    if (needsTotal) {
      print('🧭 Sync TOTAL desde Home → AutoSyncScreen');
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => const AutoSyncScreen(returnToHome: false),
        ),
      );
      if (!mounted) return;
      SyncHelper.updateGlobalStatistics(light: true).catchError((e) {
        print('⚠️ Stats post-AutoSync: $e');
      });
      return;
    }

    await BackgroundSyncService.instance.start(
      includeReferenceData: includeReferenceData,
      refreshToken: true,
      syncImagesAfter: !kIsWeb,
      assumePartial: true,
    );
  }

  /// Solo aviso informativo. Nunca Absorbe taps ni bloquea navegación.
  Widget _buildImageSyncBanner() {
    final status = ImageSyncNotifier().status.trim();
    final label =
        status.isNotEmpty ? status : 'sync_images'.tr();
    return Material(
      color: const Color(0xFFFFF7ED),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: Color(0xFFEA580C),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF9A3412),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'sync_images_can_continue'.tr(),
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFFC2410C),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSyncBlockingOverlay() {
    final svc = BackgroundSyncService.instance;
    final status = svc.status.isNotEmpty ? svc.status : 'sync_in_progress'.tr();
    final mode = svc.syncMode;
    final modeText = mode == 'partial'
        ? 'sync_mode_partial'.tr()
        : mode == 'total'
            ? 'sync_mode_total'.tr()
            : null;

    return Positioned.fill(
      child: AbsorbPointer(
        absorbing: true,
        child: Material(
          color: Colors.transparent,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Fondo oscuro + blur (bloquea taps en AppBar, body y bottom nav)
              BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                child: Container(
                  color: const Color(0xCC1F0A0A),
                ),
              ),
              SafeArea(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 340),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(22),
                          boxShadow: [
                            BoxShadow(
                              color: AppTheme.primaryColor.withValues(alpha: 0.35),
                              blurRadius: 28,
                              offset: const Offset(0, 12),
                            ),
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.18),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(28, 32, 28, 28),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 88,
                                height: 88,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      AppTheme.primaryColor,
                                      AppTheme.primaryColor.withValues(alpha: 0.75),
                                    ],
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppTheme.primaryColor
                                          .withValues(alpha: 0.4),
                                      blurRadius: 16,
                                      offset: const Offset(0, 6),
                                    ),
                                  ],
                                ),
                                child: Center(
                                  child: RotationTransition(
                                    turns: _syncIconAnimation,
                                    child: const Icon(
                                      Icons.sync_rounded,
                                      size: 42,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 22),
                              Text(
                                'sync_in_progress'.tr(),
                                textAlign: TextAlign.center,
                                style: GoogleFonts.inter(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF111827),
                                  letterSpacing: -0.3,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                status,
                                textAlign: TextAlign.center,
                                style: GoogleFonts.inter(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  color: const Color(0xFF4B5563),
                                  height: 1.35,
                                ),
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (modeText != null) ...[
                                const SizedBox(height: 14),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.primaryColor
                                        .withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    mode == 'partial'
                                        ? 'sync_mode_badge_partial'.tr()
                                        : 'sync_mode_badge_total'.tr(),
                                    style: GoogleFonts.inter(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.primaryColor,
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 20),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: const LinearProgressIndicator(
                                  minHeight: 4,
                                  backgroundColor: Color(0xFFE5E7EB),
                                  color: AppTheme.primaryColor,
                                ),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'sync_blocking_hint'.tr(),
                                textAlign: TextAlign.center,
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: const Color(0xFF9CA3AF),
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showLogoutDialogFromAppBar() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('logout'.tr()),
        content: Text('logout_confirmation'.tr()),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('cancel'.tr()),
          ),
          ElevatedButton(
            onPressed: () async {
              SellerGpsTracker.instance.stop();
              CompanyChatPoller.instance.stop();
              await SessionCleanup.onLogout();
              await fullvendorsalesmanSharedPref.instance.clearSession();
              if (!context.mounted) return;
              Navigator.of(context).pop();
              Navigator.of(context).pushNamedAndRemoveUntil(
                LoginScreen.routeName,
                (route) => false,
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryColor,
            ),
            child: Text('logout'.tr()),
          ),
        ],
      ),
    );
  }

  Widget _homeAppBarBadgeIcon({
    required IconData icon,
    required VoidCallback onPressed,
    required String tooltip,
    int badge = 0,
  }) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        IconButton(
          icon: Icon(icon),
          color: Colors.white,
          onPressed: onPressed,
          tooltip: tooltip,
        ),
        if (badge > 0)
          Positioned(
            right: 6,
            top: 6,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.primaryColor, width: 1),
              ),
              constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
              child: Text(
                badge > 99 ? '99+' : '$badge',
                style: const TextStyle(
                  color: AppTheme.primaryColor,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  height: 1.1,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
      ],
    );
  }

  List<Widget> _buildHomeAppBarActions() {
    return [
      if (_cartCount > 0)
        _homeAppBarBadgeIcon(
          icon: Icons.shopping_cart_outlined,
          tooltip: 'cart'.tr(),
          badge: _cartCount,
          onPressed: _openCartScreen,
        ),
      if (_pendingOrdersCount > 0)
        _homeAppBarBadgeIcon(
          icon: Icons.send_rounded,
          tooltip: 'pending_orders'.tr(),
          badge: _pendingOrdersCount,
          onPressed: _openPendingOrdersFromAppBar,
        ),
      TextButton(
        onPressed: _openSyncFromAppBar,
        style: TextButton.styleFrom(
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          minimumSize: const Size(0, 40),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: AnimatedBuilder(
          animation: Listenable.merge([
            _syncIconController,
            BackgroundSyncService.instance,
          ]),
          builder: (context, _) {
            // Solo el sync de datos bloquea / muestra "Syncing...".
            // Las imágenes van en background y NO dejan el botón trabado.
            final syncing = BackgroundSyncService.instance.isSyncing;
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (syncing)
                  RotationTransition(
                    turns: _syncIconAnimation,
                    child: const Icon(Icons.sync, size: 16, color: Colors.white),
                  ),
                if (syncing) const SizedBox(width: 4),
                Text(
                  syncing ? 'syncing'.tr() : 'sync'.tr(),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: Colors.white,
                  ),
                ),
              ],
            );
          },
        ),
      ),
      _homeAppBarBadgeIcon(
        icon: Icons.chat_bubble_outline,
        tooltip: 'company_chat'.tr(),
        badge: _homeChatUnread,
        onPressed: _openCompanyChatFromAppBar,
      ),
      IconButton(
        icon: const Icon(Icons.logout),
        color: Colors.white,
        tooltip: 'logout'.tr(),
        onPressed: _showLogoutDialogFromAppBar,
      ),
    ];
  }

  /// Usuario logueado (globals o prefs).
  User? get _loggedInUser {
    final globals = GlobalVariables();
    if (globals.profile != null) return globals.profile;
    try {
      final raw = fullvendorsalesmanSharedPref.instance.userInfo;
      if (raw.isEmpty) return null;
      final user = LoginDataModel.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      ).user;
      if (user != null) globals.profile = user;
      return user;
    } catch (_) {
      return null;
    }
  }

  /// Nombre de la compañía del usuario logueado (globals o prefs).
  String get _loggedInCompanyName {
    final globals = GlobalVariables();
    final companies = _loggedInCompanies;
    if (companies.isNotEmpty) {
      final activeId = globals.companyId;
      if (activeId > 0) {
        for (final c in companies) {
          final name = (c.name ?? '').trim();
          if ((c.companyId ?? 0) == activeId && name.isNotEmpty) return name;
        }
      }
      if (globals.companyId <= 0) {
        globals.companyId = companies.first.companyId ?? 0;
      }
      return (companies.first.name ?? '').trim();
    }
    return '';
  }

  /// Compañías del login (globals, salesman access o prefs).
  List<Company> get _loggedInCompanies {
    final globals = GlobalVariables();
    if (globals.Companies != null && globals.Companies!.isNotEmpty) {
      return globals.Companies!;
    }
    final fromAccess = globals.Acceso?.salesman?.companies ??
        globals.Acceso?.company?.companies;
    if (fromAccess != null && fromAccess.isNotEmpty) {
      globals.Companies = fromAccess;
      return fromAccess;
    }
    try {
      final raw = fullvendorsalesmanSharedPref.instance.userInfo;
      if (raw.isEmpty) return const [];
      final login = LoginDataModel.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
      if (login.companies != null && login.companies!.isNotEmpty) {
        globals.Companies = login.companies;
        return login.companies!;
      }
    } catch (_) {}
    return const [];
  }

  /// URL del logo de la compañía (login → globals/prefs/salesman).
  String get _loggedInCompanyLogo {
    String? fromList(List<Company>? list) {
      if (list == null || list.isEmpty) return null;
      final activeId = GlobalVariables().companyId;
      if (activeId > 0) {
        for (final c in list) {
          final logo = (c.logo ?? '').trim();
          if ((c.companyId ?? 0) == activeId && logo.isNotEmpty) return logo;
        }
      }
      for (final c in list) {
        final logo = (c.logo ?? '').trim();
        if (logo.isNotEmpty) return logo;
      }
      return null;
    }

    final globals = GlobalVariables();
    return fromList(_loggedInCompanies) ??
        fromList(globals.Acceso?.salesman?.companies) ??
        fromList(globals.Acceso?.company?.companies) ??
        fullvendorsalesmanSharedPref.instance.companyLogo.trim();
  }

  @override
  void initState() {
    super.initState();
    // Asegurar perfil / compañía en memoria para saludo y avatar
    _loggedInUser;
    _loggedInCompanyName;
    // Logo empresa + avatar vendedor: cache local y refresh si hay red
    BrandImageCache.refreshFromSession(forceNetwork: true);
    BrandImageCache.revision.addListener(_onBrandImagesChanged);
    NumberFormatters.loadCached();
    // ignore: unawaited_futures
    Apis.instance.fetchCompanyFormats();
    NumberFormatters.revision.addListener(_onCompanyFormatsChanged);
    _loadCartCountForAppBar();
    _loadPendingOrdersCountForAppBar();
    CartHelper.cartCountNotifier.addListener(_onCartCountChanged);
    CartHelper.orderCreatedNotifier.addListener(_onHomeOrderCreated);
    // Monitoreo continuo de respuestas del chat
    CompanyChatPoller.instance.start();
    _homeChatUnread = CompanyChatPoller.instance.unreadCount;
    CompanyChatPoller.instance.unreadNotifier.addListener(_onHomeChatUnreadChanged);
    CompanyChatPoller.instance.checkNow(silent: true);
    // Tracking GPS del seller cada 20 min (+ cola offline)
    SellerGpsTracker.instance.start(immediate: true);
    // Enviar pedidos guardados offline si hay red + escuchar reconexión
    _flushOfflineOrders(showFeedback: false);
    _listenConnectivityForPendingOrders();
    // Si falta la tabla requested, crearla y descargar en silencio
    SyncHelper.ensureRequestedDataSilent();

    // Configurar animación para el icono de sincronización
    _syncIconController = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    );
    _syncIconAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _syncIconController,
      curve: Curves.linear,
    ));

    // Si quedó trabado un sync de imágenes de una sesión anterior, liberar UI.
    if (ImageSyncNotifier().isSyncing) {
      ImageSyncNotifier().stopSync();
    }
    ImageSyncNotifier().addListener(_onImageSyncStateChanged);
    _onImageSyncStateChanged();
    BackgroundSyncService.instance.addListener(_onBackgroundSyncChanged);
    _onBackgroundSyncChanged();
  }

  void _onBackgroundSyncChanged() {
    final svc = BackgroundSyncService.instance;
    if (!mounted) return;
    setState(() {});
    if (svc.isSyncing) {
      if (!_syncIconController.isAnimating) {
        _syncIconController.repeat();
      }
    } else {
      _syncIconController.stop();
      _syncIconController.reset();
      // Refrescar cards (catálogo + órdenes del mes del seller).
      // _loadStatistics vive en DashboardTab; aquí actualizamos globals.
      if (svc.lastSucceeded && svc.finishedAt != null) {
        SyncHelper.updateGlobalStatistics(light: true).catchError((e) {
          print('⚠️ Stats post-background-sync: $e');
        });
      }
    }
  }

  void _onHomeOrderCreated() {
    _loadCartCountForAppBar();
    _loadPendingOrdersCountForAppBar();
  }

  void _onBrandImagesChanged() {
    if (mounted) setState(() {});
  }

  void _onCompanyFormatsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _connectivitySub?.cancel();
    CartHelper.cartCountNotifier.removeListener(_onCartCountChanged);
    CartHelper.orderCreatedNotifier.removeListener(_onHomeOrderCreated);
    CompanyChatPoller.instance.unreadNotifier
        .removeListener(_onHomeChatUnreadChanged);
    BrandImageCache.revision.removeListener(_onBrandImagesChanged);
    NumberFormatters.revision.removeListener(_onCompanyFormatsChanged);
    ImageSyncNotifier().removeListener(_onImageSyncStateChanged);
    BackgroundSyncService.instance.removeListener(_onBackgroundSyncChanged);
    CompanyChatPoller.instance.stop();
    SellerGpsTracker.instance.stop();
    _syncIconController.dispose();
    super.dispose();
  }

  void _onImageSyncStateChanged() {
    final isSyncing = ImageSyncNotifier().isSyncing;
    if (_isImageSyncing != isSyncing) {
      setState(() => _isImageSyncing = isSyncing);
      // No girar el botón Sync ni bloquear UI por imágenes.
    }
  }

  Future<void> _openProductsTab({int? categoryId}) async {
    const index = 2;
    final globals = GlobalVariables();

    void applyPendingCategory() {
      if (categoryId != null && categoryId > 0) {
        globals.pendingCategoryFilterId = categoryId;
      } else {
        globals.pendingCategoryFilterId = null;
      }
    }

    // Primero verificar si ya hay un cliente guardado en la sesión del carrito
    final session = await CartHelper.getCartCustomerAndGroup();
    final sessionCustomer = session['customer'];
    if (sessionCustomer is Map<String, dynamic> &&
        sessionCustomer.isNotEmpty) {
      final cId = sessionCustomer['customer_id'];
      final gId = sessionCustomer['group_id'];
      final disc = sessionCustomer['discount'];
      final cName = (sessionCustomer['business_name'] ??
              sessionCustomer['name'] ??
              '')
          .toString()
          .trim();
      if (cId != null) {
        globals.setOrderCustomer(
          customerId: cId is int ? cId : int.tryParse(cId.toString()),
          groupId: gId != null
              ? (gId is int ? gId : int.tryParse(gId.toString()))
              : null,
          discount: disc != null
              ? (disc is double ? disc : double.tryParse(disc.toString()))
              : null,
          name: cName,
        );
        if (!mounted) return;
        applyPendingCategory();
        _goToTab(index);
        await _loadCartCountForAppBar();
        return;
      }
    }

    if (globals.tempCustomerId == null || globals.tempCustomerId == 0) {
      final selectedCustomer = await Navigator.of(context).push<Customers>(
        MaterialPageRoute(
          builder: (context) => const SelectCustomerForOrderScreen(),
        ),
      );
      if (selectedCustomer != null && mounted) {
        await _handleNewOrderCustomer(selectedCustomer, categoryId: categoryId);
      }
      return;
    }

    if (!mounted) return;
    applyPendingCategory();
    _goToTab(index);
    await _loadCartCountForAppBar();
  }

  /// Título AppBar en Products: logo + nombre de la compañía (tap para cambiar).
  Widget _buildProductsAppBarTitle() {
    return ValueListenableBuilder<String>(
      valueListenable: GlobalVariables().orderCustomerName,
      builder: (context, name, _) {
        final display =
            name.trim().isNotEmpty ? name.trim() : 'products'.tr();
        return InkWell(
          onTap: _changeOrderCustomerFromAppBar,
          borderRadius: BorderRadius.circular(8),
          child: Row(
            children: [
              AppBrandAppBar.companyOrAppLogo(height: 28),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  display,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 17,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                name.trim().isNotEmpty
                    ? Icons.swap_horiz_rounded
                    : Icons.person_add_alt_1_rounded,
                size: 20,
                color: Colors.white.withValues(alpha: 0.9),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _changeOrderCustomerFromAppBar() async {
    final selectedCustomer = await Navigator.of(context).push<Customers>(
      MaterialPageRoute(
        builder: (context) => const SelectCustomerForOrderScreen(),
      ),
    );
    if (selectedCustomer == null || !mounted) return;

    final globals = GlobalVariables();
    final canContinue = await CartHelper.confirmCustomerChangeClearsCart(
      context,
      currentCustomerId: globals.tempCustomerId,
      newCustomerId: selectedCustomer.customerId,
    );
    if (!canContinue || !mounted) return;

    globals.setOrderCustomer(
      customerId: selectedCustomer.customerId,
      groupId: selectedCustomer.groupId,
      discount: selectedCustomer.discount?.toDouble() ?? 0.0,
      name: selectedCustomer.companyTitleName,
    );

    Map<String, dynamic>? groupJson;
    try {
      if (selectedCustomer.groupId != null && selectedCustomer.groupId! > 0) {
        final groups = await Apis.instance.getCustomerGroupsFromDatabase();
        if (groups != null) {
          for (final g in groups) {
            if (g.groupId == selectedCustomer.groupId) {
              groupJson = g.toJson();
              break;
            }
          }
        }
      }
    } catch (e) {
      print('Error cargando grupo al cambiar cliente (AppBar): $e');
    }

    await CartHelper.saveCartCustomerAndGroup(
      selectedCustomer.toJson(),
      groupJson,
    );
    await _loadCartCountForAppBar();
    setState(() {});
  }

  Future<void> _handleNewOrderCustomer(
    Customers customer, {
    int? categoryId,
  }) async {
    final globals = GlobalVariables();
    globals.setOrderCustomer(
      customerId: customer.customerId,
      groupId: customer.groupId,
      discount: customer.discount?.toDouble() ?? 0.0,
      name: customer.companyTitleName,
    );

    Map<String, dynamic>? groupJson;
    try {
      if (customer.groupId != null && customer.groupId! > 0) {
        final groups = await Apis.instance.getCustomerGroupsFromDatabase();
        if (groups != null) {
          for (final g in groups) {
            if (g.groupId == customer.groupId) {
              groupJson = g.toJson();
              break;
            }
          }
        }
      }
    } catch (e) {
      print('Error cargando grupo para nueva orden: $e');
    }

    await CartHelper.saveCartCustomerAndGroup(customer.toJson(), groupJson);

    // Solo al seleccionar: historial 12m (online) para estrellas en Products.
    // ignore: unawaited_futures
    Apis.instance.fetchCustomerPurchaseHistory(
      customerId: customer.customerId ?? 0,
      months: 12,
    );

    if (!mounted) return;
    if (categoryId != null && categoryId > 0) {
      globals.pendingCategoryFilterId = categoryId;
    } else {
      globals.pendingCategoryFilterId = null;
    }
    _goToTab(2); // Productos
    await _loadCartCountForAppBar();
  }

  Widget _buildTab(int index) {
    switch (index) {
      case 0:
        return const DashboardTab();
      case 1:
        return SalesTab(
          key: _salesTabKey,
          onCustomerSelectedForNewOrder: _handleNewOrderCustomer,
        );
      case 2:
        return const ProductsTab();
      case 3:
        return const CategoriesTab();
      case 4:
        return const CustomersTab();
      default:
        return const DashboardTab();
    }
  }

  /// Avatar del usuario logueado (AppBar / Home).
  Widget _buildLoggedInUserAvatar(
    User? user, {
    double size = 40,
    Color borderColor = Colors.white,
  }) {
    final name = (user?.displayName ?? '').trim();
    var imageUrl = (user?.image ?? '').trim();
    if (imageUrl.isEmpty) {
      imageUrl = fullvendorsalesmanSharedPref.instance.imagen.trim();
    }
    return _NetworkUserAvatar(
      imageUrl: imageUrl,
      displayName: name,
      size: size,
      borderColor: borderColor,
    );
  }

  static String _userInitials(String name) {
    final parts =
        name.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '';
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return (parts[0].substring(0, 1) + parts[1].substring(0, 1)).toUpperCase();
  }

  String _getAppBarTitle(int index) {
    switch (index) {
      case 0:
        return 'home'.tr();
      case 1:
        return 'sales'.tr();
      case 2:
        return 'products'.tr();
      case 3:
        return 'categories'.tr();
      case 4:
        return 'customers'.tr();
      default:
        return 'home'.tr();
    }
  }

  /// Acciones del AppBar cuando está en el tab Productos: icono carrito con cantidad e icono limpiar
  List<Widget> _buildProductsAppBarActions() {
    return [
      // Icono de carrito solo si hay items
      if (_cartCount > 0)
        Stack(
          clipBehavior: Clip.none,
          children: [
            IconButton(
              icon: const Icon(Icons.shopping_cart),
              tooltip: 'cart'.tr(),
              onPressed: _openCartScreen,
            ),
            Positioned(
              right: 6,
              top: 6,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                constraints: const BoxConstraints(
                  minWidth: 18,
                  minHeight: 18,
                ),
                child: Text(
                  _cartCount > 99 ? '99+' : '$_cartCount',
                  style: const TextStyle(
                    color: AppTheme.primaryColor,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ],
        ),
      // Icono para limpiar el carrito (solo si tiene items)
      if (_cartCount > 0)
        IconButton(
          icon: const Icon(Icons.delete_sweep),
          tooltip: 'clear_cart'.tr(),
          onPressed: () async {
            final confirm = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: Text('clear_cart'.tr()),
                content: Text('clear_cart_confirm'.tr()),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(false),
                    child: Text('cancel'.tr()),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(true),
                    child: Text('clear'.tr()),
                  ),
                ],
              ),
            );
            if (confirm == true && mounted) {
              await CartHelper.clearCart();
              await _loadCartCountForAppBar();
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('cart_cleared'.tr()),
                    backgroundColor: Colors.green,
                  ),
                );
              }
            }
          },
        ),
    ];
  }

  void _showProfileDialog(BuildContext context) async {
    // Renovar token antes de abrir el formulario
    await Apis.instance.ensureFreshToken();

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('profile'.tr()),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.person),
              title: Text('user_profile'.tr()),
              subtitle: Text('view_edit_profile_info'.tr()),
            ),
            ListTile(
              leading: const Icon(Icons.settings),
              title: Text('settings'.tr()),
              subtitle: Text('app_preferences_config'.tr()),
            ),
            ListTile(
              leading: const Icon(Icons.logout),
              title: Text('logout'.tr()),
              subtitle: Text('sign_out_application'.tr()),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('close'.tr()),
          ),
        ],
      ),
    );
  }

  void _goToTab(int index) {
    final next = index.clamp(0, _tabCount - 1);
    setState(() => _selectedIndex = next);
  }

  @override
  Widget build(BuildContext context) {
    // Verificación de seguridad para evitar RangeError
    final safeIndex = _selectedIndex.clamp(0, _tabCount - 1);
    final isHome = safeIndex == 0;

    return AnimatedBuilder(
      animation: Listenable.merge([
        BackgroundSyncService.instance,
        ImageSyncNotifier(),
      ]),
      builder: (context, _) {
        final syncing = BackgroundSyncService.instance.isSyncing;
        final imagesSyncing =
            !syncing && ImageSyncNotifier().isSyncing;
        return PopScope(
          canPop: !syncing,
          child: Stack(
            children: [
              Scaffold(
                appBar: AppBrandAppBar(
                  leadingWidth: isHome ? 64 : 56,
                  leading: isHome
                      ? Padding(
                          padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                          child:
                              _buildLoggedInUserAvatar(_loggedInUser, size: 40),
                        )
                      : IconButton(
                          icon: const Icon(Icons.arrow_back_rounded),
                          tooltip: 'home'.tr(),
                          onPressed: syncing ? null : () => _goToTab(0),
                        ),
                  title: isHome
                      ? AppBrandAppBar.brandedTitle('app_brand_name'.tr())
                      : (safeIndex == 2
                          ? _buildProductsAppBarTitle()
                          : AppBrandAppBar.brandedTitle(
                              _getAppBarTitle(safeIndex),
                            )),
                  titleSpacing: isHome ? 8 : null,
                  actions: [
                    if (!isHome) const CompanyChatAppBarButton(),
                    if (safeIndex == 1)
                      IconButton(
                        icon: const Icon(Icons.refresh),
                        tooltip: 'refresh'.tr(),
                        color: Colors.white,
                        onPressed: syncing
                            ? null
                            : () =>
                                _salesTabKey.currentState?.refreshFromApi(),
                      ),
                    if (!isHome && safeIndex != 2 && _cartCount > 0)
                      _homeAppBarBadgeIcon(
                        icon: Icons.shopping_cart_outlined,
                        tooltip: 'cart'.tr(),
                        badge: _cartCount,
                        onPressed: syncing ? () {} : _openCartScreen,
                      ),
                    if (isHome) ..._buildHomeAppBarActions(),
                    if (!isHome)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Center(
                          child: SizedBox(
                            width: 36,
                            height: 36,
                            child: _buildLoggedInUserAvatar(_loggedInUser,
                                size: 36),
                          ),
                        ),
                      ),
                    if (safeIndex == 2) ..._buildProductsAppBarActions(),
                  ],
                ),
                body: Column(
                  children: [
                    if (isHome) const PwaInstallBanner(),
                    // Solo aviso: no bloquea taps ni navegación.
                    if (imagesSyncing) _buildImageSyncBanner(),
                    Expanded(child: _buildTab(safeIndex)),
                  ],
                ),
                bottomNavigationBar:
                    isHome ? _buildHomeBottomNav(safeIndex) : null,
              ),
              // Overlay solo para sync parcial. Total usa AutoSyncScreen.
              if (syncing &&
                  BackgroundSyncService.instance.syncMode != 'total')
                _buildSyncBlockingOverlay(),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHomeBottomNav(int safeIndex) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 10,
            offset: const Offset(0, -5),
          ),
        ],
      ),
      child: BottomNavigationBar(
        currentIndex: safeIndex == 1 ? 0 : safeIndex,
        onTap: (index) async {
          // Índice 1 = carrito (NO Sales/Orders)
          if (index == 1) {
            await _openCartScreen();
            return;
          }
          if (index == 2) {
            await _openProductsTab();
            return;
          }
          _goToTab(index);
          // Al volver a Home, refrescar conteos de las cards
          if (index == 0) {
            SyncHelper.updateGlobalStatistics().catchError((e) {
              print('⚠️ Refresh stats Home: $e');
            });
          }
        },
        type: BottomNavigationBarType.fixed,
        backgroundColor: Colors.white,
        selectedItemColor: AppTheme.primaryColor,
        unselectedItemColor: Colors.grey[600],
        selectedLabelStyle: const TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
        unselectedLabelStyle: const TextStyle(
          fontWeight: FontWeight.w500,
          fontSize: 12,
        ),
        items: [
          BottomNavigationBarItem(
            icon: const Icon(Icons.dashboard_outlined),
            activeIcon: const Icon(Icons.dashboard),
            label: 'home'.tr(),
          ),
          BottomNavigationBarItem(
            icon: Stack(
              children: [
                const Icon(Icons.shopping_cart_outlined),
                if (_cartCount > 0)
                  Positioned(
                    right: 0,
                    top: 0,
                    child: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: const BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                      ),
                      constraints: const BoxConstraints(
                        minWidth: 12,
                        minHeight: 12,
                      ),
                      child: Text(
                        _cartCount > 99 ? '99+' : '$_cartCount',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 8,
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
              ],
            ),
            activeIcon: Stack(
              children: [
                const Icon(Icons.shopping_cart),
                if (_cartCount > 0)
                  Positioned(
                    right: 0,
                    top: 0,
                    child: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: const BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                      ),
                      constraints: const BoxConstraints(
                        minWidth: 12,
                        minHeight: 12,
                      ),
                      child: Text(
                        _cartCount > 99 ? '99+' : '$_cartCount',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 8,
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
              ],
            ),
            label: 'cart'.tr(),
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.inventory_outlined),
            activeIcon: const Icon(Icons.inventory),
            label: 'products'.tr(),
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.category_outlined),
            activeIcon: const Icon(Icons.category),
            label: 'categories'.tr(),
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.people_outline),
            activeIcon: const Icon(Icons.people),
            label: 'customers'.tr(),
          ),
        ],
      ),
    );
  }

  /// Ejecuta el proceso de sincronización (pendientes → MobileSync)
  Future<void> _executeSync() async {
    try {
      await _runSyncFlow(includeReferenceData: false);
    } catch (e) {
      print('❌ Error en sincronización: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'sync_error'.tr()}: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    }
  }

}

class DashboardTab extends StatefulWidget {
  const DashboardTab({super.key});

  @override
  State<DashboardTab> createState() => _DashboardTabState();
}

class _DashboardTabState extends State<DashboardTab> {
  int _chatUnread = 0;
  Customers? _selectedCustomer;
  List<Country_Model> _countries = [];
  /// false: mostrar card al instante (BD local); no spinner que bloquee Home.
  bool _loadingCustomer = false;
  /// Evita que un `_loadSelectedCustomer` viejo restaure el cliente tras quitarlo.
  int _customerLoadGen = 0;

  User? get _loggedInUser {
    final globals = GlobalVariables();
    if (globals.profile != null) return globals.profile;
    try {
      final raw = fullvendorsalesmanSharedPref.instance.userInfo;
      if (raw.isEmpty) return null;
      final user = LoginDataModel.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      ).user;
      if (user != null) globals.profile = user;
      return user;
    } catch (_) {
      return null;
    }
  }

  List<Company> get _loggedInCompanies {
    final globals = GlobalVariables();
    if (globals.Companies != null && globals.Companies!.isNotEmpty) {
      return globals.Companies!;
    }
    final fromAccess = globals.Acceso?.salesman?.companies ??
        globals.Acceso?.company?.companies;
    if (fromAccess != null && fromAccess.isNotEmpty) {
      globals.Companies = fromAccess;
      return fromAccess;
    }
    try {
      final raw = fullvendorsalesmanSharedPref.instance.userInfo;
      if (raw.isEmpty) return const [];
      final login = LoginDataModel.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
      if (login.companies != null && login.companies!.isNotEmpty) {
        globals.Companies = login.companies;
        return login.companies!;
      }
    } catch (_) {}
    return const [];
  }

  String get _loggedInCompanyName {
    final globals = GlobalVariables();
    final companies = _loggedInCompanies;
    if (companies.isNotEmpty) {
      final activeId = globals.companyId;
      if (activeId > 0) {
        for (final c in companies) {
          final name = (c.name ?? '').trim();
          if ((c.companyId ?? 0) == activeId && name.isNotEmpty) return name;
        }
      }
      if (globals.companyId <= 0) {
        globals.companyId = companies.first.companyId ?? 0;
      }
      return (companies.first.name ?? '').trim();
    }
    return '';
  }

  String? _logoFromCompanies(List<Company>? list) {
    if (list == null || list.isEmpty) return null;
    final activeId = GlobalVariables().companyId;
    if (activeId > 0) {
      for (final c in list) {
        final logo = (c.logo ?? '').trim();
        if ((c.companyId ?? 0) == activeId && logo.isNotEmpty) return logo;
      }
    }
    for (final c in list) {
      final logo = (c.logo ?? '').trim();
      if (logo.isNotEmpty) return logo;
    }
    return null;
  }

  String get _loggedInCompanyLogo {
    final globals = GlobalVariables();
    final fromCompanies = _logoFromCompanies(_loggedInCompanies);
    if (fromCompanies != null) return fromCompanies;

    final fromSalesman =
        _logoFromCompanies(globals.Acceso?.salesman?.companies);
    if (fromSalesman != null) return fromSalesman;

    final fromCompanyMod =
        _logoFromCompanies(globals.Acceso?.company?.companies);
    if (fromCompanyMod != null) return fromCompanyMod;

    return fullvendorsalesmanSharedPref.instance.companyLogo.trim();
  }

  @override
  void initState() {
    super.initState();
    _loggedInUser;
    _loggedInCompanyName;
    _ensureCompanyLogo();
    BrandImageCache.refreshFromSession(forceNetwork: true);
    BrandImageCache.revision.addListener(_onBrandImagesRevision);
    _loadStatistics();
    _loadCountries();
    _loadSelectedCustomer();
    GlobalVariables().orderCustomerIdNotifier.addListener(_onHomeCustomerIdChanged);
    _chatUnread = CompanyChatPoller.instance.unreadCount;
    CompanyChatPoller.instance.unreadNotifier.addListener(_onChatUnreadChanged);
    CompanyChatPoller.instance.checkNow(silent: true);
    CartHelper.orderCreatedNotifier.addListener(_onOrderCreated);
  }

  Future<void> _loadCountries() async {
    try {
      final countries = await Apis.instance.getCountries();
      if (countries != null && mounted) {
        setState(() => _countries = countries);
      }
    } catch (e) {
      print('Error cargando países (Home): $e');
    }
  }

  String _formatCustomerPhone(Customers? customer) {
    if (customer == null || !customer.hasAnyPhone) return '';
    final raw = (customer.phone?.trim().isNotEmpty == true)
        ? customer.phone!.trim()
        : (customer.cellPhone?.trim() ?? '');
    if (raw.isEmpty) return '';
    final country = PhoneFormatter.findCountryByName(
      _countries,
      customer.commercialCountry,
    );
    return PhoneFormatter.formatForDisplay(raw, country);
  }

  void _onBrandImagesRevision() {
    if (mounted) setState(() {});
  }

  void _onHomeCustomerIdChanged() {
    if (mounted) _loadSelectedCustomer();
  }

  /// Si el logo/avatar no están en prefs (sesión antigua), re-login silencioso
  /// y luego descarga + guarda bytes en BD/disco para offline.
  Future<void> _ensureCompanyLogo() async {
    final existing = _loggedInCompanyLogo;
    final prefs = fullvendorsalesmanSharedPref.instance;
    if (existing.isNotEmpty && prefs.imagen.trim().isNotEmpty) {
      print('🖼️ Logo compañía en Home: $existing');
      await BrandImageCache.refreshFromSession(forceNetwork: true);
      return;
    }
    print('🖼️ Logo/avatar incompleto — re-login silencioso para recuperarlos');
    final email = prefs.email.trim();
    final password = prefs.password;
    if (email.isEmpty || password.isEmpty) {
      await BrandImageCache.refreshFromSession(forceNetwork: true);
      return;
    }
    try {
      final loginData = await Apis.instance.login(
        username: email,
        password: password,
      );
      if (loginData == null) {
        await BrandImageCache.refreshFromSession(forceNetwork: true);
        return;
      }

      final globals = GlobalVariables();
      globals.profile = loginData.user ?? globals.profile;
      globals.Acceso = loginData.appAccess ?? globals.Acceso;
      var companies = loginData.companies;
      if (companies == null || companies.isEmpty) {
        companies = loginData.appAccess?.salesman?.companies;
      }
      if (companies != null && companies.isNotEmpty) {
        globals.Companies = companies;
        if (globals.companyId <= 0) {
          globals.companyId = companies.first.companyId ?? 0;
          prefs.companyId = globals.companyId;
        }
        String logo = '';
        final activeId = globals.companyId;
        for (final c in companies) {
          final l = (c.logo ?? '').trim();
          if (activeId > 0 && (c.companyId ?? 0) == activeId && l.isNotEmpty) {
            logo = l;
            break;
          }
          if (logo.isEmpty && l.isNotEmpty) logo = l;
        }
        if (logo.isNotEmpty) prefs.companyLogo = logo;
      }
      final userImage = (loginData.user?.image ?? '').trim();
      if (userImage.isNotEmpty) prefs.imagen = userImage;
      final newToken = (loginData.user?.token ?? '').trim();
      if (newToken.isNotEmpty) {
        prefs.token = newToken;
        token = newToken;
      }
      await loginData.save();
      await BrandImageCache.refreshFromSession(forceNetwork: true);
      if (mounted) setState(() {});
      print(
          '🖼️ Logo compañía tras re-login: ${prefs.companyLogo.isEmpty ? "(sigue vacío)" : prefs.companyLogo}');
    } catch (e) {
      print('⚠️ No se pudo recuperar logo de compañía: $e');
      await BrandImageCache.refreshFromSession(forceNetwork: false);
    }
  }

  @override
  void dispose() {
    GlobalVariables()
        .orderCustomerIdNotifier
        .removeListener(_onHomeCustomerIdChanged);
    CompanyChatPoller.instance.unreadNotifier
        .removeListener(_onChatUnreadChanged);
    BrandImageCache.revision.removeListener(_onBrandImagesRevision);
    CartHelper.orderCreatedNotifier.removeListener(_onOrderCreated);
    super.dispose();
  }

  void _onOrderCreated() {
    if (mounted) _loadStatistics();
  }

  void _onChatUnreadChanged() {
    if (!mounted) return;
    setState(() => _chatUnread = CompanyChatPoller.instance.unreadCount);
  }

  Future<void> _loadSelectedCustomer() async {
    final gen = ++_customerLoadGen;
    try {
      final globals = GlobalVariables();
      Customers? customer;

      final session = await CartHelper.getCartCustomerAndGroupResolved()
          .timeout(
        const Duration(seconds: 3),
        onTimeout: () {
          print('⚠️ getCartCustomerAndGroupResolved timeout 3s');
          return <String, dynamic>{};
        },
      );
      if (!mounted || gen != _customerLoadGen) return;

      final sessionCustomer = session['customer'];
      if (sessionCustomer is Map<String, dynamic> &&
          sessionCustomer.isNotEmpty) {
        try {
          customer = Customers.fromJson(sessionCustomer);
          final cId = customer.customerId;
          if (cId != null && cId > 0) {
            globals.setOrderCustomer(
              customerId: cId,
              groupId: customer.groupId,
              discount: customer.discount?.toDouble() ?? 0.0,
              name: customer.companyTitleName,
            );
          }
        } catch (_) {}
      }

      if (!mounted || gen != _customerLoadGen) return;
      setState(() {
        _selectedCustomer = (customer?.customerId != null &&
                customer!.customerId! > 0)
            ? customer
            : null;
        _loadingCustomer = false;
      });
    } catch (e) {
      print('Error cargando cliente en Home: $e');
      if (mounted && gen == _customerLoadGen) {
        setState(() {
          _selectedCustomer = null;
          _loadingCustomer = false;
        });
      }
    }
  }

  Future<void> _changeSelectedCustomer() async {
    final selectedCustomer = await Navigator.of(context).push<Customers>(
      MaterialPageRoute(
        builder: (context) => const SelectCustomerForOrderScreen(),
      ),
    );
    if (selectedCustomer == null || !mounted) return;

    final globals = GlobalVariables();
    final canContinue = await CartHelper.confirmCustomerChangeClearsCart(
      context,
      currentCustomerId: globals.tempCustomerId ?? _selectedCustomer?.customerId,
      newCustomerId: selectedCustomer.customerId,
    );
    if (!canContinue || !mounted) return;

    globals.setOrderCustomer(
      customerId: selectedCustomer.customerId,
      groupId: selectedCustomer.groupId,
      discount: selectedCustomer.discount?.toDouble() ?? 0.0,
      name: selectedCustomer.companyTitleName,
    );

    Map<String, dynamic>? groupJson;
    try {
      if (selectedCustomer.groupId != null && selectedCustomer.groupId! > 0) {
        final groups = await Apis.instance.getCustomerGroupsFromDatabase();
        if (groups != null) {
          for (final g in groups) {
            if (g.groupId == selectedCustomer.groupId) {
              groupJson = g.toJson();
              break;
            }
          }
        }
      }
    } catch (e) {
      print('Error cargando grupo al cambiar cliente en Home: $e');
    }

    await CartHelper.saveCartCustomerAndGroup(
      selectedCustomer.toJson(),
      groupJson,
    );

    if (!mounted) return;
    setState(() => _selectedCustomer = selectedCustomer);
    // Solo al seleccionar (con red): orderList 12 meses → historial local.
    // ignore: unawaited_futures
    Apis.instance.fetchCustomerPurchaseHistory(
      customerId: selectedCustomer.customerId ?? 0,
      months: 12,
    );
  }

  Future<void> _clearSelectedCustomer() async {
    if (_selectedCustomer == null ||
        (_selectedCustomer!.customerId ?? 0) <= 0) {
      return;
    }
    final globals = GlobalVariables();
    final canContinue = await CartHelper.confirmCustomerChangeClearsCart(
      context,
      currentCustomerId: globals.tempCustomerId ?? _selectedCustomer?.customerId,
      newCustomerId: null,
    );
    if (!canContinue || !mounted) return;

    // 1) Invalidar cargas async en curso  2) limpiar sesión BD  3) globals
    // (si se limpia globals antes, el listener recarga la sesión vieja y restaura).
    _customerLoadGen++;
    await CartHelper.clearCartCustomerAndGroup();
    if (!mounted) return;
    globals.clearOrderCustomer();
    setState(() {
      _selectedCustomer = null;
      _loadingCustomer = false;
    });
  }

  Widget _buildHomeCustomerCard() {
    if (_loadingCustomer) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: const Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    final hasCustomer = _selectedCustomer != null &&
        (_selectedCustomer!.customerId ?? 0) > 0;
    final name = _selectedCustomer?.name?.trim();
    final business = _selectedCustomer?.businessName?.trim();
    final address = hasCustomer
        ? (_selectedCustomer!.cardAddressDisplay)
        : '';
    final phone =
        hasCustomer ? _formatCustomerPhone(_selectedCustomer) : '';

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppTheme.primaryColor.withValues(alpha: 0.25),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: _changeSelectedCustomer,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    16,
                    hasCustomer ? 4 : 16,
                    16,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: AppTheme.primaryColor.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          hasCustomer
                              ? Icons.person
                              : Icons.person_add_alt_1,
                          color: AppTheme.primaryColor,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              hasCustomer
                                  ? 'selected_customer'.tr()
                                  : 'no_customer_selected'.tr(),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Colors.grey[600],
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              hasCustomer
                                  ? (name?.isNotEmpty == true
                                      ? name!
                                      : 'N/A')
                                  : 'select_customer'.tr(),
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.secondaryColor,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (hasCustomer &&
                                business != null &&
                                business.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                business,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.grey[700],
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                            if (hasCustomer && address.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Icon(Icons.location_on,
                                      size: 14, color: Colors.grey[600]),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      address,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey[600],
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            if (hasCustomer && phone.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Icon(Icons.phone,
                                      size: 14, color: Colors.grey[600]),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      phone,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey[600],
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 4),
                            Text(
                              hasCustomer
                                  ? 'tap_to_change_customer'.tr()
                                  : 'select_customer'.tr(),
                              style: TextStyle(
                                fontSize: 11,
                                color: AppTheme.primaryColor
                                    .withValues(alpha: 0.9),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        hasCustomer
                            ? Icons.swap_horiz
                            : Icons.chevron_right_rounded,
                        color: AppTheme.primaryColor.withValues(alpha: 0.8),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (hasCustomer)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: IconButton(
                tooltip: 'clear_selected_customer'.tr(),
                onPressed: _clearSelectedCustomer,
                icon: Icon(Icons.close_rounded, color: Colors.grey[600]),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _openCompanyChat() async {
    CompanyChatPoller.instance.markLocallySeen();
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const CompanyChatInboxScreen()),
    );
    await CompanyChatPoller.instance.checkNow(silent: true);
  }

  /// Carga estadísticas desde BD local (sin parsear JSON de todas las órdenes).
  Future<void> _loadStatistics() async {
    try {
      final globals = GlobalVariables();

      try {
        await SyncHelper.updateGlobalStatistics();
      } catch (e) {
        print('⚠️ Stats locales: $e');
      }

      try {
        final userId = globals.profile?.id ??
            fullvendorsalesmanSharedPref.instance.userId ??
            0;
        var sellerId = 0;
        if (userId > 0) {
          sellerId = await Apis.instance.getSellerIdByUserId(userId) ?? 0;
        }

        final now = DateTime.now();
        final stats = await Apis.instance.getSellerMonthOrderStats(
          sellerId: sellerId,
          fromDate: DateTime(now.year, now.month, 1),
          toDate: DateTime(now.year, now.month + 1, 1),
        );

        // Órdenes del mes del seller (card Orders); no pisar catálogo.
        globals.salesCount = stats.orderCount;
        globals.ordersCount = stats.orderCount;
        globals.totalSales = stats.income;
        globals.notifyStatsChanged();
        print(
            '📈 Stats: sales=${stats.orderCount} | income=${stats.income}');
      } catch (e) {
        print('⚠️ Stats órdenes: $e');
      }
    } catch (e) {
      print('Error cargando estadísticas: $e');
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final screenWidth = size.width;
    final isTablet = screenWidth >= 600;
    final isLargeTablet = screenWidth >= 900;
    final landscape = screenWidth > size.height;
    final accessColumns = landscape
        ? (screenWidth >= 1100 ? 3 : 2)
        : (isTablet ? 2 : 1);
    final accessAspect = accessColumns == 1
        ? (isTablet ? 2.85 : 2.55)
        : (landscape ? 2.6 : 2.35);
    final contentMaxWidth =
        isLargeTablet ? 1000.0 : (isTablet ? 780.0 : double.infinity);

    return Scaffold(
      backgroundColor: const Color(0xFFF3F4F6),
      body: RefreshIndicator(
        color: AppTheme.primaryColor,
        onRefresh: _loadStatistics,
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                isTablet ? 24 : 16,
                16,
                isTablet ? 24 : 16,
                24,
              ),
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: contentMaxWidth),
                  child: ValueListenableBuilder<int>(
                    valueListenable: GlobalVariables().statsRevision,
                    builder: (context, _, __) {
                      final globals = GlobalVariables();
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildWelcomeHeaderCard(),
                          const SizedBox(height: 16),
                          _buildHomeCustomerCard(),
                          const SizedBox(height: 16),
                          GridView.count(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            crossAxisCount: accessColumns,
                            crossAxisSpacing: isTablet ? 14 : 12,
                            mainAxisSpacing: isTablet ? 14 : 12,
                            childAspectRatio: accessAspect,
                            children: [
                              _buildGlassAccessCard(
                                title: 'orders'.tr(),
                                subtitle: 'qa_orders_subtitle'.tr(),
                                metric:
                                    '${globals.ordersCount} ${'orders'.tr()}',
                                caption: 'this_month'.tr(),
                                color: AppTheme.primaryColor,
                                icon: Icons.inventory_2_rounded,
                                imageAsset:
                                    'assets/images/quick_access/qa_orders.png',
                                onTap: _navigateToSalesTab,
                              ),
                              _buildGlassAccessCard(
                                title: 'categories'.tr(),
                                subtitle: 'qa_categories_subtitle'.tr(),
                                metric:
                                    '${globals.categoriesCount} ${'categories'.tr()}',
                                caption: 'in_catalog'.tr(),
                                color: const Color(0xFFF59E0B),
                                icon: Icons.category_rounded,
                                imageAsset:
                                    'assets/images/quick_access/qa_categories.png',
                                onTap: _navigateToCategoriesTab,
                              ),
                              _buildGlassAccessCard(
                                title: 'products'.tr(),
                                subtitle: 'qa_products_subtitle'.tr(),
                                metric:
                                    '${globals.productsCount} ${'products'.tr()}',
                                caption: 'in_catalog'.tr(),
                                color: const Color(0xFF2563EB),
                                icon: Icons.shopping_bag_rounded,
                                imageAsset:
                                    'assets/images/quick_access/qa_products.png',
                                onTap: _navigateToProductsTab,
                              ),
                              _buildGlassAccessCard(
                                title: 'customers'.tr(),
                                subtitle: 'qa_customers_subtitle'.tr(),
                                metric:
                                    '${globals.customersCount} ${'customers'.tr()}',
                                caption: 'in_catalog'.tr(),
                                color: const Color(0xFF16A34A),
                                icon: Icons.groups_rounded,
                                imageAsset:
                                    'assets/images/quick_access/qa_customers.png',
                                onTap: _navigateToCustomersTab,
                              ),
                              _buildGlassAccessCard(
                                title: 'company_chat'.tr(),
                                subtitle: 'qa_chat_subtitle'.tr(),
                                metric: _chatUnread > 0
                                    ? '$_chatUnread ${'new_messages'.tr()}'
                                    : '0 ${'new_messages'.tr()}',
                                caption: 'unread'.tr(),
                                color: const Color(0xFF7C3AED),
                                icon: Icons.chat_bubble_rounded,
                                imageAsset:
                                    'assets/images/quick_access/qa_chat.png',
                                onTap: _openCompanyChat,
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),
                          Center(
                            child: Text(
                              _appVersionLabel(),
                              style: TextStyle(
                                color: Colors.grey[500],
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            );
          },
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

  Widget _buildWelcomeHeaderCard() {
    final user = _loggedInUser;
    final sellerName = (user?.displayName ?? '').trim();
    final companyName = _loggedInCompanyName;
    final initialSource =
        sellerName.isNotEmpty ? sellerName : companyName;
    var avatarUrl = (user?.image ?? '').trim();
    if (avatarUrl.isEmpty) {
      avatarUrl = fullvendorsalesmanSharedPref.instance.imagen.trim();
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: SizedBox(
        height: 108,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: FractionallySizedBox(
                widthFactor: 0.55,
                child: Image.asset(
                  'assets/images/splash_hero_salesman.jpg',
                  fit: BoxFit.cover,
                  alignment: Alignment.center,
                  errorBuilder: (_, __, ___) => const ColoredBox(
                    color: Color(0xFFF3F4F6),
                  ),
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    Colors.white,
                    Colors.white,
                    Colors.white.withValues(alpha: 0.92),
                    Colors.white.withValues(alpha: 0.35),
                    Colors.transparent,
                  ],
                  stops: const [0.0, 0.42, 0.58, 0.78, 1.0],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Row(
                children: [
                  _NetworkUserAvatar(
                    imageUrl: avatarUrl,
                    displayName: initialSource,
                    size: 52,
                    borderColor: Colors.white,
                    borderWidth: 2,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text.rich(
                          TextSpan(
                            style: const TextStyle(
                              color: Color(0xFF1F2937),
                              fontSize: 17,
                              height: 1.25,
                            ),
                            children: [
                              TextSpan(text: '${'welcome_back'.tr()}, '),
                              TextSpan(
                                text: sellerName.isNotEmpty
                                    ? sellerName
                                    : 'Salesman',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          companyName.isNotEmpty
                              ? companyName
                              : 'professional_sales_management'.tr(),
                          style: TextStyle(
                            color: Colors.grey[600],
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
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

  Widget _buildGlassAccessCard({
    required String title,
    required String subtitle,
    required String metric,
    required String caption,
    required Color color,
    required IconData icon,
    required String imageAsset,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFE8EAED)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Stack(
              children: [
                Positioned(
                  right: -8,
                  bottom: -10,
                  top: 8,
                  width: 110,
                  child: Opacity(
                    opacity: 0.22,
                    child: Image.asset(
                      imageAsset,
                      fit: BoxFit.contain,
                      alignment: Alignment.bottomRight,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: color,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(icon, color: Colors.white, size: 22),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  style: const TextStyle(
                                    color: Color(0xFF111827),
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                    height: 1.15,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  subtitle,
                                  style: TextStyle(
                                    color: Colors.grey[600],
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                    height: 1.2,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.12),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.chevron_right_rounded,
                              color: color,
                              size: 20,
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Row(
                        children: [
                          Icon(Icons.bar_chart_rounded, color: color, size: 16),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  metric,
                                  style: TextStyle(
                                    color: color,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  caption,
                                  style: TextStyle(
                                    color: Colors.grey[500],
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _navigateToCategoriesTab() {
    context.findAncestorStateOfType<_HomeScreenState>()?._goToTab(3);
  }

  void _navigateToCustomersTab() {
    context.findAncestorStateOfType<_HomeScreenState>()?._goToTab(4);
  }

  void _navigateToSalesTab() {
    // Órdenes del mes (card Orders). El bottom bar "carrito" abre CartFormScreen.
    context.findAncestorStateOfType<_HomeScreenState>()?._goToTab(1);
  }

  void _navigateToProductsTab() {
    final homeScreen = context.findAncestorStateOfType<_HomeScreenState>();
    homeScreen?._openProductsTab();
  }

  void _showLogoutDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('logout'.tr()),
        content: Text('logout_confirmation'.tr()),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('cancel'.tr()),
          ),
          ElevatedButton(
            onPressed: () async {
              SellerGpsTracker.instance.stop();
              CompanyChatPoller.instance.stop();
              await SessionCleanup.onLogout();
              await fullvendorsalesmanSharedPref.instance.clearSession();
              if (!context.mounted) return;
              Navigator.of(context).pop();
              Navigator.of(context).pushNamedAndRemoveUntil(
                LoginScreen.routeName,
                (route) => false,
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryColor,
            ),
            child: Text('logout'.tr()),
          ),
        ],
      ),
    );
  }

  /// Sync desde Dashboard: pendientes primero, luego MobileSync.
  Future<void> _executeSyncFromDashboard() async {
    try {
      final home = context.findAncestorStateOfType<_HomeScreenState>();
      if (home != null) {
        await home._runSyncFlow(includeReferenceData: false);
        return;
      }
      await BackgroundSyncService.instance.start(
        includeReferenceData: false,
        refreshToken: true,
        syncImagesAfter: true,
      );
    } catch (e) {
      print('❌ Error en sincronización: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'sync_error'.tr()}: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    }
  }
}

// Enum para los tipos de vista de productos
enum ProductViewType { lista, grid, card }

class ProductsTab extends StatefulWidget {
  const ProductsTab({super.key});

  @override
  State<ProductsTab> createState() => _ProductsTabState();
}

class _ProductsTabState extends State<ProductsTab> {
  List<Map<String, dynamic>> _products = [];
  bool _isLoading = false;
  bool _isLoadingMore = false;
  String? _errorMessage;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  ProductViewType _viewType = ProductViewType.grid;

  // Paginación
  static const int _pageSize = 50; // Productos por página
  int _currentPage = 0;
  bool _hasMoreProducts = true;
  final ScrollController _scrollController = ScrollController();
  final ScrollController _categoryChipScrollController = ScrollController();
  int _totalProducts = 0;
  int _displayedProductsCount =
      50; // Cantidad de productos a mostrar inicialmente
  Timer? _searchDebounce;

  // Scroll-spy: categoría visible (NO es filtro).
  int? _spyCategoryId;
  bool _scrollSpyPaused = false;
  final GlobalKey _allCategoryChipKey = GlobalKey();
  final Map<int, GlobalKey> _categoryChipKeys = {};
  // Métricas del grid para estimar índice visible.
  int _gridCols = 2;
  double _gridMainAxisExtent = 320;
  double _gridMainSpacing = 12;
  double _gridHPad = 16;

  // Filtros: sheet y tap en chip/Categories (scroll-spy solo sin filtro)
  Set<int> _selectedCategories = {}; // IDs de categorías seleccionadas
  double _minPrice = 0.0;
  double _maxPrice = 10000.0;
  double _minStock = 0.0;
  double _maxStock = 1000.0;
  List<Map<String, dynamic>> _availableCategories = [];
  bool _isLoadingCategories = false;

  // Carrito
  Set<int> _cartProductIds = {}; // IDs de productos en el carrito
  Map<int, Map<String, dynamic>> _cartItems =
      {}; // Información del carrito por producto
  final Map<int, TextEditingController> _quantityControllers =
      {}; // Controllers para inputs de cantidad

  // Cliente seleccionado y grupo
  Customers? _selectedCustomer;
  CustomerGroup? _customerGroup;
  /// product_id que el cliente ya ha pedido (tabla requested).
  Set<int> _purchasedProductIds = {};

  // Getters para verificar si hay filtros activos
  bool get _hasActiveFilters {
    return _selectedCategories.isNotEmpty ||
        _minPrice > 0.0 ||
        _maxPrice < 10000.0 ||
        _minStock > 0.0 ||
        _maxStock < 1000.0;
  }

  @override
  void initState() {
    super.initState();
    final pendingCategory = GlobalVariables().pendingCategoryFilterId;
    GlobalVariables().pendingCategoryFilterId = null;
    // Desde Categories (u otra navegación): filtrar productos de esa categoría.
    if (pendingCategory != null && pendingCategory > 0) {
      _selectedCategories = {pendingCategory};
      _spyCategoryId = pendingCategory;
    }
    _scrollController.addListener(_onProductsScrollForSpy);
    _loadCustomerData();
    _loadProducts().then((_) {
      if (!mounted) return;
      if (pendingCategory != null && pendingCategory > 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _scrollToProductsTop();
          _ensureSpyChipVisible(pendingCategory);
        });
      } else {
        _updateSpyFromScroll();
      }
    });
    _loadCategories();
    _loadCartItems();
    CartHelper.orderCreatedNotifier.addListener(_onOrderCreated);
    GlobalVariables()
        .orderCustomerIdNotifier
        .addListener(_onOrderCustomerChanged);
  }

  void _onOrderCreated() {
    if (mounted) _loadProducts(reset: true);
  }

  void _onOrderCustomerChanged() {
    if (!mounted) return;
    _loadCustomerData().then((_) async {
      if (!mounted) return;
      await _loadCartItems();
      await _loadProducts(reset: true);
    });
  }

  /// Carga los datos del cliente seleccionado y su grupo
  Future<void> _loadCustomerData() async {
    final globals = GlobalVariables();
    Customers? customer;

    try {
      // Sesión + fallback globals (persiste si hace falta)
      final session = await CartHelper.getCartCustomerAndGroupResolved();
      final sessionCustomer = session['customer'];
      final sessionGroup = session['group'];
      if (sessionCustomer is Map<String, dynamic> &&
          sessionCustomer.isNotEmpty) {
        try {
          customer = Customers.fromJson(sessionCustomer);
          final cId = customer.customerId;
          if (cId != null && cId > 0) {
            globals.setOrderCustomer(
              customerId: cId,
              groupId: customer.groupId,
              discount: customer.discount?.toDouble() ?? 0.0,
              name: customer.companyTitleName,
            );
          }
        } catch (_) {}
      }

      if (sessionGroup is Map<String, dynamic> && sessionGroup.isNotEmpty) {
        try {
          final group = CustomerGroup.fromJson(sessionGroup);
          if (mounted) setState(() => _customerGroup = group);
        } catch (_) {}
      }

      if (!mounted) return;

      final valid = customer != null &&
          customer.customerId != null &&
          customer.customerId! > 0;

      setState(() {
        _selectedCustomer = valid ? customer : null;
        if (!valid) _purchasedProductIds = {};
      });

      if (valid) {
        globals.setOrderCustomer(
          customerId: customer.customerId,
          groupId: customer.groupId ?? globals.tempCustomerGroupId,
          discount:
              customer.discount?.toDouble() ?? globals.tempCustomerDiscount,
          name: customer.companyTitleName,
        );
        await _loadPurchasedProductsForCustomer(customer.customerId);

        final tempGroupId = globals.tempCustomerGroupId;
        if (_customerGroup == null &&
            tempGroupId != null &&
            tempGroupId > 0) {
          final groups = await Apis.instance.getCustomerGroupsFromDatabase();
          if (groups != null && mounted) {
            for (final g in groups) {
              if (g.groupId == tempGroupId) {
                setState(() => _customerGroup = g);
                break;
              }
            }
          }
        }
      }
    } catch (e) {
      print('Error cargando datos del cliente: $e');
    }

    // Nunca persistir customer=null (borra el cliente del carrito).
    if (_selectedCustomer != null &&
        (_selectedCustomer!.customerId ?? 0) > 0) {
      await CartHelper.saveCartCustomerAndGroup(
        _selectedCustomer!.toJson(),
        _customerGroup?.toJson(),
      );
    }
  }

  /// Estrellas desde historial local. API orderList 12m solo si [forceRemote]
  /// (momento de seleccionar cliente, con red).
  Future<void> _loadPurchasedProductsForCustomer(
    int? customerId, {
    bool forceRemote = false,
  }) async {
    if (customerId == null || customerId <= 0) {
      if (mounted) setState(() => _purchasedProductIds = {});
      return;
    }
    try {
      Set<int> ids;
      if (forceRemote) {
        ids = await Apis.instance.fetchCustomerPurchaseHistory(
          customerId: customerId,
          months: 12,
        );
      } else {
        ids = await Apis.instance.getPurchasedProductIdsFromHistory(customerId);
      }
      if (mounted) {
        setState(() => _purchasedProductIds = ids);
      }
      print(
        '⭐ Historial cliente $customerId: ${ids.length} productos '
        '(remote=$forceRemote)',
      );
    } catch (e) {
      print('⚠️ Error cargando historial de compras: $e');
      try {
        final local = await Apis.instance
            .getPurchasedProductIdsFromHistory(customerId);
        if (mounted) setState(() => _purchasedProductIds = local);
      } catch (_) {
        if (mounted) setState(() => _purchasedProductIds = {});
      }
    }
  }

  /// Carga los productos que están en el carrito
  Future<void> _loadCartItems() async {
    try {
      final cartItems = await CartHelper.getCartItems();
      setState(() {
        _cartProductIds =
            cartItems.map((item) => item['pro_id'] as int).toSet();
        _cartItems = {for (var item in cartItems) item['pro_id'] as int: item};
        // Actualizar controllers de cantidad
        for (var item in cartItems) {
          final proId = item['pro_id'] as int;
          final qty = item['quantity'] as int? ?? 1;
          if (_quantityControllers.containsKey(proId)) {
            _quantityControllers[proId]!.text = qty.toString();
          } else {
            _quantityControllers[proId] =
                TextEditingController(text: qty.toString());
          }
        }
        // Limpiar controllers de productos que ya no están en el carrito
        _quantityControllers
            .removeWhere((proId, _) => !_cartProductIds.contains(proId));
      });
    } catch (e) {
      print('Error cargando items del carrito: $e');
    }
  }

  /// Carga categorías para filtros (orden category/catalog).
  Future<void> _loadCategories() async {
    setState(() {
      _isLoadingCategories = true;
    });

    try {
      final db = await SyncDatabase.database;
      await SyncDatabase.ensureCategoriesSortOrderColumn();
      final categories = await db.rawQuery('''
        SELECT c.cat_id, c.category_name, c.imageurl, c.sort_order,
          (
            SELECT COUNT(*) FROM products p
            WHERE (
              p.cat_id = c.cat_id
              OR (',' || REPLACE(IFNULL(p.cats_id, ''), ' ', '') || ',')
                  LIKE '%,' || CAST(c.cat_id AS TEXT) || ',%'
            )
            AND LOWER(TRIM(CAST(IFNULL(p.status, '1') AS TEXT))) NOT IN
              ('0', 'false', 'disabled', 'disable', 'inactive', 'no', 'off')
          ) AS product_count
        FROM categories c
        WHERE LOWER(TRIM(REPLACE(IFNULL(c.category_name, ''), 'á', 'a')))
              NOT IN (
                'without category',
                'sin categoria',
                'sin category',
                'timeoutcat',
                'timeout cat'
              )
          AND LOWER(IFNULL(c.category_name, '')) NOT LIKE '%timeoutcat%'
          AND (
            TRIM(IFNULL(c.category_status, '')) = ''
            OR LOWER(TRIM(c.category_status))
                IN ('active', 'enabled', 'enable', '1', 'true', 'on', 'yes')
          )
          AND (
            SELECT COUNT(*) FROM products p
            WHERE (
              p.cat_id = c.cat_id
              OR (',' || REPLACE(IFNULL(p.cats_id, ''), ' ', '') || ',')
                  LIKE '%,' || CAST(c.cat_id AS TEXT) || ',%'
            )
            AND LOWER(TRIM(CAST(IFNULL(p.status, '1') AS TEXT))) NOT IN
              ('0', 'false', 'disabled', 'disable', 'inactive', 'no', 'off')
          ) > 0
        ORDER BY
          CAST(IFNULL(c.sort_order, 999999) AS INTEGER) ASC,
          c.cat_id ASC
      ''');

      if (mounted) {
        setState(() {
          _availableCategories = categories;
          _isLoadingCategories = false;
        });
      }
    } catch (e) {
      print('❌ Error cargando categorías para filtro: $e');
      if (mounted) {
        setState(() {
          _isLoadingCategories = false;
        });
      }
    }
  }

  /// Abre el lector de códigos de barras y aplica la búsqueda / selección.
  Future<void> _scanProductBarcode() async {
    final status = await Permission.camera.request();
    if (!mounted) return;

    if (!status.isGranted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            status.isPermanentlyDenied
                ? 'camera_permission_denied_settings'.tr()
                : 'camera_permission_required'.tr(),
          ),
          action: status.isPermanentlyDenied
              ? SnackBarAction(
                  label: 'grant_permission'.tr(),
                  onPressed: openAppSettings,
                )
              : null,
        ),
      );
      return;
    }

    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
    );

    if (!mounted || code == null || code.trim().isEmpty) return;

    final scanned = code.trim();
    _searchDebounce?.cancel();
    _searchController.text = scanned;

    setState(() {
      _searchQuery = scanned.toLowerCase();
    });

    await _loadProducts(reset: true);

    if (!mounted) return;

    final exact = await _findProductByBarcodeOrSku(scanned);
    final found = exact != null || _products.isNotEmpty;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          found
              ? 'barcode_product_found'.tr()
              : 'barcode_product_not_found'.tr(),
        ),
        backgroundColor:
            found ? AppTheme.successColor : AppTheme.warningColor,
        duration: const Duration(seconds: 2),
      ),
    );

    if (exact != null && mounted) {
      setState(() {
        _products.removeWhere(
          (p) => p['pro_id']?.toString() == exact['pro_id']?.toString(),
        );
        _products.insert(0, exact);
        _displayedProductsCount = _products.length;
        if (_products.length > _totalProducts) {
          _totalProducts = _products.length;
        }
      });

      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    }
  }

  /// Busca un producto exacto por barcode o SKU en la BD local.
  Future<Map<String, dynamic>?> _findProductByBarcodeOrSku(String code) async {
    try {
      final db = await SyncDatabase.database;
      await SyncDatabase.ensureProductsStatusColumn();
      final rows = await db.rawQuery(
        '''
        SELECT * FROM products
        WHERE CAST(IFNULL(status, 1) AS INTEGER) != 0
          AND (
            LOWER(TRIM(IFNULL(barcode, ''))) = LOWER(?)
            OR LOWER(TRIM(IFNULL(sku, ''))) = LOWER(?)
          )
        LIMIT 1
        ''',
        [code, code],
      );
      if (rows.isEmpty) return null;
      return rows.first;
    } catch (e) {
      print('❌ Error buscando producto por barcode: $e');
      return null;
    }
  }

  @override
  void dispose() {
    CartHelper.orderCreatedNotifier.removeListener(_onOrderCreated);
    GlobalVariables()
        .orderCustomerIdNotifier
        .removeListener(_onOrderCustomerChanged);
    _searchDebounce?.cancel();
    _scrollController.removeListener(_onProductsScrollForSpy);
    _scrollController.dispose();
    _categoryChipScrollController.dispose();
    _searchController.dispose();
    // Limpiar controllers de cantidad
    for (var controller in _quantityControllers.values) {
      controller.dispose();
    }
    _quantityControllers.clear();
    super.dispose();
  }

  int _productCategoryId(Map<String, dynamic> product) {
    final raw = product['cat_id'];
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    return int.tryParse('$raw') ?? 0;
  }

  GlobalKey _chipKeyForCategory(int catId) {
    return _categoryChipKeys.putIfAbsent(catId, GlobalKey.new);
  }

  void _onProductsScrollForSpy() {
    if (_scrollSpyPaused) return;
    _updateSpyFromScroll();
    _maybeLoadMoreOnScroll();
  }

  /// Infinite scroll: al acercarse al final, carga más sin tocar Show more.
  void _maybeLoadMoreOnScroll() {
    if (!_scrollController.hasClients) return;
    if (_isLoadingMore || _isLoading) return;
    final hasMore =
        _displayedProductsCount < _products.length || _hasMoreProducts;
    if (!hasMore) return;

    final pos = _scrollController.position;
    if (!pos.hasPixels || !pos.hasContentDimensions) return;
    // ~2 filas antes del final
    const threshold = 480.0;
    if (pos.pixels >= pos.maxScrollExtent - threshold) {
      _showMoreProducts();
    }
  }

  void _updateSpyFromScroll() {
    if (!mounted || !_scrollController.hasClients) return;
    final products = _products.take(_displayedProductsCount).toList();
    if (products.isEmpty) return;

    // Con filtro de categorías activo (sheet), no cambiar el spy.
    if (_selectedCategories.isNotEmpty) return;

    final offset = _scrollController.offset;
    if (offset <= 12) {
      if (_spyCategoryId != null) {
        setState(() => _spyCategoryId = null);
        _ensureSpyChipVisible(null);
      }
      return;
    }

    final index = _estimateFirstVisibleProductIndex(offset)
        .clamp(0, products.length - 1);
    final catId = _productCategoryId(products[index]);
    if (catId <= 0) return;
    if (catId == _spyCategoryId) return;
    setState(() => _spyCategoryId = catId);
    _ensureSpyChipVisible(catId);
  }

  int _estimateFirstVisibleProductIndex(double offset) {
    if (_viewType == ProductViewType.grid) {
      final rowHeight = _gridMainAxisExtent + _gridMainSpacing;
      if (rowHeight <= 0) return 0;
      final row = (offset / rowHeight).floor();
      return row * _gridCols;
    }
    // Lista / card: altura aproximada por ítem.
    final itemH = _viewType == ProductViewType.lista ? 128.0 : 220.0;
    return (offset / itemH).floor();
  }

  double _estimateOffsetForProductIndex(int index) {
    if (index <= 0) return 0;
    if (_viewType == ProductViewType.grid) {
      final row = index ~/ (_gridCols <= 0 ? 1 : _gridCols);
      return row * (_gridMainAxisExtent + _gridMainSpacing);
    }
    final itemH = _viewType == ProductViewType.lista ? 128.0 : 220.0;
    return index * itemH;
  }

  void _ensureSpyChipVisible(int? catId) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = catId == null || catId <= 0
          ? _allCategoryChipKey.currentContext
          : _chipKeyForCategory(catId).currentContext;
      if (ctx == null) return;
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.4,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  /// Filtra el listado a una categoría (tap en chip o desde Categories).
  /// [catId] null / ≤0 = Todos (sin filtro).
  Future<void> _filterByCategory(int? catId) async {
    final clear = catId == null || catId <= 0;
    final already =
        !clear && _selectedCategories.length == 1 && _selectedCategories.contains(catId);
    if (already) return;

    setState(() {
      if (clear) {
        _selectedCategories.clear();
        _spyCategoryId = null;
      } else {
        _selectedCategories = {catId};
        _spyCategoryId = catId;
      }
    });
    await _loadProducts(reset: true);
    if (!mounted) return;
    await _scrollToProductsTop(preserveSpy: !clear);
    _ensureSpyChipVisible(clear ? null : catId);
  }

  Future<void> _scrollToProductsTop({bool preserveSpy = false}) async {
    if (!preserveSpy) {
      setState(() => _spyCategoryId = null);
      _ensureSpyChipVisible(null);
    }
    if (!_scrollController.hasClients) return;
    _scrollSpyPaused = true;
    try {
      await _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    } catch (_) {}
    _scrollSpyPaused = false;
  }

  /// Muestra más productos (memoria primero; si no, siguiente página de BD).
  Future<void> _showMoreProducts() async {
    if (_isLoadingMore) return;

    // Ya hay productos cargados que aún no se muestran.
    if (_displayedProductsCount < _products.length) {
      setState(() {
        _displayedProductsCount =
            (_displayedProductsCount + _pageSize).clamp(0, _products.length);
      });
      return;
    }

    if (!_hasMoreProducts) return;

    setState(() => _isLoadingMore = true);
    try {
      // No usar _loadMoreProducts aquí: también setea _isLoadingMore y
      // salía al instante (Show more no cargaba nada).
      await _loadProducts(reset: false);
      if (!mounted) return;
      setState(() {
        _displayedProductsCount = _products.length;
      });
    } finally {
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  /// Muestra menos productos (reduce a la cantidad inicial)
  void _showLessProducts() {
    setState(() {
      _displayedProductsCount = _pageSize;
      // Si tenemos más productos cargados, mantenerlos en memoria pero mostrar menos
    });
  }

  /// Productos desde BD local (tras sync). En web las fotos van por URL.
  Future<void> _loadProducts({bool reset = true}) async {
    if (reset) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
        _currentPage = 0;
        _products = [];
        _hasMoreProducts = true;
        _displayedProductsCount = _pageSize;
      });
    }

    try {
      print('📦 Obteniendo productos de la base de datos local...');
      await _loadProductsFromDatabase(reset: reset);
    } catch (e) {
      print('❌ Error cargando productos: $e');
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
        });
      }
    } finally {
      if (mounted && _isLoading) {
        setState(() => _isLoading = false);
      }
    }
  }

  /// Descarga productos (y categorías si faltan) desde API → BD → recarga UI.
  Future<void> _downloadProductsFromApiAndReload() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    Apis.skipTokenVerifyDuringSync = true;
    Apis.instance.markTokenVerified();
    try {
      final cats = await Apis.instance.getCategories(forceRemote: false);
      if (cats == null || cats.isEmpty) {
        await SyncHelper.syncCategories();
      }
      await SyncHelper.syncProducts()
          .timeout(const Duration(minutes: 4), onTimeout: () {
        throw TimeoutException('products_sync_timeout');
      });
      await SyncHelper.updateGlobalStatistics();
      if (!mounted) return;
      await _loadProductsFromDatabase(reset: true);
    } catch (e) {
      print('❌ Error descargando productos: $e');
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
        });
      }
    } finally {
      Apis.skipTokenVerifyDuringSync = false;
      if (mounted && _isLoading) {
        setState(() => _isLoading = false);
      }
    }
  }

  /// Refresh: API → BD local → UI.
  Future<void> _refreshProductsFromAPI() async {
    final online = await ConnectivityHelper.hasInternetConnection();
    if (!online) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('no_internet_connection'.tr()),
          backgroundColor: Colors.orange,
        ),
      );
      await _loadProducts(reset: true);
      return;
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('syncing'.tr()),
        backgroundColor: AppTheme.primaryColor,
        duration: const Duration(seconds: 1),
      ),
    );
    await _downloadProductsFromApiAndReload();
    if (!mounted) return;
    if (_errorMessage == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$_totalProducts ${'products'.tr()}'),
          backgroundColor: Colors.green,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _saveProductsToDatabaseInBackground(
      List<Products> products) async {
    // Actualizar en segundo plano sin bloquear la UI
    try {
      await Apis.instance.saveProductsToDatabase(products);
      print('✅ Productos actualizados en base de datos en segundo plano');
    } catch (e) {
      print('❌ Error actualizando productos en BD en segundo plano: $e');
    }
  }

  Future<void> _loadProductsFromDatabase({bool reset = true}) async {
    try {
      print(
          '🔄 Cargando productos desde la base de datos local (página $_currentPage)...');

      // Reintentar si sync de imágenes tiene la BD busy.
      await SyncDatabase.withBusyRetry(() async {
        await _loadProductsFromDatabaseUnlocked(reset: reset);
      });
    } catch (e) {
      print('❌ Error cargando productos desde BD: $e');
      if (mounted && _products.isEmpty) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _loadProductsFromDatabaseUnlocked({bool reset = true}) async {
    try {
      // Leer productos desde la base de datos local
      final db = await SyncDatabase.database;

      // Verificar si la tabla existe
      final tableExists = await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE type='table' AND name='products'");

      if (tableExists.isEmpty) {
        throw Exception('La tabla products no existe en la base de datos');
      }

      await SyncDatabase.ensureCategoriesSortOrderColumn();
      await SyncDatabase.ensureProductsStatusColumn();
      await SyncDatabase.ensureImagenesTable();

      // Normalizar status solo en carga inicial (escritura; no en cada "más").
      if (reset) {
        try {
          await db.execute('''
            UPDATE products SET status = 1
            WHERE status IS NULL
               OR TRIM(CAST(status AS TEXT)) = ''
               OR (
                 CAST(status AS INTEGER) = 0
                 AND LOWER(TRIM(CAST(status AS TEXT))) NOT IN (
                   '0', 'false', 'disabled', 'disable', 'inactive', 'no', 'off'
                 )
               )
          ''');
        } catch (e) {
          print('⚠️ Normalizar status productos: $e');
        }
      }

      // Condiciones con alias p. (JOIN categorías para orden de catálogo)
      final List<String> whereConditions = [];
      final List<dynamic> whereArgs = [];

      // Solo ocultar disabled explícito (no CAST AS INTEGER de texto).
      whereConditions.add(
        "LOWER(TRIM(CAST(IFNULL(p.status, '1') AS TEXT))) NOT IN "
        "('0', 'false', 'disabled', 'disable', 'inactive', 'no', 'off')",
      );

      // No listar productos sin precio de venta.
      whereConditions.add('CAST(IFNULL(p.sale_price, 0) AS REAL) > 0');

      // Búsqueda por texto (nombre, SKU o código de barras)
      if (_searchQuery.isNotEmpty) {
        whereConditions.add(
          "(LOWER(p.name) LIKE ? OR LOWER(p.sku) LIKE ? OR LOWER(IFNULL(p.barcode, '')) LIKE ?)",
        );
        whereArgs.add('%$_searchQuery%');
        whereArgs.add('%$_searchQuery%');
        whereArgs.add('%$_searchQuery%');
      }

      // Filtro por categorías (cat_id principal o cats_id multi)
      if (_selectedCategories.isNotEmpty) {
        final catParts = <String>[];
        for (final id in _selectedCategories) {
          catParts.add(
            "(p.cat_id = ? OR (',' || REPLACE(IFNULL(p.cats_id, ''), ' ', '') || ',') LIKE ?)",
          );
          whereArgs.add(id);
          whereArgs.add('%,$id,%');
        }
        whereConditions.add('(${catParts.join(' OR ')})');
      }

      // Filtro por precio
      if (_minPrice > 0.0 || (_maxPrice < 10000.0 && _maxPrice > 0)) {
        whereConditions.add(
            'CAST(p.sale_price AS REAL) >= ? AND CAST(p.sale_price AS REAL) <= ?');
        whereArgs.add(_minPrice);
        whereArgs.add(_maxPrice);
      }

      // Filtro por stock
      if (_minStock > 0.0 || (_maxStock < 1000.0 && _maxStock > 0)) {
        whereConditions.add('p.stock >= ? AND p.stock <= ?');
        whereArgs.add(_minStock);
        whereArgs.add(_maxStock);
      }

      final whereClause = whereConditions.isNotEmpty
          ? 'WHERE ${whereConditions.join(' AND ')}'
          : '';

      // Orden: Categoría (sort_order catálogo) → Nombre producto
      const orderByCatalogThenName = '''
        ORDER BY
          CAST(IFNULL(c.sort_order, 999999) AS INTEGER) ASC,
          LOWER(IFNULL(p.name, '')) ASC,
          p.pro_id ASC
      ''';

      final offset = _currentPage * _pageSize;
      List<Map<String, dynamic>> products;

      if (reset || _totalProducts == 0) {
        final countResult = await db.rawQuery('''
          SELECT COUNT(*) as count
          FROM products p
          LEFT JOIN categories c ON c.cat_id = p.cat_id
          $whereClause
        ''', whereArgs);
        _totalProducts = countResult.first['count'] as int;
        print('📊 Total de productos con filtros: $_totalProducts');
      }

      if (_totalProducts == 0 && reset) {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _hasMoreProducts = false;
          });
        }
        return;
      }

      // Sin image_blob: SELECT p.* + 2k fotos = OOM en el channel de sqflite.
      final cols = await SyncDatabase.productColumnsExcludingBlob(db);
      final colSql = cols.map((c) => 'p.$c').join(', ');
      final rawRows = await db.rawQuery('''
        SELECT $colSql
        FROM products p
        LEFT JOIN categories c ON c.cat_id = p.cat_id
        $whereClause
        $orderByCatalogThenName
        LIMIT ? OFFSET ?
      ''', [...whereArgs, _pageSize, offset]);

      // sqflite devuelve mapas/listas read-only → copiar a mutables.
      products = rawRows
          .map((row) => Map<String, dynamic>.from(row))
          .toList(growable: true);

      print(
          '📦 Productos obtenidos: ${products.length} (página $_currentPage, offset: $offset)');

      if (mounted) {
        setState(() {
          if (reset) {
            _products = products;
            _displayedProductsCount =
                products.length > _pageSize ? _pageSize : products.length;
          } else {
            // Asegurar lista growable por si quedó una ref. read-only.
            if (_products.isEmpty) {
              _products = products;
            } else {
              _products = List<Map<String, dynamic>>.from(_products)
                ..addAll(products);
            }
            _displayedProductsCount = _products.length;
          }
          _currentPage++;
          _hasMoreProducts = _products.length < _totalProducts;
          _isLoading = false;
          _errorMessage = null;
        });
      }
    } catch (e) {
      print('❌ Error cargando productos: $e');
      if (mounted) {
        setState(() {
          // No tapar el listado si ya hay productos (fallo al paginar).
          if (_products.isEmpty) {
            _errorMessage = e.toString();
          }
          _isLoading = false;
        });
      }
      rethrow;
    }
  }

  Future<void> _loadMoreProducts() async {
    if (!_hasMoreProducts) return;
    // Permitir llamadas en cadena (scroll-spy a categoría) sin el flag
    // de UI de "Show more"; si ya hay un load en curso desde Show more, esperar.
    if (_isLoadingMore) {
      // Otro load activo: no duplicar.
      return;
    }
    setState(() => _isLoadingMore = true);
    try {
      await _loadProducts(reset: false);
      if (mounted) {
        setState(() => _displayedProductsCount = _products.length);
      }
    } finally {
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  Future<void> _selectCustomerForProducts() async {
    final selectedCustomer = await Navigator.of(context).push<Customers>(
      MaterialPageRoute(
        builder: (context) => const SelectCustomerForOrderScreen(),
      ),
    );
    if (selectedCustomer == null || !mounted) return;

    final globals = GlobalVariables();
    final canContinue = await CartHelper.confirmCustomerChangeClearsCart(
      context,
      currentCustomerId:
          globals.tempCustomerId ?? _selectedCustomer?.customerId,
      newCustomerId: selectedCustomer.customerId,
    );
    if (!canContinue || !mounted) return;

    globals.setOrderCustomer(
      customerId: selectedCustomer.customerId,
      groupId: selectedCustomer.groupId,
      discount: selectedCustomer.discount?.toDouble() ?? 0.0,
      name: selectedCustomer.companyTitleName,
    );

    Map<String, dynamic>? groupJson;
    try {
      if (selectedCustomer.groupId != null && selectedCustomer.groupId! > 0) {
        final groups = await Apis.instance.getCustomerGroupsFromDatabase();
        if (groups != null) {
          for (final g in groups) {
            if (g.groupId == selectedCustomer.groupId) {
              groupJson = g.toJson();
              break;
            }
          }
        }
      }
    } catch (e) {
      print('Error cargando grupo al cambiar cliente: $e');
    }

    await CartHelper.saveCartCustomerAndGroup(
      selectedCustomer.toJson(),
      groupJson,
    );

    await _loadCustomerData();
    await _loadPurchasedProductsForCustomer(
      selectedCustomer.customerId,
      forceRemote: true,
    );
    await _loadCartItems();
    await _loadProducts(reset: true);
  }

  /// Encima del search: compañía + contacto (el AppBar solo muestra compañía).
  Widget _buildProductsCustomerBanner() {
    final c = _selectedCustomer;
    if (c == null || (c.customerId ?? 0) <= 0) {
      return const SizedBox.shrink();
    }
    final company = c.companyTitleName;
    final contact = c.contactTitleName;
    if (company.isEmpty && contact.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: InkWell(
        onTap: _selectCustomerForProducts,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: AppTheme.primaryColor.withValues(alpha: 0.25),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.storefront_outlined,
                  color: AppTheme.primaryColor,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (company.isNotEmpty)
                      Text(
                        company,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.secondaryColor,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    if (contact.isNotEmpty && contact != company) ...[
                      const SizedBox(height: 2),
                      Text(
                        contact,
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey[700],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              Icon(
                Icons.swap_horiz_rounded,
                color: Colors.grey[500],
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Card del cliente (legacy; ya no se usa en Products — nombre va en AppBar).
  Widget _buildCustomerCard() {
    final hasCustomer = _selectedCustomer != null &&
        (_selectedCustomer!.customerId ?? 0) > 0;
    final name = _selectedCustomer?.name?.trim();
    final business = _selectedCustomer?.businessName?.trim();
    final address = _selectedCustomer?.commercialAddress?.trim();

    return InkWell(
      onTap: _selectCustomerForProducts,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withValues(alpha: 0.1),
              spreadRadius: 1,
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
          border: Border.all(
            color: AppTheme.primaryColor.withValues(alpha: 0.25),
            width: 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: AppTheme.primaryColor.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                hasCustomer ? Icons.person : Icons.person_add_alt_1,
                color: AppTheme.primaryColor,
                size: 28,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    hasCustomer
                        ? 'selected_customer'.tr()
                        : 'no_customer_selected'.tr(),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey[600],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    hasCustomer
                        ? (name?.isNotEmpty == true ? name! : 'N/A')
                        : 'select_customer'.tr(),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.secondaryColor,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (hasCustomer &&
                      business != null &&
                      business.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      business,
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey[700],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  if (hasCustomer &&
                      address != null &&
                      address.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          Icons.location_on,
                          size: 14,
                          color: Colors.grey[600],
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            address,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey[600],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (!hasCustomer) ...[
                    const SizedBox(height: 2),
                    Text(
                      'tap_to_change_customer'.tr(),
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey[500],
                      ),
                    ),
                  ],
                  if (hasCustomer && _customerGroup != null) ...[
                    Builder(
                      builder: (context) {
                        final percentageOnPrice =
                            _customerGroup!.percentageOnPrice?.toLowerCase() ??
                                '';
                        final percentPriceAmount =
                            _customerGroup!.percentPriceAmount ?? '';
                        final hasPriceAdjustment =
                            percentageOnPrice.contains('increase') ||
                                percentageOnPrice.contains('decrease');
                        if (hasPriceAdjustment &&
                            percentPriceAmount.isNotEmpty) {
                          final isIncrease =
                              percentageOnPrice.contains('increase');
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: isIncrease
                                      ? Colors.green.withValues(alpha: 0.1)
                                      : Colors.orange.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      isIncrease
                                          ? Icons.trending_up
                                          : Icons.trending_down,
                                      size: 14,
                                      color: isIncrease
                                          ? Colors.green[700]
                                          : Colors.orange[700],
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      isIncrease
                                          ? '${'price_increase'.tr()}: $percentPriceAmount%'
                                          : '${'price_decrease'.tr()}: $percentPriceAmount%',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: isIncrease
                                            ? Colors.green[700]
                                            : Colors.orange[700],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          );
                        }
                        return const SizedBox.shrink();
                      },
                    ),
                  ],
                ],
              ),
            ),
            Icon(
              Icons.chevron_right,
              color: Colors.grey[400],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _buildProductsCustomerBanner(),
        // Search bar con selector de vista
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            children: [
              TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'search_products'.tr(),
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_searchQuery.isNotEmpty)
                        IconButton(
                          icon: const Icon(Icons.clear),
                          tooltip: 'clear'.tr(),
                          onPressed: () {
                            _searchDebounce?.cancel();
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                            _loadProducts(reset: true);
                          },
                        ),
                      IconButton(
                        icon: const Icon(Icons.qr_code_scanner),
                        color: AppTheme.primaryColor,
                        tooltip: 'scan_barcode'.tr(),
                        onPressed: _scanProductBarcode,
                      ),
                    ],
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: Colors.grey[300]!),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: AppTheme.primaryColor),
                  ),
                  filled: true,
                  fillColor: Colors.grey[100],
                ),
                onChanged: (value) {
                  // Cancelar búsqueda anterior
                  _searchDebounce?.cancel();

                  // Crear nuevo timer para debounce (500ms)
                  _searchDebounce =
                      Timer(const Duration(milliseconds: 500), () {
                    final newQuery = value.toLowerCase();
                    if (newQuery != _searchQuery) {
                      setState(() {
                        _searchQuery = newQuery;
                      });
                      // Recargar productos con la nueva búsqueda (desde BD)
                      _loadProducts(reset: true);
                    }
                  });
                },
              ),
              const SizedBox(height: 10),
              // Carrusel de categorías (orden catálogo)
              _buildCategoriesCarousel(),
              const SizedBox(height: 10),
              // Filtro, refresh API y selector de vista
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: Stack(
                          children: [
                            Icon(
                              Icons.filter_list,
                              color: _hasActiveFilters
                                  ? AppTheme.primaryColor
                                  : Colors.grey[600],
                            ),
                            if (_hasActiveFilters)
                              Positioned(
                                right: 0,
                                top: 0,
                                child: Container(
                                  padding: const EdgeInsets.all(2),
                                  decoration: const BoxDecoration(
                                    color: Colors.red,
                                    shape: BoxShape.circle,
                                  ),
                                  constraints: const BoxConstraints(
                                    minWidth: 8,
                                    minHeight: 8,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        onPressed: () {
                          _openFilterDrawer(context);
                        },
                        tooltip: 'filter'.tr(),
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.refresh,
                          color: _isLoading
                              ? Colors.grey
                              : AppTheme.primaryColor,
                        ),
                        tooltip: 'refresh'.tr(),
                        onPressed: _isLoading ? null : _refreshProductsFromAPI,
                      ),
                    ],
                  ),
                  // Selector de tipo de vista
                  Row(
                    children: [
                      _buildViewTypeButton(
                        icon: Icons.view_list,
                        label: 'list'.tr(),
                        viewType: ProductViewType.lista,
                      ),
                      const SizedBox(width: 8),
                      _buildViewTypeButton(
                        icon: Icons.grid_view,
                        label: 'grid'.tr(),
                        viewType: ProductViewType.grid,
                      ),
                      const SizedBox(width: 8),
                      _buildViewTypeButton(
                        icon: Icons.view_module,
                        label: 'card'.tr(),
                        viewType: ProductViewType.card,
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
        // Products content
        Expanded(
          child: _buildProductsBody(),
        ),
        // Una sola línea: items + show more + total
        _buildProductsBottomBar(),
      ],
    );
  }

  int get _cartUniqueCount => _cartItems.length;

  int get _cartTotalQuantity {
    var total = 0;
    for (final item in _cartItems.values) {
      total += (item['quantity'] as int?) ?? 1;
    }
    return total;
  }

  double get _cartSubtotal {
    var total = 0.0;
    for (final item in _cartItems.values) {
      final qty = (item['quantity'] as int?) ?? 1;
      final product = item['product'];
      if (product is! Map) continue;
      final map = Map<String, dynamic>.from(product);
      total += _safeDouble(map['sale_price'] ?? map['price']) * qty;
    }
    return total;
  }

  /// Misma línea: resumen corto del carrito + espacio + Show more (aparte).
  Widget _buildProductsBottomBar() {
    final hasCart = _cartProductIds.isNotEmpty;
    final hasMore =
        _displayedProductsCount < _products.length || _hasMoreProducts;
    final canShowLess = _displayedProductsCount > _pageSize;
    if (!hasCart && !hasMore && !canShowLess) {
      return const SizedBox.shrink();
    }

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
        child: Row(
          children: [
            if (hasCart)
              Flexible(
                child: Material(
                  color: AppTheme.primaryColor,
                  elevation: 4,
                  shadowColor: Colors.black.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(22),
                  child: InkWell(
                    onTap: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (context) => const CartFormScreen(),
                        ),
                      );
                      if (mounted) await _loadCartItems();
                    },
                    borderRadius: BorderRadius.circular(22),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.shopping_cart_outlined,
                            color: Colors.white,
                            size: 18,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'cart_sku_qty'.tr(args: [
                                '$_cartUniqueCount',
                                '$_cartTotalQuantity',
                              ]),
                              style: GoogleFonts.inter(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            NumberFormatters.currency(_cartSubtotal),
                            style: GoogleFonts.inter(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right,
                            color: Colors.white,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (hasCart && (hasMore || canShowLess)) const SizedBox(width: 10),
            if (canShowLess)
              _buildShowMoreButton(
                label: 'show_less'.tr(),
                icon: Icons.expand_less,
                onTap: _isLoadingMore ? null : _showLessProducts,
              ),
            if (canShowLess && hasMore) const SizedBox(width: 8),
            if (hasMore)
              _buildShowMoreButton(
                label: 'show_more'.tr(),
                icon: Icons.expand_more,
                loading: _isLoadingMore,
                onTap: _isLoadingMore ? null : _showMoreProducts,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildShowMoreButton({
    required String label,
    required IconData icon,
    VoidCallback? onTap,
    bool loading = false,
  }) {
    return Material(
      color: AppTheme.primaryColor,
      elevation: 3,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (loading)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              else
                Icon(icon, size: 16, color: Colors.white),
              const SizedBox(width: 4),
              Text(
                label,
                style: GoogleFonts.inter(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openFilterDrawer(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.85,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (context, scrollController) => Container(
          decoration: BoxDecoration(
            color: Colors.grey[50],
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: _buildFilterDrawer(scrollController),
        ),
      ),
    );
  }

  Widget _buildFilterDrawer(ScrollController scrollController) {
    return SafeArea(
      child: Column(
        children: [
          // Handle bar
          Container(
            margin: const EdgeInsets.only(top: 8, bottom: 4),
            width: 36,
            height: 3,
            decoration: BoxDecoration(
              color: Colors.grey[400],
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          // Header del drawer
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Text(
                  'filter'.tr(),
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey[900],
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: _clearFilters,
                  style: TextButton.styleFrom(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    'clear_filters'.tr(),
                    style: TextStyle(
                      color: AppTheme.primaryColor,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close, color: Colors.grey[600], size: 22),
                  onPressed: () => Navigator.of(context).pop(),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
          ),
          // Contenido del filtro
          Expanded(
            child: ListView(
              controller: scrollController,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              children: [
                // Filtro por Categorías
                _buildCategoryFilter(),
                const SizedBox(height: 16),
                // Filtro por Precio
                _buildPriceFilter(),
                const SizedBox(height: 16),
                // Filtro por Stock
                _buildStockFilter(),
                const SizedBox(height: 12),
              ],
            ),
          ),
          // Botón aplicar
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border(
                top: BorderSide(color: Colors.grey[200]!),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      side: BorderSide(color: Colors.grey[300]!),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      'cancel'.tr(),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: Colors.grey[700],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                      _applyFilters();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryColor,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      'apply_filters'.tr(),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Carrusel horizontal: scroll-spy al listar; tap = filtrar por categoría.
  Widget _buildCategoriesCarousel() {
    if (_isLoadingCategories && _availableCategories.isEmpty) {
      return const SizedBox(
        height: 40,
        child: Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (_availableCategories.isEmpty) {
      return const SizedBox.shrink();
    }

    // Con filtro activo: chip seleccionado = filtro. Sin filtro: spy por scroll.
    final filtering = _selectedCategories.isNotEmpty;
    final showAll = !filtering && _spyCategoryId == null;

    return SizedBox(
      height: 40,
      child: ListView.separated(
        controller: _categoryChipScrollController,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 2),
        itemCount: _availableCategories.length + 1,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          if (index == 0) {
            return KeyedSubtree(
              key: _allCategoryChipKey,
              child: _buildCategoryChip(
                label: 'todos'.tr(),
                selected: showAll,
                onTap: () {
                  if (filtering) {
                    _filterByCategory(null);
                  } else {
                    _scrollToProductsTop();
                  }
                },
              ),
            );
          }

          final category = _availableCategories[index - 1];
          final catId = category['cat_id'] as int? ?? 0;
          final name =
              (category['category_name'] as String? ?? '').trim();
          if (catId <= 0 || name.isEmpty) {
            return const SizedBox.shrink();
          }
          final selected = filtering
              ? (_selectedCategories.length == 1 &&
                  _selectedCategories.contains(catId))
              : _spyCategoryId == catId;

          return KeyedSubtree(
            key: _chipKeyForCategory(catId),
            child: _buildCategoryChip(
              label: name,
              selected: selected,
              onTap: () => _filterByCategory(catId),
            ),
          );
        },
      ),
    );
  }

  Widget _buildCategoryChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: selected ? AppTheme.primaryColor : Colors.white,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: selected
                  ? AppTheme.primaryColor
                  : const Color(0xFFD1D5DB),
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13,
              color: selected ? Colors.white : const Color(0xFF4B5563),
              height: 1.1,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryFilter() {
    final allSelected =
        _selectedCategories.length == _availableCategories.length &&
            _availableCategories.isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'categories'.tr(),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Colors.grey[900],
              ),
            ),
          ),
          if (_isLoadingCategories)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (_availableCategories.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: Text(
                  'no_categories_available'.tr(),
                  style: TextStyle(
                    color: Colors.grey[600],
                    fontSize: 14,
                  ),
                ),
              ),
            )
          else
            Column(
              children: [
                // Opción "Todos"
                _buildCategoryItem(
                  categoryId: -1,
                  categoryName: 'todos'.tr(),
                  imageBlob: null,
                  imageUrl: null,
                  isSelected: allSelected,
                  onTap: () {
                    setState(() {
                      if (allSelected) {
                        _selectedCategories.clear();
                      } else {
                        _selectedCategories = _availableCategories
                            .map((c) => c['cat_id'] as int)
                            .toSet();
                      }
                    });
                  },
                ),
                const Divider(height: 1),
                // Lista de categorías
                ..._availableCategories.map((category) {
                  final catId = category['cat_id'] as int;
                  final categoryName =
                      category['category_name'] as String? ?? '';
                  final imageBlob = category['image_blob'] as Uint8List?;
                  final imageUrl = category['imageurl'] as String?;
                  final isSelected = _selectedCategories.contains(catId);

                  return _buildCategoryItem(
                    categoryId: catId,
                    categoryName: categoryName,
                    imageBlob: imageBlob,
                    imageUrl: imageUrl,
                    isSelected: isSelected,
                    onTap: () {
                      setState(() {
                        if (isSelected) {
                          _selectedCategories.remove(catId);
                        } else {
                          _selectedCategories.add(catId);
                        }
                      });
                    },
                  );
                }),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildCategoryItem({
    required int categoryId,
    required String categoryName,
    required Uint8List? imageBlob,
    required String? imageUrl,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            // Checkbox
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected ? AppTheme.primaryColor : Colors.grey[400]!,
                  width: 2,
                ),
                color: isSelected ? AppTheme.primaryColor : Colors.transparent,
              ),
              child: isSelected
                  ? const Icon(
                      Icons.check,
                      size: 14,
                      color: Colors.white,
                    )
                  : null,
            ),
            const SizedBox(width: 12),
            // Imagen de categoría
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: Colors.grey[100],
                borderRadius: BorderRadius.circular(8),
              ),
              child: categoryId == -1
                  ? Icon(Icons.all_inclusive, color: Colors.grey[600], size: 24)
                  : _buildCategoryFilterImage(imageBlob, imageUrl),
            ),
            const SizedBox(width: 12),
            // Nombre
            Expanded(
              child: Text(
                categoryName,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: isSelected ? FontWeight.w500 : FontWeight.normal,
                  color: isSelected ? AppTheme.primaryColor : Colors.grey[800],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryFilterImage(Uint8List? imageBlob, String? imageUrl) {
    // Chrome/PWA: siempre desde URL de origen (sin descargar bytes).
    if (kIsWeb) {
      final url = WebOnlineMode.imageUrl(imageUrl);
      if (url.isNotEmpty) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.network(
            url,
            width: 40,
            height: 40,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) {
              return Icon(Icons.category, color: Colors.grey[400], size: 24);
            },
          ),
        );
      }
      return Icon(Icons.category, color: Colors.grey[400], size: 24);
    }

    if (imageBlob != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.memory(
          imageBlob,
          width: 40,
          height: 40,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) {
            return Icon(Icons.category, color: Colors.grey[400], size: 24);
          },
        ),
      );
    }

    if (imageUrl != null && imageUrl.isNotEmpty) {
      return FutureBuilder<Uint8List?>(
        future: Apis.instance.getImage(imageUrl),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation<Color>(AppTheme.primaryColor),
                ),
              ),
            );
          }

          if (snapshot.hasData && snapshot.data != null) {
            return ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.memory(
                snapshot.data!,
                width: 40,
                height: 40,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return Icon(Icons.category,
                      color: Colors.grey[400], size: 24);
                },
              ),
            );
          }

          return Icon(Icons.category, color: Colors.grey[400], size: 24);
        },
      );
    }

    return Icon(Icons.category, color: Colors.grey[400], size: 24);
  }

  Widget _buildPriceFilter() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'price_range'.tr(),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Colors.grey[900],
              ),
            ),
          ),
          // Slider de rango de precio
          RangeSlider(
            values: RangeValues(_minPrice, _maxPrice),
            min: 0.0,
            max: 10000.0,
            divisions: 100,
            activeColor: AppTheme.primaryColor,
            inactiveColor: Colors.grey[200],
            labels: RangeLabels(
              '\$${_minPrice.toStringAsFixed(0)}',
              '\$${_maxPrice.toStringAsFixed(0)}',
            ),
            onChanged: (RangeValues values) {
              setState(() {
                _minPrice = values.start;
                _maxPrice = values.end;
              });
            },
          ),
          const SizedBox(height: 12),
          // Campos de entrada
          Row(
            children: [
              Expanded(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.grey[50],
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.grey[300]!),
                  ),
                  child: TextField(
                    decoration: InputDecoration(
                      labelText: 'min_price'.tr(),
                      prefixText: '\$ ',
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                      labelStyle:
                          TextStyle(color: Colors.grey[600], fontSize: 13),
                    ),
                    keyboardType: TextInputType.number,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                    onChanged: (value) {
                      final price = double.tryParse(value) ?? 0.0;
                      setState(() {
                        _minPrice = price;
                        if (_minPrice > _maxPrice) {
                          _maxPrice = _minPrice;
                        }
                      });
                    },
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.grey[50],
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.grey[300]!),
                  ),
                  child: TextField(
                    decoration: InputDecoration(
                      labelText: 'max_price'.tr(),
                      prefixText: '\$ ',
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                      labelStyle:
                          TextStyle(color: Colors.grey[600], fontSize: 13),
                    ),
                    keyboardType: TextInputType.number,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                    onChanged: (value) {
                      final price = double.tryParse(value) ?? 10000.0;
                      setState(() {
                        _maxPrice = price;
                        if (_maxPrice < _minPrice) {
                          _minPrice = _maxPrice;
                        }
                      });
                    },
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStockFilter() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'stock_range'.tr(),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Colors.grey[900],
              ),
            ),
          ),
          // Slider de rango de stock
          RangeSlider(
            values: RangeValues(_minStock, _maxStock),
            min: 0.0,
            max: 1000.0,
            divisions: 100,
            activeColor: AppTheme.primaryColor,
            inactiveColor: Colors.grey[200],
            labels: RangeLabels(
              _minStock.toStringAsFixed(0),
              _maxStock.toStringAsFixed(0),
            ),
            onChanged: (RangeValues values) {
              setState(() {
                _minStock = values.start;
                _maxStock = values.end;
              });
            },
          ),
          const SizedBox(height: 12),
          // Campos de entrada
          Row(
            children: [
              Expanded(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.grey[50],
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.grey[300]!),
                  ),
                  child: TextField(
                    decoration: InputDecoration(
                      labelText: 'min_stock'.tr(),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                      labelStyle:
                          TextStyle(color: Colors.grey[600], fontSize: 13),
                    ),
                    keyboardType: TextInputType.number,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                    onChanged: (value) {
                      final stock = double.tryParse(value) ?? 0.0;
                      setState(() {
                        _minStock = stock;
                        if (_minStock > _maxStock) {
                          _maxStock = _minStock;
                        }
                      });
                    },
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.grey[50],
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.grey[300]!),
                  ),
                  child: TextField(
                    decoration: InputDecoration(
                      labelText: 'max_stock'.tr(),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                      labelStyle:
                          TextStyle(color: Colors.grey[600], fontSize: 13),
                    ),
                    keyboardType: TextInputType.number,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                    onChanged: (value) {
                      final stock = double.tryParse(value) ?? 1000.0;
                      setState(() {
                        _maxStock = stock;
                        if (_maxStock < _minStock) {
                          _minStock = _maxStock;
                        }
                      });
                    },
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _clearFilters() {
    setState(() {
      _selectedCategories.clear();
      _minPrice = 0.0;
      _maxPrice = 10000.0;
      _minStock = 0.0;
      _maxStock = 1000.0;
    });
  }

  void _applyFilters() {
    // Aplicar filtros desde BD local
    _loadProducts(reset: true);
  }

  Widget _buildViewTypeButton({
    required IconData icon,
    required String label,
    required ProductViewType viewType,
  }) {
    final isSelected = _viewType == viewType;
    return InkWell(
      onTap: () {
        setState(() {
          _viewType = viewType;
        });
      },
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? AppTheme.primaryColor : Colors.grey[200],
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 18,
              color: isSelected ? Colors.white : Colors.grey[700],
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isSelected ? Colors.white : Colors.grey[700],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProductsBody() {
    if (_isLoading && _products.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    // Solo pantalla de error si no hay nada que mostrar.
    if (_errorMessage != null && _products.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline,
              size: 64,
              color: Colors.red[300],
            ),
            const SizedBox(height: 16),
            Text(
              'error_loading_products'.tr(),
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: Colors.red[700],
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              _errorMessage!.contains('user_not_authenticated')
                  ? 'user_not_authenticated'.tr()
                  : _errorMessage!,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Colors.red[600],
                  ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _refreshProductsFromAPI,
              icon: const Icon(Icons.refresh),
              label: Text('retry'.tr()),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red[600],
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      );
    }

    if (_products.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.inventory_outlined,
              size: 64,
              color: Colors.grey[400],
            ),
            const SizedBox(height: 16),
            Text(
              'no_products_available'.tr(),
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: Colors.grey[600],
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              'products_will_appear'.tr(),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Colors.grey[500],
                  ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _refreshProductsFromAPI,
              icon: const Icon(Icons.refresh),
              label: Text('update'.tr()),
            ),
          ],
        ),
      );
    }

    // Los productos ya están filtrados por la búsqueda en la base de datos
    final filteredProducts = _products;

    if (filteredProducts.isEmpty && _searchQuery.isNotEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.search_off,
              size: 64,
              color: Colors.grey[400],
            ),
            const SizedBox(height: 16),
            Text(
              'no_search_results'.tr(),
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: Colors.grey[600],
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              'try_different_search'.tr(),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Colors.grey[500],
                  ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    // Mostrar productos según el tipo de vista seleccionado
    switch (_viewType) {
      case ProductViewType.lista:
        return _buildListView(filteredProducts);
      case ProductViewType.grid:
        return _buildGridView(filteredProducts);
      case ProductViewType.card:
        return _buildCardView(filteredProducts);
    }
  }

  // Helpers para conversión segura de tipos
  int _safeInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is double) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }

  String _safeString(dynamic value) {
    if (value == null) return '';
    if (value is String) return value;
    if (value is int) return value.toString();
    if (value is double) return value.toString();
    return value.toString();
  }

  double _safeDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0.0;
    return 0.0;
  }

  /// Construye el card con información del cliente seleccionado

  /// En la pantalla de productos el precio mostrado se calcula con los campos
  /// del grupo del cliente: percentage_on_price y percent_price_amount.
  /// - Si percentage_on_price contiene "increase" -> precio = original * (1 + percent_price_amount/100)
  /// - Si percentage_on_price contiene "decrease" -> precio = original * (1 - percent_price_amount/100)
  /// - En otro caso se mantiene el precio original.
  double _calculateAdjustedPrice(double originalPrice) {
    if (_customerGroup == null) return originalPrice;

    final percentageOnPrice =
        _customerGroup!.percentageOnPrice?.toLowerCase() ?? '';
    final percentPriceAmount =
        double.tryParse(_customerGroup!.percentPriceAmount ?? '0') ?? 0.0;

    if (percentPriceAmount == 0.0) return originalPrice;

    if (percentageOnPrice.contains('increase')) {
      return originalPrice * (1 + (percentPriceAmount / 100));
    }
    if (percentageOnPrice.contains('decrease')) {
      return originalPrice * (1 - (percentPriceAmount / 100));
    }

    return originalPrice;
  }

  /// Primer string no vacío entre varias claves (evita `name: ''` sin fallback).
  String _firstNonEmptyString(
    Map<String, dynamic> map,
    List<String> keys, {
    String fallback = '',
  }) {
    for (final key in keys) {
      final v = _safeString(map[key]);
      if (v.isNotEmpty) return v;
    }
    return fallback;
  }

  // Obtener datos del producto de forma segura
  Map<String, dynamic> _getProductData(Map<String, dynamic> product) {
    final proId = _safeInt(product['pro_id'] ?? product['id']);
    final sku = _firstNonEmptyString(
      product,
      ['sku', 'SKU'],
      fallback: 'N/A',
    );
    final barcode = _firstNonEmptyString(
      product,
      ['barcode', 'bar_code', 'Barcode', 'ean', 'upc'],
      fallback: '',
    );
    final productName = _firstNonEmptyString(
      product,
      [
        'name',
        'product_name',
        'Name',
        'title',
        'product_title',
        'descriptions',
        'description',
      ],
      fallback: sku != 'N/A' ? sku : 'Producto',
    );
    final originalPrice =
        _safeDouble(product['sale_price'] ?? product['price']);
    // En pantalla de productos: precio según percentage_on_price y percent_price_amount del grupo
    final adjustedPrice = _calculateAdjustedPrice(originalPrice);
    // Stock negativo → mostrar 0 (no afecta BD).
    final stockRaw = _safeDouble(product['stock'] ?? 0);
    final stock = stockRaw < 0 ? 0.0 : stockRaw;
    final unitType = _safeString(product['unit_type'] ?? '');
    final minimumStockRaw = _safeDouble(product['minimum_stock'] ?? 1);
    final minimumStock =
        minimumStockRaw == 0 ? 1 : minimumStockRaw; // MOQ por defecto 1 si es 0
    final rawBlob = product['image_blob'];
    Uint8List? imageBlob;
    if (rawBlob is Uint8List && !Apis.isPlaceholderImageBytes(rawBlob)) {
      imageBlob = rawBlob;
    } else if (rawBlob is List<int>) {
      final bytes = Uint8List.fromList(rawBlob);
      if (!Apis.isPlaceholderImageBytes(bytes)) imageBlob = bytes;
    }
    // URL/uuid: imgURL → Img → default_image_id → simgURL.
    // En servidor Img suele estar vacío; la foto está en default_image_id.
    String imageUrl = _safeString(
      product['imgURL'] ??
          product['img_url'] ??
          product['Img'] ??
          product['img'] ??
          product['default_image_id'] ??
          product['defaultImageId'] ??
          product['simgURL'] ??
          product['simg_url'] ??
          '',
    );
    if (imageUrl.isEmpty) {
      for (final e in product.entries) {
        final k = e.key.toString().toLowerCase();
        if (k != 'imgurl' &&
            k != 'img_url' &&
            k != 'img' &&
            k != 'simgurl' &&
            k != 'simg_url' &&
            k != 'default_image_id' &&
            k != 'defaultimageid') {
          continue;
        }
        final v = e.value?.toString().trim() ?? '';
        if (v.isNotEmpty && v.toLowerCase() != 'null') {
          imageUrl = v;
          break;
        }
      }
    }
    // Chrome/PWA: si no hay uuid local, usar endpoint público por pro_id.
    if (imageUrl.isEmpty && kIsWeb && proId > 0) {
      imageUrl = WebOnlineMode.productImageUrl(proId);
    }
    final costPrice = _safeDouble(
      product['purchase_price'] ?? product['cost'] ?? product['cost_price'],
    );

    return {
      'proId': proId,
      'sku': sku,
      'name': productName,
      'price': adjustedPrice, // Usar precio ajustado
      'originalPrice':
          originalPrice, // Guardar precio original por si se necesita
      'costPrice': costPrice,
      'stock': stock,
      'unitType': unitType,
      'minimumStock': minimumStock,
      'imageBlob': imageBlob,
      'imageUrl': imageUrl,
      'status': _safeInt(product['status'] ?? 1),
      'barcode': barcode,
    };
  }

  /// Badge sobre la foto: código de barras (si existe).
  Widget _buildProductBarcodeBadge(
    Map<String, dynamic> data, {
    double fontSize = 10,
    EdgeInsetsGeometry padding =
        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
  }) {
    final code = (data['barcode']?.toString() ?? '').trim();
    if (code.isEmpty) return const SizedBox.shrink();
    return Container(
      constraints: const BoxConstraints(maxWidth: 140),
      padding: padding,
      decoration: BoxDecoration(
        color: const Color(0xFF22C55E),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        code,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: Colors.white,
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          height: 1.1,
        ),
      ),
    );
  }

  /// Línea MOQ (+ stock) con icono de barcode si aplica; misma altura de texto.
  Widget _buildMoqLine({
    required String text,
    required Map<String, dynamic> data,
    TextStyle? style,
    Color? iconColor,
  }) {
    final hasBarcode = (data['barcode']?.toString() ?? '').trim().isNotEmpty;
    final effectiveStyle = (style ??
            TextStyle(
              color: Colors.grey[600],
              fontWeight: FontWeight.w600,
              fontSize: 11,
            ))
        .copyWith(height: 1.0);
    final fontSize = effectiveStyle.fontSize ?? 11;
    final color = iconColor ?? effectiveStyle.color ?? Colors.grey[600]!;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (hasBarcode) ...[
          Icon(
            CupertinoIcons.barcode,
            size: fontSize,
            color: color,
          ),
          SizedBox(width: fontSize * 0.3),
        ],
        Expanded(
          child: Text(
            text,
            style: effectiveStyle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildPurchaseStar(int proId, {double size = 22}) {
    final bought = _purchasedProductIds.contains(proId);
    final icon = Icon(
      bought ? Icons.star_rounded : Icons.star_outline_rounded,
      color: bought ? const Color(0xFFFBBF24) : Colors.grey[400],
      size: size,
    );
    if (!bought) return icon;
    return GestureDetector(
      onTap: () => _showProductPurchaseHistoryModal(proId),
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: icon,
      ),
    );
  }

  Future<void> _showProductPurchaseHistoryModal(int proId) async {
    final customerId =
        _selectedCustomer?.customerId ?? GlobalVariables().tempCustomerId ?? 0;
    if (customerId <= 0) return;

    Map<String, dynamic>? product;
    for (final p in _products) {
      final id = p['pro_id'] is int
          ? p['pro_id'] as int
          : int.tryParse('${p['pro_id']}') ?? 0;
      if (id == proId) {
        product = p;
        break;
      }
    }
    final title = (product?['name'] ?? product?['sku'] ?? 'SKU $proId')
        .toString()
        .trim();

    final lines = await Apis.instance.getProductPurchaseHistoryLines(
      customerId: customerId,
      productId: proId,
    );
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        final maxH = MediaQuery.sizeOf(ctx).height * 0.7;
        return SafeArea(
          child: SizedBox(
            height: maxH,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
                  child: Row(
                    children: [
                      const Icon(Icons.star_rounded, color: Color(0xFFFBBF24)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'purchase_history'.tr(),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 17,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.grey[700],
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const Divider(height: 1),
                Expanded(
                  child: lines.isEmpty
                      ? Center(child: Text('no_purchase_history'.tr()))
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                          itemCount: lines.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final row = lines[index];
                            final orderNo =
                                (row['order_number']?.toString() ?? '').trim();
                            final orderId = row['order_id'];
                            final qty = double.tryParse('${row['qty']}') ?? 0;
                            final price =
                                double.tryParse('${row['unit_price']}') ?? 0;
                            final dateRaw =
                                (row['order_date']?.toString() ?? '').trim();
                            String dateLabel = dateRaw;
                            final parsed = DateTime.tryParse(dateRaw);
                            if (parsed != null) {
                              dateLabel = DateFormat(
                                'dd MMM yyyy',
                                context.locale.toString(),
                              ).format(parsed.toLocal());
                            }
                            return Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF9FAFB),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(0xFFE5E7EB),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    orderNo.isNotEmpty
                                        ? orderNo
                                        : '${'order'.tr()} #$orderId',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    dateLabel.isEmpty ? '-' : dateLabel,
                                    style: TextStyle(
                                      color: Colors.grey[600],
                                      fontSize: 12,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Text(
                                        '${'quantity'.tr()}: ${qty.toStringAsFixed(qty % 1 == 0 ? 0 : 2)}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                        ),
                                      ),
                                      const Spacer(),
                                      Text(
                                        NumberFormatters.currency(price),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 14,
                                          color: AppTheme.primaryColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showCostPriceToast(Map<String, dynamic> data) {
    final cost = (data['costPrice'] as double?) ?? 0.0;
    final sku = (data['sku'] as String?) ?? '';
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          sku.isNotEmpty
              ? '${'cost_price'.tr()} ($sku): ${NumberFormatters.currency(cost)}'
              : '${'cost_price'.tr()}: ${NumberFormatters.currency(cost)}',
        ),
        backgroundColor: AppTheme.secondaryColor,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  /// SKU / descripción: doble toque → toast con precio de costo.
  Widget _doubleTapCostText({
    required Map<String, dynamic> data,
    required Widget child,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onDoubleTap: () => _showCostPriceToast(data),
      child: child,
    );
  }

  // Vista de Lista
  Widget _buildListView(List<Map<String, dynamic>> products) {
    final displayedProducts = products.take(_displayedProductsCount).toList();

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: displayedProducts.length,
      itemBuilder: (context, index) {
        final product = displayedProducts[index];
        final data = _getProductData(product);
        return _buildListItem(data);
      },
    );
  }

  /// Columnas del grid según ancho + orientación.
  int _gridCrossAxisCount(Size size) {
    final w = size.width;
    final landscape = w > size.height;
    if (landscape) {
      if (w >= 1200) return 5;
      if (w >= 900) return 4;
      if (w >= 700) return 3;
      return 2;
    }
    if (w >= 900) return 4;
    if (w >= 600) return 3;
    return 2;
  }

  // Vista de Grid
  Widget _buildGridView(List<Map<String, dynamic>> products) {
    final displayedProducts = products.take(_displayedProductsCount).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final size = MediaQuery.sizeOf(context);
        final isTablet = size.width >= 600;
        final crossAxisCount = _gridCrossAxisCount(size);
        final hPad = isTablet ? 20.0 : 16.0;
        final spacing = isTablet ? 14.0 : 12.0;
        final cellWidth =
            (constraints.maxWidth - hPad * 2 - spacing * (crossAxisCount - 1)) /
                crossAxisCount;
        // Celular: un poco más alto para el stepper del carrito (evita overflow).
        // Tablet: sin cambios.
        final mainAxisExtent = isTablet
            ? (cellWidth / 0.72).clamp(280.0, 420.0)
            : (cellWidth / 0.66).clamp(300.0, 420.0);

        // Guardar métricas para el scroll-spy (índice visible).
        _gridCols = crossAxisCount;
        _gridMainAxisExtent = mainAxisExtent;
        _gridMainSpacing = spacing;
        _gridHPad = hPad;

        return GridView.builder(
          key: ValueKey(
              'grid_${size.width.round()}x${size.height.round()}_$crossAxisCount'),
          controller: _scrollController,
          padding: EdgeInsets.symmetric(horizontal: hPad),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: spacing,
            mainAxisSpacing: spacing,
            mainAxisExtent: mainAxisExtent,
          ),
          itemCount: displayedProducts.length,
          itemBuilder: (context, index) {
            final product = displayedProducts[index];
            final data = _getProductData(product);
            return _buildGridItem(data);
          },
        );
      },
    );
  }

  // Vista de Card
  Widget _buildCardView(List<Map<String, dynamic>> products) {
    final displayedProducts = products.take(_displayedProductsCount).toList();

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: displayedProducts.length,
      itemBuilder: (context, index) {
        final product = displayedProducts[index];
        final data = _getProductData(product);
        return _buildCardItem(data);
      },
    );
  }

  // Item de Lista
  Widget _buildListItem(Map<String, dynamic> data) {
    final proId = data['proId'] as int;
    final sku = data['sku'] as String;
    final name = data['name'] as String;
    final price = data['price'] as double;
    final stock = data['stock'] as double;
    final imageBlob = data['imageBlob'] as Uint8List?;
    final imageUrl = data['imageUrl'] as String?;
    final color = _getProductColor(proId);
    final isTablet = MediaQuery.sizeOf(context).width >= 600;
    // ~25–30% del ancho de fila en tablet; fijo y legible en móvil
    final imageSize = isTablet ? 112.0 : 96.0;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withValues(alpha: 0.1),
            spreadRadius: 1,
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Foto estilo catálogo: cuadrado, borde gris, producto centrado + badge
          SizedBox(
            width: imageSize,
            height: imageSize,
            child: Stack(
              children: [
                _buildProductImage(
                  imageBlob,
                  imageUrl,
                  color,
                  proId: proId,
                  width: imageSize,
                  height: imageSize,
                  borderRadius: BorderRadius.circular(12),
                  padding: const EdgeInsets.all(10),
                  backgroundColor: Colors.white,
                  borderColor: const Color(0xFF9CA3AF),
                  borderWidth: 1.2,
                ),
                Positioned(
                  top: 6,
                  left: 6,
                  child: _buildProductBarcodeBadge(
                    data,
                    fontSize: 9,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 7, vertical: 3),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          // Información
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _doubleTapCostText(
                        data: data,
                        child: Text(
                          name,
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.secondaryColor,
                                  ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    _buildPurchaseStar(proId, size: 22),
                  ],
                ),
                const SizedBox(height: 4),
                _doubleTapCostText(
                  data: data,
                  child: Text(
                    'SKU: $sku',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Colors.grey[600],
                        ),
                  ),
                ),
                const SizedBox(height: 4),
                if (data['unitType'] != null &&
                    (data['unitType'] as String).isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '${'unit_type'.tr()}: ${data['unitType']}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Colors.grey[600],
                            fontSize: 11,
                          ),
                    ),
                  ),
                Builder(
                  builder: (context) {
                    final minimumStockValue = data['minimumStock'];
                    int moqRaw = 1;
                    if (minimumStockValue != null) {
                      if (minimumStockValue is int) {
                        moqRaw = minimumStockValue;
                      } else if (minimumStockValue is double) {
                        moqRaw = minimumStockValue.toInt();
                      } else {
                        moqRaw =
                            int.tryParse(minimumStockValue.toString()) ?? 1;
                      }
                    }
                    final moq = moqRaw == 0 ? 1 : moqRaw;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: _buildMoqLine(
                        text: 'MOQ: $moq',
                        data: data,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Colors.grey[600],
                              fontSize: 11,
                            ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.inventory_2,
                          size: 16,
                          color: stock > 0 ? AppTheme.successColor : Colors.red,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Stock: ${stock.toInt()}',
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: stock > 0
                                        ? AppTheme.successColor
                                        : Colors.red,
                                    fontWeight: FontWeight.w600,
                                  ),
                        ),
                      ],
                    ),
                    Text(
                      NumberFormatters.currency(price),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: AppTheme.successColor,
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _buildCartButtons(proId, data),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Item de Grid (estilo catálogo: Enabled + cart overlay)
  Widget _buildGridItem(Map<String, dynamic> data) {
    final proId = data['proId'] as int;
    final sku = data['sku'] as String;
    final name = data['name'] as String;
    final price = data['price'] as double;
    final stock = data['stock'] as double;
    final imageBlob = data['imageBlob'] as Uint8List?;
    final imageUrl = data['imageUrl'] as String?;
    final color = _getProductColor(proId);
    // Solo celular: 1 línea (evita overflow). Tablet sin cambios (2 líneas).
    final isPhone = MediaQuery.sizeOf(context).width < 600;
    final nameMaxLines = isPhone ? 1 : 2;

    final minimumStockValue = data['minimumStock'];
    int moqRaw = 1;
    if (minimumStockValue != null) {
      if (minimumStockValue is int) {
        moqRaw = minimumStockValue;
      } else if (minimumStockValue is double) {
        moqRaw = minimumStockValue.toInt();
      } else {
        moqRaw = int.tryParse(minimumStockValue.toString()) ?? 1;
      }
    }
    final moq = moqRaw == 0 ? 1 : moqRaw;
    final displayName =
        name.trim().isNotEmpty ? name.trim() : (sku != 'N/A' ? sku : 'Producto');

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE5E7EB)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Imagen compacta (no se estira en tablets)
          AspectRatio(
            aspectRatio: 1.4,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Positioned.fill(
                  child: _buildProductImage(
                    imageBlob,
                    imageUrl,
                    color,
                    proId: proId,
                    borderRadius: BorderRadius.zero,
                    padding: const EdgeInsets.all(6),
                  ),
                ),
                Positioned(
                  top: 8,
                  left: 8,
                  child: _buildProductBarcodeBadge(data, fontSize: 10),
                ),
                Positioned(
                  top: 6,
                  right: 6,
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.9),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.08),
                          blurRadius: 4,
                        ),
                      ],
                    ),
                    child: _buildPurchaseStar(proId, size: 20),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                10,
                isPhone ? 6 : 8,
                10,
                isPhone ? 6 : 8,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Nombre: celular 1 línea; tablet 2 líneas
                  _doubleTapCostText(
                    data: data,
                    child: Text(
                      displayName,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppTheme.secondaryColor,
                        fontSize: isPhone ? 12 : 13,
                        height: 1.15,
                      ),
                      maxLines: nameMaxLines,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  SizedBox(height: isPhone ? 1 : 2),
                  _doubleTapCostText(
                    data: data,
                    child: Text(
                      'SKU: $sku',
                      style: const TextStyle(
                        color: AppTheme.primaryColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  SizedBox(height: isPhone ? 2 : 4),
                  Text(
                    NumberFormatters.currency(price),
                    style: TextStyle(
                      color: AppTheme.secondaryColor,
                      fontWeight: FontWeight.w800,
                      fontSize: isPhone ? 15 : 16,
                    ),
                  ),
                  _buildMoqLine(
                    text:
                        'MOQ $moq · ${'stock'.tr()}: ${stock.toStringAsFixed(0)}',
                    data: data,
                    style: TextStyle(
                      color: Colors.grey[600],
                      fontWeight: FontWeight.w600,
                      fontSize: 11,
                    ),
                  ),
                  const Spacer(),
                  _buildCartButtons(proId, data, compact: isPhone),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Controles del carrito (compactos / profesionales):
  /// - Sin cantidad: solo carrito+ (sin notas)
  /// - Con cantidad: notas + stepper + borrar
  /// [compact]=true solo en celular (Grid) para evitar overflow con stepper.
  Widget _buildCartButtons(
    int proId,
    Map<String, dynamic> data, {
    bool compact = false,
  }) {
    final isInCart = _cartProductIds.contains(proId);
    final cartItem = _cartItems[proId];
    final quantity = cartItem?['quantity'] as int? ?? 1;
    final notes = (cartItem?['notes'] as String?)?.trim() ?? '';
    final notesCount = notes.isEmpty ? 0 : 1;

    final minimumStockValue = data['minimumStock'];
    int moqRaw = 1;
    if (minimumStockValue != null) {
      if (minimumStockValue is int) {
        moqRaw = minimumStockValue;
      } else if (minimumStockValue is double) {
        moqRaw = minimumStockValue.toInt();
      } else {
        moqRaw = int.tryParse(minimumStockValue.toString()) ?? 1;
      }
    }
    final moq = moqRaw == 0 ? 1 : moqRaw;
    final price = (data['price'] as double?) ?? 0.0;

    // Celular (Grid): botones más chicos para que quepa en 2 columnas
    final barH = compact ? 26.0 : 30.0;
    final btn = compact ? 22.0 : 28.0;
    final iconSz = compact ? 13.0 : 15.0;
    final stepH = compact ? 22.0 : 24.0;
    final stepBtnW = compact ? 22.0 : 26.0;
    final stepMinW = compact ? 70.0 : 88.0;
    final stepMaxW = compact ? 92.0 : 110.0;

    Widget chatButton({required bool onOverlay}) {
      return Material(
        color: onOverlay ? Colors.transparent : AppTheme.primaryColor,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: () => _showNotesDialog(proId, cartItem?['notes'] as String?),
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            width: btn,
            height: btn,
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                Icon(
                  Icons.chat_bubble_outline,
                  size: iconSz,
                  color: Colors.white,
                ),
                if (onOverlay)
                  Positioned(
                    right: -2,
                    top: -2,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 3, vertical: 0.5),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryColor,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      constraints: const BoxConstraints(minWidth: 12),
                      child: Text(
                        '$notesCount',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 8,
                          fontWeight: FontWeight.w700,
                          height: 1.1,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    Widget cartPlusButton({VoidCallback? onTap}) {
      return Material(
        color: AppTheme.primaryColor,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            width: btn,
            height: btn,
            child: Icon(
              Icons.add_shopping_cart,
              size: iconSz,
              color: Colors.white,
            ),
          ),
        ),
      );
    }

    Widget deleteQtyButton() {
      return Material(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: () => _removeFromCart(proId),
          borderRadius: BorderRadius.circular(8),
          child: Container(
            width: btn,
            height: btn,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white54, width: 0.8),
            ),
            child: Icon(
              Icons.delete_outline,
              size: iconSz,
              color: Colors.white,
            ),
          ),
        ),
      );
    }

    Future<void> addByMoq() async {
      if (price <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('no_zero_price_product'.tr()),
            backgroundColor: Colors.orange,
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
      await _addToCart(proId, quantity: moq);
    }

    if (!isInCart || quantity <= 0) {
      // Notas solo con cantidad pedida.
      return Row(
        children: [
          const Spacer(),
          cartPlusButton(onTap: addByMoq),
        ],
      );
    }

    final stepper = Container(
      height: stepH,
      constraints: BoxConstraints(minWidth: stepMinW, maxWidth: stepMaxW),
      decoration: BoxDecoration(
        color: const Color(0xFFE5E7EB),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: () => _adjustCartQuantity(proId, quantity - 1, moq),
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              width: stepBtnW,
              height: stepH,
              child: Icon(Icons.remove,
                  size: compact ? 13 : 14, color: AppTheme.primaryColor),
            ),
          ),
          InkWell(
            onTap: () => _showSelectQuantitySheet(proId, quantity, moq),
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: compact ? 22 : 28),
              child: Text(
                '$quantity',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: compact ? 11 : 12,
                  color: AppTheme.secondaryColor,
                  height: 1.1,
                ),
              ),
            ),
          ),
          InkWell(
            onTap: () => _adjustCartQuantity(proId, quantity + 1, moq),
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              width: stepBtnW,
              height: stepH,
              child: Icon(Icons.add,
                  size: compact ? 13 : 14, color: AppTheme.primaryColor),
            ),
          ),
        ],
      ),
    );

    // Celular: chat + stepper + borrar (sin cart+; el + del stepper basta)
    // Tablet/Lista: incluye cart+ como antes
    return Container(
      height: barH,
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: compact ? 2 : 4),
      decoration: BoxDecoration(
        color: const Color(0xFF6B7280).withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.hardEdge,
      child: Row(
        children: [
          chatButton(onOverlay: true),
          SizedBox(width: compact ? 2 : 4),
          Expanded(
            child: Align(
              alignment: Alignment.center,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: stepper,
              ),
            ),
          ),
          SizedBox(width: compact ? 2 : 4),
          deleteQtyButton(),
          if (!compact) ...[
            const SizedBox(width: 4),
            cartPlusButton(onTap: addByMoq),
          ],
        ],
      ),
    );
  }

  /// Ajusta cantidad en carrito; si baja del MOQ, elimina el ítem.
  Future<void> _adjustCartQuantity(int proId, int newQty, int moq) async {
    if (newQty < moq) {
      await _removeFromCart(proId);
      return;
    }
    try {
      await CartHelper.updateQuantity(proId, newQty);
      await _loadCartItems();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${'error_updating_cart'.tr()}: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  /// Bottom sheet: rueda o stepper (+/-) según el switch.
  Future<void> _showSelectQuantitySheet(
    int proId,
    int currentQuantity,
    int moq,
  ) async {
    final moqFinal = moq == 0 ? 1 : moq;

    final result = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return _SelectQuantitySheet(
          initialQuantity: currentQuantity,
        );
      },
    );

    if (result == null || !mounted) return;

    if (result < moqFinal) {
      await _removeFromCart(proId);
      return;
    }

    try {
      await CartHelper.updateQuantity(proId, result);
      await _loadCartItems();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${'error_updating_cart'.tr()}: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  /// Muestra un diálogo elegante y compacto para editar la cantidad y notas
  Future<void> _showQuantityDialog(int proId, int currentQuantity, int moq,
      {required bool isInCart, double? unitPrice}) async {
    final moqFinal = moq == 0 ? 1 : moq; // MOQ por defecto 1 si es 0
    // Sin carrito: empezar en 0; el usuario elige la cantidad (mínimo MOQ al confirmar)
    final defaultValue = isInCart ? currentQuantity : 0;
    final quantityController =
        TextEditingController(text: defaultValue.toString());
    final notesController = TextEditingController(
        text: isInCart ? (_cartItems[proId]?['notes'] as String? ?? '') : '');
    int tempQuantity = defaultValue;

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 320),
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Header elegante
                Container(
                  padding: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: Colors.grey[200]!, width: 1),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.shopping_cart_outlined,
                          color: AppTheme.primaryColor,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'quantity'.tr(),
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.secondaryColor,
                              ),
                            ),
                            Text(
                              'MOQ: $moqFinal',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey[600],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                // Input de cantidad compacto y elegante
                Container(
                  decoration: BoxDecoration(
                    color: Colors.grey[50],
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.grey[200]!),
                  ),
                  child: Row(
                    children: [
                      // Botón -
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: () {
                            if (tempQuantity > moqFinal) {
                              setState(() {
                                tempQuantity--;
                                quantityController.text =
                                    tempQuantity.toString();
                              });
                            }
                          },
                          borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(16),
                            bottomLeft: Radius.circular(16),
                          ),
                          child: Container(
                            width: 48,
                            height: 56,
                            alignment: Alignment.center,
                            child: Icon(
                              Icons.remove,
                              color: tempQuantity <= moqFinal
                                  ? Colors.grey[400]
                                  : AppTheme.primaryColor,
                              size: 20,
                            ),
                          ),
                        ),
                      ),
                      // Input
                      Expanded(
                        child: TextField(
                          controller: quantityController,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.secondaryColor,
                          ),
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(vertical: 16),
                          ),
                          onChanged: (value) {
                            setState(() {
                              tempQuantity = int.tryParse(value) ?? moqFinal;
                            });
                          },
                        ),
                      ),
                      // Botón +
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: () {
                            setState(() {
                              tempQuantity++;
                              quantityController.text = tempQuantity.toString();
                            });
                          },
                          borderRadius: const BorderRadius.only(
                            topRight: Radius.circular(16),
                            bottomRight: Radius.circular(16),
                          ),
                          child: Container(
                            width: 48,
                            height: 56,
                            alignment: Alignment.center,
                            child: Icon(
                              Icons.add,
                              color: AppTheme.primaryColor,
                              size: 20,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                // Campo de notas elegante
                TextField(
                  controller: notesController,
                  decoration: InputDecoration(
                    labelText: 'notes'.tr(),
                    hintText: 'enter_notes'.tr(),
                    prefixIcon:
                        Icon(Icons.note_outlined, color: Colors.grey[600]),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.grey[300]!),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.grey[300]!),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide:
                          BorderSide(color: AppTheme.primaryColor, width: 2),
                    ),
                    filled: true,
                    fillColor: Colors.grey[50],
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                  ),
                  maxLines: 2,
                  style: const TextStyle(fontSize: 14),
                ),
                const SizedBox(height: 20),
                // Botones de acción compactos
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          side: BorderSide(color: Colors.grey[300]!),
                        ),
                        child: Text(
                          'cancel'.tr(),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey[700],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton(
                        onPressed: () {
                          final qty =
                              int.tryParse(quantityController.text) ?? moqFinal;
                          if (qty >= moqFinal) {
                            Navigator.of(context).pop({
                              'quantity': qty,
                              'notes': notesController.text.trim(),
                            });
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content:
                                    Text('La cantidad mínima es $moqFinal'),
                                backgroundColor: Colors.orange,
                                behavior: SnackBarBehavior.floating,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            );
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryColor,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 0,
                        ),
                        child: Text(
                          isInCart ? 'update'.tr() : 'add'.tr(),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (result != null) {
      final qty = result['quantity'] as int;
      final notes = result['notes'] as String?;

      if (qty <= 0) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('quantity_min_one'.tr()),
              backgroundColor: Colors.orange,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return;
      }
      if (!isInCart && (unitPrice == null || unitPrice <= 0)) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('no_zero_price_product'.tr()),
              backgroundColor: Colors.orange,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return;
      }

      if (isInCart) {
        await CartHelper.updateQuantity(proId, qty);
        if (notes != null && notes.isNotEmpty) {
          await CartHelper.updateNotes(proId, notes);
        }
        await _loadCartItems();
      } else {
        await CartHelper.addToCart(proId, quantity: qty);
        if (notes != null && notes.isNotEmpty) {
          await CartHelper.updateNotes(proId, notes);
        }
        await _loadCartItems();
      }
    }
  }

  /// Agrega un producto al carrito
  Future<void> _addToCart(int proId, {int quantity = 1}) async {
    try {
      await CartHelper.addToCart(proId, quantity: quantity);
      await _loadCartItems();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('product_added_to_cart'.tr()),
            duration: const Duration(seconds: 1),
            backgroundColor: AppTheme.successColor,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'error_adding_to_cart'.tr()}: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  /// Elimina un producto del carrito
  Future<void> _removeFromCart(int proId) async {
    try {
      await CartHelper.removeFromCart(proId);
      await _loadCartItems();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('product_removed_from_cart'.tr()),
            duration: const Duration(seconds: 1),
            backgroundColor: Colors.orange,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'error_removing_from_cart'.tr()}: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  /// Muestra un diálogo para agregar/editar notas
  Future<void> _showNotesDialog(int proId, String? currentNotes) async {
    final notesController = TextEditingController(text: currentNotes ?? '');

    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('notes'.tr()),
        content: TextField(
          controller: notesController,
          decoration: InputDecoration(
            hintText: 'enter_notes'.tr(),
            border: const OutlineInputBorder(),
          ),
          maxLines: 3,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('cancel'.tr()),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(notesController.text),
            child: Text('save'.tr()),
          ),
        ],
      ),
    );

    if (result != null) {
      try {
        await CartHelper.updateNotes(proId, result.isEmpty ? null : result);
        await _loadCartItems();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${'error_updating_notes'.tr()}: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  // Item de Card (tablet: 1 por línea, imagen grande sin deformar)
  Widget _buildCardItem(Map<String, dynamic> data) {
    final proId = data['proId'] as int;
    final sku = data['sku'] as String;
    final name = data['name'] as String;
    final price = data['price'] as double;
    final stock = data['stock'] as double;
    final imageBlob = data['imageBlob'] as Uint8List?;
    final imageUrl = data['imageUrl'] as String?;
    final color = _getProductColor(proId);
    final size = MediaQuery.sizeOf(context);
    final screenWidth = size.width;
    final isTablet = screenWidth >= 600;
    final landscape = screenWidth > size.height;
    // Tablet: imagen grande; en landscape limita altura para que quepa bien
    final imageHeight = isTablet
        ? (landscape
            ? (size.shortestSide * 0.55).clamp(220.0, 340.0)
            : (screenWidth - 32).clamp(320.0, 520.0))
        : (landscape ? 180.0 : 220.0);
    const metaRed = Color(0xFFB91C1C);

    int moq = 1;
    final minimumStockValue = data['minimumStock'];
    if (minimumStockValue != null) {
      if (minimumStockValue is int) {
        moq = minimumStockValue;
      } else if (minimumStockValue is double) {
        moq = minimumStockValue.toInt();
      } else {
        moq = int.tryParse(minimumStockValue.toString()) ?? 1;
      }
    }
    if (moq == 0) moq = 1;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: imageHeight,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                _buildProductImage(
                  imageBlob,
                  imageUrl,
                  color,
                  proId: proId,
                  width: double.infinity,
                  height: imageHeight,
                  borderRadius: BorderRadius.zero,
                  // Poco padding = la foto ocupa más sin deformarse (contain)
                  padding: EdgeInsets.all(isTablet ? 8 : 12),
                  backgroundColor: Colors.white,
                  borderColor: Colors.transparent,
                  borderWidth: 0,
                ),
                Positioned(
                  top: 12,
                  left: 12,
                  child: _buildProductBarcodeBadge(
                    data,
                    fontSize: 11,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                  ),
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: _buildPurchaseStar(proId, size: isTablet ? 28 : 24),
                ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0xFFE5E7EB)),
          Padding(
            padding: EdgeInsets.fromLTRB(
              isTablet ? 20 : 16,
              isTablet ? 16 : 14,
              isTablet ? 20 : 16,
              isTablet ? 18 : 14,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _doubleTapCostText(
                  data: data,
                  child: Text(
                    'SKU:$sku',
                    style: TextStyle(
                      color: metaRed,
                      fontWeight: FontWeight.w600,
                      fontSize: isTablet ? 14 : 12,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                _doubleTapCostText(
                  data: data,
                  child: Text(
                    name.toUpperCase(),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: isTablet ? 20 : 16,
                      color: const Color(0xFF111827),
                      height: 1.25,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                SizedBox(height: isTablet ? 10 : 8),
                Text(
                  NumberFormatters.currency(price),
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: isTablet ? 28 : 22,
                    color: const Color(0xFF111827),
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 6),
                _buildMoqLine(
                  text: 'MOQ $moq',
                  data: data,
                  iconColor: metaRed,
                  style: TextStyle(
                    color: metaRed,
                    fontWeight: FontWeight.w600,
                    fontSize: isTablet ? 14 : 12,
                  ),
                ),
                if (data['unitType'] != null &&
                    (data['unitType'] as String).isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    '${'unit_type'.tr()}: ${data['unitType']}',
                    style: TextStyle(
                      color: Colors.grey[600],
                      fontSize: isTablet ? 13 : 12,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: stock > 0
                            ? AppTheme.successColor.withValues(alpha: 0.1)
                            : Colors.red.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.inventory_2,
                            size: 16,
                            color:
                                stock > 0 ? AppTheme.successColor : Colors.red,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Stock: ${stock.toInt()}',
                            style: TextStyle(
                              color: stock > 0
                                  ? AppTheme.successColor
                                  : Colors.red,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _buildCartButtons(proId, data),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Obtener color para el producto
  Color _getProductColor(int proId) {
    final colors = [
      AppTheme.primaryColor,
      AppTheme.successColor,
      AppTheme.warningColor,
      AppTheme.accentColor,
      Colors.purple,
      Colors.teal,
      Colors.orange,
      Colors.pink,
    ];
    return colors[proId % colors.length];
  }

  /// Imagen de producto. En Chrome/PWA: URL online primero ([Image.network]).
  Widget _buildProductImage(
    Uint8List? imageBlob,
    String? imageUrl,
    Color color, {
    int proId = 0,
    double? width,
    double? height,
    BorderRadius? borderRadius,
    EdgeInsetsGeometry padding = const EdgeInsets.all(8),
    Color backgroundColor = const Color(0xFFF5F5F7),
    Color? borderColor,
    double borderWidth = 1,
  }) {
    return _ProductImageTile(
      proId: proId,
      imageBlob: imageBlob,
      imageUrl: imageUrl,
      color: color,
      width: width,
      height: height,
      borderRadius: borderRadius ?? BorderRadius.circular(10),
      padding: padding,
      backgroundColor: backgroundColor,
      borderColor: borderColor ?? Colors.grey.shade200,
      borderWidth: borderWidth,
      fallback: _buildDefaultProductIcon(color, size: (width ?? 48) * 0.45),
    );
  }

  /// Construye el icono por defecto para productos sin imagen
  Widget _buildDefaultProductIcon(Color color, {double size = 30}) {
    return Center(
      child: Container(
        width: size * 1.6,
        height: size * 1.6,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          shape: BoxShape.circle,
        ),
        child: Icon(
          Icons.inventory_2_outlined,
          size: size,
          color: color.withValues(alpha: 0.85),
        ),
      ),
    );
  }
}

class CategoriesTab extends StatefulWidget {
  const CategoriesTab({super.key});

  @override
  State<CategoriesTab> createState() => _CategoriesTabState();
}

class _CategoriesTabState extends State<CategoriesTab> {
  List<Map<String, dynamic>> _categories = [];
  bool _isLoading = false;
  bool _isRefreshing = false;
  String? _errorMessage;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  /// Cache de Futures para no re-disparar getImage en cada rebuild.
  final Map<int, Future<Uint8List?>> _categoryImageFutures = {};
  Customers? _selectedCustomer;
  List<Country_Model> _countries = [];

  @override
  void initState() {
    super.initState();
    _loadCountries();
    _loadSelectedCustomer();
    // Local primero; luego category/catalog para fijar orden oficial
    _bootstrapCategories();
  }

  Future<void> _loadCountries() async {
    try {
      final countries = await Apis.instance.getCountries();
      if (countries != null && mounted) {
        setState(() => _countries = countries);
      }
    } catch (e) {
      print('Error cargando países (Categories): $e');
    }
  }

  String _formatCustomerPhone(Customers customer) {
    if (!customer.hasAnyPhone) return '';
    final raw = (customer.phone?.trim().isNotEmpty == true)
        ? customer.phone!.trim()
        : (customer.cellPhone?.trim() ?? '');
    if (raw.isEmpty) return '';
    final country = PhoneFormatter.findCountryByName(
      _countries,
      customer.commercialCountry,
    );
    return PhoneFormatter.formatForDisplay(raw, country);
  }

  Future<void> _loadSelectedCustomer() async {
    try {
      final session = await CartHelper.getCartCustomerAndGroupResolved();
      final raw = session['customer'];
      Customers? customer;
      if (raw is Map<String, dynamic> && raw.isNotEmpty) {
        customer = Customers.fromJson(raw);
      }
      final valid = customer != null &&
          (customer.customerId ?? 0) > 0;
      if (!mounted) return;
      setState(() => _selectedCustomer = valid ? customer : null);
    } catch (e) {
      print('⚠️ CategoriesTab customer: $e');
      if (mounted) setState(() => _selectedCustomer = null);
    }
  }

  Widget _buildSelectedCustomerBanner() {
    final c = _selectedCustomer;
    if (c == null || (c.customerId ?? 0) <= 0) {
      return const SizedBox.shrink();
    }
    final name = (c.name ?? '').trim();
    final business = (c.businessName ?? '').trim();
    final address = c.cardAddressDisplay;
    final phone = _formatCustomerPhone(c);
    final title = name.isNotEmpty
        ? name
        : (business.isNotEmpty ? business : 'N/A');

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: AppTheme.primaryColor.withValues(alpha: 0.25),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: AppTheme.primaryColor.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.person,
                color: AppTheme.primaryColor,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'selected_customer'.tr(),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey[600],
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.secondaryColor,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (business.isNotEmpty && business != title) ...[
                    const SizedBox(height: 2),
                    Text(
                      business,
                      style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  if (address.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Icon(Icons.location_on,
                            size: 13, color: Colors.grey[600]),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            address,
                            style: TextStyle(
                                fontSize: 11, color: Colors.grey[600]),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (phone.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Icon(Icons.phone, size: 13, color: Colors.grey[600]),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            phone,
                            style: TextStyle(
                                fontSize: 11, color: Colors.grey[600]),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Uint8List? _bytesFromDb(dynamic raw) {
    if (raw == null) return null;
    if (raw is Uint8List) return raw.isEmpty ? null : raw;
    if (raw is List<int>) {
      if (raw.isEmpty) return null;
      return Uint8List.fromList(raw);
    }
    return null;
  }

  static String? _categoryImageUrl(Map<String, dynamic> category) {
    for (final key in ['imageurl', 'image_url', 'images', 'image']) {
      final v = category[key]?.toString().trim() ?? '';
      if (v.isEmpty) continue;
      final lower = v.toLowerCase();
      if (lower == 'null' || lower == 'nil' || v == '-' || lower == 'no-img') {
        continue;
      }
      return v;
    }
    return null;
  }

  /// 1) blob en categories 2) tabla imagenes tipo=2 3) descarga URL y cachea.
  /// En web/PWA no descarga: las vistas usan Image.network desde la URL origen.
  Future<Uint8List?> _resolveCategoryImage(Map<String, dynamic> category) {
    final catId = category['cat_id'] is int
        ? category['cat_id'] as int
        : int.tryParse('${category['cat_id']}') ?? 0;
    if (catId <= 0) return Future.value(null);

    return _categoryImageFutures.putIfAbsent(catId, () async {
      if (kIsWeb) return null;

      final url = _categoryImageUrl(category);

      final localBlob = _bytesFromDb(category['image_blob']);
      if (localBlob != null) return localBlob;

      // Sync de imágenes guarda en tabla `imagenes` (tipo=2), no en image_blob.
      final fromImagenes =
          await Apis.instance.getImageFromDatabase(2, catId);
      if (fromImagenes != null && fromImagenes.isNotEmpty) {
        await ImageDatabaseHelper.updateCategoryImageBlob(catId, fromImagenes);
        return fromImagenes;
      }

      if (url == null) return null;

      final downloaded = await Apis.instance.getImage(url);
      if (downloaded == null || downloaded.isEmpty) return null;

      await ImageDatabaseHelper.updateCategoryImageBlob(catId, downloaded);
      try {
        final db = await SyncDatabase.database;
        await SyncDatabase.ensureImagenesTable();
        await db.insert(
          'imagenes',
          {'tipo': 2, 'idobj': catId, 'imagen': downloaded},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      } catch (_) {}
      return downloaded;
    });
  }

  Future<void> _bootstrapCategories() async {
    // 1) Pintar desde BD local al instante
    await _loadCategories();
    if (!mounted) return;
    // 2) Con red: refrescar category/catalog (orden oficial) en background
    final online = await ConnectivityHelper.hasInternetConnection();
    if (online && mounted) {
      await _refreshCategoriesFromAPI(silent: true);
    }
  }

  /// Carga categorías siempre desde la base de datos local (orden sort_order).
  Future<void> _loadCategories() async {
    final showFullLoader = _categories.isEmpty;
    if (showFullLoader && mounted) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    try {
      print('📦 Cargando categorías desde la base de datos local...');

      final categories = await ImageDatabaseHelper.getCategoriesWithImages();

      print('📋 Categorías obtenidas: ${categories.length}');

      if (mounted) {
        setState(() {
          _categoryImageFutures.clear();
          _categories = categories;
          _isLoading = false;
          _errorMessage = null;
        });
      }
    } catch (e) {
      print('❌ Error cargando categorías: $e');
      if (mounted) {
        setState(() {
          if (_categories.isEmpty) _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  /// Refresh: category/catalog (API) → BD local (sort_order) → UI.
  Future<void> _refreshCategoriesFromAPI({bool silent = false}) async {
    if (_isRefreshing) return;

    final online = await ConnectivityHelper.hasInternetConnection();
    if (!online) {
      if (!mounted) return;
      if (!silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('no_internet_connection'.tr()),
            backgroundColor: Colors.orange,
          ),
        );
      }
      await _loadCategories();
      return;
    }

    if (!mounted) return;
    setState(() {
      _isRefreshing = true;
      if (!silent && _categories.isEmpty) _isLoading = true;
      _errorMessage = null;
    });
    if (!silent) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('syncing'.tr()),
          backgroundColor: AppTheme.primaryColor,
          duration: const Duration(seconds: 1),
        ),
      );
    }

    try {
      // Fuerza API category/catalog y guarda sort_order = índice del array.
      await SyncHelper.syncCategories();
      await _loadCategories();
      if (!mounted) return;
      if (!silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${_categories.length} ${'categories'.tr()}'),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      print('❌ Error refrescando categorías: $e');
      if (mounted) {
        setState(() {
          if (_categories.isEmpty) {
            _errorMessage = e.toString();
            _isLoading = false;
          }
        });
        if (!silent) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('error_refreshing_categories'.tr()),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } finally {
      if (mounted) {
        setState(() => _isRefreshing = false);
      }
    }
  }

  bool _isVisibleCategory(Map<String, dynamic> category) {
    // Misma regla: activa + con productos (ImageDatabaseHelper).
    return ImageDatabaseHelper.isListableCategory(category);
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFFF5F5F5),
      child: Column(
        children: [
          _buildSelectedCustomerBanner(),
          Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              _selectedCustomer != null ? 10 : 16,
              16,
              8,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.06),
                          blurRadius: 10,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        hintText: 'search_categories'.tr(),
                        hintStyle: TextStyle(
                          color: Colors.grey[400],
                          fontSize: 15,
                        ),
                        prefixIcon: const Icon(
                          Icons.search,
                          color: AppTheme.primaryColor,
                        ),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _searchQuery = '');
                                },
                              )
                            : null,
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                      ),
                      onChanged: (value) {
                        setState(() {
                          _searchQuery = value.toLowerCase();
                        });
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Material(
                  color: AppTheme.primaryColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    onTap: (_isLoading || _isRefreshing)
                        ? null
                        : () => _refreshCategoriesFromAPI(silent: false),
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: _isRefreshing
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: AppTheme.primaryColor,
                              ),
                            )
                          : const Icon(
                              Icons.refresh,
                              color: AppTheme.primaryColor,
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: _buildCategoriesBody()),
        ],
      ),
    );
  }

  Widget _buildCategoriesBody() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline,
              size: 64,
              color: Colors.red[300],
            ),
            const SizedBox(height: 16),
            Text(
              'error_loading_categories'.tr(),
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: Colors.red[700],
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              _errorMessage!.contains('user_not_authenticated')
                  ? 'user_not_authenticated'.tr()
                  : _errorMessage!,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Colors.red[600],
                  ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _isRefreshing
                  ? null
                  : () => _refreshCategoriesFromAPI(silent: false),
              icon: const Icon(Icons.refresh),
              label: Text('retry'.tr()),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red[600],
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      );
    }

    if (_categories.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.category_outlined,
              size: 64,
              color: Colors.grey[400],
            ),
            const SizedBox(height: 16),
            Text(
              'no_categories_available'.tr(),
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: Colors.grey[600],
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              'categories_will_appear'.tr(),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Colors.grey[500],
                  ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _isRefreshing
                  ? null
                  : () => _refreshCategoriesFromAPI(silent: false),
              icon: const Icon(Icons.refresh),
              label: Text('update'.tr()),
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Visible + búsqueda (sin Without category / inactivas)
          Builder(
            builder: (context) {
              final visible = _categories.where(_isVisibleCategory).toList();
              final filteredCategories = _searchQuery.isEmpty
                  ? visible
                  : visible.where((category) {
                      final categoryName =
                          category['category_name']?.toString().toLowerCase() ??
                              '';
                      return categoryName.contains(_searchQuery);
                    }).toList();

              if (filteredCategories.isEmpty && _searchQuery.isNotEmpty) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.search_off,
                        size: 64,
                        color: Colors.grey[400],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'no_search_results'.tr(),
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              color: Colors.grey[600],
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'try_different_search'.tr(),
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: Colors.grey[500],
                            ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                );
              }

              final size = MediaQuery.sizeOf(context);
              final isTablet = size.width >= 600;
              final landscape = size.width > size.height;
              final crossAxisCount = landscape
                  ? (size.width >= 1100
                      ? 5
                      : (size.width >= 800 ? 4 : 3))
                  : (size.width >= 900
                      ? 4
                      : (isTablet ? 3 : 2));
              final childAspectRatio = landscape
                  ? (isTablet ? 1.15 : 1.05)
                  : (isTablet ? 0.95 : 1.05);

              return GridView.builder(
                key: ValueKey(
                    'cats_${size.width.round()}x${size.height.round()}_$crossAxisCount'),
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: crossAxisCount,
                  crossAxisSpacing: isTablet ? 14 : 12,
                  mainAxisSpacing: isTablet ? 14 : 12,
                  childAspectRatio: childAspectRatio,
                ),
                itemCount: filteredCategories.length,
                itemBuilder: (context, index) {
                  final category = filteredCategories[index];
                  return _buildCategoryCard(context, category);
                },
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryCard(
      BuildContext context, Map<String, dynamic> category) {
    final catId = category['cat_id'] is int
        ? category['cat_id'] as int
        : int.tryParse('${category['cat_id']}') ?? 0;
    final categoryName = category['category_name'] as String? ?? 'Categoría';
    final productCount = () {
      final raw = category['product_count'];
      if (raw is int) return raw;
      if (raw is num) return raw.toInt();
      return int.tryParse('$raw') ?? 0;
    }();
    const accent = AppTheme.primaryColor;
    final isTablet = MediaQuery.sizeOf(context).width >= 600;
    // Tablet 60% / celular 30%
    final imageRatio = isTablet ? 0.60 : 0.30;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          if (catId <= 0) return;
          final home =
              context.findAncestorStateOfType<_HomeScreenState>();
          home?._openProductsTab(categoryId: catId);
        },
        borderRadius: BorderRadius.circular(18),
        child: Ink(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.07),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: isTablet ? 12 : 10,
              vertical: isTablet ? 12 : 10,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final imageSize = (constraints.maxHeight * imageRatio)
                    .clamp(isTablet ? 72.0 : 48.0, constraints.maxWidth * 0.9);
                return Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox(
                      height: imageSize,
                      width: imageSize,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: () {
                          return FutureBuilder<Uint8List?>(
                            future: _resolveCategoryImage(category),
                            builder: (context, snapshot) {
                              if (snapshot.connectionState ==
                                  ConnectionState.waiting) {
                                return ColoredBox(
                                  color: const Color(0xFFF3F4F6),
                                  child: Center(
                                    child: SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        valueColor:
                                            AlwaysStoppedAnimation<Color>(
                                                accent),
                                      ),
                                    ),
                                  ),
                                );
                              }
                              final bytes = snapshot.data;
                              if (bytes != null && bytes.isNotEmpty) {
                                return _fittedCategoryPhoto(
                                  bytes,
                                  accent,
                                  categoryName,
                                );
                              }
                              return ColoredBox(
                                color: const Color(0xFFF3F4F6),
                                child: Icon(
                                  _iconForCategoryName(categoryName),
                                  size: imageSize * 0.45,
                                  color: Colors.grey[400],
                                ),
                              );
                            },
                          );
                        }(),
                      ),
                    ),
                    SizedBox(height: isTablet ? 10 : 8),
                    Text(
                      categoryName,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF444444),
                        // +20% respecto a 14 / 13
                        fontSize: isTablet ? 16.8 : 15.6,
                        height: 1.2,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$productCount ${'products'.tr().toLowerCase()}',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontWeight: FontWeight.w600,
                        color: accent,
                        fontSize: isTablet ? 12.5 : 11.5,
                        height: 1.1,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  /// Imagen con bordes semi-redondos (30% del card).
  Widget _fittedCategoryPhoto(
    Uint8List bytes,
    Color color,
    String categoryName,
  ) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.memory(
        bytes,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        alignment: Alignment.center,
        filterQuality: FilterQuality.medium,
        errorBuilder: (context, error, stackTrace) {
          return ColoredBox(
            color: const Color(0xFFF3F4F6),
            child: Icon(
              _iconForCategoryName(categoryName),
              size: 28,
              color: Colors.grey[400],
            ),
          );
        },
      ),
    );
  }

  /// Icono estable según el nombre de la categoría (no aleatorio)
  IconData _iconForCategoryName(String name) {
    final n = name.toLowerCase().trim();

    if (n.contains('candle') || n.contains('vela')) {
      return Icons.local_fire_department_rounded;
    }
    if (n.contains('cell') ||
        n.contains('phone') ||
        n.contains('móvil') ||
        n.contains('movil') ||
        n.contains('accesor')) {
      return Icons.smartphone_rounded;
    }
    if (n.contains('coffee') || n.contains('café') || n.contains('cafe')) {
      return Icons.coffee_rounded;
    }
    if (n.contains('ceramic') || n.contains('cerám') || n.contains('ceram')) {
      return Icons.emoji_food_beverage_rounded;
    }
    if (n.contains('cook') ||
        n.contains('kitchen') ||
        n.contains('cocina') ||
        n.contains('pot')) {
      return Icons.restaurant_rounded;
    }
    if (n.contains('decor') || n.contains('home') || n.contains('hogar')) {
      return Icons.chair_rounded;
    }
    if (n.contains('applian') ||
        n.contains('electro') ||
        n.contains('blender')) {
      return Icons.kitchen_rounded;
    }
    if (n.contains('bead') || n.contains('jewel') || n.contains('joya')) {
      return Icons.diamond_rounded;
    }
    if (n.contains('toy') || n.contains('juguete')) return Icons.toys_rounded;
    if (n.contains('sport') || n.contains('deporte')) {
      return Icons.sports_soccer_rounded;
    }
    if (n.contains('book') || n.contains('libro')) return Icons.menu_book_rounded;
    if (n.contains('food') || n.contains('grocery') || n.contains('comida')) {
      return Icons.local_grocery_store_rounded;
    }
    if (n.contains('cloth') ||
        n.contains('fashion') ||
        n.contains('ropa') ||
        n.contains('wear')) {
      return Icons.checkroom_rounded;
    }
    if (n.contains('beauty') || n.contains('cosmetic') || n.contains('belleza')) {
      return Icons.spa_rounded;
    }
    if (n.contains('garden') || n.contains('jardin') || n.contains('plant')) {
      return Icons.yard_rounded;
    }
    if (n.contains('tool') || n.contains('herramient')) {
      return Icons.handyman_rounded;
    }
    if (n.contains('pet') || n.contains('mascota')) return Icons.pets_rounded;
    if (n.contains('baby') || n.contains('bebé') || n.contains('bebe')) {
      return Icons.child_care_rounded;
    }
    if (n.contains('warmer') || n.contains('heat')) {
      return Icons.whatshot_rounded;
    }

    // Fallback estable por hash del nombre
    const fallbacks = [
      Icons.category_rounded,
      Icons.storefront_rounded,
      Icons.shopping_bag_rounded,
      Icons.inventory_2_rounded,
      Icons.widgets_rounded,
      Icons.auto_awesome_mosaic_rounded,
    ];
    final hash = n.codeUnits.fold<int>(0, (a, b) => a + b);
    return fallbacks[hash % fallbacks.length];
  }
}

class ProfileTab extends StatelessWidget {
  const ProfileTab({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBrandAppBar(
        titleText: 'profile'.tr(),
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.person_outline,
              size: 64,
              color: AppTheme.primaryColor,
            ),
            const SizedBox(height: 16),
            Text(
              'user_profile'.tr(),
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: AppTheme.secondaryColor,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'coming_soon'.tr(),
              style: const TextStyle(
                fontSize: 16,
                color: Colors.grey,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SelectQuantitySheet extends StatefulWidget {
  final int initialQuantity;

  const _SelectQuantitySheet({required this.initialQuantity});

  @override
  State<_SelectQuantitySheet> createState() => _SelectQuantitySheetState();
}

class _SelectQuantitySheetState extends State<_SelectQuantitySheet> {
  static const int _maxQty = 10000;

  late int _selectedQty;
  bool _useWheel = true;
  late final TextEditingController _quantityController;
  FixedExtentScrollController? _pickerController;

  @override
  void initState() {
    super.initState();
    _selectedQty = widget.initialQuantity.clamp(0, _maxQty);
    _quantityController = TextEditingController(text: '$_selectedQty');
    _pickerController = FixedExtentScrollController(initialItem: _selectedQty);
  }

  @override
  void dispose() {
    _quantityController.dispose();
    _pickerController?.dispose();
    _pickerController = null;
    super.dispose();
  }

  void _setQty(int qty) {
    final next = qty.clamp(0, _maxQty);
    if (next == _selectedQty) return;
    setState(() {
      _selectedQty = next;
      if (_quantityController.text != '$_selectedQty') {
        _quantityController.text = '$_selectedQty';
      }
    });
  }

  void _confirm() {
    final qty = _useWheel
        ? _selectedQty
        : (int.tryParse(_quantityController.text) ?? _selectedQty);
    Navigator.of(context).pop(qty.clamp(0, _maxQty));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Container(
        decoration: const BoxDecoration(
          color: Color(0xFFFFF7F5),
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'select_quantity'.tr(),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.secondaryColor,
                      ),
                    ),
                  ),
                  Switch(
                    value: _useWheel,
                    activeThumbColor: Colors.white,
                    activeTrackColor: const Color(0xFF8B4513),
                    inactiveThumbColor: const Color(0xFF8B7355),
                    inactiveTrackColor: const Color(0xFFD4C4B0),
                    onChanged: (v) {
                      if (v == _useWheel) return;
                      if (v) {
                        _pickerController = FixedExtentScrollController(
                          initialItem: _selectedQty,
                        );
                        setState(() => _useWheel = true);
                      } else {
                        setState(() => _useWheel = false);
                        final old = _pickerController;
                        _pickerController = null;
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          old?.dispose();
                        });
                        _quantityController.text = '$_selectedQty';
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 180,
                child: _useWheel
                    ? CupertinoPicker(
                        key: ValueKey(_pickerController),
                        scrollController: _pickerController,
                        itemExtent: 40,
                        magnification: 1.15,
                        useMagnifier: true,
                        squeeze: 1.1,
                        selectionOverlay:
                            CupertinoPickerDefaultSelectionOverlay(
                          background: Colors.grey.withValues(alpha: 0.18),
                        ),
                        onSelectedItemChanged: _setQty,
                        children: List.generate(
                          _maxQty + 1,
                          (i) => Center(
                            child: Text(
                              '$i',
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w500,
                                color: AppTheme.secondaryColor,
                              ),
                            ),
                          ),
                        ),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton(
                            onPressed: _selectedQty > 0
                                ? () => _setQty(_selectedQty - 1)
                                : null,
                            icon: Icon(
                              Icons.remove,
                              size: 28,
                              color: _selectedQty > 0
                                  ? AppTheme.secondaryColor
                                  : Colors.grey[400],
                            ),
                          ),
                          const SizedBox(width: 12),
                          SizedBox(
                            width: 110,
                            child: TextField(
                              controller: _quantityController,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(5),
                              ],
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                              ),
                              decoration: InputDecoration(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 12,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  borderSide: BorderSide(
                                    color: Colors.grey[700]!,
                                  ),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  borderSide: const BorderSide(
                                    color: AppTheme.primaryColor,
                                    width: 1.5,
                                  ),
                                ),
                              ),
                              onChanged: (value) {
                                final parsed =
                                    int.tryParse(value) ?? _selectedQty;
                                setState(() {
                                  _selectedQty = parsed.clamp(0, _maxQty);
                                });
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          IconButton(
                            onPressed: _selectedQty < _maxQty
                                ? () => _setQty(_selectedQty + 1)
                                : null,
                            icon: Icon(
                              Icons.add,
                              size: 28,
                              color: _selectedQty < _maxQty
                                  ? AppTheme.secondaryColor
                                  : Colors.grey[400],
                            ),
                          ),
                        ],
                      ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _confirm,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryColor,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    'update_quantity_to'.tr(args: ['$_selectedQty']),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Avatar circular: cache local (BD/disco) + refresh de red; fallback iniciales.
class _NetworkUserAvatar extends StatefulWidget {
  final String imageUrl;
  final String displayName;
  final double size;
  final Color borderColor;
  final double borderWidth;
  final IconData fallbackIcon;

  const _NetworkUserAvatar({
    required this.imageUrl,
    required this.displayName,
    this.size = 40,
    this.borderColor = Colors.white,
    this.borderWidth = 2,
    this.fallbackIcon = Icons.person,
  });

  @override
  State<_NetworkUserAvatar> createState() => _NetworkUserAvatarState();
}

class _NetworkUserAvatarState extends State<_NetworkUserAvatar> {
  Future<Uint8List?>? _bytesFuture;
  String? _loadedUrl;
  int _lastRevision = -1;

  static String _initials(String name) {
    final parts =
        name.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts[0].substring(0, 1) + parts[1].substring(0, 1)).toUpperCase();
  }

  @override
  void initState() {
    super.initState();
    BrandImageCache.revision.addListener(_onCacheRevision);
  }

  @override
  void dispose() {
    BrandImageCache.revision.removeListener(_onCacheRevision);
    super.dispose();
  }

  void _onCacheRevision() {
    if (!mounted) return;
    _bytesFuture = null;
    _loadedUrl = null;
    _ensureLoad();
    setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ensureLoad();
  }

  @override
  void didUpdateWidget(covariant _NetworkUserAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) {
      _bytesFuture = null;
      _loadedUrl = null;
      _ensureLoad();
    }
  }

  void _ensureLoad() {
    final url = widget.imageUrl.trim();
    final rev = BrandImageCache.revision.value;
    if (url == _loadedUrl && _bytesFuture != null && rev == _lastRevision) {
      return;
    }
    _loadedUrl = url;
    _lastRevision = rev;
    // Cache local / prefs; descarga si hace falta (URL corregida en getImage).
    _bytesFuture = _loadAvatarBytes(url);
  }

  Future<Uint8List?> _loadAvatarBytes(String widgetUrl) async {
    // 1) Cache (prefs/profile URL)
    var bytes = await BrandImageCache.userAvatar(forceRefresh: false);
    if (bytes != null && bytes.isNotEmpty) return bytes;

    // 2) Descargar con URL del widget o de sesión
    final url = widgetUrl.isNotEmpty
        ? widgetUrl
        : fullvendorsalesmanSharedPref.instance.imagen.trim();
    if (url.isEmpty) return null;

    final uid = GlobalVariables().profile?.id ??
        fullvendorsalesmanSharedPref.instance.userId ??
        0;
    bytes = await BrandImageCache.resolve(
      url: url,
      tipo: BrandImageCache.tipoUserAvatar,
      idobj: uid > 0 ? uid : 1,
      forceRefresh: true,
    );
    return bytes;
  }

  Widget _fallback() {
    final initials = _initials(widget.displayName);
    if (initials.isNotEmpty) {
      return CircleAvatar(
        radius: widget.size / 2,
        backgroundColor: Colors.white,
        foregroundColor: AppTheme.primaryColor,
        child: Text(
          initials,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: widget.size * 0.34,
          ),
        ),
      );
    }
    return CircleAvatar(
      radius: widget.size / 2,
      backgroundColor: Colors.white,
      child: Icon(
        widget.fallbackIcon,
        color: AppTheme.primaryColor,
        size: widget.size * 0.55,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: widget.borderColor,
          width: widget.borderWidth,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipOval(
        child: ColoredBox(
          color: Colors.white,
          child: () {
            return FutureBuilder<Uint8List?>(
              future: _bytesFuture,
              builder: (context, snapshot) {
                final bytes = snapshot.data;
                if (bytes != null && bytes.isNotEmpty) {
                  return Image.memory(
                    bytes,
                    width: widget.size,
                    height: widget.size,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                    errorBuilder: (_, __, ___) => _fallback(),
                  );
                }
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return Center(
                    child: SizedBox(
                      width: widget.size * 0.35,
                      height: widget.size * 0.35,
                      child: const CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                  );
                }
                return _fallback();
              },
            );
          }(),
        ),
      ),
    );
  }
}

/// Foto de producto.
/// Chrome/PWA: siempre Image.network desde URL de origen (sin descargar).
/// Móvil: blob local / tabla imagenes / descarga bajo demanda.
class _ProductImageTile extends StatefulWidget {
  final int proId;
  final Uint8List? imageBlob;
  final String? imageUrl;
  final Color color;
  final double? width;
  final double? height;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry padding;
  final Color backgroundColor;
  final Color borderColor;
  final double borderWidth;
  final Widget fallback;

  const _ProductImageTile({
    required this.proId,
    required this.imageBlob,
    required this.imageUrl,
    required this.color,
    required this.width,
    required this.height,
    required this.borderRadius,
    required this.padding,
    required this.backgroundColor,
    required this.borderColor,
    required this.borderWidth,
    required this.fallback,
  });

  @override
  State<_ProductImageTile> createState() => _ProductImageTileState();
}

class _ProductImageTileState extends State<_ProductImageTile> {
  static final Map<String, Uint8List> _memoryCache = {};

  Uint8List? _bytes;
  bool _loadingBytes = false;

  /// URL pública de origen para Chrome/PWA (sin token).
  String get _webOriginUrl {
    if (widget.proId > 0) {
      return WebOnlineMode.productImageUrl(widget.proId);
    }
    final raw = (widget.imageUrl ?? '').trim();
    if (raw.isEmpty) return '';
    return WebOnlineMode.imageUrl(raw);
  }

  String get _rawUrl => (widget.imageUrl ?? '').trim();

  String get _cacheKey =>
      widget.proId > 0 ? 'p${widget.proId}|$_rawUrl' : 'u|$_rawUrl';

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      _loadBytes();
    }
  }

  @override
  void didUpdateWidget(covariant _ProductImageTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.proId != widget.proId ||
        oldWidget.imageUrl != widget.imageUrl ||
        oldWidget.imageBlob != widget.imageBlob) {
      _bytes = null;
      if (!kIsWeb) {
        _loadBytes();
      }
    }
  }

  Future<void> _loadBytes() async {
    final cached = _memoryCache[_cacheKey];
    if (cached != null && cached.isNotEmpty) {
      if (mounted) {
        setState(() {
          _bytes = cached;
          _loadingBytes = false;
        });
      }
      return;
    }

    final blob = widget.imageBlob;
    if (blob != null &&
        blob.isNotEmpty &&
        !Apis.isPlaceholderImageBytes(blob)) {
      final copy = Uint8List.fromList(blob);
      _memoryCache[_cacheKey] = copy;
      if (mounted) {
        setState(() {
          _bytes = copy;
          _loadingBytes = false;
        });
      }
      return;
    }

    if (mounted) setState(() => _loadingBytes = true);

    Uint8List? loaded;
    try {
      if (widget.proId > 0) {
        final local =
            await Apis.instance.getImageFromDatabase(1, widget.proId);
        if (local != null && !Apis.isPlaceholderImageBytes(local)) {
          loaded = Uint8List.fromList(local);
        }
      }
      if (loaded == null && _rawUrl.isNotEmpty) {
        final remote = await Apis.instance.getImage(_rawUrl);
        if (remote != null && remote.isNotEmpty) {
          loaded = Uint8List.fromList(remote);
        }
      }
    } catch (e) {
      print('⚠️ ProductImageTile bytes: $e');
    }

    if (loaded != null && loaded.isNotEmpty) {
      _memoryCache[_cacheKey] = loaded;
    }
    if (!mounted) return;
    setState(() {
      _bytes = loaded;
      _loadingBytes = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: widget.width,
      height: widget.height,
      decoration: BoxDecoration(
        color: widget.backgroundColor,
        borderRadius: widget.borderRadius,
        border: Border.all(color: widget.borderColor, width: widget.borderWidth),
      ),
      child: ClipRRect(
        borderRadius: widget.borderRadius,
        child: Padding(
          padding: widget.padding,
          child: _buildBody(),
        ),
      ),
    );
  }

  Widget _buildBody() {
    // Chrome / PWA: solo URL de origen (el navegador cachea; no descargamos).
    if (kIsWeb) {
      final url = _webOriginUrl;
      if (url.isEmpty) return Center(child: widget.fallback);
      return Image.network(
        url,
        width: widget.width,
        height: widget.height,
        fit: BoxFit.contain,
        alignment: Alignment.center,
        filterQuality: FilterQuality.medium,
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(
                  widget.color.withValues(alpha: 0.7),
                ),
              ),
            ),
          );
        },
        errorBuilder: (context, error, stackTrace) {
          return Center(child: widget.fallback);
        },
      );
    }

    if (_loadingBytes) {
      return Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            valueColor: AlwaysStoppedAnimation<Color>(
              widget.color.withValues(alpha: 0.7),
            ),
          ),
        ),
      );
    }

    final bytes = _bytes;
    if (bytes != null && bytes.isNotEmpty) {
      return Image.memory(
        bytes,
        width: widget.width,
        height: widget.height,
        fit: BoxFit.contain,
        alignment: Alignment.center,
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
        errorBuilder: (context, error, stackTrace) {
          return Center(child: widget.fallback);
        },
      );
    }

    return Center(child: widget.fallback);
  }
}
