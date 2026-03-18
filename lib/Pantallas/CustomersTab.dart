import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import '../theme/app_theme.dart';
import '../Models/Customers.dart';
import '../Models/Country_Model.dart';
import '../network/apis.dart';
import '../utils/ConnectivityHelper.dart';
import 'CreateCustomerScreen.dart';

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
  
  /// Busca un país por nombre
  Country_Model? _findCountryByName(String? countryName) {
    if (countryName == null || countryName.isEmpty) return null;
    try {
      return _countries.firstWhere(
        (country) => country.name?.toLowerCase() == countryName.toLowerCase(),
        orElse: () => Country_Model(),
      );
    } catch (e) {
      return null;
    }
  }
  
  /// Obtiene la ruta de la bandera basada en el sortname
  String? _getFlagPath(String? sortname) {
    if (sortname == null || sortname.isEmpty) return null;
    // Los archivos de banderas están en assets/flags y se nombran con el sortname en minúsculas
    return 'assets/flags/${sortname.toLowerCase()}.png';
  }
  
  /// Verifica si el teléfono ya tiene el código del país
  bool _hasCountryCode(String? phone, String? phonecode) {
    if (phone == null || phone.isEmpty || phonecode == null || phonecode.isEmpty) {
      return false;
    }
    
    // Limpiar el teléfono de caracteres no numéricos excepto +
    final cleanPhone = phone.replaceAll(RegExp(r'[^\d+]'), '');
    
    // Verificar si comienza con + seguido del código del país
    if (cleanPhone.startsWith('+')) {
      final codeWithoutPlus = phonecode.replaceAll(RegExp(r'[^\d]'), '');
      return cleanPhone.startsWith('+$codeWithoutPlus');
    }
    
    // Verificar si comienza directamente con el código del país
    final codeWithoutPlus = phonecode.replaceAll(RegExp(r'[^\d]'), '');
    return cleanPhone.startsWith(codeWithoutPlus);
  }
  
  /// Completa el teléfono con el código del país si no lo tiene
  String _completePhoneWithCountryCode(String? phone, String? phonecode) {
    // Si el teléfono está vacío o en blanco, retornar vacío
    if (phone == null || phone.trim().isEmpty) {
      return '';
    }
    
    final cleanPhone = phone.trim();
    
    // Si después de limpiar está vacío, retornar vacío
    if (cleanPhone.isEmpty) {
      return '';
    }
    
    // Si no hay código de país, retornar el teléfono tal cual
    if (phonecode == null || phonecode.trim().isEmpty) {
      return cleanPhone;
    }
    
    // Si ya tiene el código del país, retornar tal cual
    if (_hasCountryCode(cleanPhone, phonecode)) {
      return cleanPhone;
    }
    
    // Limpiar el teléfono de caracteres no numéricos
    final digitsOnly = cleanPhone.replaceAll(RegExp(r'[^\d]'), '');
    
    // Si no quedan dígitos, retornar vacío
    if (digitsOnly.isEmpty) {
      return '';
    }
    
    // Limpiar el código del país
    final cleanCode = phonecode.replaceAll(RegExp(r'[^\d]'), '');
    
    // Si el código está vacío, retornar el teléfono tal cual
    if (cleanCode.isEmpty) {
      return cleanPhone;
    }
    
    // Agregar el código del país con +
    return '+$cleanCode$digitsOnly';
  }
  
  /// Formatea el teléfono usando el phonemask del país
  String _formatPhoneWithMask(String phone, String? phonemask) {
    if (phonemask == null || phonemask.isEmpty) {
      return phone;
    }
    
    // Limpiar el teléfono de caracteres no numéricos excepto +
    String cleanPhone = phone.replaceAll(RegExp(r'[^\d+]'), '');
    
    if (cleanPhone.isEmpty) {
      return '';
    }
    
    // Si el teléfono tiene +, mantenerlo, si no agregarlo si el mask lo tiene
    bool hasPlus = cleanPhone.startsWith('+');
    if (!hasPlus && phonemask.startsWith('+')) {
      cleanPhone = '+$cleanPhone';
      hasPlus = true;
    }
    
    // Si el teléfono tiene + pero el mask no, remover el + temporalmente
    if (hasPlus && !phonemask.startsWith('+')) {
      cleanPhone = cleanPhone.substring(1);
    }
    
    // Extraer solo los dígitos para el formateo
    final digits = cleanPhone.replaceAll(RegExp(r'[^\d]'), '');
    
    if (digits.isEmpty) {
      return '';
    }
    
    // Contar cuántos dígitos se necesitan según el mask
    int requiredDigits = 0;
    for (int i = 0; i < phonemask.length; i++) {
      final char = phonemask[i];
      if (char == '#' || char == '0' || char == '9' || char == 'X' || char == 'x') {
        requiredDigits++;
      }
    }
    
    // Si no hay suficientes dígitos para completar el mask, retornar vacío
    if (digits.length < requiredDigits) {
      return '';
    }
    
    // Aplicar el formateo
    String formatted = phonemask;
    int digitIndex = 0;
    
    // Reemplazar los caracteres de formato con los dígitos del teléfono
    for (int i = 0; i < formatted.length && digitIndex < digits.length; i++) {
      final char = formatted[i];
      if (char == '#' || char == '0' || char == '9' || char == 'X' || char == 'x') {
        formatted = formatted.substring(0, i) + 
                   digits[digitIndex] + 
                   formatted.substring(i + 1);
        digitIndex++;
      }
    }
    
    // Si quedan caracteres de formato sin reemplazar, el teléfono no está completo
    if (formatted.contains('#') || formatted.contains('X') || formatted.contains('x')) {
      return '';
    }
    
    return formatted;
  }
  
  /// Verifica si el teléfono está completo según el phonemask
  bool _isPhoneComplete(String phone, String? phonemask, String? phonecode) {
    if (phone.isEmpty) return false;
    
    // Limpiar el teléfono de caracteres no numéricos excepto +
    final cleanPhone = phone.replaceAll(RegExp(r'[^\d+]'), '');
    final digits = cleanPhone.replaceAll(RegExp(r'[^\d]'), '');
    
    // Si no hay mask, considerar completo si tiene al menos 7 dígitos (sin contar código de país)
    if (phonemask == null || phonemask.isEmpty) {
      // Si tiene código de país, restarlo de la cuenta
      int codeLength = 0;
      if (phonecode != null && phonecode.isNotEmpty) {
        codeLength = phonecode.replaceAll(RegExp(r'[^\d]'), '').length;
      }
      final phoneDigits = digits.length - codeLength;
      return phoneDigits >= 7;
    }
    
    // Contar cuántos dígitos se esperan según el mask (sin contar el + si existe)
    int expectedDigits = 0;
    for (int i = 0; i < phonemask.length; i++) {
      final char = phonemask[i];
      if (char == '#' || char == '0' || char == '9' || char == 'X' || char == 'x') {
        expectedDigits++;
      }
    }
    
    // Verificar si tiene todos los dígitos esperados
    // Si el teléfono ya tiene el código del país, debe tener todos los dígitos
    // Si no tiene el código, debe tener al menos los dígitos del número local
    if (_hasCountryCode(phone, phonecode)) {
      // Ya tiene código, debe tener todos los dígitos esperados
      return digits.length >= expectedDigits;
    } else {
      // No tiene código, debe tener al menos los dígitos del número local
      int codeLength = 0;
      if (phonecode != null && phonecode.isNotEmpty) {
        codeLength = phonecode.replaceAll(RegExp(r'[^\d]'), '').length;
      }
      final localDigits = expectedDigits - codeLength;
      return digits.length >= localDigits;
    }
  }
  
  /// Obtiene el teléfono formateado para mostrar
  String _getFormattedPhone(String? phone, Country_Model? country) {
    // Si el teléfono está vacío, null o solo espacios en blanco, retornar vacío sin aplicar nada
    if (phone == null || phone.trim().isEmpty) {
      return '';
    }
    
    // Limpiar espacios en blanco
    final cleanPhone = phone.trim();
    
    // Si después de limpiar está vacío, retornar vacío
    if (cleanPhone.isEmpty) {
      return '';
    }
    
    // Si no hay país, retornar el teléfono tal cual (sin formateo)
    if (country == null) {
      return cleanPhone;
    }
    
    // Verificar si el teléfono está completo antes de formatear
    if (!_isPhoneComplete(cleanPhone, country.phonemask, country.phonecode)) {
      return '';
    }
    
    // Completar con código del país si no lo tiene
    final phoneWithCode = _completePhoneWithCountryCode(cleanPhone, country.phonecode);
    
    // Si después de completar está vacío, retornar vacío
    if (phoneWithCode.isEmpty) {
      return '';
    }
    
    // Formatear con el mask si existe
    final formatted = _formatPhoneWithMask(phoneWithCode, country.phonemask);
    
    // Si el formateo resultó en vacío, retornar vacío
    if (formatted.isEmpty) {
      return '';
    }
    
    return formatted;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Carga clientes siempre desde la base de datos local
  Future<void> _loadCustomers() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // Siempre leer desde base de datos local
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

  /// Refresca clientes desde la API (si hay internet) y actualiza la BD
  Future<void> _refreshCustomersFromAPI() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // Verificar conectividad
      final hasConnection = await ConnectivityHelper.hasInternetConnection();
      
      if (hasConnection) {
        print('🔄 Refrescando clientes desde la API...');
        
        // Obtener clientes desde la API
        final customersFromAPI = await Apis.instance.getCustomers();
        
        if (customersFromAPI != null && customersFromAPI.isNotEmpty) {
          // Actualizar base de datos
          await Apis.instance.saveCustomersToDatabase(customersFromAPI);
          print('✅ Clientes actualizados en base de datos');
          
          // Recargar desde BD local
          await _loadCustomersFromDatabase();
        } else {
          // Si la API no devuelve datos, leer de BD local
          await _loadCustomersFromDatabase();
        }
      } else {
        // Sin conexión: mostrar mensaje y leer desde base de datos local
        print('📵 Sin conexión - Obteniendo clientes de la base de datos local...');
        await _loadCustomersFromDatabase();
        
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
      print('❌ Error refrescando clientes desde API: $e');
      // En caso de error, intentar desde base de datos local
      print('🔄 Intentando obtener clientes desde base de datos local...');
      await _loadCustomersFromDatabase();
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('error_refreshing_customers'.tr()),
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
    const double minCardHeight = 180.0;
    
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

              if (customer.hasCommercialAddress || customer.commercialLocationDisplay.isNotEmpty) ...[
                Row(
                  children: [
                    Icon(Icons.location_on,
                        size: 16, color: Colors.grey.shade600),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        customer.commercialLocationDisplay.isNotEmpty
                            ? customer.commercialLocationDisplay
                            : customer.commercialAddress ?? '',
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.grey.shade700,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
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

  void _showCustomerDetails(Customers customer) async {
    // Renovar token antes de abrir el formulario
    await Apis.instance.ensureFreshToken();
    
    if (!mounted) return;
    
    // Verificar si tiene dirección
    String? fullAddress;
    if (customer.hasCommercialAddress || customer.fullCommercialAddress.isNotEmpty) {
      fullAddress = customer.fullCommercialAddress;
    } else if (customer.hasDispatchAddress || customer.fullDispatchAddress.isNotEmpty) {
      fullAddress = customer.fullDispatchAddress;
    }
    
    // Si hay dirección, geocodificar para obtener coordenadas
    LatLng? location;
    if (fullAddress != null && fullAddress.isNotEmpty) {
      // Mostrar diálogo de carga
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => Center(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 16),
                  Text('obtaining_location'.tr()),
                ],
              ),
            ),
          ),
        ),
      );
      
      // Geocodificar en segundo plano
      location = await _geocodeAddress(fullAddress);
      
      if (!mounted) return;
      Navigator.of(context).pop(); // Cerrar diálogo de carga
    }
    
    if (!mounted) return;
    _showCustomerDetailsDialog(customer, fullAddress, location);
  }
  
  void _showCustomerDetailsDialog(Customers customer, String? fullAddress, LatLng? location) {
    if (!mounted) return;
    
    // Buscar el país del cliente para formatear teléfonos
    final country = _findCountryByName(customer.commercialCountry);
    
    showDialog(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 500, maxHeight: 700),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header con título y botón cerrar
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withOpacity(0.1),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(16),
                    topRight: Radius.circular(16),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        customer.displayName,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              // Contenido con scroll
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (customer.businessName != null) ...[
                        _buildDetailRow('business_name'.tr(), customer.businessName!),
                        const SizedBox(height: 12),
                      ],
                      _buildDetailRow('email'.tr(), customer.displayEmail),
                      // Mostrar teléfono solo si el formateo no está vacío
                      Builder(
                        builder: (context) {
                          final formattedPhone = _getFormattedPhone(customer.phone, country);
                          if (formattedPhone.isEmpty) {
                            return const SizedBox.shrink();
                          }
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 12),
                              _buildDetailRow('phone'.tr(), formattedPhone),
                            ],
                          );
                        },
                      ),
                      // Mostrar celular solo si tiene valor y el formateo no está vacío
                      if (customer.cellPhone != null && customer.cellPhone!.isNotEmpty) ...[
                        Builder(
                          builder: (context) {
                            final formattedCellPhone = _getFormattedPhone(customer.cellPhone, country);
                            if (formattedCellPhone.isEmpty) {
                              return const SizedBox.shrink();
                            }
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 12),
                                _buildDetailRow('cell_phone'.tr(), formattedCellPhone),
                              ],
                            );
                          },
                        ),
                      ],
                      const SizedBox(height: 12),
                      if (customer.taxId != null) ...[
                        _buildDetailRow('text_id'.tr(), customer.taxId!),
                        const SizedBox(height: 12),
                      ],
                      if (customer.hasCommercialAddress) ...[
                        _buildDetailRow(
                            'commercial_address'.tr(), customer.commercialAddress!),
                        const SizedBox(height: 12),
                      ],
                      if (customer.commercialLocationDisplay.isNotEmpty) ...[
                        _buildDetailRow(
                            'location'.tr(), customer.commercialLocationDisplay),
                        const SizedBox(height: 12),
                      ],
                      if (customer.hasDispatchAddress) ...[
                        _buildDetailRow(
                            'dispatch_address'.tr(), customer.dispatchAddress!),
                        const SizedBox(height: 12),
                      ],
                      if (customer.fullDispatchAddress.isNotEmpty) ...[
                        _buildDetailRow(
                            'dispatch_location'.tr(), customer.fullDispatchAddress),
                        const SizedBox(height: 12),
                      ],
                      if (customer.hasDiscount) ...[
                        _buildDetailRow('discount'.tr(),
                            '${customer.discountPercentage.toStringAsFixed(1)}%'),
                        const SizedBox(height: 12),
                      ],
                      if (customer.hasBalance) ...[
                        _buildDetailRow('balance_id'.tr(),
                            '\$${customer.balanceAsDouble.toStringAsFixed(2)}'),
                        const SizedBox(height: 12),
                      ],
                      if (customer.hasSales) ...[
                        _buildDetailRow(
                            'sales'.tr(), '\$${customer.salesAsDouble.toStringAsFixed(2)}'),
                        const SizedBox(height: 12),
                      ],
                      _buildDetailRow('status'.tr(), customer.statusDisplay),
                      if (customer.notes != null) ...[
                        const SizedBox(height: 12),
                        _buildDetailRow('notes'.tr(), customer.notes!),
                      ],
                      // Mapa si hay dirección y coordenadas
                      if (fullAddress != null && fullAddress.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        const Divider(),
                        const SizedBox(height: 16),
                        Text(
                          'location_on_map'.tr(),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey.shade700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          height: 300,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.grey.shade300),
                            color: Colors.white,
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: location != null
                                ? _buildMap(location, customer.displayName)
                                : _buildMapError(fullAddress),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              // Botones de acción
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: const BorderRadius.only(
                    bottomLeft: Radius.circular(16),
                    bottomRight: Radius.circular(16),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text('close'.tr()),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
  
  /// Geocodifica una dirección usando servicios gratuitos
  Future<LatLng?> _geocodeAddress(String address) async {
    if (address.isEmpty) return null;
    
    final cleanAddress = address.trim();
    
    // Intentar con OpenStreetMap Nominatim
    LatLng? location = await _geocodeWithNominatim(cleanAddress);
    if (location != null) return location;
    
    // Si falla, intentar con Photon
    location = await _geocodeWithPhoton(cleanAddress);
    if (location != null) return location;
    
    return null;
  }
  
  /// Geocodifica usando OpenStreetMap Nominatim
  Future<LatLng?> _geocodeWithNominatim(String address) async {
    try {
      final encodedAddress = Uri.encodeComponent(address);
      final url = Uri.parse(
        'https://nominatim.openstreetmap.org/search?q=$encodedAddress&format=json&limit=1&addressdetails=1',
      );
      
      final response = await http.get(
        url,
        headers: {
          'User-Agent': 'FullVendorSalesman/1.0.3',
          'Accept': 'application/json',
        },
      ).timeout(
        const Duration(seconds: 8),
        onTimeout: () {
          throw TimeoutException('Timeout en Nominatim');
        },
      );
      
      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        if (data.isNotEmpty && data[0] is Map) {
          final result = data[0] as Map<String, dynamic>;
          final latStr = result['lat']?.toString();
          final lonStr = result['lon']?.toString();
          
          if (latStr != null && lonStr != null) {
            final lat = double.tryParse(latStr);
            final lon = double.tryParse(lonStr);
            
            if (lat != null && lon != null && 
                lat >= -90 && lat <= 90 && 
                lon >= -180 && lon <= 180) {
              return LatLng(lat, lon);
            }
          }
        }
      }
    } catch (e) {
      print('Error en Nominatim: $e');
    }
    return null;
  }
  
  /// Geocodifica usando Photon
  Future<LatLng?> _geocodeWithPhoton(String address) async {
    try {
      final encodedAddress = Uri.encodeComponent(address);
      final url = Uri.parse(
        'https://photon.komoot.io/api/?q=$encodedAddress&limit=1',
      );
      
      final response = await http.get(
        url,
        headers: {
          'User-Agent': 'FullVendorSalesman/1.0.3',
          'Accept': 'application/json',
        },
      ).timeout(
        const Duration(seconds: 8),
        onTimeout: () {
          throw TimeoutException('Timeout en Photon');
        },
      );
      
      if (response.statusCode == 200) {
        final Map<String, dynamic> data = json.decode(response.body);
        final features = data['features'] as List<dynamic>?;
        
        if (features != null && features.isNotEmpty) {
          final feature = features[0] as Map<String, dynamic>;
          final geometry = feature['geometry'] as Map<String, dynamic>?;
          
          if (geometry != null) {
            final coordinates = geometry['coordinates'] as List<dynamic>?;
            if (coordinates != null && coordinates.length >= 2) {
              final lon = (coordinates[0] as num?)?.toDouble();
              final lat = (coordinates[1] as num?)?.toDouble();
              
              if (lat != null && lon != null && 
                  lat >= -90 && lat <= 90 && 
                  lon >= -180 && lon <= 180) {
                return LatLng(lat, lon);
              }
            }
          }
        }
      }
    } catch (e) {
      print('Error en Photon: $e');
    }
    return null;
  }
  
  /// Construye el widget del mapa usando flutter_map
  Widget _buildMap(LatLng location, String customerName) {
    return FlutterMap(
      options: MapOptions(
        initialCenter: location,
        initialZoom: 15.0,
        minZoom: 5.0,
        maxZoom: 18.0,
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.fullvendor.salesman',
          maxZoom: 19,
        ),
        MarkerLayer(
          markers: [
            Marker(
              point: location,
              width: 80,
              height: 80,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.3),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.location_on,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.2),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Text(
                      customerName,
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
  
  /// Construye un widget de error cuando no se puede geocodificar
  Widget _buildMapError(String address) {
    return Container(
      color: Colors.grey.shade100,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.location_off,
            size: 48,
            color: Colors.grey.shade600,
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'could_not_get_location'.tr(),
              style: TextStyle(
                color: Colors.grey.shade700,
                fontSize: 14,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: () => _openGoogleMaps(address),
            icon: const Icon(Icons.map, size: 18),
            label: Text('open_in_google_maps'.tr()),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryColor,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
  
  /// Abre Google Maps con la dirección
  Future<void> _openGoogleMaps(String address) async {
    try {
      final encodedAddress = Uri.encodeComponent(address);
      final googleMapsUrl = Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=$encodedAddress',
      );
      
      if (await canLaunchUrl(googleMapsUrl)) {
        await launchUrl(
          googleMapsUrl,
          mode: LaunchMode.externalApplication,
        );
      }
    } catch (e) {
      print('Error abriendo Google Maps: $e');
    }
  }

  Widget _buildDetailRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 100,
          child: Text(
            '$label:',
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontSize: 14),
          ),
        ),
      ],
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
