/// Helpers para parsear JSON de APIs que mezclan tipos (bool/int/string).
class JsonParsers {
  static bool? asBool(dynamic value) {
    if (value == null) return null;
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      final v = value.trim().toLowerCase();
      if (v == 'true' || v == '1' || v == 'yes') return true;
      if (v == 'false' || v == '0' || v == 'no') return false;
    }
    return null;
  }

  static int? asInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) {
      final t = value.trim();
      if (t.isEmpty) return null;
      final asInt = int.tryParse(t);
      if (asInt != null) return asInt;
      final asDouble = double.tryParse(t);
      return asDouble?.toInt();
    }
    return null;
  }

  static String? asString(dynamic value) {
    if (value == null) return null;
    if (value is String) return value;
    return value.toString();
  }

  static DateTime? asDateTime(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is String && value.isNotEmpty) {
      var s = value.trim();
      // API legado: "2026-03-20 10:00:00" → ISO-8601
      if (RegExp(r'^\d{4}-\d{2}-\d{2} \d').hasMatch(s)) {
        s = s.replaceFirst(' ', 'T');
      }
      try {
        return DateTime.parse(s);
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  static Map<String, dynamic>? asMap(dynamic value) {
    if (value == null) return null;
    if (value is Map<String, dynamic>) return value;
    if (value is Map) {
      return value.map((key, val) => MapEntry(key.toString(), val));
    }
    return null;
  }

  /// URL de imagen: string directo o mapa `{url|path|image|imageurl|...}`.
  static String? asImageUrl(dynamic value) {
    if (value == null) return null;
    if (value is String) {
      final t = value.trim();
      return t.isEmpty || t.toLowerCase() == 'null' ? null : t;
    }
    final map = asMap(value);
    if (map == null) {
      final s = value.toString().trim();
      return s.isEmpty || s.toLowerCase() == 'null' ? null : s;
    }
    for (final key in [
      'url',
      'path',
      'image',
      'imageurl',
      'image_url',
      'logo',
      'logo_url',
      'src',
      'full_url',
      'public_url',
    ]) {
      final v = asString(map[key])?.trim();
      if (v != null && v.isNotEmpty && v.toLowerCase() != 'null') return v;
    }
    return null;
  }

  /// Primera URL no vacía entre varias claves del JSON.
  static String? firstImageUrl(Map<String, dynamic> json, List<String> keys) {
    for (final key in keys) {
      final url = asImageUrl(json[key]);
      if (url != null && url.isNotEmpty) return url;
    }
    return null;
  }

  /// Avatar de usuario: prioriza `avatar_url`; si `image` es UUID → `/api/v2/images/{id}`.
  static String? resolveUserAvatarUrl(Map<String, dynamic> json) {
    final avatarUrl = asImageUrl(json['avatar_url']);
    if (avatarUrl != null && avatarUrl.isNotEmpty) return avatarUrl;

    final fromKeys = firstImageUrl(json, const [
      'photo',
      'avatar',
      'image_url',
      'imageurl',
      'user_image',
      'user_photo',
      'picture',
      'profile_image',
      'profile_photo',
    ]);
    if (fromKeys != null && fromKeys.isNotEmpty) return fromKeys;

    final image = asString(json['image'])?.trim();
    if (image == null || image.isEmpty || image.toLowerCase() == 'null') {
      return null;
    }
    if (image.startsWith('http://') || image.startsWith('https://')) {
      return image;
    }
    if (image.contains('/')) {
      return image.startsWith('/') ? image : '/$image';
    }
    // UUID / id → relativo a baseUrl (.../api/v2/), sin repetir /api/v2/
    return 'images/$image';
  }

  /// Logo/avatar de compañía: prioriza `avatar_url`.
  static String? resolveCompanyAvatarUrl(Map<String, dynamic> json) {
    final avatarUrl = asImageUrl(json['avatar_url']);
    if (avatarUrl != null && avatarUrl.isNotEmpty) return avatarUrl;

    final fromKeys = firstImageUrl(json, const [
      'logo',
      'company_logo',
      'logo_url',
      'logoUrl',
      'image_url',
      'imageurl',
      'photo',
      'avatar',
    ]);
    if (fromKeys != null && fromKeys.isNotEmpty) return fromKeys;

    final image = asString(json['image'])?.trim();
    if (image == null || image.isEmpty || image.toLowerCase() == 'null') {
      return null;
    }
    if (image.startsWith('http://') || image.startsWith('https://')) {
      return image;
    }
    if (image.contains('/')) {
      return image.startsWith('/') ? image : '/$image';
    }
    return 'images/$image';
  }
}
