import 'package:flutter/material.dart';

/// Centra el contenido y limita el ancho en tablets/pantallas anchas.
/// En teléfonos se comporta como un padding normal a todo el ancho.
class TabletConstrainedContent extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  final double wideBreakpoint;
  final double phonePadding;
  final double tabletPadding;
  final bool scrollable;
  final bool centerVertically;

  const TabletConstrainedContent({
    super.key,
    required this.child,
    this.maxWidth = 420,
    this.wideBreakpoint = 600,
    this.phonePadding = 24,
    this.tabletPadding = 48,
    this.scrollable = true,
    this.centerVertically = true,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= wideBreakpoint;
        final horizontalPad = isWide ? tabletPadding : phonePadding;
        final contentMaxWidth = isWide ? maxWidth : double.infinity;
        final minHeight = (constraints.maxHeight - phonePadding * 2)
            .clamp(0.0, double.infinity);

        Widget content = ConstrainedBox(
          constraints: BoxConstraints(maxWidth: contentMaxWidth),
          child: child,
        );

        if (centerVertically && scrollable) {
          content = ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight),
            child: Center(child: content),
          );
        }

        if (scrollable) {
          return SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: horizontalPad,
              vertical: phonePadding,
            ),
            child: content,
          );
        }

        return Padding(
          padding: EdgeInsets.symmetric(
            horizontal: horizontalPad,
            vertical: phonePadding,
          ),
          child: Center(child: content),
        );
      },
    );
  }
}
