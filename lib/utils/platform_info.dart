import 'package:flutter/foundation.dart';

/// Detección de plataforma sin `dart:io` (seguro en web).
bool get isIOSPlatform =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

bool get isAndroidPlatform =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
