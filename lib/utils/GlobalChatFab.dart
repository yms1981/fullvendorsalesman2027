import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../Pantallas/chat/CompanyChatInboxScreen.dart';
import '../application/application_global_keys.dart';
import '../theme/app_theme.dart';
import 'CompanyChatPoller.dart';

/// Abre el inbox de Company Chat (usa navigatorKey global).
Future<void> openCompanyChat() async {
  final nav = fullvendorsalesman().navigationKey.currentState;
  if (nav == null) return;
  CompanyChatPoller.instance.markLocallySeen();
  await nav.push(
    MaterialPageRoute(builder: (_) => const CompanyChatInboxScreen()),
  );
  await CompanyChatPoller.instance.checkNow(silent: true);
}

/// Botón de chat para AppBar (sin FAB flotante).
class CompanyChatAppBarButton extends StatelessWidget {
  final Color iconColor;

  const CompanyChatAppBarButton({
    super.key,
    this.iconColor = Colors.white,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: CompanyChatPoller.instance.unreadNotifier,
      builder: (context, _) {
        final unread = CompanyChatPoller.instance.unreadCount;
        return IconButton(
          tooltip: 'company_chat'.tr(),
          onPressed: openCompanyChat,
          icon: Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(Icons.chat_bubble_outline, color: iconColor),
              if (unread > 0)
                Positioned(
                  right: -4,
                  top: -4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppTheme.primaryColor, width: 1),
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 16,
                      minHeight: 16,
                    ),
                    child: Text(
                      unread > 99 ? '99+' : '$unread',
                      style: const TextStyle(
                        color: AppTheme.primaryColor,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        height: 1.1,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
