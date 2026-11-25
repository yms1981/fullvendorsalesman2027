import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import 'BrandImageCache.dart';

/// AppBar estándar FullVendor: rojo, texto/iconos blancos + logo.
class AppBrandAppBar extends StatelessWidget implements PreferredSizeWidget {
  const AppBrandAppBar({
    super.key,
    this.title,
    this.titleText,
    this.actions,
    this.leading,
    this.leadingWidth,
    this.automaticallyImplyLeading = true,
    this.centerTitle = false,
    this.titleSpacing,
  });

  final Widget? title;
  final String? titleText;
  final List<Widget>? actions;
  final Widget? leading;
  final double? leadingWidth;
  final bool automaticallyImplyLeading;
  final bool centerTitle;
  final double? titleSpacing;

  static const String logoAsset = 'assets/images/app_logo.png';

  /// Logo de app en colores originales (rojo sobre pastilla blanca para contrastar).
  static Widget logo({double height = 28}) {
    return Container(
      height: height + 4,
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Image.asset(
        logoAsset,
        height: height,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      ),
    );
  }

  /// Logo de empresa (cache local) con fallback al asset de app.
  static Widget companyOrAppLogo({double height = 28}) {
    return ValueListenableBuilder<int>(
      valueListenable: BrandImageCache.revision,
      builder: (context, _, __) {
        return FutureBuilder<Uint8List?>(
          future: BrandImageCache.companyLogo(forceRefresh: false),
          builder: (context, snap) {
            final bytes = snap.data;
            if (bytes != null && bytes.isNotEmpty) {
              return Container(
                height: height + 4,
                constraints: BoxConstraints(maxWidth: height * 2.6),
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Image.memory(
                  bytes,
                  height: height,
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                  errorBuilder: (_, __, ___) => logo(height: height),
                ),
              );
            }
            return logo(height: height);
          },
        );
      },
    );
  }

  /// Título con logo a la izquierda (uso en AppBars custom).
  static Widget brandedTitle(
    String text, {
    TextStyle? style,
    int maxLines = 1,
    double logoHeight = 28,
    bool useCompanyLogo = true,
  }) {
    return Row(
      children: [
        useCompanyLogo
            ? companyOrAppLogo(height: logoHeight)
            : logo(height: logoHeight),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            maxLines: maxLines,
            overflow: TextOverflow.ellipsis,
            style: style ??
                const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                ),
          ),
        ),
      ],
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final titleWidget = title ?? brandedTitle(titleText ?? '');

    return AppBar(
      backgroundColor: AppTheme.primaryColor,
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: centerTitle,
      automaticallyImplyLeading: automaticallyImplyLeading,
      leading: leading,
      leadingWidth: leadingWidth,
      titleSpacing: titleSpacing,
      title: titleWidget,
      iconTheme: const IconThemeData(color: Colors.white),
      actionsIconTheme: const IconThemeData(color: Colors.white),
      systemOverlayStyle: SystemUiOverlayStyle.light,
      actions: actions,
    );
  }
}
