import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import '../Models/LoginDataModel.dart';
import '../Models/TermsOfSale_Model.dart';
import '../Models/CustomerGroup_Model.dart';
import '../Models/Country_Model.dart';
import '../Models/State_Model.dart';
import '../Models/City_Model.dart';
import '../Models/Seller_Model.dart';
import '../network/apis.dart';
import 'dart:convert';

class CreateCustomerScreen extends StatefulWidget {
  const CreateCustomerScreen({Key? key}) : super(key: key);

  @override
  State<CreateCustomerScreen> createState() => _CreateCustomerScreenState();
}

class _CreateCustomerScreenState extends State<CreateCustomerScreen> {
  final _formKey = GlobalKey<FormState>();
  final _scrollController = ScrollController();
  bool _isLoading = false;
  bool _isLoadingData = true;

  // Controllers
  final _nameController = TextEditingController();
  final _businessNameController = TextEditingController();
  final _taxIdController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _cellPhoneController = TextEditingController();
  final _notesController = TextEditingController();
  final _commercialAddressController = TextEditingController();
  final _commercialDeliveryAddressController = TextEditingController();
  final _commercialZoneController = TextEditingController();
  final _commercialZipCodeController = TextEditingController();
  final _dispatchAddressController = TextEditingController();
  final _dispatchDeliveryAddressController = TextEditingController();
  final _dispatchZoneController = TextEditingController();
  final _dispatchZipCodeController = TextEditingController();
  final _dispatchShippingNotesController = TextEditingController();
  final _custIdKorController = TextEditingController();
  final _discountController = TextEditingController();
  final _passwordController = TextEditingController();

  // Dropdowns
  TermsOfSale? _selectedTerm;
  CustomerGroup? _selectedGroup;
  Country_Model? _selectedCommercialCountry;
  State_Model? _selectedCommercialState;
  City_Model? _selectedCommercialCity;
  Country_Model? _selectedDispatchCountry;
  State_Model? _selectedDispatchState;
  City_Model? _selectedDispatchCity;

  // Lists
  List<TermsOfSale> _terms = [];
  List<CustomerGroup> _customerGroups = [];
  List<Country_Model> _countries = [];
  List<State_Model> _allStates = [];
  List<City_Model> _allCities = [];
  List<State_Model> _commercialStates = [];
  List<City_Model> _commercialCities = [];
  List<State_Model> _dispatchStates = [];
  List<City_Model> _dispatchCities = [];
  List<Seller_Model> _sellers = [];
  List<Seller_Model> _selectedSellers = [];

  // Checkboxes
  bool _catalogEmails = false;
  bool _customerStatus = true;

