import 'dart:collection';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class BatteryNotificationTarget {
  static const kinds = {
    'soc',
    'lowTemperature',
    'temperature',
    'delta',
    'connection',
    'fullCharge',
    'test'
  };
  final String id, device, kind, title, message;
  final DateTime time;
  const BatteryNotificationTarget(
      this.id, this.device, this.kind, this.title, this.message, this.time);
  static BatteryNotificationTarget? parse(dynamic value) {
    if (value is! Map) return null;
    String? string(String key, int max) {
      final v = value[key];
      return v is String && v.trim().isNotEmpty && v.length <= max ? v : null;
    }

    final id = string('id', 128),
        device = string('device', 128),
        kind = string('kind', 32),
        title = string('title', 256),
        message = string('message', 2048);
    final stamp = value['time'];
    if (id == null ||
        device == null ||
        kind == null ||
        !kinds.contains(kind) ||
        title == null ||
        message == null ||
        stamp is! int ||
        stamp <= 0 ||
        stamp > 8640000000000000) return null;
    return BatteryNotificationTarget(id, device, kind, title, message,
        DateTime.fromMillisecondsSinceEpoch(stamp));
  }
}

/// Separate channel so incoming taps cannot replace monitoring/update handlers.
/// Native retains a tap until the real workspace has accepted its route.
class NotificationLinks extends ChangeNotifier {
  static const channel = MethodChannel('ro.localbms/notification_links');
  final bool supported;
  NotificationLinks({bool? supported})
      : supported = supported ?? Platform.isAndroid;
  final _pending = Queue<BatteryNotificationTarget>();
  final _seen = <String>{};
  bool _started = false, _disposed = false;
  BatteryNotificationTarget? get pending => _pending.firstOrNull;
  void _receive(dynamic data) {
    if (_disposed) return;
    final target = BatteryNotificationTarget.parse(data);
    if (target == null || !_seen.add(target.id)) return;
    if (_seen.length > 100) _seen.remove(_seen.first);
    _pending.add(target);
    notifyListeners();
  }

  Future<void> start() async {
    if (_started || !supported || _disposed) return;
    _started = true;
    channel.setMethodCallHandler((call) async {
      if (call.method == 'openAlert') _receive(call.arguments);
    });
    try {
      _receive(await channel.invokeMethod<dynamic>('pendingAlert'));
    } on MissingPluginException {
      /* A desktop or older host has no tap channel. */
    } on PlatformException {
      /* Keep the channel available for subsequent taps. */
    }
  }

  Future<void> handled(BatteryNotificationTarget target) async {
    _pending.removeWhere((value) => value.id == target.id);
    if (!supported || _disposed) return;
    try {
      await channel.invokeMethod<void>('ackAlert', {'id': target.id});
    } on MissingPluginException {/* Older host. */} on PlatformException {
      /* Duplicate delivery is filtered by id. */
    }
  }

  @override
  void dispose() {
    _disposed = true;
    if (_started) channel.setMethodCallHandler(null);
    super.dispose();
  }
}
