import '../Models/Country_Model.dart';

/// Formatea teléfonos con prefijo y máscara del país.
class PhoneFormatter {
  static bool _isMaskSlot(String char) =>
      char == '#' || char == '0' || char == '9' || char == 'X' || char == 'x';

  static String _digitsOnly(String value) =>
      value.replaceAll(RegExp(r'[^\d]'), '');

  static String _codeDigits(String? phonecode) =>
      (phonecode ?? '').replaceAll(RegExp(r'[^\d]'), '');

  static bool hasCountryCode(String? phone, String? phonecode) {
    if (phone == null || phone.isEmpty) return false;
    final code = _codeDigits(phonecode);
    if (code.isEmpty) return false;
    final cleanPhone = phone.replaceAll(RegExp(r'[^\d+]'), '');
    if (cleanPhone.startsWith('+')) {
      return cleanPhone.startsWith('+$code');
    }
    return cleanPhone.startsWith(code);
  }

  /// Completa el prefijo del país (+código) si falta.
  static String completeWithCountryCode(String? phone, String? phonecode) {
    if (phone == null || phone.trim().isEmpty) return '';
    final cleanPhone = phone.trim();
    final code = _codeDigits(phonecode);
    if (code.isEmpty) {
      final digits = _digitsOnly(cleanPhone);
      return digits.isEmpty ? '' : (cleanPhone.startsWith('+') ? '+$digits' : digits);
    }

    if (hasCountryCode(cleanPhone, phonecode)) {
      final digits = _digitsOnly(cleanPhone);
      if (digits.startsWith(code)) return '+$digits';
      return cleanPhone.startsWith('+') ? cleanPhone : '+$digits';
    }

    final digitsOnly = _digitsOnly(cleanPhone);
    if (digitsOnly.isEmpty) return '';

    // Evitar duplicar si el usuario escribió 001 / 00código
    if (digitsOnly.startsWith('00$code')) {
      return '+${digitsOnly.substring(2)}';
    }
    if (digitsOnly.startsWith('0$code') && digitsOnly.length > code.length + 1) {
      // Casos raros; preferir anteponer código a dígitos locales
    }

    return '+$code$digitsOnly';
  }

  static int _maskDigitCount(String phonemask) {
    var count = 0;
    for (var i = 0; i < phonemask.length; i++) {
      if (_isMaskSlot(phonemask[i])) count++;
    }
    return count;
  }

  /// Aplica máscara permitiendo números parciales (no exige longitud completa).
  static String _applyMaskToDigits(String digits, String phonemask) {
    if (digits.isEmpty) return '';
    final buffer = StringBuffer();
    var digitIndex = 0;

    for (var i = 0; i < phonemask.length; i++) {
      final char = phonemask[i];
      if (_isMaskSlot(char)) {
        if (digitIndex >= digits.length) break;
        buffer.write(digits[digitIndex++]);
      } else {
        // No escribir separadores si ya no quedan dígitos
        if (digitIndex >= digits.length) break;
        buffer.write(char);
      }
    }

    // Dígitos sobrantes (máscara más corta que el número)
    while (digitIndex < digits.length) {
      buffer.write(digits[digitIndex++]);
    }
    return buffer.toString();
  }

  /// Aplica la máscara del país. Si [phonecode] viene, alinea dígitos locales/internacionales.
  static String formatWithMask(
    String phone, {
    String? phonemask,
    String? phonecode,
  }) {
    if (phonemask == null || phonemask.trim().isEmpty) return phone;

    final allDigits = _digitsOnly(phone);
    if (allDigits.isEmpty) return '';

    final requiredDigits = _maskDigitCount(phonemask);
    if (requiredDigits == 0) return phone;

    final code = _codeDigits(phonecode);
    final maskIncludesPlus = phonemask.trimLeft().startsWith('+');
    var digitsForMask = allDigits;

    // Máscara nacional (sin +): quitar código de país de los dígitos
    if (!maskIncludesPlus &&
        code.isNotEmpty &&
        allDigits.startsWith(code) &&
        allDigits.length > code.length) {
      digitsForMask = allDigits.substring(code.length);
    }

    // Máscara internacional (+...): anteponer código si falta
    if (maskIncludesPlus && code.isNotEmpty && !allDigits.startsWith(code)) {
      digitsForMask = '$code$allDigits';
    }

    // Si sobran dígitos en máscara nacional fija, usar los últimos (local)
    if (!maskIncludesPlus && digitsForMask.length > requiredDigits) {
      digitsForMask =
          digitsForMask.substring(digitsForMask.length - requiredDigits);
    } else if (maskIncludesPlus && digitsForMask.length > requiredDigits) {
      digitsForMask = digitsForMask.substring(0, requiredDigits);
    }

    final masked = _applyMaskToDigits(digitsForMask, phonemask);
    if (masked.isNotEmpty) return masked;
    return phone;
  }

