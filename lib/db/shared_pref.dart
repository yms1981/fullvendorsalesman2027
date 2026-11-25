import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Shared preferences for the FullVendor app.
/// Sensitive values (password, token) are stored in [FlutterSecureStorage]
/// with an in-memory cache for synchronous access after [init].
class fullvendorsalesmanSharedPref {
  static final fullvendorsalesmanSharedPref _instance =
      fullvendorsalesmanSharedPref._internal();
  static fullvendorsalesmanSharedPref get instance => _instance;
  fullvendorsalesmanSharedPref._internal();

  SharedPreferences? _sharedPref;
  static const FlutterSecureStorage _secure = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  String _cachedPassword = '';
  String _cachedToken = '';
  String _cachedMyToken = '';
  String _cachedAppSalesmanApiKey = '';

  /// Default AppSalesman X-Api-Key (orderListCompany, etc.).
  static const String defaultAppSalesmanApiKey =
      'f008aa014308059be6c1c20ed70a006e';

  SharedPreferences _sharedPreferences() {
    if (_sharedPref == null) {
      throw StateError(
          'fullvendorsalesmanSharedPref.init() must be called before use');
    }
    return _sharedPref!;
  }

  /// Clave de prefs aislada por usuario (evita cruzar cliente/config entre logins).
  String _userScopedKey(String base, {int? forUserId}) {
    final uid = forUserId ?? (userId ?? 0);
    if (uid > 0) return '${base}_u$uid';
    return base;
  }

  Map<String, dynamic> get defaultCustomer {
    final prefs = _sharedPreferences();
    final key = _userScopedKey('defaultCustomer');
    String? customerString = prefs.getString(key);
    // Legacy global (migración suave)
    if ((customerString == null || customerString.isEmpty) &&
        key != 'defaultCustomer') {
      customerString = prefs.getString('defaultCustomer');
    }
    if (customerString == null || customerString.isEmpty) return {};
    return jsonDecode(customerString);
  }

  Map<String, dynamic> get logindatamodel {
    String? customerString = _sharedPreferences().getString('logindatamodel');
    if (customerString == null || customerString.isEmpty) return {};
    return jsonDecode(customerString);
  }

  int get syncDbVersion => _sharedPreferences().getInt('dbVersion') ?? 1;

  String get parteId => _sharedPreferences().getString('parteId') ?? '0';

  set syncDbVersion(int dbVersion) {
    _sharedPreferences().setInt('dbVersion', dbVersion);
  }

  set parteId(String sparteId) {
    _sharedPreferences().setString('parteId', sparteId);
  }

  bool get isOnService => _sharedPreferences().getBool('isOnService') ?? true;

  set isOnService(bool isOnService) {
    _sharedPreferences().setBool('isOnService', isOnService);
  }

  bool get isOfflineLogin =>
      _sharedPreferences().getBool('isOfflineLogin') ?? false;

  set isOfflineLogin(bool isOfflineLogin) {
    _sharedPreferences().setBool('isOfflineLogin', isOfflineLogin);
  }

  bool get isNotificationSub =>
      _sharedPreferences().getBool('isNotificationSub') ?? false;

  set isNotificationSub(bool? isNotificationSub) {
    _sharedPreferences()
        .setBool('isNotificationSub', isNotificationSub ?? false);
  }

  int get lastMicroUpdatedOn =>
      _sharedPreferences().getInt('lastMicroUpdatedOn') ?? 0;

  set lastMicroUpdatedOn(int lastMicroUpdatedOn) {
    _sharedPreferences().setInt('lastMicroUpdatedOn', lastMicroUpdatedOn);
  }

  set defaultCustomer(Map<dynamic, dynamic> customer) {
    final prefs = _sharedPreferences();
    final key = _userScopedKey('defaultCustomer');
    if (customer.isEmpty) {
      prefs.remove(key);
      prefs.remove('defaultCustomer');
      return;
    }
    prefs.setString(key, jsonEncode(customer));
    prefs.remove('defaultCustomer');
  }

  Future<void> clearDefaultCustomer({int? forUserId}) async {
    final prefs = _sharedPreferences();
    await prefs.remove(_userScopedKey('defaultCustomer', forUserId: forUserId));
    await prefs.remove('defaultCustomer');
  }

