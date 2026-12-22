import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'controller.dart';
import 'protocol.dart';
import 'storage.dart';
import 'transport.dart';
import 'current_average.dart';
import 'reading_schedule.dart';

typedef MonitorTransportFactory = Future<BmsTransport> Function(String, bool);

/// A separate request queue/decoder/transport per battery. No write operation.
class BatteryMonitorSession extends ChangeNotifier {
  final SavedBattery battery;
  final HistoryStore store;
  final MonitorTransportFactory factory;
  final int Function() interval;
  BatterySample? sample;
  final currentWindow = RecentCurrentWindow();
  String model = '', error = '';
  bool connected = false, busy = false, _closed = false;
  BmsTransport? _transport;
  DateTime? _lastStored, _lastAttempt, _retryAt;
  int _retries = 0;
  bool _identityAttempted = false;
  Future<void>? _operation;
  BatteryMonitorSession(
      {required this.battery,
      required this.store,
      required this.factory,
      required this.interval});

  bool get fresh =>
      connected &&
      sample != null &&
      DateTime.now().difference(sample!.time) <
          ReadingSchedule.freshness(interval());

  Future<JbdFrame> _read(BmsTransport transport, int register) {
    if (![3, 4, 5].contains(register)) {
      throw StateError('Monitorizarea permite numai citirea stării.');
    }
    return transport.exchange(JbdProtocol.request(register));
  }

  Future<BatterySample> _sample(BmsTransport transport) async {
    if (transport is BatteryTelemetryTransport && transport.monitoringOnly) {
      return transport.readTelemetry();
    }
    final basic = await _read(transport, 3);
    final cells = await _read(transport, 4);
    return JbdProtocol.basic(basic.data)
        .withCells(JbdProtocol.cells(cells.data));
  }

  Future<void> tick({DateTime? at}) =>
      _operation ??= _tick(at: at).whenComplete(() => _operation = null);
  Future<void> retryReading() {
    if (_closed || busy) return Future.value();
    _retryAt = null;
    _lastAttempt = null;
    return tick();
  }

  Future<void> _tick({DateTime? at}) async {
    final now = at ?? DateTime.now();
    if (_closed ||
        busy ||
        (_retryAt != null && now.isBefore(_retryAt!)) ||
        (connected &&
            _lastAttempt != null &&
            now.difference(_lastAttempt!).inSeconds < interval())) return;
    busy = true;
    _lastAttempt = now;
    notifyListeners();
    try {
      if (_transport == null) {
        var transport = await factory(battery.id, false);
        if (_closed) {
          await transport.close();
          return;
        }
        _transport = transport;
        try {
          sample = await _sample(transport);
        } on TimeoutException {
          if (transport is! BleTransport ||
              !transport.hasAlternativeWriteMode) {
            rethrow;
          }
          transport = await factory(battery.id, true);
          if (_closed) {
            await transport.close();
            return;
          }
          _transport = transport;
          sample = await _sample(transport);
        }
        if (!_identityAttempted &&
            !_closed &&
            sample?.sourceProtocol == 'jbd') {
          _identityAttempted = true;
          model = ascii
              .decode((await _read(transport, 5)).data, allowInvalid: true)
              .replaceAll('\u0000', '')
              .trim();
        }
      } else {
        sample = await _sample(_transport!);
      }
      if (_closed) return;
      connected = true;
      currentWindow.add(sample!,
          maxGap: ReadingSchedule.currentAverageGap(interval()));
      _retryAt = null;
      _retries = 0;
      error = '';
      if (_lastStored == null ||
          sample!.time.difference(_lastStored!).inSeconds >= 10) {
        try {
          await store.add(battery.id, sample!);
          _lastStored = sample!.time;
        } catch (e) {
          error = 'Citire activă; istoricul nu s-a salvat: $e';
        }
      }
    } catch (e) {
      if (_closed) return;
      connected = false;
      currentWindow.clear();
      error = '$e';
      final transport = _transport;
      _transport = null;
      try {
        await transport?.close();
      } catch (_) {/* Already lost. */}
      _retryAt = now.add(Duration(seconds: min(30, 2 << min(_retries++, 4))));
    } finally {
      busy = false;
      if (!_closed) notifyListeners();
    }
  }

  Future<void> close() async {
    currentWindow.clear();
    _closed = true;
    connected = false;
    final transport = _transport;
    _transport = null;
    try {
      await transport?.close();
    } catch (_) {/* Already lost. */}
    // A BLE open already in progress must finish/close before control can take
    // this MAC. Otherwise the late open can disconnect the new owner.
    await _operation;
  }
}

class FleetReading {
  final SavedBattery battery;
  final BatterySample? sample;
  final String model, state;
  final bool connected, fresh;
  final CurrentAverage? currentAverage;
  final String error;
  const FleetReading(this.battery, this.sample, this.model, this.state,
      {required this.connected,
      required this.fresh,
      this.currentAverage,
      this.error = ''});
}

class FleetController extends ChangeNotifier {
  final BmsController primary;
  late final MonitorTransportFactory transportFactory;
  final sessions = <String, BatteryMonitorSession>{};
  final wanted = <String>{};
  final int maxConnections;
  Timer? _timer;
  bool _disposed = false, _reconciling = false;
  bool _loaded = false;
  bool get initialized => _loaded;
  bool background = false;
  String error = '';
  static const _platform = MethodChannel('ro.localbms/monitor');
  FleetController(this.primary,
      {MonitorTransportFactory? transportFactory,
      this.maxConnections = 4,
      bool automatic = true}) {
    this.transportFactory = transportFactory ?? _open;
    primary.beforeConnect = _claim;
    primary.usesExternalMonitor = (id) => wanted.contains(id);
    primary.addListener(_changed);
    if (automatic) {
      _timer = Timer.periodic(
          const Duration(seconds: 1), (_) => unawaited(reconcile()));
    }
  }
  Future<BmsTransport> _open(String id, bool alternate) async {
    if (primary.isolated) return DemoTransport();
    final options = primary.batteries
        .where((b) => b.id == id)
        .firstOrNull
        ?.connectionOptions;
    final response = options?.preferResponse ?? false;
    final transport = BleTransport(BluetoothDevice.fromId(id), (_) {},
        preferResponse: alternate ? !response : response,
        connectionOptions: options);
    try {
      await transport.open();
      return transport;
    } catch (_) {
      await transport.close();
      rethrow;
    }
  }

