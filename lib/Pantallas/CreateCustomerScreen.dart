import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import '../Models/LoginDataModel.dart';
import '../Models/TermsOfSale_Model.dart';
import '../Models/CustomerGroup_Model.dart';
import '../Models/Country_Model.dart';
import '../Models/State_Model.dart';
import '../Models/City_Model.dart';
import '../Models/PostalCode_Model.dart';
import '../Models/Seller_Model.dart';
import '../application/globalVariables.dart';
import '../common_widgets/SearchableSelectField.dart';
import '../database/SyncDatabase.dart';
import '../database/SyncHelper.dart';
import '../db/shared_pref.dart';
import '../network/apis.dart';
import '../utils/AppBrandAppBar.dart';
import 'dart:convert';

class CreateCustomerScreen extends StatefulWidget {
  const CreateCustomerScreen({super.key});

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
  final _dispatchAddressController = TextEditingController();
  final _dispatchDeliveryAddressController = TextEditingController();
  final _dispatchZoneController = TextEditingController();
  final _dispatchShippingNotesController = TextEditingController();
  final _discountController = TextEditingController();
  final _passwordController = TextEditingController();

  // Dropdowns
  TermsOfSale? _selectedTerm;
  CustomerGroup? _selectedGroup;
  Country_Model? _selectedCommercialCountry;
  State_Model? _selectedCommercialState;
  City_Model? _selectedCommercialCity;
  PostalCode_Model? _selectedCommercialZip;
  Country_Model? _selectedDispatchCountry;
  State_Model? _selectedDispatchState;
  City_Model? _selectedDispatchCity;
  PostalCode_Model? _selectedDispatchZip;

  // Lists
  List<TermsOfSale> _terms = [];
  List<CustomerGroup> _customerGroups = [];
  List<Country_Model> _countries = [];
  List<State_Model> _allStates = [];
  List<City_Model> _allCities = [];
  List<State_Model> _commercialStates = [];
  List<City_Model> _commercialCities = [];
  List<PostalCode_Model> _commercialZips = [];
  List<State_Model> _dispatchStates = [];
  List<City_Model> _dispatchCities = [];
  List<PostalCode_Model> _dispatchZips = [];
  /// Seller de la sesión (solo lectura; no se elige manualmente).
  Seller_Model? _assignedSeller;