  /// Limpia config de pedido del usuario (cliente, notas, seller cache).
  Future<void> clearUserOrderConfig({int? forUserId}) async {
    final prefs = _sharedPreferences();
    final uid = forUserId ?? (userId ?? 0);
    await prefs.remove(_userScopedKey('defaultCustomer', forUserId: uid));
    await prefs.remove(_userScopedKey('orderComment', forUserId: uid));
    await prefs.remove(_userScopedKey('sellerId', forUserId: uid));
    await prefs.remove('defaultCustomer');
    await prefs.remove('orderComment');
    await prefs.remove('sellerId');
  }

  set logindatamodel(Map<dynamic, dynamic> logindatamodel) {
    _sharedPreferences()
        .setString('logindatamodel', jsonEncode(logindatamodel));
  }

  String get email => _sharedPreferences().getString('email') ?? '';

  set email(String email) {
    _sharedPreferences().setString('email', email);
  }

  String get username => _sharedPreferences().getString('username') ?? '';

  set username(String username) {
    _sharedPreferences().setString('username', username);
  }

  String get imagen => _sharedPreferences().getString('imagen') ?? '';

  set imagen(String imagen) {
    _sharedPreferences().setString('imagen', imagen);
  }

  /// URL del logo de la compañía (login).
  String get companyLogo =>
      _sharedPreferences().getString('companyLogo') ?? '';

  set companyLogo(String companyLogo) {
    _sharedPreferences().setString('companyLogo', companyLogo);
  }

  /// JSON de formatos moneda/fecha (POST app-salesman/companyFormats).
  String get companyFormatsJson =>
      _sharedPreferences().getString('companyFormatsJson') ?? '';

  set companyFormatsJson(String value) {
    _sharedPreferences().setString('companyFormatsJson', value);
  }

  String get password => _cachedPassword;

  String get token => _cachedToken;

  set password(String password) {
    _cachedPassword = password;
    _secure.write(key: 'password', value: password);
    // Remove legacy plaintext copy if present.
    _sharedPreferences().remove('password');
  }

  set token(String token) {
    _cachedToken = token;
    _secure.write(key: 'token', value: token);
    _sharedPreferences().remove('token');
  }

  int? get idTecnico => _sharedPreferences().getInt('idTecnico') ?? 0;

  int? get companyId => _sharedPreferences().getInt('companyId') ?? 0;

  int? get isBackend => _sharedPreferences().getInt('isBackend') ?? 0;

  int? get userId => _sharedPreferences().getInt('userId') ?? 0;

  set userId(int? userId) {
    _sharedPreferences().setInt('userId', userId ?? 0);
  }

  /// id de fila en tabla `sellers` (no confundir con userId). Por usuario.
  int get sellerId {
    final prefs = _sharedPreferences();
    final key = _userScopedKey('sellerId');
    return prefs.getInt(key) ?? prefs.getInt('sellerId') ?? 0;
  }

  set sellerId(int value) {
    final prefs = _sharedPreferences();
    final key = _userScopedKey('sellerId');
    prefs.setInt(key, value);
    prefs.remove('sellerId');
  }

  /// UUID estable del dispositivo para MobileSync (`/api/v3/movilregister`).
  String get deviceUuid =>
      _sharedPreferences().getString('deviceUuid') ?? '';

  set deviceUuid(String value) {
    _sharedPreferences().setString('deviceUuid', value);
  }

  set idTecnico(int? idTecnico) {
    _sharedPreferences().setInt('idTecnico', idTecnico ?? 0);
  }

  set companyId(int? companyId) {
    _sharedPreferences().setInt('companyId', companyId ?? 0);
  }

  set isBackend(int? isBackend) {
    _sharedPreferences().setInt('isBackend', isBackend ?? 0);
  }

  set userInfo(String userInfo) {
    _sharedPreferences().setString('userInfo', userInfo);
  }

  set myToken(String myToken) {
    _cachedMyToken = myToken;
    _secure.write(key: 'myToken', value: myToken);
    _sharedPreferences().remove('myToken');
  }

  String get userInfo => _sharedPreferences().getString('userInfo') ?? '';

  String get myToken => _cachedMyToken;

  /// X-Api-Key para endpoints app-salesman (sin Bearer).
  String get appSalesmanApiKey =>
      _cachedAppSalesmanApiKey.isNotEmpty
          ? _cachedAppSalesmanApiKey
          : defaultAppSalesmanApiKey;

  set appSalesmanApiKey(String value) {
    _cachedAppSalesmanApiKey = value;
    _secure.write(key: 'appSalesmanApiKey', value: value);
  }

  set userType(String userType) {
    _sharedPreferences().setString('userType', userType);
  }

