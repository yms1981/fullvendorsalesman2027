import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/app_theme.dart';
import '../Models/Customers.dart';
import '../Models/Country_Model.dart';
import '../Models/CatalogLink_Model.dart';
import '../network/apis.dart';
import '../network/telecom_apis.dart';
import '../utils/CatalogMessageHelper.dart';
import '../utils/ConnectivityHelper.dart';
import '../utils/NumberFormatters.dart';
import '../utils/PhoneFormatter.dart';
import 'CreateCustomerScreen.dart';
import 'CustomerDetailsScreen.dart';

class CustomersTab extends StatefulWidget {
  const CustomersTab({super.key});

  @override
  State<CustomersTab> createState() => _CustomersTabState();
}

class _CustomersTabState extends State<CustomersTab> {
  List<Customers> _customers = [];
  List<Country_Model> _countries = [];
  bool _isLoading = false;
  String? _errorMessage;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadCustomers();
    _loadCountries();
  }
  
  /// Carga los países desde la base de datos
  Future<void> _loadCountries() async {
    try {
      final countries = await Apis.instance.getCountries();
      if (countries != null && mounted) {
        setState(() {
          _countries = countries;
        });
      }
    } catch (e) {
      print('Error cargando países: $e');
    }
  }
  
  Country_Model? _findCountryByName(String? countryName) {
    return PhoneFormatter.findCountryByName(_countries, countryName);
  }

  String? _getFlagPath(String? sortname) {
    if (sortname == null || sortname.isEmpty) return null;
    return 'assets/flags/${sortname.toLowerCase()}.png';
  }

  String _getFormattedPhone(String? phone, Country_Model? country) {
    return PhoneFormatter.formatForDisplay(phone, country);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Carga clientes desde la BD local (tras sync).
  Future<void> _loadCustomers() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      print('📦 Obteniendo clientes de la base de datos local...');
      await _loadCustomersFromDatabase();
    } catch (e) {
      print('❌ Error cargando clientes: $e');
      if (mounted) {
        setState(() {
          _errorMessage = 'Error al cargar clientes: $e';
          _isLoading = false;
        });
      }
    }
  }

  /// Refresh: API → BD local → UI. Sin Refresh, la lista siempre es local.
  Future<void> _refreshCustomersFromAPI() async {
    final online = await ConnectivityHelper.hasInternetConnection();
    if (!online) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('no_internet_connection'.tr()),
          backgroundColor: Colors.orange,
        ),
      );
      await _loadCustomers();
      return;
    }

    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('syncing'.tr()),
        backgroundColor: AppTheme.primaryColor,
        duration: const Duration(seconds: 1),
      ),
    );

    try {
      await Apis.instance.getCustomers(forceRemote: true);
      await _loadCustomersFromDatabase();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${_customers.length} ${'customers'.tr()}'),
          backgroundColor: Colors.green,
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      print('❌ Refresh clientes: $e');
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'sync_error'.tr()}: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
  
  Future<void> _saveCustomersToDatabaseInBackground(List<Customers> customers) async {
    // Actualizar en segundo plano sin bloquear la UI
    try {
      await Apis.instance.saveCustomersToDatabase(customers);
      print('✅ Clientes actualizados en base de datos en segundo plano');
    } catch (e) {
      print('❌ Error actualizando clientes en BD en segundo plano: $e');
    }
  }
  
  Future<void> _loadCustomersFromDatabase() async {
    try {
      print('🔄 Cargando clientes desde la base de datos local...');
      final customers = await Apis.instance.getCustomersFromDatabase();

      if (customers != null && customers.isNotEmpty) {
        if (mounted) {
          setState(() {
            _customers = customers;
            _isLoading = false;
          });
          print('✅ ${customers.length} clientes cargados desde BD local');
        }
      } else {
        if (mounted) {
          setState(() {
            _errorMessage = 'No se pudieron cargar los clientes';
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Error al cargar clientes: $e';
          _isLoading = false;
        });
      }
      print('❌ Error cargando clientes desde BD local: $e');
    }
  }

  List<Customers> get _filteredCustomers {
    if (_searchQuery.isEmpty) return _customers;

    return _customers.where((customer) {
      final name = customer.name?.toLowerCase() ?? '';
      final businessName = customer.businessName?.toLowerCase() ?? '';
      final email = customer.email?.toLowerCase() ?? '';
      final phone = customer.phone?.toLowerCase() ?? '';
      final query = _searchQuery.toLowerCase();

      return name.contains(query) ||
          businessName.contains(query) ||
          email.contains(query) ||
          phone.contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Barra de búsqueda y botón refresh
        Container(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: 'search_customers'.tr(),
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
                      borderSide: BorderSide(color: Colors.grey.shade300),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: AppTheme.primaryColor),
                    ),
                  ),
                  onChanged: (value) {
                    setState(() {
                      _searchQuery = value;
                    });
                  },
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.refresh),
                onPressed: _refreshCustomersFromAPI,
                tooltip: 'refresh'.tr(),
              ),
              IconButton(
                icon: const Icon(Icons.add),
                onPressed: _showAddCustomerDialog,
                tooltip: 'add_customer'.tr(),
              ),
            ],
          ),
        ),

        // Contenido principal
        Expanded(
          child: _buildContent(),
        ),
      ],
    );
  }

  Widget _buildContent() {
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
              color: Colors.grey.shade400,
            ),
            const SizedBox(height: 16),
            Text(
              _errorMessage!,
              style: TextStyle(
                fontSize: 16,
                color: Colors.grey.shade600,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _loadCustomers,
              child: Text('retry'.tr()),
            ),
          ],
        ),
      );
    }

    if (_filteredCustomers.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              _searchQuery.isEmpty ? Icons.people_outline : Icons.search_off,
              size: 64,
              color: Colors.grey.shade400,
            ),
            const SizedBox(height: 16),
            Text(
              _searchQuery.isEmpty
                  ? 'no_customers_found'.tr()
                  : 'no_customers_match_search'.tr(),
              style: TextStyle(
                fontSize: 16,
                color: Colors.grey.shade600,
              ),
              textAlign: TextAlign.center,
            ),
            if (_searchQuery.isNotEmpty) ...[
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () {
                  _searchController.clear();
                  setState(() {
                    _searchQuery = '';
                  });
                },
                child: Text('clear_search'.tr()),
              ),
            ],
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: _filteredCustomers.length,
      itemBuilder: (context, index) {
        final customer = _filteredCustomers[index];
        return _buildCustomerCard(customer);
      },
    );
  }

  Widget _buildCustomerCard(Customers customer) {
    // Buscar el país del cliente
    final country = _findCountryByName(customer.commercialCountry);
    final flagPath = _getFlagPath(country?.sortname);
    
    // Calcular altura mínima para mantener todos los cards del mismo tamaño
    const double minCardHeight = 260.0;
    
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _showCustomerDetails(customer),
        child: Container(
          constraints: const BoxConstraints(minHeight: minCardHeight),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Nombre, bandera y estado
              Row(
                children: [
                  // Bandera del país
                  if (flagPath != null) ...[
                    Container(
                      width: 32,
                      height: 24,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: Image.asset(
                          flagPath,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) {
                            return Container(
                              color: Colors.grey.shade200,
                              child: Icon(
                                Icons.flag,
                                size: 16,
                                color: Colors.grey.shade400,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      customer.displayName,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (customer.customerStatus != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: customer.customerStatus == 1
                            ? Colors.green.shade100
                            : Colors.orange.shade100,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        customer.customerStatus == 1 ? 'Activo' : 'Inactivo',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: customer.customerStatus == 1
                              ? Colors.green.shade700
                              : Colors.orange.shade700,
                        ),
                      ),
                    ),
                ],
              ),

              if (customer.businessName != null) ...[
                const SizedBox(height: 4),
                Text(
                  customer.businessName!,
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.grey.shade600,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],

              const SizedBox(height: 12),

              // Información de contacto (solo mostrar si existe)
              if (customer.hasEmail) ...[
                Row(
                  children: [
                    Icon(Icons.email, size: 16, color: Colors.grey.shade600),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        customer.email ?? '',
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.grey.shade700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],

              // Mostrar teléfono solo si tiene valor y el formateo no está vacío
              if (customer.hasPhone) ...[
                Builder(
                  builder: (context) {
                    final formattedPhone = _getFormattedPhone(customer.phone, country);
                    if (formattedPhone.isEmpty) {
                      return const SizedBox.shrink();
                    }
                    return Row(
                      children: [
                        Icon(Icons.phone, size: 16, color: Colors.grey.shade600),
                        const SizedBox(width: 8),
                        Text(
                          formattedPhone,
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey.shade700,
                          ),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 8),
              ],

              // Mostrar celular solo si tiene valor y el formateo no está vacío
              if (customer.hasCellPhone) ...[
                Builder(
                  builder: (context) {
                    final formattedCellPhone = _getFormattedPhone(customer.cellPhone, country);
                    if (formattedCellPhone.isEmpty) {
                      return const SizedBox.shrink();
                    }
                    return Row(
                      children: [
                        Icon(Icons.phone_android, size: 16, color: Colors.grey.shade600),
                        const SizedBox(width: 8),
                        Text(
                          formattedCellPhone,
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey.shade700,
                          ),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 8),
              ],

              if (customer.cardAddressDisplay.isNotEmpty) ...[
                Row(
                  children: [
                    Icon(Icons.location_on,
                        size: 16, color: Colors.grey.shade600),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        customer.cardAddressDisplay,
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.grey.shade700,
                        ),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],

              // Saldo / balance del cliente
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: (customer.balanceAsDouble < 0)
                      ? Colors.red.shade50
                      : AppTheme.primaryColor.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: (customer.balanceAsDouble < 0)
                        ? Colors.red.shade200
                        : AppTheme.primaryColor.withValues(alpha: 0.15),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.account_balance_wallet_outlined,
                      size: 18,
                      color: (customer.balanceAsDouble < 0)
                          ? Colors.red.shade700
                          : AppTheme.primaryColor,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${'balance_id'.tr()}: ',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey.shade700,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        NumberFormatters.currency(customer.balanceAsDouble),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: (customer.balanceAsDouble < 0)
                              ? Colors.red.shade700
                              : AppTheme.secondaryColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Send Catalog: Email / WhatsApp / SMS (solo si catalog_emails)
              if (customer.canSendCatalogActions) ...[
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'sendcatalog'.tr(),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Colors.grey.shade700,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _buildActionButton(
                        label: 'email'.tr(),
                        icon: Icons.email_outlined,
                        color: Colors.blue.shade700,
                        onTap: () => _onEmailCustomer(customer),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _buildActionButton(
                        label: 'whatsapp'.tr(),
                        icon: Icons.chat,
                        color: const Color(0xFF25D366),
                        onTap: () =>
                            _onWhatsAppCustomer(customer, country),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _buildActionButton(
                        label: 'sms'.tr(),
                        icon: Icons.sms_outlined,
                        color: Colors.deepOrange.shade700,
                        onTap: () => _onSmsCustomer(customer, country),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(height: 4),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: color,
                  height: 1.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _onSendCatalog(Customers customer) async {
    final id = customer.customerId;
    if (id == null || id <= 0) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        content: Row(
          children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 16),
            Expanded(child: Text('generating_catalog_link'.tr())),
          ],
        ),
      ),
    );

    CatalogLinkResult? result;
    try {
      final online = await ConnectivityHelper.hasInternetConnection();
      if (online) {
        result = await Apis.instance.generateCatalogLink(customerId: id);
      } else {
        result = CatalogLinkResult.fail('no_internet_connection'.tr());
      }
    } catch (e) {
      result = CatalogLinkResult.fail(e.toString());
    }

    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pop();

    if (result.success &&
        result.link != null &&
        result.link!.trim().isNotEmpty) {
      await _showCatalogLinkSheet(customer, result);
      return;
    }

    // Fallback: abrir email al cliente con asunto de catálogo
    if (customer.hasEmail) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.error?.isNotEmpty == true
                ? result.error!
                : 'catalog_link_error'.tr(),
          ),
          backgroundColor: Colors.orange,
        ),
      );
      final uri = Uri.parse(
        'mailto:${customer.email}'
        '?subject=${Uri.encodeComponent('sendcatalog'.tr())}'
        '&body=${Uri.encodeComponent('${'sendcatalog'.tr()}\n\n${customer.displayName}')}',
      );
      await _launchExternal(uri);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.error?.isNotEmpty == true
                ? result.error!
                : 'catalog_link_error'.tr(),
          ),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _showCatalogLinkSheet(
    Customers customer,
    CatalogLinkResult result,
  ) async {
    final link = result.link!.trim();
    final country = _countryFor(customer);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'catalog_link_ready'.tr(),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.secondaryColor,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  customer.displayName,
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: SelectableText(
                    link,
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
                if (result.expirationDate != null &&
                    result.expirationDate!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    '${'expires'.tr()}: ${result.expirationDate}',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: link));
                          if (!ctx.mounted) return;
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('link_copied'.tr()),
                              backgroundColor: AppTheme.successColor,
                            ),
                          );
                        },
                        icon: const Icon(Icons.copy),
                        label: Text('copy'.tr()),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          Navigator.pop(ctx);
                          await Share.share(
                            link,
                            subject: 'sendcatalog'.tr(),
                          );
                        },
                        icon: const Icon(Icons.share),
                        label: Text('share'.tr()),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryColor,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          Navigator.pop(ctx);
                          await _launchExternal(Uri.parse(link));
                        },
                        icon: const Icon(Icons.open_in_browser),
                        label: Text('open'.tr()),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          Navigator.pop(ctx);
                          final raw = (customer.cellPhone?.isNotEmpty == true)
                              ? customer.cellPhone!
                              : (customer.phone ?? '');
                          final digits =
                              PhoneFormatter.digitsForDialing(raw, country);
                          if (digits.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('no_phone'.tr()),
                                backgroundColor: Colors.orange,
                              ),
                            );
                            return;
                          }
                          final msg = Uri.encodeComponent(
                            '${'sendcatalog'.tr()}\n$link',
                          );
                          await _launchExternal(
                            Uri.parse('https://wa.me/$digits?text=$msg'),
                          );
                        },
                        icon: const Icon(Icons.chat),
                        label: Text('whatsapp'.tr()),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF25D366),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Country_Model? _countryFor(Customers customer) {
    return _findCountryByName(customer.commercialCountry);
  }

  Future<void> _onEmailCustomer(Customers customer) async {
    if (!customer.hasEmail) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('no_email'.tr()),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final customerId = customer.customerId;
    if (customerId == null || customerId <= 0) return;

    _showBusyDialog('sending_catalog_email'.tr());

    try {
      final online = await ConnectivityHelper.hasInternetConnection();
      if (!online) {
        if (!mounted) return;
        _hideBusyDialog();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('no_internet_connection'.tr()),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }

      final linkResult =
          await Apis.instance.generateCatalogLink(customerId: customerId);
      if (!linkResult.success ||
          linkResult.link == null ||
          linkResult.link!.trim().isEmpty) {
        if (!mounted) return;
        _hideBusyDialog();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              linkResult.error?.isNotEmpty == true
                  ? linkResult.error!
                  : 'catalog_link_error'.tr(),
            ),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      final html = CatalogMessageHelper.buildCatalogEmailHtml(
        customerName: customer.displayName,
        catalog: linkResult,
      );

      final sendResult = await TelecomApis.instance.sendEmailSimple(
        to: [customer.email!.trim()],
        subject: 'sendcatalog'.tr(),
        body: html,
        isHtml: true,
      );

      if (!mounted) return;
      _hideBusyDialog();

      if (sendResult.success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('catalog_email_sent'.tr()),
            backgroundColor: AppTheme.successColor,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              sendResult.error?.isNotEmpty == true
                  ? sendResult.error!
                  : 'catalog_email_error'.tr(),
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      _hideBusyDialog();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${'catalog_email_error'.tr()}: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _onWhatsAppCustomer(
    Customers customer,
    Country_Model? country,
  ) async {
    final raw = (customer.cellPhone?.isNotEmpty == true)
        ? customer.cellPhone!
        : (customer.phone ?? '');
    final digits = PhoneFormatter.digitsForDialing(raw, country);
    if (digits.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('no_phone'.tr()),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final customerId = customer.customerId;
    if (customerId == null || customerId <= 0) return;

    _showBusyDialog('checking_whatsapp'.tr());

    try {
      final online = await ConnectivityHelper.hasInternetConnection();
      if (!online) {
        if (!mounted) return;
        _hideBusyDialog();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('no_internet_connection'.tr()),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }

      final registered =
          await TelecomApis.instance.isWhatsAppRegistered(digits);
      if (!registered) {
        if (!mounted) return;
        _hideBusyDialog();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('whatsapp_number_not_registered'.tr()),
            backgroundColor: Colors.orange,
            duration: const Duration(seconds: 4),
          ),
        );
        return;
      }

      if (!mounted) return;
      // Actualizar texto del loading
      _hideBusyDialog();
      _showBusyDialog('generating_catalog_link'.tr());

      final linkResult =
          await Apis.instance.generateCatalogLink(customerId: customerId);
      if (!linkResult.success ||
          linkResult.link == null ||
          linkResult.link!.trim().isEmpty) {
        if (!mounted) return;
        _hideBusyDialog();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              linkResult.error?.isNotEmpty == true
                  ? linkResult.error!
                  : 'catalog_link_error'.tr(),
            ),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      final message = CatalogMessageHelper.buildCatalogWhatsAppText(
        customerName: customer.displayName,
        catalog: linkResult,
      );

      final sendResult = await TelecomApis.instance.whatsAppSendSimple(
        to: digits,
        message: message,
      );

      if (!mounted) return;
      _hideBusyDialog();

      if (sendResult.success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('catalog_whatsapp_sent'.tr()),
            backgroundColor: AppTheme.successColor,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              sendResult.error?.isNotEmpty == true
                  ? sendResult.error!
                  : 'catalog_whatsapp_error'.tr(),
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      _hideBusyDialog();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${'catalog_whatsapp_error'.tr()}: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _onSmsCustomer(
    Customers customer,
    Country_Model? country,
  ) async {
    final raw = (customer.cellPhone?.isNotEmpty == true)
        ? customer.cellPhone!
        : (customer.phone ?? '');
    final digits = PhoneFormatter.digitsForDialing(raw, country);
    if (digits.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('no_phone'.tr()),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final customerId = customer.customerId;
    if (customerId == null || customerId <= 0) return;

    _showBusyDialog('sending_catalog_sms'.tr());

    try {
      final online = await ConnectivityHelper.hasInternetConnection();
      if (!online) {
        if (!mounted) return;
        _hideBusyDialog();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('no_internet_connection'.tr()),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }

      final linkResult =
          await Apis.instance.generateCatalogLink(customerId: customerId);
      if (!linkResult.success ||
          linkResult.link == null ||
          linkResult.link!.trim().isEmpty) {
        if (!mounted) return;
        _hideBusyDialog();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              linkResult.error?.isNotEmpty == true
                  ? linkResult.error!
                  : 'catalog_link_error'.tr(),
            ),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      final message = CatalogMessageHelper.buildCatalogWhatsAppText(
        customerName: customer.displayName,
        catalog: linkResult,
      );

      final sendResult = await TelecomApis.instance.sendSmsSimple(
        to: digits,
        message: message,
      );

      if (!mounted) return;
      _hideBusyDialog();

      if (sendResult.success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('catalog_sms_sent'.tr()),
            backgroundColor: AppTheme.successColor,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              sendResult.error?.isNotEmpty == true
                  ? sendResult.error!
                  : 'catalog_sms_error'.tr(),
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      _hideBusyDialog();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${'catalog_sms_error'.tr()}: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _showBusyDialog(String message) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        content: Row(
          children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 16),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
  }

  void _hideBusyDialog() {
    if (!mounted) return;
    final nav = Navigator.of(context, rootNavigator: true);
    if (nav.canPop()) nav.pop();
  }

  Future<void> _launchExternal(Uri uri) async {
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('something_went_wrong'.tr()),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('something_went_wrong'.tr()),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _showCustomerDetails(Customers customer) async {
    await Apis.instance.ensureFreshToken();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CustomerDetailsScreen(
          customer: customer,
          countries: _countries,
        ),
      ),
    );
  }

  void _showAddCustomerDialog() async {
    // Renovar token antes de abrir el formulario
    await Apis.instance.ensureFreshToken();
    
    if (!mounted) return;
    
    // Navegar a la pantalla de crear cliente
    final result = await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => const CreateCustomerScreen(),
      ),
    );
    
    // Si el cliente se creó exitosamente, recargar la lista
    if (result == true) {
      _loadCustomers();
    }
  }
}
