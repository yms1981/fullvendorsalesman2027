import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Paleta rojo / blanco para el chat empresarial (marca FullVendor).
class WaChatTheme {
  static const Color primary = AppTheme.primaryColor; // rojo
  static const Color primaryDark = Color(0xFFB91C1C);
  static const Color accent = AppTheme.primaryColor;
  static const Color sentBubble = Color(0xFFFEE2E2);
  static const Color receivedBubble = Colors.white;
  static const Color chatBg = Color(0xFFFAFAFA);
  static const Color listBg = Colors.white;
  static const Color inputBar = Color(0xFFF3F4F6);
  static const Color subtitle = Color(0xFF6B7280);
  static const Color time = Color(0xFF9CA3AF);
  static const Color unreadTime = AppTheme.primaryColor;
  static const Color divider = Color(0xFFF3F4F6);
  static const Color name = Color(0xFF111827);

  // Compatibilidad con pantallas que usaban nombres "teal"
  static const Color teal = primary;
  static const Color tealDark = primaryDark;

  static const avatarColors = <Color>[
    Color(0xFFDC2626),
    Color(0xFFEF4444),
    Color(0xFFB91C1C),
    Color(0xFFF87171),
    Color(0xFF991B1B),
    Color(0xFFE11D48),
    Color(0xFFBE123C),
    Color(0xFF9F1239),
  ];

  static Color avatarColorFor(String seed) {
    if (seed.isEmpty) return avatarColors.first;
    final code = seed.codeUnits.fold<int>(0, (a, b) => a + b);
    return avatarColors[code % avatarColors.length];
  }
}