  // Login data
  LoginDataModel? _loginData;
  int? _companyId;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
    _emailController.addListener(_onEmailChanged);
  }

  void _onEmailChanged() {
    setState(() {});
  }

  Future<void> _loadInitialData() async {
    setState(() {
      _isLoadingData = true;
    });

    try {
      // Cargar LoginDataModel
      _loginData = await LoginDataModel.loadFromStorage();
      if (_loginData != null) {
        _companyId = _loginData!.companies?.isNotEmpty == true
            ? _loginData!.companies!.first.companyId
            : 0;
      }

      // Cargar datos (primero intenta desde API y si falla usa base de datos local)
      final results = await Future.wait([
        Apis().getTermsOfSale(), // términos de pago
        Apis().getCustomerGroups(), // grupos de clientes
        Apis().getCountriesFromDatabase(),
        Apis().getStatesFromDatabase(),
        Apis().getCitiesFromDatabase(),
        Apis().getSellers(),
      ]);

      setState(() {
        _terms = (results[0] as List<TermsOfSale>?) ?? [];
        _customerGroups = (results[1] as List<CustomerGroup>?) ?? [];
        _countries = (results[2] as List<Country_Model>?) ?? [];
        _allStates = (results[3] as List<State_Model>?) ?? [];
        _allCities = (results[4] as List<City_Model>?) ?? [];
        _sellers = (results[5] as List<Seller_Model>?) ?? [];
        _isLoadingData = false;
      });

      // Si por alguna razón no hay términos o grupos, avisar al usuario
      if ((_terms.isEmpty || _customerGroups.isEmpty) && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('error_loading_data'.tr()),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      print('Error cargando datos iniciales: $e');
      setState(() {
        _isLoadingData = false;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${'error_loading_data'.tr()}: $e')),
        );
      }
    }
  }

  void _filterCommercialStatesByCountry(Country_Model? country) {
    setState(() {
      _selectedCommercialState = null;
      _selectedCommercialCity = null;
      if (country != null && country.id != null) {
        _commercialStates =
            _allStates.where((s) => s.countryId == country.id).toList();
      } else {
        _commercialStates = [];
      }
      _commercialCities = [];
    });
  }

  void _filterCommercialCitiesByState(State_Model? state) {
    setState(() {
      _selectedCommercialCity = null;
      if (state != null && state.id != null) {
        _commercialCities =
            _allCities.where((c) => c.stateId == state.id).toList();
      } else {
        _commercialCities = [];
      }
    });
  }

  void _filterDispatchStatesByCountry(Country_Model? country) {
    setState(() {
      _selectedDispatchState = null;
      _selectedDispatchCity = null;
      if (country != null && country.id != null) {
        _dispatchStates =
            _allStates.where((s) => s.countryId == country.id).toList();
      } else {
        _dispatchStates = [];
      }
      _dispatchCities = [];
    });
  }

  void _filterDispatchCitiesByState(State_Model? state) {
    setState(() {
      _selectedDispatchCity = null;
      if (state != null && state.id != null) {
        _dispatchCities =
            _allCities.where((c) => c.stateId == state.id).toList();
      } else {
        _dispatchCities = [];
      }
    });
  }

  Future<void> _submitForm() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    // Validar todos los campos requeridos según la API
    String? errorMessage;

    if (_companyId == null || _companyId == 0) {
      errorMessage = 'missing_company_id'.tr();
    } else if (_nameController.text.trim().isEmpty) {
      errorMessage = 'please_enter_contact_name'.tr();
    } else if (_businessNameController.text.trim().isEmpty) {
      errorMessage = 'please_enter_business_name'.tr();
    } else if (_taxIdController.text.trim().isEmpty) {
      errorMessage = 'please_enter_text_id'.tr();
    } else if (_phoneController.text.trim().isEmpty) {
      errorMessage = 'please_enter_phone'.tr();
    } else if (_selectedSellers.isEmpty) {
      errorMessage = 'please_select_at_least_one_seller'.tr();
    } else if (_selectedTerm == null || _selectedTerm?.termId == null) {
      errorMessage = 'please_select_payment_condition'.tr();
    } else if (_selectedGroup == null || _selectedGroup?.groupId == null) {
      errorMessage = 'please_select_role'.tr();
    } else if (_commercialAddressController.text.trim().isEmpty) {
      errorMessage = 'please_enter_commercial_address'.tr();
    }

    if (errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errorMessage),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 4),
        ),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      // Construir array de IDs de sellers seleccionados (requerido, min:1)
      final List<int> sellersIds = _selectedSellers
          .map((seller) => seller.id ?? 0)
          .where((id) => id > 0)
          .toList();

      // Convertir city ID de String a int si es posible, puede devolver null
      int? parseCityId(String? cityId) {
        if (cityId == null || cityId.isEmpty) return null;
        return int.tryParse(cityId);
      }

      // Construir JSON con TODOS los campos (requeridos y opcionales)
      // Si un campo opcional no tiene valor, se envía como null
      final customerData = <String, dynamic>{
        // Campos requeridos (ya validados antes)
        "company_id": _companyId ?? 0,
        "name": _nameController.text.trim(),
        "business_name": _businessNameController.text.trim(),
        "tax_id": _taxIdController.text.trim(),
        "phone": _phoneController.text.trim(),
        "sellers": sellersIds,
        "term_id": _selectedTerm?.termId ?? 0,
        "group_id": _selectedGroup?.groupId ?? 0,
        "commercial_address": _commercialAddressController.text.trim(),

        // Campos opcionales: si están vacíos o no seleccionados, van como null
        "discount": _discountController.text.trim().isEmpty
            ? null
            : double.tryParse(_discountController.text.trim()),
        "email": _emailController.text.trim().isEmpty
            ? null
            : _emailController.text.trim(),
        "cell_phone": _cellPhoneController.text.trim().isEmpty
            ? null
            : _cellPhoneController.text.trim(),
        "catalog_emails": _catalogEmails ? 1 : 0,
        "seller_assign_catalog": 1,
        "commercial_delivery_address":
            _commercialDeliveryAddressController.text.trim().isEmpty
                ? null
                : _commercialDeliveryAddressController.text.trim(),
        "commercial_country": _selectedCommercialCountry?.id,
        "commercial_state": _selectedCommercialState?.id,
        "commercial_city": parseCityId(_selectedCommercialCity?.id),
        "commercial_zip_code": _commercialZipCodeController.text.trim().isEmpty
            ? null
            : _commercialZipCodeController.text.trim(),
        "commercial_zone": _commercialZoneController.text.trim().isEmpty
            ? null
            : _commercialZoneController.text.trim(),
        "dispatch_address": _dispatchAddressController.text.trim().isEmpty
            ? null
            : _dispatchAddressController.text.trim(),
        "dispatch_delivery_address":
            _dispatchDeliveryAddressController.text.trim().isEmpty
                ? null
                : _dispatchDeliveryAddressController.text.trim(),
        "dispatch_country": _selectedDispatchCountry?.id,
        "dispatch_state": _selectedDispatchState?.id,
        "dispatch_city": parseCityId(_selectedDispatchCity?.id),
        "dispatch_zip_code": _dispatchZipCodeController.text.trim().isEmpty
            ? null
            : _dispatchZipCodeController.text.trim(),
        "dispatch_zone": _dispatchZoneController.text.trim().isEmpty
            ? null
            : _dispatchZoneController.text.trim(),
        "dispatch_shipping_notes":
            _dispatchShippingNotesController.text.trim().isEmpty
                ? null
                : _dispatchShippingNotesController.text.trim(),
      };

      // Usar el método específico createCustomer que incluye el token automáticamente
      final response = await Apis().createCustomer(customerData);

      // Verificar si la respuesta indica éxito (200 OK)
      if (response.containsKey('message') || response.containsKey('data')) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                  response['message'] ?? 'customer_created_successfully'.tr()),
              backgroundColor: Colors.green,
            ),
          );
          Navigator.of(context).pop(true); // Retornar true para indicar éxito
        }
        return;
      }

      // Si llegamos aquí, la respuesta no tiene el formato esperado
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('customer_created_successfully'.tr()),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.of(context).pop(true);
      }
    } on CustomerValidationException catch (e) {
      // Error de validación (422 Unprocessable Entity)
      print('❌ Error de validación: ${e.message}');
      print('📋 Errores: ${jsonEncode(e.errors)}');

      // Construir mensaje de error con todos los campos que fallaron
      String errorMessage = e.message;
      List<String> errorDetails = [];

      e.errors.forEach((field, messages) {
        if (messages is List) {
          for (var msg in messages) {
            errorDetails.add('$field: $msg');
          }
        } else {
          errorDetails.add('$field: $messages');
        }
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(errorMessage,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                if (errorDetails.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  ...errorDetails.take(3).map((detail) => Text(
                        detail,
                        style: const TextStyle(fontSize: 12),
                      )),
                  if (errorDetails.length > 3)
                    Text('... y ${errorDetails.length - 3} más',
                        style: const TextStyle(
                            fontSize: 12, fontStyle: FontStyle.italic)),
                ],
              ],
            ),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 6),
          ),
        );
      }
    } on CustomerAuthenticationException catch (e) {
      // Error de autenticación (401 Unauthorized)
      print('❌ Error de autenticación: ${e.message}');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('authentication_error'.tr() + ': ${e.message}'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } on CustomerPermissionException catch (e) {
      // Error de permisos (403 Forbidden)
      print('❌ Error de permisos: ${e.message}');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('permission_error'.tr() + ': ${e.message}'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } on CustomerCreationException catch (e) {
      // Otro tipo de error
      print('❌ Error creando cliente: ${e.message} (Status: ${e.statusCode})');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'error_creating_customer'.tr()}: ${e.message}'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } catch (e) {
      // Error genérico no esperado
      print('❌ Error inesperado creando cliente: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'error_creating_customer'.tr()}: ${e.toString()}'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5),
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

  @override
  void dispose() {
    _nameController.dispose();
    _businessNameController.dispose();
    _taxIdController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _cellPhoneController.dispose();
    _notesController.dispose();
    _commercialAddressController.dispose();
    _commercialDeliveryAddressController.dispose();
    _commercialZoneController.dispose();
    _commercialZipCodeController.dispose();
    _dispatchAddressController.dispose();
    _dispatchDeliveryAddressController.dispose();
    _dispatchZoneController.dispose();
    _dispatchZipCodeController.dispose();
    _dispatchShippingNotesController.dispose();
    _custIdKorController.dispose();
    _discountController.dispose();
    _passwordController.dispose();
    _scrollController.dispose();
    _emailController.removeListener(_onEmailChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('create_customer'.tr()),
        backgroundColor: Theme.of(context).primaryColor,
        foregroundColor: Colors.white,
      ),
      body: _isLoadingData
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _formKey,
              child: Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      controller: _scrollController,
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Información básica
                          _buildSectionTitle('basic_information'.tr()),
                          TextFormField(
                            controller: _nameController,
                            decoration: InputDecoration(
                              labelText: 'contact_name'.tr(),
                              hintText: 'enter_contact_name'.tr(),
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.person),
                            ),
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'please_enter_contact_name'.tr();
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _businessNameController,
                            decoration: InputDecoration(
                              labelText: 'business_name'.tr(),
                              hintText: 'enter_business_name'.tr(),
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.business),
                            ),
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'please_enter_business_name'.tr();
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _taxIdController,
                            decoration: InputDecoration(
                              labelText: 'text_id'.tr(),
                              hintText: 'enter_text_id'.tr(),
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.badge),
                            ),
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'please_enter_text_id'.tr();
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 16),

                          // Términos y Grupo
                          DropdownButtonFormField<TermsOfSale>(
                            value: _selectedTerm,
                            decoration: InputDecoration(
                              labelText: 'payment_condition'.tr(),
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.payment),
                            ),
                            items: _terms.map((term) {
                              return DropdownMenuItem(
                                value: term,
                                child: Text(term.name ?? ''),
                              );
                            }).toList(),
                            onChanged: (value) {
                              setState(() {
                                _selectedTerm = value;
                              });
                            },
                            validator: (value) {
                              if (value == null) {
                                return 'please_select_payment_condition'.tr();
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 16),
                          DropdownButtonFormField<CustomerGroup>(
                            value: _selectedGroup,
                            decoration: InputDecoration(
                              labelText: 'select_role'.tr(),
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.group),
                            ),
                            items: _customerGroups.map((group) {
                              return DropdownMenuItem(
                                value: group,
                                child: Text(group.name ?? ''),
                              );
                            }).toList(),
                            onChanged: (value) {
                              setState(() {
                                _selectedGroup = value;
                              });
                            },
                            validator: (value) {
                              if (value == null) {
                                return 'please_select_role'.tr();
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 16),
                          // Campo multiselect de vendedores
                          _buildSellersMultiselect(),
                          const SizedBox(height: 16),

                          // Contacto
                          _buildSectionTitle('contact_information'.tr()),
                          TextFormField(
                            controller: _emailController,
                            decoration: InputDecoration(
                              labelText: 'email'.tr(),
                              hintText: 'enter_email'.tr(),
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.email),
                            ),
                            keyboardType: TextInputType.emailAddress,
                          ),
                          if (_emailController.text.trim().isNotEmpty) ...[
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _passwordController,
                              decoration: InputDecoration(
                                labelText: 'password'.tr(),
                                border: const OutlineInputBorder(),
                                prefixIcon: const Icon(Icons.lock),
                              ),
                              obscureText: true,
                            ),
                          ],
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _phoneController,
                            decoration: InputDecoration(
                              labelText: 'phone'.tr(),
                              hintText: 'enter_contact_number'.tr(),
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.phone),
                            ),
                            keyboardType: TextInputType.phone,
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'please_enter_phone'.tr();
                              }
                              return null;
                            },
                            onChanged: (_) =>
                                setState(() {}), // Para actualizar validación
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _cellPhoneController,
                            decoration: InputDecoration(
                              labelText: 'cell_phone'.tr(),
                              hintText: 'enter_cell_phone'.tr(),
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.phone_android),
                            ),
                            keyboardType: TextInputType.phone,
                            onChanged: (_) =>
                                setState(() {}), // Para actualizar validación
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _notesController,
                            decoration: InputDecoration(
                              labelText: 'note_optional'.tr(),
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.note),
                            ),
                            maxLines: 3,
                          ),
                          const SizedBox(height: 16),

                          // Dirección Comercial
                          _buildSectionTitle('commercial_address'.tr()),
                          TextFormField(
                            controller: _commercialAddressController,
                            decoration: InputDecoration(
                              labelText: 'address'.tr(),
                              hintText: 'enter_address'.tr(),
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.location_on),
                            ),
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'please_enter_commercial_address'.tr();
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _commercialDeliveryAddressController,
                            decoration: InputDecoration(
                              labelText: 'delivery_address'.tr(),
                              hintText: 'enter_address'.tr(),
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.local_shipping),
                            ),
                          ),
                          const SizedBox(height: 16),
                          DropdownButtonFormField<Country_Model>(
                            value: _selectedCommercialCountry,
                            decoration: InputDecoration(
                              labelText: 'country'.tr(),
                              hintText: 'enter_country'.tr(),
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.public),
                            ),
                            items: _countries.map((country) {
                              return DropdownMenuItem(
                                value: country,
                                child: Text(country.name ?? ''),
                              );
                            }).toList(),
                            onChanged: (value) {
                              setState(() {
                                _selectedCommercialCountry = value;
                                _filterCommercialStatesByCountry(value);
                              });
                            },
                          ),
                          const SizedBox(height: 16),
                          DropdownButtonFormField<State_Model>(
                            value: _selectedCommercialState,
                            decoration: InputDecoration(
                              labelText: 'state'.tr(),
                              hintText: 'enter_state'.tr(),
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.map),
                            ),
                            items: _commercialStates.map((state) {
                              return DropdownMenuItem(
                                value: state,
                                child: Text(state.name ?? ''),
                              );
                            }).toList(),
                            onChanged: (value) {
                              setState(() {
                                _selectedCommercialState = value;
                                _filterCommercialCitiesByState(value);
                              });
                            },
                          ),
                          const SizedBox(height: 16),
                          DropdownButtonFormField<City_Model>(
                            value: _selectedCommercialCity,
                            decoration: InputDecoration(
                              labelText: 'city'.tr(),
                              hintText: 'enter_city'.tr(),
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.location_city),
                            ),
                            items: _commercialCities.map((city) {
                              return DropdownMenuItem(
                                value: city,
                                child: Text(city.name ?? ''),
                              );
                            }).toList(),
                            onChanged: (value) {
                              setState(() {
                                _selectedCommercialCity = value;
                              });
                            },
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _commercialZoneController,
                            decoration: InputDecoration(
                              labelText: 'zone'.tr(),
                              hintText: 'enter_zone'.tr(),
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.place),
                            ),
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _commercialZipCodeController,
                            decoration: InputDecoration(
                              labelText: 'zip_code'.tr(),
                              hintText: 'enter_zip_code'.tr(),
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.markunread_mailbox),
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Dirección de Despacho
                          _buildSectionTitle('dispatch_address'.tr()),
                          TextFormField(
                            controller: _dispatchAddressController,
                            decoration: InputDecoration(
                              labelText: 'address'.tr(),
                              hintText: 'enter_address'.tr(),
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.location_on),
                            ),
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _dispatchDeliveryAddressController,
                            decoration: InputDecoration(
                              labelText: 'delivery_address'.tr(),
                              hintText: 'enter_address'.tr(),
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.local_shipping),
                            ),
                          ),
                          const SizedBox(height: 16),
                          DropdownButtonFormField<Country_Model>(
                            value: _selectedDispatchCountry,
                            decoration: InputDecoration(
                              labelText: 'country'.tr(),
                              hintText: 'enter_country'.tr(),
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.public),
                            ),
                            items: _countries.map((country) {
                              return DropdownMenuItem(
                                value: country,
                                child: Text(country.name ?? ''),
                              );
                            }).toList(),
                            onChanged: (value) {
                              setState(() {
                                _selectedDispatchCountry = value;
                                _filterDispatchStatesByCountry(value);
                              });
                            },
                          ),
                          const SizedBox(height: 16),
                          DropdownButtonFormField<State_Model>(
                            value: _selectedDispatchState,
                            decoration: InputDecoration(
                              labelText: 'state'.tr(),
                              hintText: 'enter_state'.tr(),
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.map),
                            ),
                            items: _dispatchStates.map((state) {
                              return DropdownMenuItem(
                                value: state,
                                child: Text(state.name ?? ''),
                              );
                            }).toList(),
                            onChanged: (value) {
                              setState(() {
                                _selectedDispatchState = value;
                                _filterDispatchCitiesByState(value);
                              });
                            },
                          ),
                          const SizedBox(height: 16),
                          DropdownButtonFormField<City_Model>(
                            value: _selectedDispatchCity,
                            decoration: InputDecoration(
                              labelText: 'city'.tr(),
                              hintText: 'enter_city'.tr(),
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.location_city),
                            ),
                            items: _dispatchCities.map((city) {
                              return DropdownMenuItem(
                                value: city,
                                child: Text(city.name ?? ''),
                              );
                            }).toList(),
                            onChanged: (value) {
                              setState(() {
                                _selectedDispatchCity = value;
                              });
                            },
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _dispatchZoneController,
                            decoration: InputDecoration(
                              labelText: 'zone'.tr(),
                              hintText: 'enter_zone'.tr(),
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.place),
                            ),
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _dispatchZipCodeController,
                            decoration: InputDecoration(
                              labelText: 'zip_code'.tr(),
                              hintText: 'enter_zip_code'.tr(),
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.markunread_mailbox),
                            ),
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _dispatchShippingNotesController,
                            decoration: InputDecoration(
                              labelText: 'shipping_notes'.tr(),
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.note),
                            ),
                            maxLines: 3,
                          ),
                          const SizedBox(height: 16),

                          // Información Adicional
                          _buildSectionTitle('additional_information'.tr()),
                          TextFormField(
                            controller: _custIdKorController,
                            decoration: InputDecoration(
                              labelText: 'erp_id'.tr(),
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.tag),
                            ),
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _discountController,
                            decoration: InputDecoration(
                              labelText: 'discount'.tr(),
                              hintText: 'enter_discount'.tr(),
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.percent),
                            ),
                            keyboardType: TextInputType.number,
                          ),
                          const SizedBox(height: 16),
                          CheckboxListTile(
                            title: Text('send_catalog_email'.tr()),
                            value: _catalogEmails,
                            onChanged: (value) {
                              setState(() {
                                _catalogEmails = value ?? false;
                              });
                            },
                          ),
                          CheckboxListTile(
                            title: Text('active_customer'.tr()),
                            value: _customerStatus,
                            onChanged: (value) {
                              setState(() {
                                _customerStatus = value ?? true;
                              });
                            },
                          ),
                          const SizedBox(height: 32),
                        ],
                      ),
                    ),
                  ),
                  // Botones de acción
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.1),
                          blurRadius: 4,
                          offset: const Offset(0, -2),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextButton(
                            onPressed: _isLoading
                                ? null
                                : () => Navigator.of(context).pop(),
                            child: Text('cancel'.tr()),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          flex: 2,
                          child: ElevatedButton(
                            onPressed: _isLoading ? null : _submitForm,
                            style: ElevatedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 16),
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
                                : Text('save_new_customer'.tr()),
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

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 16),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
          color: Colors.blue,
        ),
      ),
    );
  }

  Widget _buildSellersMultiselect() {
    return InkWell(
      onTap: () => _showSellersDialog(),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: 'sellers'.tr(),
          hintText: _selectedSellers.isEmpty
              ? 'select_sellers'.tr()
              : '${_selectedSellers.length} ${'selected'.tr()}',
          border: const OutlineInputBorder(),
          prefixIcon: const Icon(Icons.people),
          suffixIcon: const Icon(Icons.arrow_drop_down),
        ),
        child: Text(
          _selectedSellers.isEmpty
              ? ''
              : _selectedSellers
                  .map((seller) => seller.userName ?? '')
                  .join(', '),
          style: TextStyle(
            color: _selectedSellers.isEmpty ? Colors.grey[600] : Colors.black87,
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }

  Future<void> _showSellersDialog() async {
    final List<Seller_Model> tempSelectedSellers = List.from(_selectedSellers);

    await showDialog(
      context: context,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text('select_sellers'.tr()),
              content: SizedBox(
                width: double.maxFinite,
                child: _sellers.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(20.0),
                          child: Text('no_sellers_available'.tr()),
                        ),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: _sellers.length,
                        itemBuilder: (context, index) {
                          final seller = _sellers[index];
                          final isSelected =
                              tempSelectedSellers.any((s) => s.id == seller.id);

                          return CheckboxListTile(
                            title: Text(
                              seller.userName ??
                                  '${'seller'.tr()} ${seller.id}',
                              style: const TextStyle(fontSize: 16),
                            ),
                            subtitle: seller.userEmail != null
                                ? Text(
                                    seller.userEmail!,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey[600],
                                    ),
                                  )
                                : null,
                            value: isSelected,
                            onChanged: (bool? value) {
                              setDialogState(() {
                                if (value == true) {
                                  if (!tempSelectedSellers
                                      .any((s) => s.id == seller.id)) {
                                    tempSelectedSellers.add(seller);
                                  }
                                } else {
                                  tempSelectedSellers
                                      .removeWhere((s) => s.id == seller.id);
                                }
                              });
                            },
                          );
                        },
                      ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    setDialogState(() {
                      tempSelectedSellers.clear();
                    });
                  },
                  child: Text('clear_all'.tr()),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text('cancel'.tr()),
                ),
                ElevatedButton(
                  onPressed: () {
                    setState(() {
                      _selectedSellers = List.from(tempSelectedSellers);
                    });
                    Navigator.of(context).pop();
                  },
                  child: Text('confirm'.tr()),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
