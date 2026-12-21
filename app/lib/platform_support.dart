import 'package:flutter/foundation.dart';

/// Features with native implementations in this repository.
/// Keep iOS foreground BLE separate from Android's persistent service.
abstract final class PlatformSupport {
  static bool get ios => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
  static bool get android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static bool get apkUpdates => android;
  static bool get androidMonitoring => android;
  static bool get macQrConnection => android;
}