  /// Formato para UI: completa prefijo + aplica máscara del país.
  /// Siempre deja visible el prefijo internacional (+código).
  static String formatForDisplay(String? phone, Country_Model? country) {
    if (phone == null || phone.trim().isEmpty) return '';
    final cleanPhone = phone.trim();
    if (country == null) return _fallbackNational(cleanPhone);

    final withCode = completeWithCountryCode(cleanPhone, country.phonecode);
    if (withCode.isEmpty) return cleanPhone;

    final code = _codeDigits(country.phonecode);
    final masked = formatWithMask(
      withCode,
      phonemask: country.phonemask,
      phonecode: country.phonecode,
    );

    if (masked.isNotEmpty) {
      return _ensureVisiblePrefix(masked, code);
    }

    // Fallback US si no hay máscara útil
    final sort = country.sortname?.toUpperCase();
    final name = country.name?.toLowerCase() ?? '';
    final isUs = sort == 'US' ||
        name.contains('united states') ||
        name == 'usa' ||
        code == '1';
    if (isUs) {
      final digits = _digitsOnly(withCode);
      var local = digits;
      if (local.startsWith('1') && local.length >= 11) {
        local = local.substring(1);
      }
      if (local.length >= 10) {
        local = local.substring(0, 10);
        return '+1 (${local.substring(0, 3)}) ${local.substring(3, 6)}-${local.substring(6)}';
      }
      if (local.isNotEmpty) {
        return '+1 $local';
      }
    }

    return withCode;
  }

  /// Antepone +código si la máscara era nacional y no lo incluye.
  static String _ensureVisiblePrefix(String formatted, String code) {
    if (code.isEmpty) return formatted;
    final trimmed = formatted.trimLeft();
    if (trimmed.startsWith('+')) return trimmed;
    // Máscara nacional: "(331) 307-7153" → "+1 (331) 307-7153"
    return '+$code $trimmed';
  }

  /// Dígitos E.164 sin '+' para tel:/wa.me (con prefijo de país si se conoce).
  static String digitsForDialing(String? phone, Country_Model? country) {
    if (phone == null || phone.trim().isEmpty) return '';
    if (country == null) return _digitsOnly(phone);
    final withCode = completeWithCountryCode(phone, country.phonecode);
    return _digitsOnly(withCode);
  }

  static String _fallbackNational(String phone) {
    final digits = _digitsOnly(phone);
    if (digits.length == 10) {
      return '(${digits.substring(0, 3)}) ${digits.substring(3, 6)}-${digits.substring(6)}';
    }
    if (digits.length == 11 && digits.startsWith('1')) {
      final local = digits.substring(1);
      return '+1 (${local.substring(0, 3)}) ${local.substring(3, 6)}-${local.substring(6)}';
    }
    if (phone.trim().startsWith('+')) return '+$digits';
    return phone.trim();
  }

  static Country_Model? findCountryByName(
    List<Country_Model> countries,
    String? countryName,
  ) {
    if (countryName == null || countryName.trim().isEmpty) return null;
    final needle = countryName.trim().toLowerCase();
    try {
      return countries.firstWhere(
        (c) =>
            (c.name?.toLowerCase() == needle) ||
            (c.sortname?.toLowerCase() == needle),
      );
    } catch (_) {
      for (final c in countries) {
        final name = c.name?.toLowerCase() ?? '';
        final sort = c.sortname?.toLowerCase() ?? '';
        if (name.contains(needle) ||
            needle.contains(name) ||
            (sort.isNotEmpty && (needle == sort || needle.startsWith(sort)))) {
          return c;
        }
      }
      if (needle.contains('united states') ||
          needle == 'usa' ||
          needle == 'us') {
        try {
          return countries.firstWhere(
            (c) =>
                c.sortname?.toUpperCase() == 'US' ||
                (c.name?.toLowerCase().contains('united states') ?? false),
          );
        } catch (_) {}
      }
      return null;
    }
  }
}
