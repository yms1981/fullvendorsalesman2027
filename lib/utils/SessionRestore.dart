import 'dart:convert';

import '../Models/LoginDataModel.dart';
import '../application/globalVariables.dart';
import '../db/shared_pref.dart';
import '../network/apis.dart';
import 'BrandImageCache.dart';
import 'ConnectivityHelper.dart';
import 'NumberFormatters.dart';

/// Restaura la sesión guardada (email/password/token) al reabrir la app.
class SessionRestore {
  /// true si hay sesión usable (credenciales o token).
  static bool get hasSavedSession {
    final prefs = fullvendorsalesmanSharedPref.instance;
    final hasCreds = prefs.email.trim().isNotEmpty && prefs.password.isNotEmpty;
    final hasToken = prefs.token.isNotEmpty;
    return prefs.isLoggedIn || hasCreds || hasToken;
  }

  /// Carga perfil/token en memoria y, si hay red, renueva el token
  /// con el mismo email/password guardados.
  static Future<bool> restore({bool tryRefreshToken = true}) async {
    final prefs = fullvendorsalesmanSharedPref.instance;
    final email = prefs.email.trim();
    final password = prefs.password;
    final savedToken = prefs.token;

    _restoreProfileFromStorage();
    NumberFormatters.loadCached();

    if (savedToken.isNotEmpty) {
      token = savedToken;
    }

    final hasCreds = email.isNotEmpty && password.isNotEmpty;
    if (!hasCreds && savedToken.isEmpty && !prefs.isLoggedIn) {
      return false;
    }

    if (tryRefreshToken && hasCreds) {
      try {
        final online = await ConnectivityHelper.hasInternetConnection();
        if (online) {
          final ok = await Apis.instance.refreshLogin();
          if (ok) {
            prefs.isLoggedIn = true;
            prefs.isOfflineLogin = false;
            print('✅ Sesión restaurada con token renovado');
            await BrandImageCache.refreshFromSession(forceNetwork: true);
            // ignore: unawaited_futures
            Apis.instance.fetchCompanyFormats();
            return true;
          }
          // Si falla el refresh pero hay token viejo, seguir logueado offline/API
          print('⚠️ No se pudo renovar token; se reutiliza sesión local');
        }
      } catch (e) {
        print('⚠️ Error renovando sesión: $e');
      }
    }

    if (savedToken.isNotEmpty || hasCreds || prefs.isLoggedIn) {
      prefs.isLoggedIn = true;
      if (prefs.token.isNotEmpty) {
        token = prefs.token;
      }
      print('✅ Sesión restaurada (credenciales/token locales)');
      await BrandImageCache.refreshFromSession(forceNetwork: true);
      // ignore: unawaited_futures
      Apis.instance.fetchCompanyFormats();
      return true;
    }

    return false;
  }

  static void _restoreProfileFromStorage() {
    try {
      final prefs = fullvendorsalesmanSharedPref.instance;
      final raw = prefs.userInfo;
      if (raw.isEmpty) return;

      final login = LoginDataModel.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
      final globals = GlobalVariables();
      globals.profile = login.user;
      globals.Acceso = login.appAccess;

      var companies = login.companies;
      if (companies == null || companies.isEmpty) {
        companies = login.appAccess?.salesman?.companies ??
            login.appAccess?.company?.companies;
      }
      globals.Companies = companies;

      final userImage = (login.user?.image ?? '').trim();
      if (userImage.isNotEmpty) {
        prefs.imagen = userImage;
      }

      if (companies != null && companies.isNotEmpty) {
        final company = companies.first;
        if (globals.companyId <= 0) {
          globals.companyId = company.companyId ?? 0;
          if (globals.companyId > 0) {
            prefs.companyId = globals.companyId;
          }
        }
        var logo = (company.logo ?? '').trim();
        if (logo.isEmpty) {
          final salesmanCos = login.appAccess?.salesman?.companies;
          if (salesmanCos != null) {
            for (final c in salesmanCos) {
              final l = (c.logo ?? '').trim();
              if (l.isNotEmpty) {
                logo = l;
                break;
              }
            }
          }
        }
        if (logo.isNotEmpty) {
          prefs.companyLogo = logo;
        }
      }

      final uid = login.user?.id;
      if (uid != null && uid > 0) {
        prefs.userId = uid;
      }
    } catch (e) {
      print('⚠️ No se pudo restaurar perfil: $e');
    }
  }
}