  List<FleetReading> get readings => [
        for (final b in primary.batteries)
          if (primary.selected?.id == b.id &&
              (primary.connected || primary.connecting))
            FleetReading(b, primary.sample, primary.model, primary.state,
                connected: primary.connected,
                fresh: primary.fresh,
                currentAverage: primary.currentAverage,
                error: primary.error)
          else
            FleetReading(
                b,
                sessions[b.id]?.sample,
                sessions[b.id]?.model ?? '',
                sessions[b.id]?.connected == true
                    ? 'Conectat'
                    : wanted.contains(b.id)
                        ? 'Se conectează / reconectează'
                        : 'Oprit',
                connected: sessions[b.id]?.connected == true,
                fresh: sessions[b.id]?.fresh == true,
                currentAverage: sessions[b.id]?.currentWindow.value,
                error: sessions[b.id]?.error ?? '')
      ];

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _claim(String id) async {
    final session = sessions.remove(id);
    if (session != null) {
      session.removeListener(_changed);
      await session.close();
      session.dispose();
    }
  }

  Future<void> setMonitoring(String id, bool enabled) async {
    if (enabled) {
      if (!primary.batteries.any((b) => b.id == id)) {
        throw StateError('Conectează mai întâi bateria pentru a o salva.');
      }
      if (!wanted.contains(id) && wanted.length >= maxConnections) {
        throw StateError('Limita curentă este $maxConnections baterii.');
      }
      wanted.add(id);
    } else {
      wanted.remove(id);
      await _claim(id);
      final battery = primary.batteries.where((b) => b.id == id).firstOrNull;
      if (battery != null && primary.connectionTarget != id) {
        await primary.evaluateBatteryAlerts(battery, null,
            connected: false, monitoring: false);
      }
    }
    if (!primary.isolated) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('fleet_devices', wanted.toList());
    }
    await reconcile();
    _changed();
  }

  Future<void> retryReading(String id) async {
    if (primary.selected?.id == id &&
        (primary.connectionTarget == id || primary.reconnecting)) {
      await primary.retryReading();
      return;
    }
    if (!wanted.contains(id)) return;
    await reconcile();
    await sessions[id]?.retryReading();
  }

  Future<void> reconcile() async {
    if (_disposed || _reconciling) return;
    _reconciling = true;
    try {
      if (!primary.ready) return;
      if (!_loaded) {
        final prefs =
            primary.isolated ? null : await SharedPreferences.getInstance();
        wanted.addAll((prefs?.getStringList('fleet_devices') ?? [])
            .where((id) => primary.batteries.any((b) => b.id == id))
            .take(maxConnections));
        _loaded = true;
      }
      final target = primary.connectionTarget;
      final eligible = primary.batteries
          .where((b) => wanted.contains(b.id) && b.id != target)
          .take(max(0, maxConnections - (target == null ? 0 : 1)))
          .toList();
      final ids = eligible.map((b) => b.id).toSet();
      for (final id
          in sessions.keys.where((id) => !ids.contains(id)).toList()) {
        await _claim(id);
      }
      for (final battery in eligible) {
        if (primary.connectionTarget == battery.id ||
            _disposed ||
            !wanted.contains(battery.id)) continue;
        final session = sessions.putIfAbsent(battery.id, () {
          final s = BatteryMonitorSession(
              battery: battery,
              store: primary.store,
              factory: transportFactory,
              interval: () => primary.interval);
          s.addListener(_changed);
          return s;
        });
        // Different transports may run concurrently; each owns its queue.
        unawaited(session.tick().then((_) async {
          if (!_disposed && sessions[battery.id] == session) {
            await primary.observeHeating(battery, session.sample,
                connected: session.connected);
            await primary.evaluateBatteryAlerts(battery, session.sample,
                connected: session.connected, monitoring: true);
          }
        }));
      }
      if (background && wanted.isEmpty) await setBackground(false);
      error = '';
    } catch (e) {
      error = 'Monitorizarea nu a putut fi pregătită: $e';
    } finally {
      _reconciling = false;
    }
    _changed();
  }

  Future<void> setBackground(bool enabled) async {
    if (enabled && wanted.isEmpty) {
      throw StateError('Alege bateriile de monitorizat.');
    }
    if (Platform.isAndroid && !primary.isolated) {
      if (enabled &&
          await _platform.invokeMethod<bool>('requestAlertPermission') !=
              true) {
        throw StateError('Permite notificările în Android.');
      }
      await _platform.invokeMethod(enabled ? 'start' : 'stop',
          {'owner': 'fleet', 'name': 'Panou baterii'});
    }
    background = enabled;
    _changed();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    primary.removeListener(_changed);
    primary.beforeConnect = null;
    primary.usesExternalMonitor = null;
    for (final s in sessions.values) {
      s.removeListener(_changed);
      unawaited(s.close());
      s.dispose();
    }
    sessions.clear();
    if (Platform.isAndroid && !primary.isolated) {
      unawaited(_platform
          .invokeMethod('stop', {'owner': 'fleet'}).catchError((_) {}));
    }
    super.dispose();
  }
}
