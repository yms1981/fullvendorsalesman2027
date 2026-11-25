import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../network/apis.dart';
import 'notification/notifications.dart';

/// Polling en segundo plano del chat empresarial.
/// Mientras la app esté en primer plano (resumed), consulta unread cada [interval]
/// y notifica cuando llegan respuestas nuevas.
class CompanyChatPoller with WidgetsBindingObserver {
  CompanyChatPoller._();
  static final CompanyChatPoller instance = CompanyChatPoller._();

  static const Duration interval = Duration(seconds: 12);

  final ValueNotifier<int> unreadNotifier = ValueNotifier<int>(0);
  /// Se incrementa cuando hay mensajes nuevos (para refrescar listas).
  final ValueNotifier<int> refreshTick = ValueNotifier<int>(0);

  Timer? _timer;
  bool _running = false;
  bool _checking = false;
  bool _observerAttached = false;
  int _lastNotifiedUnread = 0;
  bool _suppressNextNotify = true; // no notificar al primer check

  bool get isRunning => _running;
  int get unreadCount => unreadNotifier.value;

  /// Arranca el monitoreo (idempotente).
  void start() {
    if (!_observerAttached) {
      WidgetsBinding.instance.addObserver(this);
      _observerAttached = true;
    }
    if (_running) {
      checkNow(silent: true);
      return;
    }
    _running = true;
    _suppressNextNotify = true;
    _schedule();
    checkNow(silent: true);
    if (kDebugMode) print('💬 CompanyChatPoller iniciado');
  }

  /// Detiene el monitoreo (logout / salir de Home).
  void stop() {
    _timer?.cancel();
    _timer = null;
    _running = false;
    if (_observerAttached) {
      WidgetsBinding.instance.removeObserver(this);
      _observerAttached = false;
    }
    if (kDebugMode) print('💬 CompanyChatPoller detenido');
  }

  void _schedule() {
    _timer?.cancel();
    if (!_running) return;
    _timer = Timer.periodic(interval, (_) => checkNow());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_running) return;
    switch (state) {
      case AppLifecycleState.resumed:
        _schedule();
        checkNow(silent: true);
        break;
      case AppLifecycleState.inactive:
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        _timer?.cancel();
        _timer = null;
        // Un último check al salir a segundo plano
        if (state == AppLifecycleState.paused) {
          checkNow(silent: true);
        }
        break;
    }
  }

  /// Consulta inmediata del contador de no leídos.
  Future<void> checkNow({bool silent = false}) async {
    if (_checking) return;
    _checking = true;
    try {
      final result = await Apis.instance.getCompanyChatUnreadCount();
      var total = result.total < 0 ? 0 : result.total;
      if (total <= 0 && result.byConversation.isNotEmpty) {
        total = result.byConversation.values.fold<int>(0, (a, b) => a + b);
      }
      final previous = unreadNotifier.value;

      if (unreadNotifier.value != total) {
        unreadNotifier.value = total;
      }

      final increased = total > previous || total > _lastNotifiedUnread;
      if (increased && total > 0) {
        refreshTick.value = refreshTick.value + 1;
        if (!_suppressNextNotify && !silent) {
          await _notifyNewMessages(total);
        }
        _lastNotifiedUnread = total;
      } else if (total == 0) {
        _lastNotifiedUnread = 0;
      }

      _suppressNextNotify = false;
    } catch (e) {
      if (kDebugMode) print('💬 Poller chat error: $e');
    } finally {
      _checking = false;
    }
  }

  /// Marca como “visto” el badge local tras abrir el chat (el API read lo hace el hilo).
  void markLocallySeen() {
    _lastNotifiedUnread = unreadNotifier.value;
  }

  Future<void> _notifyNewMessages(int total) async {
    try {
      await NotificationHelper.showChatNotification(
        title: 'company_chat'.tr(),
        body: total == 1
            ? 'chat_new_reply_one'.tr()
            : 'chat_new_reply_many'.tr(namedArgs: {'count': '$total'}),
      );
    } catch (e) {
      if (kDebugMode) print('💬 No se pudo mostrar notificación chat: $e');
    }
  }
}
