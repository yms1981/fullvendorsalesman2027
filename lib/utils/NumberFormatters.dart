import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import '../Models/CompanyFormats_Model.dart';
import '../application/globalVariables.dart';
import '../db/shared_pref.dart';

/// Formato de números/fechas según la compañía (app-salesman/companyFormats).
class NumberFormatters {
  static CompanyFormats _formats = CompanyFormats.defaults;

  /// Escuchar para redibujar montos cuando llega el formato de la API.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static CompanyFormats get formats => _formats;

  static void apply(CompanyFormats formats) {
    _formats = formats;
    fullvendorsalesmanSharedPref.instance.companyFormatsJson = formats.encode();
    GlobalVariables().companyFormats = formats;
    revision.value++;
  }

  /// Carga desde prefs/memoria (offline).
  static void loadCached() {
    final fromGlobals = GlobalVariables().companyFormats;
    if (fromGlobals != null) {
      _formats = fromGlobals;
      return;
    }
    final cached = CompanyFormats.tryDecode(
      fullvendorsalesmanSharedPref.instance.companyFormatsJson,
    );
    if (cached != null) {
      _formats = cached;
      GlobalVariables().companyFormats = cached;
    }
  }

  static String currency(num? value, {bool decimals = true}) {
    loadCached();
    final v = (value ?? 0).toDouble();
    final digits = decimals ? _formats.digits : 0;
    return _formatWithSeparators(v, digits: digits, withSymbol: true);
  }

  static String moneyCard(num? value) {
    final v = (value ?? 0).toDouble();
    if (v.abs() >= 1000) return currency(v, decimals: false);
    return currency(v);
  }

  static String integer(num? value) {
    loadCached();
    return _formatWithSeparators(
      (value ?? 0).toDouble(),
      digits: 0,
      withSymbol: false,
    );
  }

  static String number(num? value, {int? digits}) {
    loadCached();
    return _formatWithSeparators(
      (value ?? 0).toDouble(),
      digits: digits ?? _formats.digits,
      withSymbol: false,
    );
  }

  /// Fecha según format_php de la compañía (m/d/Y, d/m/Y, Y-m-d, …).
  static String date(DateTime? dt, {bool withTime = false}) {
    if (dt == null) return '';
    loadCached();
    final pattern = phpDateToDart(_formats.dateFormatPhp);
    final time = withTime ? ' HH:mm' : '';
    try {
      return DateFormat('$pattern$time').format(dt);
    } catch (_) {
      return DateFormat('MM/dd/yyyy$time').format(dt);
    }
  }

  static String phpDateToDart(String php) {
    final p = php.trim();
    if (p.isEmpty) return 'MM/dd/yyyy';
    final out = StringBuffer();
    for (var i = 0; i < p.length; i++) {
      final c = p[i];
      if (c == '\\' && i + 1 < p.length) {
        out.write(p[++i]);
        continue;
      }
      switch (c) {
        case 'Y':
          out.write('yyyy');
          break;
        case 'y':
          out.write('yy');
          break;
        case 'm':
          out.write('MM');
          break;
        case 'n':
          out.write('M');
          break;
        case 'd':
          out.write('dd');
          break;
        case 'j':
          out.write('d');
          break;
        case 'M':
          out.write('MMM');
          break;
        case 'F':
          out.write('MMMM');
          break;
        default:
          out.write(c);
      }
    }
    return out.toString();
  }

  static String _formatWithSeparators(
    double value, {
    required int digits,
    required bool withSymbol,
  }) {
    final group = _formats.groupSeparator;
    final radix = _formats.radixPoint;
    final symbol = _formats.currencySymbol;

    final neg = value < 0;
    final abs = value.abs();
    final d = digits < 0 ? 0 : digits;
    final fixed = abs.toStringAsFixed(d);
    final parts = fixed.split('.');
    final intPart = _groupDigits(parts[0], group);
    final frac = parts.length > 1 && d > 0 ? '$radix${parts[1]}' : '';
    final body = '$intPart$frac';
    final signed = neg ? '-$body' : body;
    if (!withSymbol) return signed;
    return '$symbol$signed';
  }

  static String _groupDigits(String digits, String sep) {
    if (sep.isEmpty) return digits;
    final buf = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      final fromEnd = digits.length - i;
      if (i > 0 && fromEnd % 3 == 0) buf.write(sep);
      buf.write(digits[i]);
    }
    return buf.toString();
  }
}