  String get userType => _sharedPreferences().getString('userType') ?? '';

  set isLoggedIn(bool isLoggedIn) {
    _sharedPreferences().setBool('isLoggedIn', isLoggedIn);
  }

  bool get isLoggedIn => _sharedPreferences().getBool('isLoggedIn') ?? false;

  /// Forzar sync total en el próximo arranque (p. ej. cambio de compañía).
  bool get forceTotalSync =>
      _sharedPreferences().getBool('forceTotalSync') ?? false;

  set forceTotalSync(bool value) {
    _sharedPreferences().setBool('forceTotalSync', value);
  }

  String get orderComment {
    final prefs = _sharedPreferences();
    final key = _userScopedKey('orderComment');
    return prefs.getString(key) ?? prefs.getString('orderComment') ?? '';
  }

  set orderComment(String orderComment) {
    final prefs = _sharedPreferences();
    final key = _userScopedKey('orderComment');
    if (orderComment.isEmpty) {
      prefs.remove(key);
      prefs.remove('orderComment');
      return;
    }
    prefs.setString(key, orderComment);
    prefs.remove('orderComment');
  }

  set lastDbUpdateCheck(String lastDbUpdateCheck) {
    _sharedPreferences().setString('lastDbUpdateCheck', lastDbUpdateCheck);
  }

  String get lastDbUpdateCheck =>
      _sharedPreferences().getString('lastDbUpdateCheck') ?? '';

  bool? get showPresentation {
    return _sharedPreferences().getBool('showPresentation');
  }

  set showPresentation(bool? value) {
    if (value != null) {
      _sharedPreferences().setBool('showPresentation', value);
    }
  }

  Future<void> init() async {
    _sharedPref = await SharedPreferences.getInstance();
    await _migrateSecretsFromPrefs();
    _cachedPassword = await _secure.read(key: 'password') ?? '';
    _cachedToken = await _secure.read(key: 'token') ?? '';
    _cachedMyToken = await _secure.read(key: 'myToken') ?? '';
    _cachedAppSalesmanApiKey =
        await _secure.read(key: 'appSalesmanApiKey') ?? '';
    if (_cachedAppSalesmanApiKey.isEmpty) {
      appSalesmanApiKey = defaultAppSalesmanApiKey;
    }
  }

  /// Moves legacy plaintext secrets into secure storage once.
  Future<void> _migrateSecretsFromPrefs() async {
    try {
      final prefs = _sharedPref!;
      final legacyPassword = prefs.getString('password');
      if (legacyPassword != null && legacyPassword.isNotEmpty) {
        await _secure.write(key: 'password', value: legacyPassword);
        await prefs.remove('password');
      }
      final legacyToken = prefs.getString('token');
      if (legacyToken != null && legacyToken.isNotEmpty) {
        await _secure.write(key: 'token', value: legacyToken);
        await prefs.remove('token');
      }
      final legacyMyToken = prefs.getString('myToken');
      if (legacyMyToken != null && legacyMyToken.isNotEmpty) {
        await _secure.write(key: 'myToken', value: legacyMyToken);
        await prefs.remove('myToken');
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Secret migration failed: $e');
      }
    }
  }

  /// Clears session secrets and login flags (logout).
  /// No borra cuentas guardadas (`saved_account_pwd_*` / SavedAccounts DB).
  Future<void> clearSession() async {
    _cachedPassword = '';
    _cachedToken = '';
    _cachedMyToken = '';
    await _secure.delete(key: 'password');
    await _secure.delete(key: 'token');
    await _secure.delete(key: 'myToken');

    final prefs = _sharedPreferences();
    await prefs.remove('password');
    await prefs.remove('token');
    await prefs.remove('myToken');
    await prefs.remove('userInfo');
    await prefs.remove('logindatamodel');
    await prefs.remove('email');
    await prefs.remove('username');
    await prefs.remove('imagen');
    await prefs.remove('companyLogo');
    await prefs.remove('companyFormatsJson');
    // Limpiar config de pedido del usuario actual (y claves legacy globales).
    final uid = prefs.getInt('userId') ?? 0;
    await clearUserOrderConfig(forUserId: uid);
    await prefs.setBool('isLoggedIn', false);
    await prefs.setBool('isOfflineLogin', false);
    // Conservar userId/companyId solo como referencia de “última sesión”
    // para detectar cambio de usuario/compañía en el próximo login.
  }

  Future<void> clear() async {
    await clearSession();
    await _sharedPreferences().clear();
  }
}
