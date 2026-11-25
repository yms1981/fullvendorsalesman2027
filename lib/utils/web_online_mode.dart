import 'package:flutter/foundation.dart';

import '../network/apis.dart';

/// Fotos en Chrome/web: URLs públicas sin token.
class WebOnlineMode {
  static bool get isWeb => kIsWeb;

  /// URL lista para [Image.network] (`/public/images/{uuid}`).
  static String imageUrl(String? raw) {
    if (raw == null || raw.trim().isEmpty) return '';
    return Apis.resolveImageFullUrl(raw.trim(), authenticated: false);
  }

  /// Foto de producto por pro_id (resuelve default_image_id en el servidor).
  /// GET /api/v2/public/products/{proId}/image
  static String productImageUrl(int proId) {
    if (proId <= 0) return '';
    final base = baseUrl.endsWith('/') ? baseUrl : '$baseUrl/';
    return '${base}public/products/$proId/image';
  }

  /// Vacío: endpoints públicos no requieren Bearer.
  static Map<String, String> imageAuthHeaders() => const {};
}
