import 'dart:async';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import '../theme/app_theme.dart';
import '../application/globalVariables.dart';
import '../database/SyncHelper.dart';
import '../database/ImageDatabaseHelper.dart';
import '../database/SyncDatabase.dart';
import '../network/apis.dart';
import '../utils/ConnectivityHelper.dart';
import '../utils/ImageSyncNotifier.dart';
import '../Models/Products.dart';
import '../Models/Customers.dart';
import '../Models/CustomerGroup_Model.dart';
import '../database/CartHelper.dart';
import 'AutoSyncScreen.dart';
import 'LoginScreen.dart';
import 'CustomersTab.dart';
import 'CartFormScreen.dart';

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

  final List<Widget> _screens = [
    const DashboardTab(),
    const SalesTab(),
    const ProductsTab(),
    const CategoriesTab(),
    const CustomersTab(),
  ];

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

  @override
  void initState() {
    super.initState();
    _loadCartCountForAppBar();
    CartHelper.cartCountNotifier.addListener(_onCartCountChanged);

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

    // Escuchar cambios en el estado de sincronización de imágenes
    ImageSyncNotifier().addListener(_onImageSyncStateChanged);
    _onImageSyncStateChanged();
  }

  @override
  void dispose() {
    CartHelper.cartCountNotifier.removeListener(_onCartCountChanged);
    ImageSyncNotifier().removeListener(_onImageSyncStateChanged);
    _syncIconController.dispose();
    super.dispose();
  }

  void _onImageSyncStateChanged() {
    final isSyncing = ImageSyncNotifier().isSyncing;
    if (_isImageSyncing != isSyncing) {
      setState(() {
        _isImageSyncing = isSyncing;
      });

      if (isSyncing) {
        _syncIconController.repeat();
      } else {
        _syncIconController.stop();
        _syncIconController.reset();
      }
    }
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
      // Icono de carrito con cantidad de items
      Stack(
        clipBehavior: Clip.none,
        children: [
          IconButton(
            icon: const Icon(Icons.shopping_cart),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (context) => const CartFormScreen(),
                ),
              );
            },
          ),
          if (_cartCount > 0)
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

  @override
  Widget build(BuildContext context) {
    // Verificación de seguridad para evitar RangeError
    final safeIndex = _selectedIndex.clamp(0, _screens.length - 1);
    return Scaffold(
      appBar: AppBar(
        title: Text(_getAppBarTitle(safeIndex)),
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: safeIndex == 2 ? _buildProductsAppBarActions() : const [],
      ),
      body: _screens[safeIndex],
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.1),
              blurRadius: 10,
              offset: const Offset(0, -5),
            ),
          ],
        ),
        child: BottomNavigationBar(
          currentIndex: safeIndex,
          onTap: (index) async {
            // Si intenta ir al tab de productos (índice 2), verificar cliente seleccionado
            if (index == 2) {
              final globals = GlobalVariables();
              // Primero verificar si ya hay un cliente guardado en la sesión del carrito
              final session = await CartHelper.getCartCustomerAndGroup();
              final sessionCustomer = session['customer'];
              if (sessionCustomer is Map<String, dynamic> &&
                  sessionCustomer.isNotEmpty) {
                final cId = sessionCustomer['customer_id'];
                final gId = sessionCustomer['group_id'];
                final disc = sessionCustomer['discount'];
                if (cId != null) {
                  globals.tempCustomerId =
                      cId is int ? cId : int.tryParse(cId.toString());
                  globals.tempCustomerGroupId = gId != null
                      ? (gId is int ? gId : int.tryParse(gId.toString()))
                      : null;
                  globals.tempCustomerDiscount = disc != null
                      ? (disc is double
                          ? disc
                          : double.tryParse(disc.toString()))
                      : null;
                  setState(() => _selectedIndex = index);
                  _loadCartCountForAppBar();
                  return;
                }
              }
              if (globals.tempCustomerId == null ||
                  globals.tempCustomerId == 0) {
                // No hay cliente en sesión ni en globals, mostrar diálogo
                final selectedCustomer =
                    await _showCustomerSelectionDialog(context);
                if (selectedCustomer != null) {
                  globals.tempCustomerId = selectedCustomer.customerId;
                  globals.tempCustomerGroupId = selectedCustomer.groupId;
                  globals.tempCustomerDiscount =
                      selectedCustomer.discount?.toDouble();
                  setState(() => _selectedIndex = index);
                  if (index == 2) _loadCartCountForAppBar();
                }
                return;
              }
            }
            setState(() => _selectedIndex = index);
            if (index == 2) _loadCartCountForAppBar();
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
              label: 'sales'.tr(),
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
      ),
    );
  }

  /// Ejecuta el proceso de sincronización
  Future<void> _executeSync() async {
    try {
      print('🔄 Iniciando sincronización desde HomeScreen...');

      // Mostrar mensaje de inicio
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('sync_preparing'.tr()),
            backgroundColor: AppTheme.primaryColor,
            duration: const Duration(seconds: 2),
          ),
        );
      }

      // Paso 1: Preparar base de datos
      await SyncHelper.syncCategories();
      print('✅ Categorías sincronizadas');

      // Paso 2: Sincronizar productos
      await SyncHelper.syncProducts();
      print('✅ Productos sincronizados');

      // Paso 3: Verificar integridad
      await SyncHelper.verifyDataIntegrity();
      print('✅ Integridad verificada');

      // Paso 4: Actualizar estadísticas
      await SyncHelper.updateGlobalStatistics();
      print('✅ Estadísticas actualizadas');

      // Recargar estadísticas locales (se actualizarán automáticamente en DashboardTab)
      print('📊 Estadísticas locales se actualizarán automáticamente');

      // Mostrar mensaje de éxito
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('sync_successful'.tr()),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      print('❌ Error en sincronización: $e');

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
      // La sincronización ha terminado
      print('🏁 Sincronización completada');
    }
  }

  /// Muestra un diálogo para seleccionar un cliente antes de entrar a productos
  Future<Customers?> _showCustomerSelectionDialog(BuildContext context) async {
    // Cargar clientes primero
    List<Customers> customers = [];
    try {
      final customersList = await Apis.instance.getCustomersFromDatabase();
      customers = customersList ?? [];
    } catch (e) {
      print('Error cargando clientes: $e');
    }

    return showDialog<Customers?>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        String searchQuery = '';
        final searchController = TextEditingController();

        return StatefulBuilder(
          builder: (context, setDialogState) {
            // Filtrar clientes según búsqueda
            final filteredCustomers = searchQuery.isEmpty
                ? customers
                : customers.where((customer) {
                    final name = customer.name?.toLowerCase() ?? '';
                    final businessName =
                        customer.businessName?.toLowerCase() ?? '';
                    final taxId = customer.taxId?.toLowerCase() ?? '';
                    final query = searchQuery.toLowerCase();
                    return name.contains(query) ||
                        businessName.contains(query) ||
                        taxId.contains(query);
                  }).toList();

            return AlertDialog(
              title: Row(
                children: [
                  const Icon(Icons.person, color: AppTheme.primaryColor),
                  const SizedBox(width: 8),
                  Expanded(child: Text('customer_selection'.tr())),
                ],
              ),
              content: SizedBox(
                width: double.maxFinite,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Campo de búsqueda
                    TextField(
                      controller: searchController,
                      decoration: InputDecoration(
                        hintText: 'search_customers'.tr(),
                        prefixIcon: const Icon(Icons.search),
                        border: const OutlineInputBorder(),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                      ),
                      onChanged: (value) {
                        setDialogState(() {
                          searchQuery = value;
                        });
                      },
                    ),
                    const SizedBox(height: 16),
                    // Lista de clientes
                    if (filteredCustomers.isEmpty)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.all(20.0),
                          child: Text(
                            searchQuery.isEmpty
                                ? 'no_customers_found'.tr()
                                : 'no_customers_match_search'.tr(),
                            style: TextStyle(color: Colors.grey[600]),
                          ),
                        ),
                      )
                    else
                      Flexible(
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: filteredCustomers.length,
                          itemBuilder: (context, index) {
                            final customer = filteredCustomers[index];
                            return ListTile(
                              leading: CircleAvatar(
                                backgroundColor:
                                    AppTheme.primaryColor.withOpacity(0.1),
                                child: Icon(
                                  Icons.person,
                                  color: AppTheme.primaryColor,
                                ),
                              ),
                              title: Text(
                                customer.name ?? 'N/A',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (customer.businessName != null &&
                                      customer.businessName!.isNotEmpty)
                                    Text(customer.businessName!),
                                  if (customer.taxId != null &&
                                      customer.taxId!.isNotEmpty)
                                    Text('Tax ID: ${customer.taxId}'),
                                  if (customer.discount != null &&
                                      customer.discount! > 0)
                                    Text(
                                      'Discount: ${customer.discount}%',
                                      style: TextStyle(
                                        color: AppTheme.primaryColor,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                ],
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () {
                                Navigator.of(dialogContext).pop(customer);
                              },
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(null),
                  child: Text('cancel'.tr()),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class DashboardTab extends StatefulWidget {
  const DashboardTab({super.key});

  @override
  State<DashboardTab> createState() => _DashboardTabState();
}

class _DashboardTabState extends State<DashboardTab> {
  // Variables para las estadísticas
  int salesCount = 0;
  int productsCount = 0;
  int customersCount = 0;
  double totalSales = 0.0;
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadStatistics();
  }

  /// Carga las estadísticas desde las variables globales
  Future<void> _loadStatistics() async {
    try {
      // Obtener instancia de variables globales
      final globals = GlobalVariables();

      if (mounted) {
        setState(() {
          salesCount = globals.salesCount;
          productsCount = globals.productsCount;
          customersCount = globals.customersCount;
          totalSales = globals.totalSales;
          isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          // Valores por defecto en caso de error
          salesCount = 0;
          productsCount = 0;
          customersCount = 0;
          totalSales = 0.0;
          isLoading = false;
        });
      }
      print('Error cargando estadísticas: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: Text('app_name'.tr()),
        backgroundColor: Colors.white,
        foregroundColor: AppTheme.secondaryColor,
        elevation: 0,
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () async {
              // Navegar a AutoSyncScreen (mismo formulario que se usa en el login)
              // Usar pushReplacement para que se comporte exactamente igual que desde login
              Navigator.of(context).pushReplacement(
                MaterialPageRoute(
                  builder: (context) =>
                      const AutoSyncScreen(returnToHome: true),
                ),
              );
            },
            tooltip: 'sync_start'.tr(),
          ),
          IconButton(
            icon: const Icon(Icons.notifications_outlined),
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('notifications_coming_soon'.tr())),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () {
              _showLogoutDialog(context);
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Saludo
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
                    'welcome_back'.tr(),
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'professional_sales_management'.tr(),
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: Colors.white.withOpacity(0.9),
                        ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // Estadísticas rápidas
            Text(
              'daily_summary'.tr(),
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppTheme.secondaryColor,
                  ),
            ),
            const SizedBox(height: 16),

            Row(
              children: [
                Expanded(
                  child: _buildStatCard(
                    context,
                    'sales'.tr(),
                    isLoading ? '...' : salesCount.toString(),
                    Icons.trending_up,
                    AppTheme.successColor,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildStatCard(
                    context,
                    'products'.tr(),
                    isLoading ? '...' : productsCount.toString(),
                    Icons.inventory,
                    AppTheme.primaryColor,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(
                  child: _buildStatCard(
                    context,
                    'customers'.tr(),
                    isLoading ? '...' : customersCount.toString(),
                    Icons.people,
                    AppTheme.warningColor,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildStatCard(
                    context,
                    'income'.tr(),
                    isLoading ? '...' : '\$${totalSales.toStringAsFixed(0)}',
                    Icons.attach_money,
                    AppTheme.accentColor,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 24),

            // Acciones rápidas
            Text(
              'quick_access'.tr(),
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppTheme.secondaryColor,
                  ),
            ),
            const SizedBox(height: 16),

            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 1.2,
              children: [
                _buildActionCard(
                  context,
                  'categories'.tr(),
                  Icons.category,
                  AppTheme.primaryColor,
                  () => _navigateToCategoriesTab(),
                ),
                _buildActionCard(
                  context,
                  'products'.tr(),
                  Icons.inventory_2,
                  AppTheme.successColor,
                  () => _showComingSoon(context, 'manage_products'.tr()),
                ),
                _buildActionCard(
                  context,
                  'catalogs'.tr(),
                  Icons.library_books,
                  AppTheme.secondaryColor,
                  () => _showComingSoon(context, 'manage_catalogs'.tr()),
                ),
                _buildActionCard(
                  context,
                  'customers'.tr(),
                  Icons.people_alt,
                  AppTheme.warningColor,
                  () => _showComingSoon(context, 'manage_customers'.tr()),
                ),
                _buildActionCard(
                  context,
                  'orders'.tr(),
                  Icons.shopping_bag,
                  AppTheme.accentColor,
                  () => _showComingSoon(context, 'manage_orders'.tr()),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatCard(
    BuildContext context,
    String title,
    String value,
    IconData icon,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const Spacer(),
              Text(
                value,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.secondaryColor,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            title,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Colors.grey[600],
                ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionCard(
    BuildContext context,
    String title,
    IconData icon,
    Color color,
    VoidCallback onTap,
  ) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(20),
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
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 32),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppTheme.secondaryColor,
                  ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  void _showComingSoon(BuildContext context, String feature) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$feature - ${'coming_soon'.tr()}'),
        backgroundColor: AppTheme.primaryColor,
      ),
    );
  }

  void _navigateToCategoriesTab() {
    // Cambiar al tab de categorías (índice 3)
    // Necesitamos acceder al HomeScreen para cambiar el tab
    final homeScreen = context.findAncestorStateOfType<_HomeScreenState>();
    if (homeScreen != null) {
      homeScreen.setState(() {
        homeScreen._selectedIndex = 3;
      });
    }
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
            onPressed: () {
              Navigator.of(context).pop();
              Navigator.of(context).pushReplacementNamed(LoginScreen.routeName);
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

  /// Ejecuta el proceso de sincronización desde DashboardTab
  Future<void> _executeSyncFromDashboard() async {
    try {
      print('🔄 Iniciando sincronización desde DashboardTab...');

      // Mostrar loading
      setState(() {
        isLoading = true;
      });

      // Mostrar mensaje de inicio
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('sync_preparing'.tr()),
          backgroundColor: AppTheme.primaryColor,
          duration: const Duration(seconds: 2),
        ),
      );

      // Paso 1: Sincronizar categorías
      await SyncHelper.syncCategories();
      print('✅ Categorías sincronizadas');

      // Paso 2: Sincronizar productos
      await SyncHelper.syncProducts();
      print('✅ Productos sincronizados');

      // Paso 3: Verificar integridad
      await SyncHelper.verifyDataIntegrity();
      print('✅ Integridad verificada');

      // Paso 4: Actualizar estadísticas
      await SyncHelper.updateGlobalStatistics();
      print('✅ Estadísticas actualizadas');

      // Recargar estadísticas locales
      await _loadStatistics();

      // Mostrar mensaje de éxito
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('sync_successful'.tr()),
          backgroundColor: Colors.green,
          duration: const Duration(seconds: 3),
        ),
      );
    } catch (e) {
      print('❌ Error en sincronización: $e');

      // Mostrar mensaje de error
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${'sync_error'.tr()}: $e'),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 5),
        ),
      );
    } finally {
      // Detener loading
      setState(() {
        isLoading = false;
      });
    }
  }
}

class SalesTab extends StatefulWidget {
  const SalesTab({super.key});

  @override
  State<SalesTab> createState() => _SalesTabState();
}

class _SalesTabState extends State<SalesTab> {
  int _cartCount = 0;

  @override
  void initState() {
    super.initState();
    _loadCartCount();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadCartCount();
  }

  Future<void> _loadCartCount() async {
    final count = await CartHelper.getCartCount();
    if (mounted) {
      setState(() {
        _cartCount = count;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: Text('sales'.tr()),
        backgroundColor: Colors.white,
        foregroundColor: AppTheme.secondaryColor,
        elevation: 0,
        actions: [
          Stack(
            children: [
              IconButton(
                icon: const Icon(Icons.shopping_cart),
                onPressed: () {
                  // TODO: Navegar a la pantalla del carrito
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('cart_screen_coming_soon'.tr()),
                    ),
                  );
                },
              ),
              if (_cartCount > 0)
                Positioned(
                  right: 8,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: Colors.red,
                      shape: BoxShape.circle,
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 16,
                      minHeight: 16,
                    ),
                    child: Text(
                      _cartCount > 99 ? '99+' : '$_cartCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.shopping_cart_outlined,
              size: 64,
              color: AppTheme.primaryColor,
            ),
            const SizedBox(height: 16),
            Text(
              'manage_sales'.tr(),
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
  int _totalProducts = 0;
  int _displayedProductsCount =
      50; // Cantidad de productos a mostrar inicialmente
  Timer? _searchDebounce;

  // Filtros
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
  Map<int, TextEditingController> _quantityControllers =
      {}; // Controllers para inputs de cantidad

  // Cliente seleccionado y grupo
  Customers? _selectedCustomer;
  CustomerGroup? _customerGroup;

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
    _loadCustomerData();
    _loadProducts();
    _loadCategories();
    _loadCartItems();
    CartHelper.orderCreatedNotifier.addListener(_onOrderCreated);
  }

  void _onOrderCreated() {
    if (mounted) _loadProducts(reset: true);
  }

  /// Carga los datos del cliente seleccionado y su grupo
  Future<void> _loadCustomerData() async {
    final globals = GlobalVariables();
    if (globals.tempCustomerId != null && globals.tempCustomerId! > 0) {
      try {
        // Cargar cliente desde la base de datos
        final customers = await Apis.instance.getCustomersFromDatabase();
        if (customers != null) {
          final customer = customers.firstWhere(
            (c) => c.customerId == globals.tempCustomerId,
            orElse: () => customers.first,
          );

          setState(() {
            _selectedCustomer = customer;
          });

          // Cargar grupo de cliente
          if (globals.tempCustomerGroupId != null &&
              globals.tempCustomerGroupId! > 0) {
            final groups = await Apis.instance.getCustomerGroupsFromDatabase();
            if (groups != null) {
              final group = groups.firstWhere(
                (g) => g.groupId == globals.tempCustomerGroupId,
                orElse: () => groups.first,
              );
              setState(() {
                _customerGroup = group;
              });
            }
          }
        }
      } catch (e) {
        print('Error cargando datos del cliente: $e');
      }
    }
    // Guardar cliente y grupo en la sesión del carrito para no perder los datos en cálculos
    if (_selectedCustomer != null || _customerGroup != null) {
      await CartHelper.saveCartCustomerAndGroup(
        _selectedCustomer?.toJson(),
        _customerGroup?.toJson(),
      );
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

  /// Carga categorías siempre desde la base de datos local (para filtros)
  Future<void> _loadCategories() async {
    setState(() {
      _isLoadingCategories = true;
    });

    try {
      final db = await SyncDatabase.database;
      final categories = await db.query(
        'categories',
        columns: ['cat_id', 'category_name', 'imageurl', 'image_blob'],
        orderBy: 'category_name ASC',
      );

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

  @override
  void dispose() {
    CartHelper.orderCreatedNotifier.removeListener(_onOrderCreated);
    _searchDebounce?.cancel();
    _scrollController.dispose();
    _searchController.dispose();
    // Limpiar controllers de cantidad
    for (var controller in _quantityControllers.values) {
      controller.dispose();
    }
    _quantityControllers.clear();
    super.dispose();
  }

  /// Muestra más productos
  void _showMoreProducts() {
    if (_isLoadingMore || !_hasMoreProducts) return;

    setState(() {
      _isLoadingMore = true;
    });

    _loadMoreProducts().then((_) {
      if (mounted) {
        setState(() {
          _displayedProductsCount = _products.length;
          _isLoadingMore = false;
        });
      }
    });
  }

  /// Muestra menos productos (reduce a la cantidad inicial)
  void _showLessProducts() {
    setState(() {
      _displayedProductsCount = _pageSize;
      // Si tenemos más productos cargados, mantenerlos en memoria pero mostrar menos
    });
  }

  /// Carga productos siempre desde la base de datos local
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
      // Siempre leer desde base de datos local
      print('📦 Obteniendo productos de la base de datos local...');
      await _loadProductsFromDatabase(reset: reset);
    } catch (e) {
      print('❌ Error cargando productos: $e');
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  /// Refresca productos desde la API (si hay internet) y actualiza la BD
  Future<void> _refreshProductsFromAPI() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _currentPage = 0;
      _products = [];
      _hasMoreProducts = true;
    });

    try {
      // Verificar conectividad
      final hasConnection = await ConnectivityHelper.hasInternetConnection();

      if (hasConnection) {
        print('🔄 Refrescando productos desde la API...');

        // Obtener productos desde la API
        final productsFromAPI = await Apis.instance.getProductos();

        if (productsFromAPI != null && productsFromAPI.isNotEmpty) {
          // Actualizar base de datos
          await Apis.instance.saveProductsToDatabase(productsFromAPI);
          print('✅ Productos actualizados en base de datos');

          // Recargar desde BD local
          await _loadProductsFromDatabase(reset: true);
        } else {
          // Si la API no devuelve datos, leer de BD local
          await _loadProductsFromDatabase(reset: true);
        }
      } else {
        // Sin conexión: mostrar mensaje y leer desde base de datos local
        print(
            '📵 Sin conexión - Obteniendo productos de la base de datos local...');
        await _loadProductsFromDatabase(reset: true);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('no_internet_connection'.tr()),
              backgroundColor: Colors.orange,
            ),
          );
        }
      }
    } catch (e) {
      print('❌ Error refrescando productos desde API: $e');
      // En caso de error, intentar desde base de datos local
      print('🔄 Intentando obtener productos desde base de datos local...');
      try {
        await _loadProductsFromDatabase(reset: true);
      } catch (_) {
        // Si la BD también falla, dejar lista vacía
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('error_refreshing_products'.tr()),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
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

      // Leer productos desde la base de datos local
      final db = await SyncDatabase.database;

      // Verificar si la tabla existe
      final tableExists = await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE type='table' AND name='products'");

      if (tableExists.isEmpty) {
        throw Exception('La tabla products no existe en la base de datos');
      }

      // Construir condiciones de filtro
      final List<String> whereConditions = [];
      final List<dynamic> whereArgs = [];

      // Búsqueda por texto
      if (_searchQuery.isNotEmpty) {
        whereConditions.add('(LOWER(name) LIKE ? OR LOWER(sku) LIKE ?)');
        whereArgs.add('%$_searchQuery%');
        whereArgs.add('%$_searchQuery%');
      }

      // Filtro por categorías
      if (_selectedCategories.isNotEmpty) {
        final placeholders = _selectedCategories.map((_) => '?').join(',');
        whereConditions.add('cat_id IN ($placeholders)');
        whereArgs.addAll(_selectedCategories);
      }

      // Filtro por precio (solo si el usuario cambió los valores)
      // Los valores por defecto son 0.0 y 10000.0, así que solo filtrar si son diferentes
      if (_minPrice > 0.0 || (_maxPrice < 10000.0 && _maxPrice > 0)) {
        whereConditions.add(
            'CAST(sale_price AS REAL) >= ? AND CAST(sale_price AS REAL) <= ?');
        whereArgs.add(_minPrice);
        whereArgs.add(_maxPrice);
      }

      // Filtro por stock (solo si el usuario cambió los valores)
      // Los valores por defecto son 0.0 y 1000.0, así que solo filtrar si son diferentes
      if (_minStock > 0.0 || (_maxStock < 1000.0 && _maxStock > 0)) {
        whereConditions.add('stock >= ? AND stock <= ?');
        whereArgs.add(_minStock);
        whereArgs.add(_maxStock);
      }

      // Construir la consulta SQL
      final whereClause = whereConditions.isNotEmpty
          ? 'WHERE ${whereConditions.join(' AND ')}'
          : '';

      // Consultar productos con paginación y filtros
      final offset = _currentPage * _pageSize;
      List<Map<String, dynamic>> products;

      // Contar total de productos con filtros
      if (reset || _totalProducts == 0) {
        final countResult = await db.rawQuery('''
          SELECT COUNT(*) as count FROM products $whereClause
        ''', whereArgs);
        _totalProducts = countResult.first['count'] as int;
        print('📊 Total de productos con filtros: $_totalProducts');
      }

      if (_totalProducts == 0 && reset) {
        // Solo mostrar error si es la primera carga, no si es paginación
        if (mounted) {
          setState(() {
            _isLoading = false;
            _hasMoreProducts = false;
          });
        }
        return;
      }

      // Obtener productos con filtros
      products = await db.rawQuery('''
        SELECT * FROM products 
        $whereClause
        ORDER BY name ASC
        LIMIT ? OFFSET ?
      ''', [...whereArgs, _pageSize, offset]);

      print(
          '📦 Productos obtenidos: ${products.length} (página $_currentPage, offset: $offset)');

      if (mounted) {
        setState(() {
          if (reset) {
            _products = products;
            _displayedProductsCount =
                products.length > _pageSize ? _pageSize : products.length;
          } else {
            _products.addAll(products);
            _displayedProductsCount = _products.length;
          }
          _currentPage++;
          _hasMoreProducts = _products.length < _totalProducts;
          _isLoading = false;
        });
      }
    } catch (e) {
      print('❌ Error cargando productos: $e');
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _loadMoreProducts() async {
    if (_isLoadingMore || !_hasMoreProducts) return;

    setState(() {
      _isLoadingMore = true;
    });

    try {
      await _loadProducts(reset: false);
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingMore = false;
        });
      }
    }
  }

  /// Muestra el diálogo de selección de clientes
  Future<Customers?> _showCustomerSelectionDialog(BuildContext context) async {
    // Cargar clientes primero
    List<Customers> customers = [];
    try {
      final customersList = await Apis.instance.getCustomersFromDatabase();
      customers = customersList ?? [];
    } catch (e) {
      print('Error cargando clientes: $e');
    }

    return showDialog<Customers?>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        String searchQuery = '';
        final searchController = TextEditingController();

        return StatefulBuilder(
          builder: (context, setDialogState) {
            // Filtrar clientes según búsqueda
            final filteredCustomers = searchQuery.isEmpty
                ? customers
                : customers.where((customer) {
                    final name = customer.name?.toLowerCase() ?? '';
                    final businessName =
                        customer.businessName?.toLowerCase() ?? '';
                    final taxId = customer.taxId?.toLowerCase() ?? '';
                    final query = searchQuery.toLowerCase();
                    return name.contains(query) ||
                        businessName.contains(query) ||
                        taxId.contains(query);
                  }).toList();

            return AlertDialog(
              title: Row(
                children: [
                  const Icon(Icons.person, color: AppTheme.primaryColor),
                  const SizedBox(width: 8),
                  Expanded(child: Text('customer_selection'.tr())),
                ],
              ),
              content: SizedBox(
                width: double.maxFinite,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Campo de búsqueda
                    TextField(
                      controller: searchController,
                      decoration: InputDecoration(
                        hintText: 'search_customers'.tr(),
                        prefixIcon: const Icon(Icons.search),
                        border: const OutlineInputBorder(),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                      ),
                      onChanged: (value) {
                        setDialogState(() {
                          searchQuery = value;
                        });
                      },
                    ),
                    const SizedBox(height: 16),
                    // Lista de clientes
                    if (filteredCustomers.isEmpty)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.all(20.0),
                          child: Text(
                            searchQuery.isEmpty
                                ? 'no_customers_found'.tr()
                                : 'no_customers_match_search'.tr(),
                            style: TextStyle(color: Colors.grey[600]),
                          ),
                        ),
                      )
                    else
                      Flexible(
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: filteredCustomers.length,
                          itemBuilder: (context, index) {
                            final customer = filteredCustomers[index];
                            return ListTile(
                              leading: CircleAvatar(
                                backgroundColor:
                                    AppTheme.primaryColor.withOpacity(0.1),
                                child: Icon(
                                  Icons.person,
                                  color: AppTheme.primaryColor,
                                ),
                              ),
                              title: Text(
                                customer.name ?? 'N/A',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (customer.businessName != null &&
                                      customer.businessName!.isNotEmpty)
                                    Text(customer.businessName!),
                                  if (customer.taxId != null &&
                                      customer.taxId!.isNotEmpty)
                                    Text('Tax ID: ${customer.taxId}'),
                                  if (customer.discount != null &&
                                      customer.discount! > 0)
                                    Text(
                                      'Discount: ${customer.discount}%',
                                      style: TextStyle(
                                        color: AppTheme.primaryColor,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                ],
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () {
                                Navigator.of(dialogContext).pop(customer);
                              },
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(null),
                  child: Text('cancel'.tr()),
                ),
              ],
            );
          },
        );
      },
    );
  }

  /// Construye el card con información del cliente seleccionado
  Widget _buildCustomerCard() {
    if (_selectedCustomer == null) return const SizedBox.shrink();

    return InkWell(
      onTap: () async {
        // Mostrar diálogo de selección de clientes
        final selectedCustomer = await _showCustomerSelectionDialog(context);

        if (selectedCustomer != null && mounted) {
          // Actualizar variables globales
          final globals = GlobalVariables();
          globals.tempCustomerId = selectedCustomer.customerId;
          globals.tempCustomerGroupId = selectedCustomer.groupId;
          globals.tempCustomerDiscount =
              selectedCustomer.discount?.toDouble() ?? 0.0;

          // Recargar datos del cliente y grupo
          await _loadCustomerData();

          // Recargar productos para aplicar nuevos precios
          await _loadProducts(reset: true);
        }
      },
      borderRadius: BorderRadius.circular(12),
      child: Container(
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withOpacity(0.1),
              spreadRadius: 1,
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
          border: Border.all(
            color: AppTheme.primaryColor.withOpacity(0.2),
            width: 1,
          ),
        ),
        child: Row(
          children: [
            // Icono del cliente
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: AppTheme.primaryColor.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.person,
                color: AppTheme.primaryColor,
                size: 30,
              ),
            ),
            const SizedBox(width: 16),
            // Información del cliente
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _selectedCustomer!.name ?? 'N/A',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.secondaryColor,
                    ),
                  ),
                  if (_selectedCustomer!.businessName != null &&
                      _selectedCustomer!.businessName!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      _selectedCustomer!.businessName!,
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey[700],
                      ),
                    ),
                  ],
                  if (_selectedCustomer!.commercialAddress != null &&
                      _selectedCustomer!.commercialAddress!.isNotEmpty) ...[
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
                            _selectedCustomer!.commercialAddress!,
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
                  // Mostrar información de ajuste de precio si aplica
                  if (_customerGroup != null) ...[
                    Builder(
                      builder: (context) {
                        final percentageOnPrice =
                            _customerGroup!.percentageOnPrice?.toLowerCase() ??
                                '';
                        final percentPriceAmount =
                            _customerGroup!.percentPriceAmount ?? '';

                        // Verificar si contiene "increase" o "decrease"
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
                                      ? Colors.green.withOpacity(0.1)
                                      : Colors.orange.withOpacity(0.1),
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
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Card del cliente seleccionado
        if (_selectedCustomer != null) _buildCustomerCard(),
        // Search bar con selector de vista
        Container(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'search_products'.tr(),
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _searchController.clear();
                            setState(() {
                              _searchQuery = '';
                            });
                          },
                        )
                      : null,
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
              const SizedBox(height: 12),
              // Filtro y Selector de tipo de vista
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Icono de filtro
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
                  // Selector de tipo de vista
                  Row(
                    children: [
                      _buildViewTypeButton(
                        icon: Icons.view_list,
                        label: 'Lista',
                        viewType: ProductViewType.lista,
                      ),
                      const SizedBox(width: 8),
                      _buildViewTypeButton(
                        icon: Icons.grid_view,
                        label: 'Grid',
                        viewType: ProductViewType.grid,
                      ),
                      const SizedBox(width: 8),
                      _buildViewTypeButton(
                        icon: Icons.view_module,
                        label: 'Card',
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
      ],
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
                }).toList(),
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

  // Obtener datos del producto de forma segura
  Map<String, dynamic> _getProductData(Map<String, dynamic> product) {
    final proId = _safeInt(product['pro_id'] ?? product['id']);
    final sku = _safeString(product['sku'] ?? 'N/A');
    final productName =
        _safeString(product['name'] ?? product['product_name'] ?? 'Producto');
    final originalPrice =
        _safeDouble(product['sale_price'] ?? product['price']);
    // En pantalla de productos: precio según percentage_on_price y percent_price_amount del grupo
    final adjustedPrice = _calculateAdjustedPrice(originalPrice);
    final stock = _safeDouble(product['stock'] ?? 0);
    final unitType = _safeString(product['unit_type'] ?? '');
    final minimumStockRaw = _safeDouble(product['minimum_stock'] ?? 1);
    final minimumStock =
        minimumStockRaw == 0 ? 1 : minimumStockRaw; // MOQ por defecto 1 si es 0
    final imageBlob = product['image_blob'] as Uint8List?;
    // Usar Img primero, si no está disponible usar imgURL como fallback
    final imgField = _safeString(product['Img'] ?? product['img'] ?? '');
    final imgUrlField =
        _safeString(product['imgURL'] ?? product['img_url'] ?? '');
    final imageUrl = imgField.isNotEmpty ? imgField : imgUrlField;

    return {
      'proId': proId,
      'sku': sku,
      'name': productName,
      'price': adjustedPrice, // Usar precio ajustado
      'originalPrice':
          originalPrice, // Guardar precio original por si se necesita
      'stock': stock,
      'unitType': unitType,
      'minimumStock': minimumStock,
      'imageBlob': imageBlob,
      'imageUrl': imageUrl,
    };
  }

  // Vista de Lista
  Widget _buildListView(List<Map<String, dynamic>> products) {
    final displayedProducts = products.take(_displayedProductsCount).toList();
    final hasMore =
        _displayedProductsCount < products.length || _hasMoreProducts;
    final canShowLess = _displayedProductsCount > _pageSize;

    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: displayedProducts.length,
            itemBuilder: (context, index) {
              final product = displayedProducts[index];
              final data = _getProductData(product);
              return _buildListItem(data);
            },
          ),
        ),
        // Botones de paginación
        if (hasMore || canShowLess)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 10,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (canShowLess)
                  ElevatedButton.icon(
                    onPressed: _isLoadingMore ? null : _showLessProducts,
                    icon: const Icon(Icons.expand_less),
                    label: Text('show_less'.tr()),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.grey[300],
                      foregroundColor: Colors.grey[800],
                      padding: const EdgeInsets.symmetric(
                          horizontal: 24, vertical: 12),
                    ),
                  ),
                if (canShowLess && hasMore) const SizedBox(width: 16),
                if (hasMore)
                  ElevatedButton.icon(
                    onPressed: _isLoadingMore ? null : _showMoreProducts,
                    icon: _isLoadingMore
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.expand_more),
                    label: Text('show_more'.tr()),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 24, vertical: 12),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  // Vista de Grid
  Widget _buildGridView(List<Map<String, dynamic>> products) {
    final displayedProducts = products.take(_displayedProductsCount).toList();
    final hasMore =
        _displayedProductsCount < products.length || _hasMoreProducts;
    final canShowLess = _displayedProductsCount > _pageSize;

    return Column(
      children: [
        Expanded(
          child: GridView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 0.75,
            ),
            itemCount: displayedProducts.length,
            itemBuilder: (context, index) {
              final product = displayedProducts[index];
              final data = _getProductData(product);
              return _buildGridItem(data);
            },
          ),
        ),
        // Botones de paginación
        if (hasMore || canShowLess)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 10,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (canShowLess)
                  ElevatedButton.icon(
                    onPressed: _isLoadingMore ? null : _showLessProducts,
                    icon: const Icon(Icons.expand_less),
                    label: Text('show_less'.tr()),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.grey[300],
                      foregroundColor: Colors.grey[800],
                      padding: const EdgeInsets.symmetric(
                          horizontal: 24, vertical: 12),
                    ),
                  ),
                if (canShowLess && hasMore) const SizedBox(width: 16),
                if (hasMore)
                  ElevatedButton.icon(
                    onPressed: _isLoadingMore ? null : _showMoreProducts,
                    icon: _isLoadingMore
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.expand_more),
                    label: Text('show_more'.tr()),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 24, vertical: 12),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  // Vista de Card
  Widget _buildCardView(List<Map<String, dynamic>> products) {
    final displayedProducts = products.take(_displayedProductsCount).toList();
    final hasMore =
        _displayedProductsCount < products.length || _hasMoreProducts;
    final canShowLess = _displayedProductsCount > _pageSize;

    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: displayedProducts.length,
            itemBuilder: (context, index) {
              final product = displayedProducts[index];
              final data = _getProductData(product);
              return _buildCardItem(data);
            },
          ),
        ),
        // Botones de paginación
        if (hasMore || canShowLess)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 10,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (canShowLess)
                  ElevatedButton.icon(
                    onPressed: _isLoadingMore ? null : _showLessProducts,
                    icon: const Icon(Icons.expand_less),
                    label: Text('show_less'.tr()),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.grey[300],
                      foregroundColor: Colors.grey[800],
                      padding: const EdgeInsets.symmetric(
                          horizontal: 24, vertical: 12),
                    ),
                  ),
                if (canShowLess && hasMore) const SizedBox(width: 16),
                if (hasMore)
                  ElevatedButton.icon(
                    onPressed: _isLoadingMore ? null : _showMoreProducts,
                    icon: _isLoadingMore
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.expand_more),
                    label: Text('show_more'.tr()),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 24, vertical: 12),
                    ),
                  ),
              ],
            ),
          ),
      ],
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

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            spreadRadius: 1,
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          // Imagen
          Container(
            width: 70,
            height: 70,
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: _buildProductImage(imageBlob, imageUrl, color,
                width: 70, height: 70),
          ),
          const SizedBox(width: 12),
          // Información
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.secondaryColor,
                      ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  'SKU: $sku',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Colors.grey[600],
                      ),
                ),
                const SizedBox(height: 4),
                // Unit Type y Minimum Stock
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
                      child: Row(
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            size: 12,
                            color: Colors.grey[600],
                          ),
                          const SizedBox(width: 2),
                          Text(
                            'MOQ: $moq',
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: Colors.grey[600],
                                      fontSize: 11,
                                    ),
                          ),
                        ],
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
                      '\$${price.toStringAsFixed(2)}',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: AppTheme.successColor,
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Botones del carrito
                _buildCartButtons(proId, data),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Item de Grid
  Widget _buildGridItem(Map<String, dynamic> data) {
    final proId = data['proId'] as int;
    final sku = data['sku'] as String;
    final name = data['name'] as String;
    final price = data['price'] as double;
    final stock = data['stock'] as double;
    final imageBlob = data['imageBlob'] as Uint8List?;
    final imageUrl = data['imageUrl'] as String?;

    final color = _getProductColor(proId);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            spreadRadius: 1,
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Imagen
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: _buildProductImage(imageBlob, imageUrl, color),
            ),
          ),
          const SizedBox(height: 8),
          // Nombre
          Text(
            name,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppTheme.secondaryColor,
                ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          // SKU
          Text(
            'SKU: $sku',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Colors.grey[600],
                  fontSize: 11,
                ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 6),
          // Unit Type y Minimum Stock
          if (data['unitType'] != null &&
              (data['unitType'] as String).isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '${'unit_type'.tr()}: ${data['unitType']}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Colors.grey[600],
                      fontSize: 10,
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
                  moqRaw = int.tryParse(minimumStockValue.toString()) ?? 1;
                }
              }
              final moq = moqRaw == 0 ? 1 : moqRaw;
              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 12,
                      color: Colors.grey[600],
                    ),
                    const SizedBox(width: 2),
                    Text(
                      'MOQ: $moq',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Colors.grey[600],
                            fontSize: 10,
                          ),
                    ),
                  ],
                ),
              );
            },
          ),
          // Stock y Precio
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.inventory_2,
                    size: 14,
                    color: stock > 0 ? AppTheme.successColor : Colors.red,
                  ),
                  const SizedBox(width: 2),
                  Text(
                    '${stock.toInt()}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: stock > 0 ? AppTheme.successColor : Colors.red,
                          fontWeight: FontWeight.w600,
                          fontSize: 11,
                        ),
                  ),
                ],
              ),
              Text(
                '\$${price.toStringAsFixed(2)}',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppTheme.successColor,
                      fontWeight: FontWeight.bold,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Botones del carrito
          _buildCartButtons(proId, data),
        ],
      ),
    );
  }

  /// Construye los botones del carrito (agregar, eliminar, notas)
  Widget _buildCartButtons(int proId, Map<String, dynamic> data) {
    final isInCart = _cartProductIds.contains(proId);
    final cartItem = _cartItems[proId];
    final quantity = cartItem?['quantity'] as int? ?? 1;
    // Manejar minimumStock que puede ser int, double o null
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
    final moq = moqRaw == 0 ? 1 : moqRaw; // MOQ por defecto 1 si es 0

    // Obtener o crear controller para este producto
    if (!_quantityControllers.containsKey(proId)) {
      // Si no está en el carrito, usar MOQ como valor por defecto
      final defaultValue = isInCart ? quantity : moq;
      _quantityControllers[proId] =
          TextEditingController(text: defaultValue.toString());
    }
    final quantityController = _quantityControllers[proId]!;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!isInCart) ...[
            // Input de cantidad (clickeable para abrir diálogo)
            InkWell(
              onTap: () => _showQuantityDialog(proId, moq, moq,
                  isInCart: false,
                  unitPrice: (data['price'] as double?) ?? 0.0),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: 50,
                padding:
                    const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border:
                      Border.all(color: AppTheme.primaryColor.withOpacity(0.3)),
                ),
                child: Text(
                  moq.toString(),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.primaryColor,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            // Botón agregar (solo icono, moderno)
            Material(
              color: AppTheme.primaryColor,
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                onTap: () {
                  final qty = int.tryParse(quantityController.text) ?? moq;
                  final price = (data['price'] as double?) ?? 0.0;
                  if (price <= 0) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('no_zero_price_product'.tr()),
                        backgroundColor: Colors.orange,
                        behavior: SnackBarBehavior.floating,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    );
                    return;
                  }
                  if (qty < 1) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('La cantidad mínima es $moq'),
                        backgroundColor: Colors.orange,
                        behavior: SnackBarBehavior.floating,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    );
                    return;
                  }
                  if (qty >= moq) {
                    _addToCart(proId, quantity: qty);
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('La cantidad mínima es $moq'),
                        backgroundColor: Colors.orange,
                        behavior: SnackBarBehavior.floating,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    );
                  }
                },
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  child: const Icon(
                    Icons.add_shopping_cart,
                    size: 20,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
          if (isInCart) ...[
            // Botón remover (solo icono, moderno)
            Material(
              color: Colors.red[50],
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                onTap: () => _removeFromCart(proId),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  child: Icon(
                    Icons.remove_shopping_cart,
                    size: 20,
                    color: Colors.red[700],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            // Input de cantidad (clickeable para abrir diálogo)
            InkWell(
              onTap: () =>
                  _showQuantityDialog(proId, quantity, moq, isInCart: true),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: 50,
                padding:
                    const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border:
                      Border.all(color: AppTheme.primaryColor.withOpacity(0.3)),
                ),
                child: Text(
                  quantity.toString(),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.primaryColor,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            // Botón notas (solo icono, moderno)
            Material(
              color: Colors.blue[50],
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                onTap: () =>
                    _showNotesDialog(proId, cartItem?['notes'] as String?),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  child: Icon(
                    Icons.note_outlined,
                    size: 20,
                    color: Colors.blue[700],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Muestra un diálogo elegante y compacto para editar la cantidad y notas
  Future<void> _showQuantityDialog(int proId, int currentQuantity, int moq,
      {required bool isInCart, double? unitPrice}) async {
    final moqFinal = moq == 0 ? 1 : moq; // MOQ por defecto 1 si es 0
    // Si no está en el carrito, usar MOQ como valor por defecto
    final defaultValue = isInCart ? currentQuantity : moqFinal;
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
                          color: AppTheme.primaryColor.withOpacity(0.1),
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

  // Item de Card
  Widget _buildCardItem(Map<String, dynamic> data) {
    final proId = data['proId'] as int;
    final sku = data['sku'] as String;
    final name = data['name'] as String;
    final price = data['price'] as double;
    final stock = data['stock'] as double;
    final imageBlob = data['imageBlob'] as Uint8List?;
    final imageUrl = data['imageUrl'] as String?;

    final color = _getProductColor(proId);

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.15),
            spreadRadius: 2,
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Imagen grande
          Container(
            height: 200,
            width: double.infinity,
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(16),
                topRight: Radius.circular(16),
              ),
            ),
            child: ClipRRect(
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(16),
                topRight: Radius.circular(16),
              ),
              child: _buildProductImage(imageBlob, imageUrl, color,
                  width: double.infinity, height: 200),
            ),
          ),
          // Contenido
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Nombre
                Text(
                  name,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.secondaryColor,
                      ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 8),
                // SKU
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.grey[100],
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'SKU: $sku',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Colors.grey[700],
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
                const SizedBox(height: 12),
                // Unit Type y Minimum Stock
                if (data['unitType'] != null &&
                    (data['unitType'] as String).isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      '${'unit_type'.tr()}: ${data['unitType']}',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Colors.grey[600],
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
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            size: 16,
                            color: Colors.grey[600],
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'MOQ: $moq',
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                                  color: Colors.grey[600],
                                ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                // Stock y Precio
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Stock
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: stock > 0
                            ? AppTheme.successColor.withOpacity(0.1)
                            : Colors.red.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.inventory_2,
                            size: 18,
                            color:
                                stock > 0 ? AppTheme.successColor : Colors.red,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Stock: ${stock.toInt()}',
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                                  color: stock > 0
                                      ? AppTheme.successColor
                                      : Colors.red,
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                        ],
                      ),
                    ),
                    // Precio
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryColor.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '\$${price.toStringAsFixed(2)}',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              color: AppTheme.primaryColor,
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                // Botones del carrito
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

  /// Construye la imagen del producto usando BLOB, getImage o icono por defecto
  Widget _buildProductImage(Uint8List? imageBlob, String? imageUrl, Color color,
      {double? width, double? height}) {
    // Si hay BLOB, usarlo directamente
    if (imageBlob != null && imageBlob.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.memory(
          imageBlob,
          width: width,
          height: height,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) {
            return _buildDefaultProductIcon(color, size: width ?? 30);
          },
        ),
      );
    }

    // Si no hay BLOB pero hay URL, usar getImage para descargarla
    if (imageUrl != null && imageUrl.isNotEmpty) {
      return FutureBuilder<Uint8List?>(
        future: Apis.instance.getImage(imageUrl),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            // Mostrar indicador de carga mientras se descarga
            return Center(
              child: SizedBox(
                width: (width ?? 30) * 0.6,
                height: (height ?? 30) * 0.6,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(color),
                ),
              ),
            );
          }

          if (snapshot.hasData &&
              snapshot.data != null &&
              snapshot.data!.isNotEmpty) {
            // Mostrar imagen descargada
            return ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.memory(
                snapshot.data!,
                width: width,
                height: height,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return _buildDefaultProductIcon(color, size: width ?? 30);
                },
              ),
            );
          }

          // Si falla la descarga o no hay datos, mostrar icono por defecto
          return _buildDefaultProductIcon(color, size: width ?? 30);
        },
      );
    }

    // Si no hay ni BLOB ni URL, mostrar icono por defecto
    return _buildDefaultProductIcon(color, size: width ?? 30);
  }

  /// Construye el icono por defecto para productos sin imagen
  Widget _buildDefaultProductIcon(Color color, {double size = 30}) {
    // Iconos para diferentes productos
    final icons = [
      Icons.inventory,
      Icons.shopping_bag,
      Icons.local_grocery_store,
      Icons.category,
      Icons.star,
      Icons.favorite,
      Icons.shopping_cart,
      Icons.store,
    ];

    final iconIndex = DateTime.now().millisecond % icons.length;
    final icon = icons[iconIndex];

    return Icon(
      icon,
      size: size,
      color: color,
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
  String? _errorMessage;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  /// Carga categorías siempre desde la base de datos local
  Future<void> _loadCategories() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      print('📦 Cargando categorías desde la base de datos local...');

      // Leer categorías desde la base de datos local
      final categories = await ImageDatabaseHelper.getCategoriesWithImages();

      print('📋 Categorías obtenidas: ${categories.length}');

      if (mounted) {
        setState(() {
          _categories = categories;
          _isLoading = false;
        });
      }
    } catch (e) {
      print('❌ Error cargando categorías: $e');
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  /// Refresca categorías desde la API (si hay internet) y actualiza la BD
  Future<void> _refreshCategoriesFromAPI() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // Verificar conectividad
      final hasConnection = await ConnectivityHelper.hasInternetConnection();

      if (hasConnection) {
        print('🔄 Refrescando categorías desde la API...');

        // Obtener categorías desde la API
        final categoriesFromAPI = await Apis.instance.getCategories();

        if (categoriesFromAPI != null && categoriesFromAPI.isNotEmpty) {
          // Actualizar base de datos
          await Apis.instance.saveCategoriesToDatabase(categoriesFromAPI);
          print('✅ Categorías actualizadas en base de datos');

          // Recargar desde BD local
          await _loadCategories();
        } else {
          // Si la API no devuelve datos, leer de BD local
          await _loadCategories();
        }
      } else {
        // Sin conexión: mostrar mensaje y leer desde base de datos local
        print(
            '📵 Sin conexión - Obteniendo categorías de la base de datos local...');
        await _loadCategories();

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('no_internet_connection'.tr()),
              backgroundColor: Colors.orange,
            ),
          );
        }
      }
    } catch (e) {
      print('❌ Error refrescando categorías desde API: $e');
      // En caso de error, intentar desde base de datos local
      await _loadCategories();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('error_refreshing_categories'.tr()),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Search bar with refresh and add buttons
        Container(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: 'search_categories'.tr(),
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchController.clear();
                              setState(() {
                                _searchQuery = '';
                              });
                            },
                          )
                        : null,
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
                    setState(() {
                      _searchQuery = value.toLowerCase();
                    });
                  },
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.refresh),
                onPressed: _refreshCategoriesFromAPI,
                tooltip: 'refresh'.tr(),
              ),
            ],
          ),
        ),
        // Categories content
        Expanded(
          child: _buildCategoriesBody(),
        ),
      ],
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
              onPressed: _refreshCategoriesFromAPI,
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
              onPressed: _loadCategories,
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
          // Filtrar categorías según la búsqueda
          Builder(
            builder: (context) {
              final filteredCategories = _searchQuery.isEmpty
                  ? _categories
                  : _categories.where((category) {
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

              // Grid de categorías filtradas
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 1.2,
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
    final catId = category['cat_id'] as int? ?? 0;
    final categoryName = category['category_name'] as String? ?? 'Categoría';
    final imageBlob = category['image_blob'] as Uint8List?;
    // Usar imageurl primero, si no está disponible usar images como fallback
    final imageUrl =
        category['imageurl'] as String? ?? category['images'] as String?;
    // Obtener conteo de productos asociados
    final productCount = category['product_count'] as int? ?? 0;

    // Colores para diferentes categorías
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

    final colorIndex = catId % colors.length;
    final color = colors[colorIndex];

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            spreadRadius: 1,
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Imagen de la categoría (BLOB, getImage o por defecto)
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: _buildCategoryImage(imageBlob, imageUrl, color),
          ),
          const SizedBox(height: 8),
          Text(
            categoryName,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppTheme.secondaryColor,
                ),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          // Mostrar conteo de productos asociados
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '$productCount ${'items'.tr()}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w500,
                    fontSize: 11,
                  ),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }

  /// Construye la imagen de la categoría usando BLOB, getImage o icono por defecto
  Widget _buildCategoryImage(
      Uint8List? imageBlob, String? imageUrl, Color color) {
    // Si hay BLOB, usarlo directamente
    if (imageBlob != null && imageBlob.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.memory(
          imageBlob,
          width: 60,
          height: 60,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) {
            return _buildDefaultCategoryIcon(color);
          },
        ),
      );
    }

    // Si no hay BLOB pero hay URL, usar getImage para descargarla
    if (imageUrl != null && imageUrl.isNotEmpty) {
      return FutureBuilder<Uint8List?>(
        future: Apis.instance.getImage(imageUrl),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            // Mostrar indicador de carga mientras se descarga
            return Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(color),
                ),
              ),
            );
          }

          if (snapshot.hasData &&
              snapshot.data != null &&
              snapshot.data!.isNotEmpty) {
            // Mostrar imagen descargada
            return ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.memory(
                snapshot.data!,
                width: 60,
                height: 60,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return _buildDefaultCategoryIcon(color);
                },
              ),
            );
          }

          // Si falla la descarga o no hay datos, mostrar icono por defecto
          return _buildDefaultCategoryIcon(color);
        },
      );
    }

    // Si no hay ni BLOB ni URL, mostrar icono por defecto
    return _buildDefaultCategoryIcon(color);
  }

  /// Construye el icono por defecto para categorías sin imagen
  Widget _buildDefaultCategoryIcon(Color color) {
    // Iconos para diferentes categorías
    final icons = [
      Icons.category,
      Icons.devices,
      Icons.checkroom,
      Icons.home,
      Icons.sports,
      Icons.book,
      Icons.toys,
      Icons.local_grocery_store,
    ];

    final iconIndex = DateTime.now().millisecond % icons.length;
    final icon = icons[iconIndex];

    return Icon(
      icon,
      size: 30,
      color: color,
    );
  }
}

class ProfileTab extends StatelessWidget {
  const ProfileTab({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: Text('profile'.tr()),
        backgroundColor: Colors.white,
        foregroundColor: AppTheme.secondaryColor,
        elevation: 0,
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
