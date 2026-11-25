import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'SavedAccountsDatabase.dart';

/// Cuenta recordada para el selector de login.
class SavedAccount {
  final String email;
  final String displayName;
  final String companyName;
  final int? userId;
  final DateTime lastLoginAt;

  const SavedAccount({
    required this.email,
    this.displayName = '',
    this.companyName = '',
    this.userId,
    required this.lastLoginAt,
  });

  String get subtitle {
    final company = companyName.trim();
    if (company.isNotEmpty) return company;
    final name = displayName.trim();
    if (name.isNotEmpty) return name;
    return email;
  }
}

/// Guarda emails/contraseñas de logins exitosos.
/// Metadatos en SQLite; passwords en [FlutterSecureStorage] (sobreviven al logout).
class SavedAccountsHelper {
  static const FlutterSecureStorage _secure = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  static String _pwdKey(String email) =>
      'saved_account_pwd_${email.trim().toLowerCase()}';

  static Future<void> saveAccount({
    required String email,
    required String password,
    String? displayName,
    String? companyName,
    int? userId,
  }) async {
    final normalized = email.trim().toLowerCase();
    if (normalized.isEmpty || password.isEmpty) return;

    try {
      await _secure.write(key: _pwdKey(normalized), value: password);

      final db = await SavedAccountsDatabase.database;
      final now = DateTime.now().toIso8601String();
      final existing = await db.query(
        'saved_accounts',
        where: 'email = ?',
        whereArgs: [normalized],
        limit: 1,
      );

      final row = <String, Object?>{
        'email': normalized,
        'display_name': (displayName ?? '').trim(),
        'company_name': (companyName ?? '').trim(),
        'user_id': userId,
        'last_login_at': now,
      };

      if (existing.isEmpty) {
        await db.insert('saved_accounts', {
          ...row,
          'created_at': now,
        });
      } else {
        await db.update(
          'saved_accounts',
          row,
          where: 'email = ?',
          whereArgs: [normalized],
        );
      }
    } catch (e) {
      if (kDebugMode) debugPrint('SavedAccountsHelper.saveAccount: $e');
    }
  }

  static Future<List<SavedAccount>> listAccounts() async {
    try {
      final db = await SavedAccountsDatabase.database;
      final rows = await db.query(
        'saved_accounts',
        orderBy: 'last_login_at DESC',
      );
      return rows
          .map(
            (r) => SavedAccount(
              email: (r['email'] ?? '').toString(),
              displayName: (r['display_name'] ?? '').toString(),
              companyName: (r['company_name'] ?? '').toString(),
              userId: r['user_id'] is int
                  ? r['user_id'] as int
                  : int.tryParse('${r['user_id'] ?? ''}'),
              lastLoginAt: DateTime.tryParse('${r['last_login_at'] ?? ''}') ??
                  DateTime.fromMillisecondsSinceEpoch(0),
            ),
          )
          .where((a) => a.email.isNotEmpty)
          .toList();
    } catch (e) {
      if (kDebugMode) debugPrint('SavedAccountsHelper.listAccounts: $e');
      return const [];
    }
  }

  static Future<String?> getPassword(String email) async {
    final normalized = email.trim().toLowerCase();
    if (normalized.isEmpty) return null;
    try {
      return await _secure.read(key: _pwdKey(normalized));
    } catch (e) {
      if (kDebugMode) debugPrint('SavedAccountsHelper.getPassword: $e');
      return null;
    }
  }

  static Future<void> deleteAccount(String email) async {
    final normalized = email.trim().toLowerCase();
    if (normalized.isEmpty) return;
    try {
      await _secure.delete(key: _pwdKey(normalized));
      final db = await SavedAccountsDatabase.database;
      await db.delete(
        'saved_accounts',
        where: 'email = ?',
        whereArgs: [normalized],
      );
    } catch (e) {
      if (kDebugMode) debugPrint('SavedAccountsHelper.deleteAccount: $e');
    }
  }

  /// Deja solo la cuenta indicada (borra el resto de logins guardados).
  static Future<void> keepOnlyEmail(String email) async {
    final keep = email.trim().toLowerCase();
    if (keep.isEmpty) {
      await clearAll();
      return;
    }
    final accounts = await listAccounts();
    for (final a in accounts) {
      if (a.email != keep) {
        await deleteAccount(a.email);
      }
    }
  }

  static Future<void> clearAll() async {
    final accounts = await listAccounts();
    for (final a in accounts) {
      await deleteAccount(a.email);
    }
  }
}
