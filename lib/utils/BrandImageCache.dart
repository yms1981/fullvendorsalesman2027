import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../application/globalVariables.dart';
import '../database/SyncDatabase.dart';
import '../db/shared_pref.dart';
import '../network/apis.dart';
import 'ConnectivityHelper.dart';
import 'app_documents.dart';

/// Cache local (SQLite `imagenes` + archivos) para avatar del vendedor y logo de empresa.
/// Así siguen visibles offline; al abrir Home se refrescan si hay red.
class BrandImageCache {
  BrandImageCache._();

  /// tipo en tabla `imagenes` (1=producto, 2=categoría).
  static const int tipoUserAvatar = 10;
  static const int tipoCompanyLogo = 11;

  /// Incrementa al guardar bytes nuevos → AppBar/Home pueden reconstruirse.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static void _bump() => revision.value = revision.value + 1;

  static int _userId() {
    final g = GlobalVariables();
    final fromProfile = g.profile?.id;
    if (fromProfile != null && fromProfile > 0) return fromProfile;
    return fullvendorsalesmanSharedPref.instance.userId ?? 0;
  }

  static int _companyId() {
    final id = GlobalVariables().companyId;
    if (id > 0) return id;
    return fullvendorsalesmanSharedPref.instance.companyId ?? 0;
  }

  static String _userUrl() {
    final fromProfile = (GlobalVariables().profile?.image ?? '').trim();
    if (fromProfile.isNotEmpty) return fromProfile;
    return fullvendorsalesmanSharedPref.instance.imagen.trim();
  }

  static String _companyUrl() {
    final prefs = fullvendorsalesmanSharedPref.instance;
    final fromPrefs = prefs.companyLogo.trim();
    if (fromPrefs.isNotEmpty) return fromPrefs;
    final companies = GlobalVariables().Companies;
    if (companies != null && companies.isNotEmpty) {
      final active = _companyId();
      for (final c in companies) {
        final logo = (c.logo ?? '').trim();
        if (active > 0 && (c.companyId ?? 0) == active && logo.isNotEmpty) {
          return logo;
        }
      }
      for (final c in companies) {
        final logo = (c.logo ?? '').trim();
        if (logo.isNotEmpty) return logo;
      }
    }
    return '';
  }

  static Future<Uint8List?> loadLocal(int tipo, int idobj) async {
    if (idobj <= 0) return null;
    try {
      await SyncDatabase.ensureImagenesTable();
      final db = await SyncDatabase.database;
      final rows = await db.query(
        'imagenes',
        columns: ['imagen'],
        where: 'tipo = ? AND idobj = ?',
        whereArgs: [tipo, idobj],
        limit: 1,
      );
      if (rows.isEmpty) return null;
      final raw = rows.first['imagen'];
      if (raw is Uint8List && raw.isNotEmpty) return raw;
      if (raw is List<int> && raw.isNotEmpty) return Uint8List.fromList(raw);
    } catch (e) {
      debugPrint('BrandImageCache.loadLocal DB: $e');
    }

    if (kIsWeb) return null;

    try {
      final path = await _filePath(tipo, idobj);
      if (path.isEmpty) return null;
      final bytes = await readBytesFromFile(path);
      if (bytes != null && bytes.isNotEmpty) {
        return Uint8List.fromList(bytes);
      }
    } catch (e) {
      debugPrint('BrandImageCache.loadLocal file: $e');
    }
    return null;
  }

