import 'package:flutter/material.dart';

// Colores principales (morado/blanco)
const Color appPrimaryColor = Color(0xFF6A1B9A); // Purple 800
const Color appPrimaryLightColor = Color(0xFFEDE7F6); // Lavender light
const Color appSecondaryColor = Color(0xFF512DA8); // Deep Purple 600
const Color appAccentColor = Color(0xFF7B1FA2); // Purple 700
const Color appSuccessColor = Color(0xFF10B981);
const Color appErrorColor = Color(0xFFEF4444);
const Color appWarningColor = Color(0xFFF59E0B);

// Colores de fondo
const Color appBackgroundColor = Color(0xFFF8FAFC);
const Color appSurfaceColor = Colors.white;
const Color appCardColor = Colors.white;
const Color fragmentBackgroundColor = Colors.white;

// Colores de texto
const Color appTextPrimaryColor = Color(0xFF1E293B);
const Color appTextSecondaryColor = Color(0xFF64748B);
const Color appTextTertiaryColor = Color(0xFF94A3B8);

// Gradientes
const Gradient appPrimaryGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [
    appPrimaryColor,
    appSecondaryColor,
  ],
);

const Gradient appSecondaryGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [
    appSecondaryColor,
    Color(0xFF334155),
  ],
);

// Bordes redondeados
const double appBorderRadiusSmall = 8.0;
const double appBorderRadiusMedium = 12.0;
const double appBorderRadiusLarge = 16.0;
const double appBorderRadiusXLarge = 24.0;

// Sombras
const List<BoxShadow> appShadowSmall = [
  BoxShadow(
    color: Color(0x0A000000),
    blurRadius: 4,
    offset: Offset(0, 2),
  ),
];

const List<BoxShadow> appShadowMedium = [
  BoxShadow(
    color: Color(0x1A000000),
    blurRadius: 8,
    offset: Offset(0, 4),
  ),
];

const List<BoxShadow> appShadowLarge = [
  BoxShadow(
    color: Color(0x29000000),
    blurRadius: 12,
    offset: Offset(0, 6),
  ),
];

// Estilos de borde
const BorderRadius fragmentBorderRadius = BorderRadius.only(
  topLeft: Radius.circular(appBorderRadiusXLarge),
  topRight: Radius.circular(appBorderRadiusXLarge),
);

const BoxDecoration fragmentBoxDecoration = BoxDecoration(
  color: appSurfaceColor,
  borderRadius: fragmentBorderRadius,
  boxShadow: appShadowSmall,
);

// Espaciado
const double appSpacingXSmall = 4.0;
const double appSpacingSmall = 8.0;
const double appSpacingMedium = 16.0;
const double appSpacingLarge = 24.0;
const double appSpacingXLarge = 32.0;

// Animaciones
const Duration appAnimationDurationFast = Duration(milliseconds: 200);
const Duration appAnimationDurationMedium = Duration(milliseconds: 300);
const Duration appAnimationDurationSlow = Duration(milliseconds: 400);

// Curvas de animación
const Curve appAnimationCurve = Curves.easeInOut;
const Curve appAnimationCurveEnter = Curves.easeOut;
const Curve appAnimationCurveExit = Curves.easeIn;