  // Checkboxes
  bool _catalogEmails = false;
  bool _customerStatus = true;
  /// Dispatch = commercial (por defecto).
  bool _sameAsCommercialAddress = true;
  /// Mostrar/ocultar password del portal.
  bool _obscurePassword = true;
  /// Evita pisar un password que el usuario ya editó.
  bool _passwordTouchedByUser = false;
  static const String _defaultPortalPassword = '12345678';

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
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      if (_passwordController.text.isNotEmpty) {
        _passwordController.clear();
      }
      _passwordTouchedByUser = false;
      _obscurePassword = true;
    } else if (!_passwordTouchedByUser &&
        (_passwordController.text.isEmpty ||
            _passwordController.text == _defaultPortalPassword)) {
      _passwordController.text = _defaultPortalPassword;
    }
    setState(() {});
  }

  Future<void> _loadInitialData() async {
    setState(() {
      _isLoadingData = true;
    });

    try {
      // Cargar LoginDataModel + company activa (prefs/globals, no solo first)
      _loginData = await LoginDataModel.loadFromStorage();
      final activeCompany = GlobalVariables().companyId > 0
          ? GlobalVariables().companyId
          : (fullvendorsalesmanSharedPref.instance.companyId ?? 0);
      if (activeCompany > 0) {
        _companyId = activeCompany;
      } else if (_loginData != null) {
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
        _resolveSessionSeller(),
      ]);

      final companyId = _companyId ?? 0;
      List<TermsOfSale> terms = (results[0] as List<TermsOfSale>?) ?? [];
      List<CustomerGroup> groups =
          (results[1] as List<CustomerGroup>?) ?? [];
      // Refuerzo local: si los ítems traen company_id, aislar por empresa activa.
      if (companyId > 0) {
        if (terms.any((t) => (t.companyId ?? 0) > 0)) {
          terms =
              terms.where((t) => (t.companyId ?? 0) == companyId).toList();
        }
        if (groups.any((g) => (g.companyId ?? 0) > 0)) {
          groups =
              groups.where((g) => (g.companyId ?? 0) == companyId).toList();
        }
      }

      final assigned = results[5] as Seller_Model?;
      final countries = (results[2] as List<Country_Model>?) ?? [];
      final allStates = (results[3] as List<State_Model>?) ?? [];
      final allCities = (results[4] as List<City_Model>?) ?? [];

      // País por defecto = país de la compañía (formats / clientes locales).
      final defaultCountry = await _resolveCompanyCountry(countries);
      // Términos / grupo default de la compañía.
      final defaultTerm = await _resolveDefaultTerm(terms, companyId);
      final defaultGroup = await _resolveDefaultGroup(groups, companyId);

      setState(() {
        _terms = terms;
        _customerGroups = groups;
        _selectedTerm = defaultTerm;
        _selectedGroup = defaultGroup;
        _countries = countries;
        _allStates = allStates;
        _allCities = allCities;
        _assignedSeller = assigned;
        _isLoadingData = false;
        if (defaultCountry != null) {
          _applyCommercialCountry(defaultCountry, notify: false);
          _applyDispatchCountry(defaultCountry, notify: false);
        }
      });

      // Sync ZIP del país de la compañía (background) y cargar selects.
      if (defaultCountry?.id != null) {
        // ignore: unawaited_futures
        SyncHelper.syncPostalCodes(countryId: defaultCountry!.id).then((_) {
          if (!mounted) return;
          _reloadCommercialZips();
          _reloadDispatchZips();
        });
      } else {
        await _reloadCommercialZips();
        await _reloadDispatchZips();
      }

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

  /// Seller de la sesión activa (no lista de otras empresas).
  Future<Seller_Model?> _resolveSessionSeller() async {
    try {
      final apis = Apis();
      final sellerId = await apis.resolveLoggedInSellerId();
      final prefs = fullvendorsalesmanSharedPref.instance;
      final profile = GlobalVariables().profile;
      final userId = profile?.id ?? prefs.userId ?? 0;
      final email = (profile?.email ?? prefs.email).trim();
      final name = (profile?.name ?? '').trim();

      if (sellerId <= 0) {
        print('❌ No se pudo resolver seller_id de la sesión');
        return null;
      }

      // Nombre/email desde la fila local del seller (si existe).
      String? sellerName = name.isNotEmpty ? name : null;
      String? sellerEmail = email.isNotEmpty ? email : null;
      try {
        final db = await SyncDatabase.database;
        await SyncDatabase.ensureSellersTableOn(db);
        final rows = await db.query(
          'sellers',
          where: 'id = ?',
          whereArgs: [sellerId],
          limit: 1,
        );
        if (rows.isNotEmpty) {
          final row = rows.first;
          final n = (row['user_name'] ?? '').toString().trim();
          final e = (row['user_email'] ?? '').toString().trim();
          if (n.isNotEmpty) sellerName = n;
          if (e.isNotEmpty) sellerEmail = e;
        }
      } catch (_) {}

      return Seller_Model(
        id: sellerId,
        userId: userId > 0 ? userId : null,
        companyId: _companyId,
        phoneNumber: profile?.phone,
        cellNumber: profile?.cellphone,
        fax: profile?.fax,
        created: null,
        updatedAt: null,
        status: 1,
        allCustomers: 0,
        proforma: 0,
        emailOnSalesmanOrder: 0,
        deletedAt: null,
        isDefault: true,
        userName: sellerName ??
            (sellerEmail != null && sellerEmail.isNotEmpty
                ? sellerEmail
                : null),
        userEmail: sellerEmail,
        userPhone: profile?.phone,
        userCellphone: profile?.cellphone,
      );
    } catch (e) {
      print('❌ Error resolviendo seller de sesión: $e');
      return null;
    }
  }

  String? _flagAssetPath(String? sortname) {
    if (sortname == null || sortname.trim().isEmpty) return null;
    return 'assets/flags/${sortname.trim().toLowerCase()}.png';
  }

  Widget? _countryFlag(Country_Model country, {double w = 28, double h = 20}) {
    final path = _flagAssetPath(country.sortname);
    if (path == null) return null;
    return Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: Colors.grey.shade300),
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.asset(
        path,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Icon(
          Icons.flag,
          size: h * 0.7,
          color: Colors.grey.shade400,
        ),
      ),
    );
  }

  /// País de la compañía: code_regional (en_US→US) o moda de clientes locales.
  TermsOfSale? _pickDefaultTerm(List<TermsOfSale> terms) {
    for (final t in terms) {
      if (t.isDefault) return t;
    }
    return null;
  }

  CustomerGroup? _pickDefaultGroup(List<CustomerGroup> groups) {
    for (final g in groups) {
      if (g.isDefault) return g;
    }
    return null;
  }

  Future<TermsOfSale?> _resolveDefaultTerm(
    List<TermsOfSale> terms,
    int companyId,
  ) async {
    final fromFlag = _pickDefaultTerm(terms);
    if (fromFlag != null) return fromFlag;
    if (companyId <= 0 || terms.isEmpty) return null;
    try {
      final raw = await Apis().get('termsofsale/company/$companyId');
      final map =
          raw is Map ? Map<String, dynamic>.from(raw as Map) : null;
      final id = int.tryParse('${map?['term_id'] ?? ''}');
      if (id == null || id <= 0) return null;
      for (final t in terms) {
        if (t.termId == id) return t;
      }
    } catch (e) {
      print('⚠️ No se pudo obtener término default: $e');
    }
    return null;
  }

  Future<CustomerGroup?> _resolveDefaultGroup(
    List<CustomerGroup> groups,
    int companyId,
  ) async {
    final fromFlag = _pickDefaultGroup(groups);
    if (fromFlag != null) return fromFlag;
    if (companyId <= 0 || groups.isEmpty) return null;
    try {
      final raw =
          await Apis().get('company/$companyId/customer-groups/default');
      final map =
          raw is Map ? Map<String, dynamic>.from(raw as Map) : null;
      final id = int.tryParse('${map?['group_id'] ?? ''}');
      if (id == null || id <= 0) return null;
      for (final g in groups) {
        if (g.groupId == id) return g;
      }
    } catch (e) {
      print('⚠️ No se pudo obtener grupo default: $e');
    }
    return null;
  }

  Future<Country_Model?> _resolveCompanyCountry(
    List<Country_Model> countries,
  ) async {
    if (countries.isEmpty) return null;

    final regional =
        (GlobalVariables().companyFormats?.codeRegional ?? '').trim();
    if (regional.isNotEmpty) {
      final parts = regional.split(RegExp(r'[_-]'));
      final code = parts.isNotEmpty ? parts.last.toUpperCase() : '';
      if (code.length == 2) {
        for (final c in countries) {
          if ((c.sortname ?? '').toUpperCase() == code) return c;
        }
      }
    }

    try {
      final db = await SyncDatabase.database;
      final rows = await db.rawQuery('''
        SELECT commercial_country AS c, COUNT(*) AS n
        FROM customers
        WHERE commercial_country IS NOT NULL AND TRIM(commercial_country) != ''
        GROUP BY commercial_country
        ORDER BY n DESC
        LIMIT 1
      ''');
      if (rows.isNotEmpty) {
        final name = (rows.first['c'] ?? '').toString().trim();
        if (name.isNotEmpty) {
          final needle = name.toLowerCase();
          for (final c in countries) {
            if ((c.name ?? '').toLowerCase() == needle ||
                (c.sortname ?? '').toLowerCase() == needle ||
                (c.id?.toString() == name)) {
              return c;
            }
          }
        }
      }
    } catch (_) {}

    return null;
  }

  void _applyCommercialCountry(Country_Model? country, {bool notify = true}) {
    void apply() {
      _selectedCommercialCountry = country;
      _selectedCommercialState = null;
      _selectedCommercialCity = null;
      _selectedCommercialZip = null;
      _commercialZips = [];
      if (country?.id != null) {
        _commercialStates =
            _allStates.where((s) => s.countryId == country!.id).toList();
      } else {
        _commercialStates = [];
      }
      _commercialCities = [];
    }

    if (notify) {
      setState(apply);
      _reloadCommercialZips();
      if (country?.id != null) {
        // ignore: unawaited_futures
        SyncHelper.syncPostalCodes(countryId: country!.id).then((_) {
          if (mounted) _reloadCommercialZips();
        });
      }
    } else {
      apply();
    }
  }

  void _applyCommercialState(State_Model? state, {bool notify = true}) {
    void apply() {
      _selectedCommercialState = state;
      _selectedCommercialCity = null;
      _selectedCommercialZip = null;
      if (state?.id != null) {
        _commercialCities =
            _allCities.where((c) => c.stateId == state!.id).toList();
      } else {
        _commercialCities = [];
      }
    }

    if (notify) {
      setState(apply);
      _reloadCommercialZips();
    } else {
      apply();
    }
  }

  void _applyCommercialCity(City_Model? city, {bool notify = true}) {
    void apply() {
      _selectedCommercialCity = city;
      _selectedCommercialZip = null;
    }

    if (notify) {
      setState(apply);
      _reloadCommercialZips();
    } else {
      apply();
    }
  }

  Future<void> _reloadCommercialZips() async {
    final zips = await Apis().searchPostalCodes(
      countryId: _selectedCommercialCountry?.id,
      stateId: _selectedCommercialState?.id,
      cityId: _selectedCommercialCity?.id,
    );
    if (!mounted) return;
    setState(() => _commercialZips = zips);
  }

  void _applyCommercialZip(PostalCode_Model? zip) {
    setState(() {
      _selectedCommercialZip = zip;
      if (zip == null) return;

      // Cascada inversa: ZIP → state/city si faltan (docs GEO_POSTAL_CODES).
      if (_selectedCommercialState == null && (zip.stateId ?? 0) > 0) {
        State_Model? st;
        for (final s in _commercialStates) {
          if (s.id == zip.stateId) {
            st = s;
            break;
          }
        }
        if (st == null) {
          for (final s in _allStates) {
            if (s.id == zip.stateId) {
              st = s;
              break;
            }
          }
        }
        if (st != null) {
          _selectedCommercialState = st;
          _commercialCities =
              _allCities.where((c) => c.stateId == st!.id).toList();
        }
      }

      if (_selectedCommercialCity == null &&
          (zip.cityId != null || (zip.placeName ?? '').isNotEmpty)) {
        City_Model? city;
        if (zip.cityId != null) {
          final cid = zip.cityId.toString();
          for (final c in _commercialCities) {
            if (c.id == cid || c.id == '${zip.cityId}') {
              city = c;
              break;
            }
          }
        }
        if (city == null && (zip.placeName ?? '').isNotEmpty) {
          final needle = zip.placeName!.toLowerCase();
          for (final c in _commercialCities) {
            if ((c.name ?? '').toLowerCase() == needle) {
              city = c;
              break;
            }
          }
        }
        if (city != null) _selectedCommercialCity = city;
      }
    });
  }

  /// Replica commercial → dispatch (UI) cuando el check está activo.
  void _copyCommercialToDispatch() {
    _dispatchAddressController.text = _commercialAddressController.text;
    _dispatchDeliveryAddressController.text =
        _commercialDeliveryAddressController.text;
    _dispatchZoneController.text = _commercialZoneController.text;
    _selectedDispatchCountry = _selectedCommercialCountry;
    _selectedDispatchState = _selectedCommercialState;
    _selectedDispatchCity = _selectedCommercialCity;
    _selectedDispatchZip = _selectedCommercialZip;
    _dispatchStates = List.from(_commercialStates);
    _dispatchCities = List.from(_commercialCities);
    _dispatchZips = List.from(_commercialZips);
  }

  void _applyDispatchCountry(Country_Model? country, {bool notify = true}) {
    void apply() {
      _selectedDispatchCountry = country;
      _selectedDispatchState = null;
      _selectedDispatchCity = null;
      _selectedDispatchZip = null;
      _dispatchZips = [];
      if (country?.id != null) {
        _dispatchStates =
            _allStates.where((s) => s.countryId == country!.id).toList();
      } else {
        _dispatchStates = [];
      }
      _dispatchCities = [];
    }

    if (notify) {
      setState(apply);
      _reloadDispatchZips();
      if (country?.id != null) {
        // ignore: unawaited_futures
        SyncHelper.syncPostalCodes(countryId: country!.id).then((_) {
          if (mounted) _reloadDispatchZips();
        });
      }
    } else {
      apply();
    }
  }

  void _applyDispatchState(State_Model? state, {bool notify = true}) {
    void apply() {
      _selectedDispatchState = state;
      _selectedDispatchCity = null;
      _selectedDispatchZip = null;
      if (state?.id != null) {
        _dispatchCities =
            _allCities.where((c) => c.stateId == state!.id).toList();
      } else {
        _dispatchCities = [];
      }
    }

    if (notify) {
      setState(apply);
      _reloadDispatchZips();
    } else {
      apply();
    }
  }

  void _applyDispatchCity(City_Model? city, {bool notify = true}) {
    void apply() {
      _selectedDispatchCity = city;
      _selectedDispatchZip = null;
    }

    if (notify) {
      setState(apply);
      _reloadDispatchZips();
    } else {
      apply();
    }
  }

  Future<void> _reloadDispatchZips() async {
    final zips = await Apis().searchPostalCodes(
      countryId: _selectedDispatchCountry?.id,
      stateId: _selectedDispatchState?.id,
      cityId: _selectedDispatchCity?.id,
    );
    if (!mounted) return;
    setState(() => _dispatchZips = zips);
  }

  void _applyDispatchZip(PostalCode_Model? zip) {
    setState(() {
      _selectedDispatchZip = zip;
      if (zip == null) return;

      if (_selectedDispatchState == null && (zip.stateId ?? 0) > 0) {
        State_Model? st;
        for (final s in _dispatchStates) {
          if (s.id == zip.stateId) {
            st = s;
            break;
          }
        }
        if (st == null) {
          for (final s in _allStates) {
            if (s.id == zip.stateId) {
              st = s;
              break;
            }
          }
        }
        if (st != null) {
          _selectedDispatchState = st;
          _dispatchCities =
              _allCities.where((c) => c.stateId == st!.id).toList();
        }
      }

      if (_selectedDispatchCity == null &&
          (zip.cityId != null || (zip.placeName ?? '').isNotEmpty)) {
        City_Model? city;
        if (zip.cityId != null) {
          final cid = '${zip.cityId}';
          for (final c in _dispatchCities) {
            if (c.id == cid) {
              city = c;
              break;
            }
          }
        }
        if (city == null && (zip.placeName ?? '').isNotEmpty) {
          final needle = zip.placeName!.toLowerCase();
          for (final c in _dispatchCities) {
            if ((c.name ?? '').toLowerCase() == needle) {
              city = c;
              break;
            }
          }
        }
        if (city != null) _selectedDispatchCity = city;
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
    } else if ((_assignedSeller?.id ?? 0) <= 0) {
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
      // Seller de la sesión (readonly) — requerido por API (min:1)
      final List<int> sellersIds = [
        if ((_assignedSeller?.id ?? 0) > 0) _assignedSeller!.id!,
      ];

      // API: country = id numérico; state/city = NOMBRE (el backend guarda texto
      // y el formulario de edición resuelve por nombre, no por id).
      String? geoCountryId(dynamic id) {
        if (id == null) return null;
        final s = id.toString().trim();
        return s.isEmpty ? null : s;
      }

      String? geoName(String? name) {
        final s = (name ?? '').trim();
        return s.isEmpty ? null : s;
      }

      final useCommercialDispatch = _sameAsCommercialAddress;
      final dispatchCountry = useCommercialDispatch
          ? _selectedCommercialCountry
          : _selectedDispatchCountry;
      final dispatchState = useCommercialDispatch
          ? _selectedCommercialState
          : _selectedDispatchState;
      final dispatchCity = useCommercialDispatch
          ? _selectedCommercialCity
          : _selectedDispatchCity;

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
        // Password del portal (solo si hay email). Vacío → backend usa 12345678.
        "portal_password": () {
          final email = _emailController.text.trim();
          if (email.isEmpty) return null;
          final pwd = _passwordController.text.trim();
          return pwd.isEmpty ? _defaultPortalPassword : pwd;
        }(),
        "cell_phone": _cellPhoneController.text.trim().isEmpty
            ? null
            : _cellPhoneController.text.trim(),
        "catalog_emails": _catalogEmails ? 1 : 0,
        // Assign catalog order = seller que crea el cliente (sesión).
        "seller_assign_catalog": _assignedSeller!.id!,
        "commercial_delivery_address":
            _commercialDeliveryAddressController.text.trim().isEmpty
                ? null
                : _commercialDeliveryAddressController.text.trim(),
        "commercial_country":
            geoCountryId(_selectedCommercialCountry?.id),
        "commercial_state": geoName(_selectedCommercialState?.name),
        "commercial_city": geoName(_selectedCommercialCity?.name),
        "commercial_zip_code":
            (_selectedCommercialZip?.postalCode ?? '').trim().isEmpty
                ? null
                : _selectedCommercialZip!.postalCode!.trim(),
        "commercial_zone": _commercialZoneController.text.trim().isEmpty
            ? null
            : _commercialZoneController.text.trim(),
        // Si el check está activo, dispatch = commercial.
        "dispatch_address": useCommercialDispatch
            ? (_commercialAddressController.text.trim().isEmpty
                ? null
                : _commercialAddressController.text.trim())
            : (_dispatchAddressController.text.trim().isEmpty
                ? null
                : _dispatchAddressController.text.trim()),
        "dispatch_delivery_address": useCommercialDispatch
            ? (_commercialDeliveryAddressController.text.trim().isEmpty
                ? null
                : _commercialDeliveryAddressController.text.trim())
            : (_dispatchDeliveryAddressController.text.trim().isEmpty
                ? null
                : _dispatchDeliveryAddressController.text.trim()),
        "dispatch_country": geoCountryId(dispatchCountry?.id),
        "dispatch_state": geoName(dispatchState?.name),
        "dispatch_city": geoName(dispatchCity?.name),
        "dispatch_zip_code": () {
          final zip = useCommercialDispatch
              ? _selectedCommercialZip
              : _selectedDispatchZip;
          final code = (zip?.postalCode ?? '').trim();
          return code.isEmpty ? null : code;
        }(),
        "dispatch_zone": useCommercialDispatch
            ? (_commercialZoneController.text.trim().isEmpty
                ? null
                : _commercialZoneController.text.trim())
            : (_dispatchZoneController.text.trim().isEmpty
                ? null
                : _dispatchZoneController.text.trim()),
        "dispatch_shipping_notes":
            _dispatchShippingNotesController.text.trim().isEmpty
                ? null
                : _dispatchShippingNotesController.text.trim(),
      };

      final response = await Apis().createCustomer(customerData);
      final statusCode = response['statusCode'] as int? ?? 0;
      final ok = response['ok'] == true ||
          (statusCode >= 200 && statusCode < 300);

      if (!ok) {
        throw CustomerCreationException(
          message: response['message']?.toString() ?? 'Error creando cliente',
          statusCode: statusCode,
        );
      }

      if (mounted) {
        final rawMsg = response['message']?.toString();
        final msg = (rawMsg == null ||
                rawMsg.isEmpty ||
                rawMsg == 'customer_created_successfully')
            ? 'customer_created_successfully'.tr()
            : rawMsg;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg),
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
            content: Text('${'authentication_error'.tr()}: ${e.message}'),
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
            content: Text('${'permission_error'.tr()}: ${e.message}'),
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
    _dispatchAddressController.dispose();
    _dispatchDeliveryAddressController.dispose();
    _dispatchZoneController.dispose();
    _dispatchShippingNotesController.dispose();
    _discountController.dispose();
    _passwordController.dispose();
    _scrollController.dispose();
    _emailController.removeListener(_onEmailChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBrandAppBar(
        titleText: 'create_customer'.tr(),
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
                              labelText: _reqLabel('contact_name'),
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
                              labelText: _reqLabel('business_name'),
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
                              labelText: _reqLabel('text_id'),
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

                          // Términos y Grupo (preseleccionados con default de compañía)
                          DropdownButtonFormField<TermsOfSale>(
                            key: ValueKey('term-${_selectedTerm?.termId}'),
                            initialValue: _selectedTerm,
                            decoration: InputDecoration(
                              labelText: _reqLabel('payment_condition'),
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
                            key: ValueKey('group-${_selectedGroup?.groupId}'),
                            initialValue: _selectedGroup,
                            decoration: InputDecoration(
                              labelText: _reqLabel('select_role'),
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
                          // Seller de la sesión (readonly)
                          _buildAssignedSellerReadonly(),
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
                                labelText: _reqLabel('password'),
                                hintText: 'enter_password'.tr(),
                                border: const OutlineInputBorder(),
                                prefixIcon: const Icon(Icons.lock),
                                suffixIcon: IconButton(
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_off
                                        : Icons.visibility,
                                  ),
                                  onPressed: () {
                                    setState(() {
                                      _obscurePassword = !_obscurePassword;
                                    });
                                  },
                                ),
                              ),
                              obscureText: _obscurePassword,
                              onChanged: (_) {
                                _passwordTouchedByUser = true;
                              },
                              validator: (value) {
                                if (_emailController.text.trim().isEmpty) {
                                  return null;
                                }
                                final pwd = (value ?? '').trim();
                                if (pwd.isEmpty) {
                                  return 'password_required'.tr();
                                }
                                if (pwd.length < 6) {
                                  return 'password_must_be_at_least_6_characters'
                                      .tr();
                                }
                                return null;
                              },
                            ),
                          ],
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _phoneController,
                            decoration: InputDecoration(
                              labelText: _reqLabel('phone'),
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
                              labelText: _reqLabel('address'),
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
                          SearchableSelectField<Country_Model>(
                            label: 'country'.tr(),
                            hint: 'enter_country'.tr(),
                            icon: Icons.public,
                            value: _selectedCommercialCountry,
                            items: _countries,
                            itemLabel: (c) => c.name ?? '',
                            itemSearchText: (c) =>
                                '${c.name ?? ''} ${c.sortname ?? ''}',
                            itemLeading: (c) => _countryFlag(c),
                            onChanged: (value) =>
                                _applyCommercialCountry(value),
                          ),
                          const SizedBox(height: 16),
                          SearchableSelectField<State_Model>(
                            label: 'state'.tr(),
                            hint: 'enter_state'.tr(),
                            icon: Icons.map,
                            value: _selectedCommercialState,
                            items: _commercialStates,
                            itemLabel: (s) => s.name ?? '',
                            enabled: _selectedCommercialCountry != null,
                            onChanged: (value) =>
                                _applyCommercialState(value),
                          ),
                          const SizedBox(height: 16),
                          SearchableSelectField<City_Model>(
                            label: 'city'.tr(),
                            hint: 'enter_city'.tr(),
                            icon: Icons.location_city,
                            value: _selectedCommercialCity,
                            items: _commercialCities,
                            itemLabel: (c) => c.name ?? '',
                            enabled: _selectedCommercialState != null,
                            onChanged: (value) => _applyCommercialCity(value),
                          ),
                          const SizedBox(height: 16),
                          SearchableSelectField<PostalCode_Model>(
                            label: 'zip_code'.tr(),
                            hint: 'enter_zip_code'.tr(),
                            icon: Icons.markunread_mailbox,
                            value: _selectedCommercialZip,
                            items: _commercialZips,
                            itemLabel: (z) => z.displayLabel,
                            itemSearchText: (z) =>
                                '${z.postalCode ?? ''} ${z.placeName ?? ''}',
                            enabled: _selectedCommercialCountry != null,
                            onChanged: (value) => _applyCommercialZip(value),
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
                          const SizedBox(height: 8),
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            title: Text('same_as_commercial_address'.tr()),
                            value: _sameAsCommercialAddress,
                            onChanged: (value) {
                              setState(() {
                                _sameAsCommercialAddress = value ?? true;
                                // Al marcar o desmarcar, despacho parte de commercial.
                                _copyCommercialToDispatch();
                              });
                            },
                          ),
                          const SizedBox(height: 8),

                          // Dirección de Despacho (oculta si = commercial)
                          if (!_sameAsCommercialAddress) ...[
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
                            SearchableSelectField<Country_Model>(
                              label: 'country'.tr(),
                              hint: 'enter_country'.tr(),
                              icon: Icons.public,
                              value: _selectedDispatchCountry,
                              items: _countries,
                              itemLabel: (c) => c.name ?? '',
                              itemSearchText: (c) =>
                                  '${c.name ?? ''} ${c.sortname ?? ''}',
                              itemLeading: (c) => _countryFlag(c),
                              onChanged: (value) =>
                                  _applyDispatchCountry(value),
                            ),
                            const SizedBox(height: 16),
                            SearchableSelectField<State_Model>(
                              label: 'state'.tr(),
                              hint: 'enter_state'.tr(),
                              icon: Icons.map,
                              value: _selectedDispatchState,
                              items: _dispatchStates,
                              itemLabel: (s) => s.name ?? '',
                              enabled: _selectedDispatchCountry != null,
                              onChanged: (value) =>
                                  _applyDispatchState(value),
                            ),
                            const SizedBox(height: 16),
                            SearchableSelectField<City_Model>(
                              label: 'city'.tr(),
                              hint: 'enter_city'.tr(),
                              icon: Icons.location_city,
                              value: _selectedDispatchCity,
                              items: _dispatchCities,
                              itemLabel: (c) => c.name ?? '',
                              enabled: _selectedDispatchState != null,
                              onChanged: (value) =>
                                  _applyDispatchCity(value),
                            ),
                            const SizedBox(height: 16),
                            SearchableSelectField<PostalCode_Model>(
                              label: 'zip_code'.tr(),
                              hint: 'enter_zip_code'.tr(),
                              icon: Icons.markunread_mailbox,
                              value: _selectedDispatchZip,
                              items: _dispatchZips,
                              itemLabel: (z) => z.displayLabel,
                              itemSearchText: (z) =>
                                  '${z.postalCode ?? ''} ${z.placeName ?? ''}',
                              enabled: _selectedDispatchCountry != null,
                              onChanged: (value) =>
                                  _applyDispatchZip(value),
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
                          ],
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

                          // Información Adicional (ERP ID oculto: no se usa al crear)
                          _buildSectionTitle('additional_information'.tr()),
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
                          color: Colors.black.withValues(alpha: 0.1),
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

  /// Label con asterisco rojo para campos obligatorios.
  String _reqLabel(String key) => '${key.tr()} *';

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

  Widget _buildAssignedSellerReadonly() {
    final seller = _assignedSeller;
    final label = seller == null
        ? 'no_sellers_available'.tr()
        : [
            if ((seller.userName ?? '').trim().isNotEmpty) seller.userName!.trim(),
            if ((seller.userEmail ?? '').trim().isNotEmpty)
              seller.userEmail!.trim(),
          ].where((s) => s.isNotEmpty).join(' · ');

    return InputDecorator(
      decoration: InputDecoration(
        labelText: _reqLabel('sellers'),
        border: const OutlineInputBorder(),
        prefixIcon: const Icon(Icons.person),
        filled: true,
        fillColor: Colors.grey.shade100,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label.isNotEmpty ? label : 'seller'.tr(),
              style: const TextStyle(color: Colors.black87),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Icon(Icons.lock_outline, size: 18, color: Colors.grey.shade600),
        ],
      ),
    );
  }
}