  static Future<void> saveLocal(int tipo, int idobj, Uint8List bytes) async {
    if (idobj <= 0 || bytes.isEmpty) return;
    try {
      await SyncDatabase.ensureImagenesTable();
      final db = await SyncDatabase.database;
      await db.insert(
        'imagenes',
        {
          'tipo': tipo,
          'idobj': idobj,
          'imagen': bytes,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (e) {
      debugPrint('BrandImageCache.saveLocal DB: $e');
    }

    if (!kIsWeb) {
      try {
        final path = await _filePath(tipo, idobj);
        if (path.isNotEmpty) {
          await writeBytesToFile(path, bytes);
        }
      } catch (e) {
        debugPrint('BrandImageCache.saveLocal file: $e');
      }
    }

    _bump();
  }

  static Future<String> _filePath(int tipo, int idobj) async {
    final docs = await appDocumentsPath();
    if (docs.isEmpty) return '';
    final name = tipo == tipoCompanyLogo
        ? 'company_$idobj.bin'
        : 'user_$idobj.bin';
    return p.join(docs, 'brand_images', name);
  }

  /// Local primero; con [forceRefresh] y red re-descarga y guarda (Home/login).
  /// En web online: siempre prioriza red (sin depender de sync de blobs).
  static Future<Uint8List?> resolve({
    required String url,
    required int tipo,
    required int idobj,
    bool forceRefresh = false,
  }) async {
    final trimmed = url.trim();
    final online = await ConnectivityHelper.hasInternetConnection();

    if (kIsWeb && online && trimmed.isNotEmpty) {
      final fresh = await _downloadAndSave(trimmed, tipo, idobj);
      if (fresh != null && fresh.isNotEmpty) return fresh;
    }

    final local = await loadLocal(tipo, idobj);
    if (trimmed.isEmpty) return local;

    if (!forceRefresh && local != null && local.isNotEmpty) {
      return local;
    }

    if (!online) return local;

    final fresh = await _downloadAndSave(trimmed, tipo, idobj);
    return fresh ?? local;
  }

  static Future<Uint8List?> _downloadAndSave(
    String url,
    int tipo,
    int idobj,
  ) async {
    try {
      final resolved = Apis.resolveImageFullUrl(url);
      debugPrint('BrandImageCache ↓ tipo=$tipo idobj=$idobj → $resolved');
      final bytes = await Apis.instance.getImage(url);
      if (bytes == null || bytes.isEmpty) {
        debugPrint('BrandImageCache ↓ falló descarga tipo=$tipo');
        return null;
      }
      await saveLocal(tipo, idobj, bytes);
      return bytes;
    } catch (e) {
      debugPrint('BrandImageCache download: $e');
      return null;
    }
  }

  static Future<Uint8List?> userAvatar({bool forceRefresh = false}) {
    return resolve(
      url: _userUrl(),
      tipo: tipoUserAvatar,
      idobj: _userId() > 0 ? _userId() : 1,
      forceRefresh: forceRefresh,
    );
  }

  static Future<Uint8List?> companyLogo({bool forceRefresh = false}) {
    final cid = _companyId() > 0 ? _companyId() : 1;
    return resolve(
      url: _companyUrl(),
      tipo: tipoCompanyLogo,
      idobj: cid,
      forceRefresh: forceRefresh,
    );
  }

  /// Al entrar a Home / tras login: refresca URLs en prefs y re-descarga bytes.
  static Future<void> refreshFromSession({bool forceNetwork = true}) async {
    final prefs = fullvendorsalesmanSharedPref.instance;
    final userUrl = _userUrl();
    final companyUrl = _companyUrl();
    if (userUrl.isNotEmpty) prefs.imagen = userUrl;
    if (companyUrl.isNotEmpty) prefs.companyLogo = companyUrl;

    final online = forceNetwork &&
        await ConnectivityHelper.hasInternetConnection();
    if (!online) {
      await userAvatar(forceRefresh: false);
      await companyLogo(forceRefresh: false);
      return;
    }

    await Future.wait([
      userAvatar(forceRefresh: true),
      companyLogo(forceRefresh: true),
    ]);
    debugPrint(
      '🖼️ BrandImageCache refreshed | user=${userUrl.isEmpty ? "(vacío)" : userUrl} | company=${companyUrl.isEmpty ? "(vacío)" : companyUrl}',
    );
  }
}
