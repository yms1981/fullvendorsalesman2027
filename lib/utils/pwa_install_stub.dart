/// Stub no-web: PWA no aplica.
class PwaInstall {
  static bool get isWeb => false;
  static bool get isInstalled => true;
  static bool get canInstall => false;

  static void init() {}

  static Future<bool> promptInstall() async => false;

  static void addInstallableListener(void Function() _) {}

  static void removeInstallableListener(void Function() _) {}
}
