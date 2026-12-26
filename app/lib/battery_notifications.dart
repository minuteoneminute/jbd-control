import 'dart:io';
import 'package:flutter/services.dart';

enum NotificationAccess { allowed, blocked, unavailable, simulated }

/// A notification test never changes thresholds or real alert episodes.
class BatteryNotifications {
  static const channel = MethodChannel('ro.localbms/monitor');
  final bool simulated;
  final bool supported;
  BatteryNotifications({this.simulated = false, bool? supported})
      : supported = supported ?? Platform.isAndroid;

  Future<NotificationAccess> access({bool request = false}) async {
    if (simulated) return NotificationAccess.simulated;
    if (!supported) return NotificationAccess.unavailable;
    final allowed = await channel
        .invokeMethod<bool>(request ? 'requestAlertPermission' : 'alertStatus');
    if (allowed == null) return NotificationAccess.unavailable;
    return allowed ? NotificationAccess.allowed : NotificationAccess.blocked;
  }

  Future<bool> test(String device, String name) async {
    if (simulated || !supported) return false;
    return await channel.invokeMethod<bool>('testAlert', {
          'device': device,
          'title': 'Test notificare · $name',
          'message':
              'Notificările RONIC funcționează pe acest telefon. Acesta este un test, nu o alertă a bateriei.'
        }) ??
        false;
  }

  Future<void> openSettings() async {
    if (!simulated && supported) {
      await channel.invokeMethod<void>('openAlertSettings');
    }
  }
}
