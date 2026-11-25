import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

/// Helpers PWA solo en navegador (beforeinstallprompt + standalone).
class PwaInstall {
  static bool get isWeb => true;

  static bool get isInstalled {
    final w = web.window;
    if (w.matchMedia('(display-mode: standalone)').matches) return true;
    try {
      final nav = w.navigator as JSObject;
      final standalone = nav.getProperty('standalone'.toJS);
      if (standalone != null && standalone.dartify() == true) return true;
    } catch (_) {}
    final flag = w.getProperty('__fvPwaInstalled'.toJS);
    return flag != null && flag.dartify() == true;
  }

  static bool get canInstall {
    if (isInstalled) return false;
    final prompt = web.window.getProperty('__fvPwaInstallPrompt'.toJS);
    return prompt != null && !identical(prompt.dartify(), null);
  }

  static final List<void Function()> _listeners = [];

  static void init() {
    void notify(web.Event _) {
      for (final l in List<void Function()>.from(_listeners)) {
        l();
      }
    }

    web.window.addEventListener('fv-pwa-installable', notify.toJS);
    web.window.addEventListener('fv-pwa-installed', notify.toJS);
  }

  static void addInstallableListener(void Function() listener) {
    _listeners.add(listener);
  }

  static void removeInstallableListener(void Function() listener) {
    _listeners.remove(listener);
  }

  static Future<bool> promptInstall() async {
    final prompt = web.window.getProperty('__fvPwaInstallPrompt'.toJS);
    if (prompt == null) return false;
    try {
      final jsPrompt = prompt as JSObject;
      final promptFn = jsPrompt.getProperty('prompt'.toJS);
      if (promptFn == null) return false;
      (promptFn as JSFunction).callAsFunction(jsPrompt);
      final choice = jsPrompt.getProperty('userChoice'.toJS);
      if (choice != null) {
        await (choice as JSPromise).toDart;
      }
      web.window.setProperty('__fvPwaInstallPrompt'.toJS, null);
      return true;
    } catch (_) {
      return false;
    }
  }
}
