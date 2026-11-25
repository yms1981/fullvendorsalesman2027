import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'pwa_install.dart';

/// Banner / diálogo para instalar la PWA en Chrome (y navegadores compatibles).
class PwaInstallBanner extends StatefulWidget {
  const PwaInstallBanner({super.key});

  @override
  State<PwaInstallBanner> createState() => _PwaInstallBannerState();
}

class _PwaInstallBannerState extends State<PwaInstallBanner> {
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) return;
    PwaInstall.init();
    _refresh();
    PwaInstall.addInstallableListener(_onInstallable);
  }

  void _onInstallable() {
    if (mounted) _refresh();
  }

  void _refresh() {
    setState(() {
      _visible = PwaInstall.canInstall && !PwaInstall.isInstalled;
    });
  }

  @override
  void dispose() {
    PwaInstall.removeInstallableListener(_onInstallable);
    super.dispose();
  }

  Future<void> _install() async {
    final ok = await PwaInstall.promptInstall();
    if (!mounted) return;
    _refresh();
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('pwa_install_done'.tr())),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb || !_visible) return const SizedBox.shrink();

    return Material(
      color: Colors.transparent,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Card(
            color: AppTheme.primaryColor,
            elevation: 4,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
              child: Row(
                children: [
                  const Icon(Icons.install_desktop, color: Colors.white),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'pwa_install_title'.tr(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          'pwa_install_subtitle'.tr(),
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _visible = false),
                    child: Text(
                      'pwa_install_later'.tr(),
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppTheme.primaryColor,
                    ),
                    onPressed: _install,
                    child: Text('pwa_install_action'.tr()),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
