import 'dart:async';
import 'dart:convert';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'protocol.dart';
import 'bms_monitoring_protocol.dart';
import 'connection_options.dart';
import 'bms_identification.dart';
import 'bestway_protocol.dart';

abstract class BmsTransport {
  Future<JbdFrame> exchange(List<int> request);
  Future<void> close();
}

/// Optional telemetry driver; existing JBD transports keep their command API.
abstract class BatteryTelemetryTransport implements BmsTransport {
  bool get monitoringOnly;
  Map<String, Object?> get telemetryDiagnostic;
  Future<BatterySample> readTelemetry();
}

enum BleBatteryProfile { jbd, bmsMonitoring }

abstract class BestwayBatteryTransport implements BatteryTelemetryTransport {
  BestwayAdapter? get bestway;
}

class BleTransport implements BestwayBatteryTransport {
  final BluetoothDevice device;
  final FrameDecoder decoder = FrameDecoder();
  BluetoothCharacteristic? _write;
  StreamSubscription<List<int>>? _values;
  Completer<JbdFrame>? _pending;
  int? _expected;
  late final _monitoringDecoder = MonitoringFrameDecoder(
      commands: _useBestway
          ? const {0, 0x10, 0x12, 0x20, 0x41}
          : const {0, 0x10, 0x12});
  Completer<MonitoringFrame>? _monitoringPending;
  int? _monitoringExpected;
  final _monitoringRx = <String>[];
  BleBatteryProfile? _profile;
  late final _monitoringReader = BmsMonitoringReader(_monitoringExchange,
      preferredVariant: connectionOptions?.monitoringVariant);
  bool _closed = false;
  final void Function(String) log;
  final bool preferResponse;
  final bool readOnly;
  final BatteryConnectionOptions? connectionOptions;
  final List<Map<String, Object?>> trace = [];
  final List<Map<String, Object?>> identityReads = [];
  final _channels =
      <BleBatteryProfile, (BluetoothCharacteristic, BluetoothCharacteristic)>{};
  final List<Map<String, Object>> services = [];
  BestwayAdapter? _bestway;
  BluetoothCharacteristic? _function, _monitoringNotify;
  Completer<List<int>>? _modulePending;
  bool get _useBestway =>
      connectionOptions?.protocol == ConnectionProtocol.bestway ||
      (!readOnly && BestwayProtocol.knownUnit(device.remoteId.str));
  @override
  BestwayAdapter? get bestway => _bestway;
  BleTransport(this.device, this.log,
      {bool? preferResponse, this.connectionOptions, this.readOnly = false})
      : preferResponse =
            preferResponse ?? connectionOptions?.preferResponse ?? false;
  List<BatteryConnectionOptions> get readCandidates {
    final result = <BatteryConnectionOptions>[];
    final protocols = BestwayProtocol.knownUnit(device.remoteId.str)
        ? [
            ConnectionProtocol.bestway,
            ...ConnectionProtocol.values
                .where((p) => p != ConnectionProtocol.bestway)
          ]
        : ConnectionProtocol.values;
    for (final protocol in protocols) {
      if (protocol == ConnectionProtocol.bestway &&
          !BestwayProtocol.knownUnit(device.remoteId.str)) continue;
      final channel = _channels[protocol == ConnectionProtocol.jbd
          ? BleBatteryProfile.jbd
          : BleBatteryProfile.bmsMonitoring];
      if (channel == null) continue;
      final properties = channel.$2.properties;
      if (properties.writeWithoutResponse) {
        result.add(BatteryConnectionOptions(protocol));
      }
      if (properties.write) {
        result.add(BatteryConnectionOptions(protocol, preferResponse: true));
      }
    }
    return result;
  }

  void _capture(String direction, List<int> bytes) {
    if (!readOnly && _bestway == null) return;
    trace.add({
      'time': DateTime.now().toUtc().toIso8601String(),
      'direction': direction,
      'length': bytes.length,
      'hex': bytes
          .take(256)
          .map((v) => v.toRadixString(16).padLeft(2, '0'))
          .join(),
      if (bytes.length > 256) 'truncated': true,
    });
    if (trace.length > 64) trace.removeAt(0);
  }

  Future<void> _ensureActive() async {
    if (_closed) {
      await _values?.cancel();
      await device.disconnect();
      throw StateError('Conexiunea Bluetooth este închisă.');
    }
  }

  @override
  bool get monitoringOnly => _profile == BleBatteryProfile.bmsMonitoring;
  @override
  Map<String, Object?> get telemetryDiagnostic => {
        if (monitoringOnly)
          ...(_bestway?.diagnostic ?? _monitoringReader.diagnostic),
        'rejectedFrames': _monitoringDecoder.rejected,
        'recentRxHex': List.of(_monitoringRx),
      };
  @override
  Future<BatterySample> readTelemetry() async {
    if (!monitoringOnly) throw StateError('Driver de monitorizare inactiv.');
    try {
      final adapter = _bestway;
      if (adapter != null) {
        if (!adapter.identityAttempted) {
          try {
            await adapter.identify();
          } catch (e) {
            log('Identificare Bestway nereușită: $e');
          }
        }
        final next = await adapter.read();
        if (adapter.verified &&
            adapter.moduleAvailable &&
            !adapter.nameAttempted) {
          try {
            await adapter.readName();
          } catch (e) {
            log('Citirea numelui Bluetooth nu a fost confirmată: $e');
          }
        }
        return next;
      }
      return await _monitoringReader.read();
    } on TimeoutException {
      await close();
      rethrow;
    }
  }

  bool get hasAlternativeWriteMode =>
      _write?.properties.write == true &&
      _write?.properties.writeWithoutResponse == true;
  bool get withoutResponse => preferResponse
      ? _write?.properties.write != true
      : _write?.properties.writeWithoutResponse == true;

  Future<String> open({bool discoveryOnly = false}) async {
    await _ensureActive();
    await device.connect(
        timeout: const Duration(seconds: 15), autoConnect: false, mtu: null);
    await _ensureActive();
    log('BLE conectat; fără cerere de mărire MTU.');
    final discovered = await device.discoverServices();
    await _ensureActive();
    final description = StringBuffer();
    BluetoothCharacteristic? notify;
    BluetoothCharacteristic? legacyNotify, legacyWrite;
    for (final service in discovered) {
      services.add({
        'uuid': service.uuid.toString(),
        'characteristics': [
          for (final c in service.characteristics)
            {
              'uuid': c.uuid.toString(),
              'read': c.properties.read,
              'write': c.properties.write,
              'writeWithoutResponse': c.properties.writeWithoutResponse,
              'notify': c.properties.notify,
              'indicate': c.properties.indicate,
            }
        ],
      });
      description.writeln('Service ${service.uuid}');
      for (final c in service.characteristics) {
        description.writeln(
            '  ${c.uuid}: read=${c.properties.read} write=${c.properties.write} writeWithoutResponse=${c.properties.writeWithoutResponse} notify=${c.properties.notify} indicate=${c.properties.indicate}');
        if (service.uuid == Guid('ff00') &&
            c.uuid == Guid('ff01') &&
            (c.properties.notify || c.properties.indicate)) notify = c;
        if (service.uuid == Guid('ff00') &&
            c.uuid == Guid('ff02') &&
            (c.properties.write || c.properties.writeWithoutResponse)) {
          _write = c;
        }
        if (service.uuid == Guid('ffe0') && c.uuid == Guid('ffe1')) {
          if (c.properties.notify || c.properties.indicate) legacyNotify = c;
          if (c.properties.write || c.properties.writeWithoutResponse) {
            legacyWrite = c;
          }
        }
        if (service.uuid == Guid('ffe0') &&
            c.uuid == Guid('ffe2') &&
            (c.properties.write || c.properties.writeWithoutResponse)) {
          _function = c;
        }
      }
    }
    log(description.toString());
    if (notify != null && _write != null) {
      _channels[BleBatteryProfile.jbd] = (notify, _write!);
    }
    if (legacyNotify != null && legacyWrite != null) {
      _channels[BleBatteryProfile.bmsMonitoring] = (legacyNotify, legacyWrite);
    }
    if (discoveryOnly) return description.toString();
    _profile = _useBestway
        ? BleBatteryProfile.bmsMonitoring
        : connectionOptions == null
            ? _channels.keys.firstOrNull
            : connectionOptions!.isJbd
                ? BleBatteryProfile.jbd
                : BleBatteryProfile.bmsMonitoring;
    final channel = _channels[_profile];
    notify = channel?.$1;
    _write = channel?.$2;
    if (monitoringOnly) {
      log(_useBestway
          ? 'Verific profilul Bestway prin identitate și telemetrie.'
          : 'Profil BLE FFE0 / FFE1; verific protocolul BMS Monitoring prin citire.');
    }
    if (notify == null || _write == null) {
      throw StateError(
          'Dispozitivul nu oferă un profil Bluetooth compatibil (JBD sau BMS Monitoring). Vezi diagnosticul.');
    }
    _monitoringNotify = notify;
    if (_useBestway) {
      _bestway = BestwayAdapter(
          id: device.remoteId.str,
          exchange: _monitoringExchange,
          sendMos: _sendBestwayMos,
          writeModule: _writeBestwayModule,
          queryModule: _queryBestwayModule,
          writable: () => !readOnly && !_closed && _write != null,
          moduleAvailable: _function != null);
    }
    _values = notify.onValueReceived.listen((bytes) {
      _capture('rx', bytes);
      log('RX ${bytes.length} octeți; primul octet ${bytes.isEmpty ? "-" : "0x${bytes.first.toRadixString(16)}"}');
      if (monitoringOnly) {
        _monitoringRx.add(bytes
            .take(244)
            .map((v) => v.toRadixString(16).padLeft(2, '0'))
            .join());
        if (_monitoringRx.length > 16) _monitoringRx.removeAt(0);
        for (final frame in _monitoringDecoder.add(bytes)) {
          log('Cadru BMS Monitoring: 0x${frame.command.toRadixString(16)}, ${frame.bytes.length} octeți');
          if (_monitoringPending != null &&
              !_monitoringPending!.isCompleted &&
              (frame.command == _monitoringExpected || frame.command == 0)) {
            _monitoringPending!.complete(frame);
          }
        }
        return;
      }
      for (final frame in decoder.add(bytes)) {
        log('Cadru JBD valid: registru 0x${frame.register.toRadixString(16)}, stare ${frame.status}, date ${frame.data.length} octeți');
        if (_pending != null &&
            !_pending!.isCompleted &&
            frame.register == _expected) _pending!.complete(frame);
      }
    });
    await notify.setNotifyValue(true);
    await _ensureActive();
    log('Notificări active; scriere ${withoutResponse ? "fără răspuns GATT" : "cu răspuns GATT"}.');
    await Future<void>.delayed(const Duration(milliseconds: 350));
    await _ensureActive();
    return description.toString();
  }

  /// Fixed standard identity catalog; no vendor commands or register sweep.
  Future<Map<String, String>> readDeviceInformation() async {
    await _ensureActive();
    final info = <String, String>{};
    identityReads.clear();
    for (final field in identityAttributes) {
      identityReads.add(<String, Object?>{
        'field': field.key,
        'service': field.service,
        'characteristic': field.uuid,
        'status': 'notChecked',
      });
    }
    for (var index = 0; index < identityAttributes.length; index++) {
      final field = identityAttributes[index], record = identityReads[index];
      await _ensureActive();
      final characteristic = device.servicesList
          .where((s) => s.uuid == Guid(field.service))
          .expand((s) => s.characteristics)
          .where((c) => c.uuid == Guid(field.uuid))
          .firstOrNull;
      if (characteristic == null) {
        record['status'] = 'notExposed';
        continue;
      }
      if (!characteristic.properties.read) {
        record['status'] = 'notReadable';
        continue;
      }
      record['started'] = DateTime.now().toUtc().toIso8601String();
      try {
        final bytes = await characteristic.read(timeout: 4);
        await _ensureActive();
        _capture('deviceInformation:${field.key}', bytes);
        record['rawHex'] = bytes
            .take(512)
            .map((v) => v.toRadixString(16).padLeft(2, '0'))
            .join();
        record['length'] = bytes.length;
        final value = identityValue(field, bytes);
        record['status'] = value.isEmpty ? 'empty' : 'received';
        if (value.isNotEmpty) {
          info[field.key] = value;
          record['value'] = value;
        }
      } on FormatException catch (e) {
        record['status'] = 'invalid';
        record['error'] = e.toString();
      } catch (e) {
        record['status'] = 'failed';
        record['error'] = e.toString();
        log('Identificare Bluetooth ${field.key}: $e');
        if (_closed) rethrow;
      } finally {
        record['ended'] = DateTime.now().toUtc().toIso8601String();
      }
    }
    return info;
  }

  /// Standard radio diagnostics; the module level is never used as BMS SOC.
  Future<Map<String, Object?>> readBluetoothDiagnostics() async {
    await _ensureActive();
    final result = <String, Object?>{
      'mtu': device.mtuNow,
      'rssi': <String, Object?>{'status': 'notChecked'},
      'moduleBatteryLevel': <String, Object?>{'status': 'notExposed'},
    };
    final signal = result['rssi'] as Map<String, Object?>;
    try {
      signal['dbm'] = await device.readRssi(timeout: 4);
      await _ensureActive();
      signal['status'] = 'received';
    } catch (e) {
      signal['status'] = 'failed';
      signal['error'] = e.toString();
    }
    await _ensureActive();
    final level = result['moduleBatteryLevel'] as Map<String, Object?>;
    level['source'] = 'GATT 180F/2A19';
    level['note'] =
        'Nivelul raportat de modulul Bluetooth, separat de SOC-ul BMS.';
    final characteristic = device.servicesList
        .where((s) => s.uuid == Guid('180f'))
        .expand((s) => s.characteristics)
        .where((c) => c.uuid == Guid('2a19'))
        .firstOrNull;
    if (characteristic != null) {
      if (!characteristic.properties.read) {
        level['status'] = 'notReadable';
      } else {
        try {
          final bytes = await characteristic.read(timeout: 4);
          await _ensureActive();
          _capture('moduleBatteryLevel', bytes);
          level['rawHex'] = bytes
              .take(512)
              .map((v) => v.toRadixString(16).padLeft(2, '0'))
              .join();
          if (bytes.length == 1 && bytes.single <= 100) {
            level['status'] = 'received';
            level['percent'] = bytes.single;
          } else {
            level['status'] = 'invalid';
          }
        } catch (e) {
          level['status'] = 'failed';
          level['error'] = e.toString();
        }
      }
    }
    await _ensureActive();
    return result;
  }

  @override
  Future<JbdFrame> exchange(List<int> request) async {
    if (readOnly && !_diagnosticReadAllowed(request)) {
      throw UnsupportedError(
          'Testul permite numai citirile documentate, fără comenzi de configurare.');
    }
    if (monitoringOnly) {
      throw UnsupportedError(
          'Această generație permite numai monitorizarea; comenzile JBD sunt indisponibile.');
    }
    if (_closed || _write == null) {
      throw StateError('Conexiunea Bluetooth este închisă.');
    }
    if (_pending != null) {
      throw StateError('O cerere Bluetooth este deja în curs.');
    }
    decoder.clear();
    final pending = Completer<JbdFrame>();
    _pending = pending;
    _expected = request[2];
    log('TX registru 0x${request[2].toRadixString(16)}, ${request.length} octeți, withoutResponse=$withoutResponse');
    _capture('tx', request);
    try {
      // Listen to both futures immediately: a disconnect/response timeout may
      // happen while Android is still completing the characteristic write.
      final results = await Future.wait<Object?>([
        _write!.write(request, withoutResponse: withoutResponse, timeout: 8),
        pending.future.timeout(const Duration(seconds: 8)),
      ], eagerError: true);
      final frame = results[1] as JbdFrame;
      if (frame.status != 0) {
        throw StateError(
            'BMS a refuzat comanda 0x${frame.register.toRadixString(16)} (stare 0x${frame.status.toRadixString(16)}).');
      }
      return frame;
    } on TimeoutException {
      log('Timeout registru 0x${request[2].toRadixString(16)}; cadre respinse: ${decoder.rejected}.');
      // JBD has no transaction ID. Reconnect after timeout so a delayed reply
      // cannot be mistaken for the answer to a later command.
      await close();
      rethrow;
    } finally {
      _pending = null;
      _expected = null;
    }
  }

  static bool _diagnosticReadAllowed(List<int> request) => [
        JbdProtocol.request(3),
        JbdProtocol.request(4),
        JbdProtocol.request(5),
        JbdProtocol.parameterRead(0, 32),
      ].any((allowed) =>
          allowed.length == request.length &&
          List.generate(allowed.length, (i) => i)
              .every((i) => allowed[i] == request[i]));

  Future<void> _sendBestwayMos(List<int> bytes) async {
    await _ensureActive();
    if (_bestway?.canControl != true ||
        _monitoringPending != null ||
        _modulePending != null ||
        ![true, false].any((charging) => [true, false].any((enabled) {
              final allowed =
                  BestwayProtocol.mos(charging: charging, enabled: enabled);
              return allowed.length == bytes.length &&
                  List.generate(bytes.length, (i) => i)
                      .every((i) => bytes[i] == allowed[i]);
            }))) throw StateError('Comandă Bestway indisponibilă.');
    _capture('txMos', bytes);
    await _write!.write(bytes, withoutResponse: withoutResponse, timeout: 8);
  }

  Future<void> _writeBestwayModule(List<int> bytes) async {
    await _ensureActive();
    if (_bestway?.canRename != true ||
        _function == null ||
        _modulePending != null ||
        _monitoringPending != null) {
      throw StateError('Redenumire Bluetooth indisponibilă.');
    }
    final reset =
        bytes.length == 3 && bytes[0] == 0xe9 && bytes[1] == 1 && bytes[2] == 1;
    if (!reset && (bytes.length < 3 || bytes[0] != 0xe6 || bytes[1] != 0x61)) {
      throw UnsupportedError('Numai redenumirea legacy este disponibilă.');
    }
    if (!reset) {
      BestwayProtocol.rename(ascii.decode(bytes.sublist(2)));
    }
    _capture(reset ? 'txRadioRestart' : 'txBluetoothName', bytes);
    await _function!.write(bytes,
        withoutResponse: _function!.properties.writeWithoutResponse,
        timeout: 8);
  }

  Future<List<int>> _queryBestwayModule(List<int> request) async {
    await _ensureActive();
    if (_function == null ||
        _monitoringNotify == null ||
        _bestway?.verified != true ||
        request.length != 2 ||
        request[0] != 0xe6 ||
        request[1] != 0x62 ||
        _modulePending != null ||
        _monitoringPending != null) {
      throw StateError('Citire Bluetooth Bestway indisponibilă.');
    }
    final reply = Completer<List<int>>();
    _modulePending = reply;
    void receive(List<int> bytes) {
      if (bytes.isNotEmpty && bytes.first == 0x62 && !reply.isCompleted) {
        _capture('moduleRx', bytes);
        reply.complete(List.of(bytes));
      }
    }

    final streams = [
      _monitoringNotify!.onValueReceived.listen(receive),
      _function!.onValueReceived.listen(receive),
    ];
    try {
      if (_function!.properties.notify || _function!.properties.indicate) {
        await _function!.setNotifyValue(true);
      }
      _capture('moduleQueryLegacy', request);
      final results = await Future.wait<Object?>([
        _function!.write(request,
            withoutResponse: _function!.properties.writeWithoutResponse,
            timeout: 8),
        reply.future.timeout(const Duration(seconds: 3)),
      ], eagerError: true);
      return results[1] as List<int>;
    } finally {
      _modulePending = null;
      for (final stream in streams) {
        await stream.cancel();
      }
    }
  }

  Future<MonitoringFrame> _monitoringExchange(List<int> request) async {
    final reads = [
      BmsMonitoringProtocol.request(0x10),
      BmsMonitoringProtocol.request(0x12),
      if (_bestway != null) BestwayProtocol.frame(0x20)
    ];
    if (!reads.any((r) =>
        r.length == request.length &&
        List.generate(r.length, (i) => i).every((i) => r[i] == request[i]))) {
      throw UnsupportedError(
          'Canalul de citire permite numai telemetria și identificarea documentate.');
    }
    if (_closed || _write == null) {
      throw StateError('Conexiunea Bluetooth este închisă.');
    }
    if (_monitoringPending != null || _pending != null) {
      throw StateError('O cerere Bluetooth este deja în curs.');
    }
    _monitoringDecoder.clear();
    final pending = Completer<MonitoringFrame>();
    _monitoringPending = pending;
    _monitoringExpected = request[4];
    log('TX citire BMS Monitoring 0x${request[4].toRadixString(16)}');
    _capture('tx', request);
    try {
      final result = await Future.wait<Object?>([
        _write!.write(request, withoutResponse: withoutResponse, timeout: 8),
        pending.future.timeout(const Duration(seconds: 5)),
      ], eagerError: true);
      return result[1] as MonitoringFrame;
    } finally {
      _monitoringPending = null;
      _monitoringExpected = null;
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    if (_modulePending != null && !_modulePending!.isCompleted) {
      _modulePending!.completeError(StateError('Conexiune întreruptă.'));
    }
    if (_pending != null && !_pending!.isCompleted) {
      _pending!.completeError(StateError('Conexiune întreruptă.'));
    }
    if (_monitoringPending != null && !_monitoringPending!.isCompleted) {
      _monitoringPending!.completeError(StateError('Conexiune întreruptă.'));
    }
    await _values?.cancel();
    await device.disconnect();
  }
}

// The simulator uses the same payload formats, parser and command confirmation
// paths. Binary framing is verified separately against published JBD vectors.
class DemoTransport implements BmsTransport {
  final Duration latency;
  DemoTransport(
      {this.latency = const Duration(milliseconds: 60),
      Map<int, int>? parameters}) {
    if (parameters != null) _parameters.addAll(parameters);
  }
  int _fet = 3, _tick = 0;
  final Map<int, int> _parameters = {
    for (var i = 0; i < 32; i++) i: 0,
    0: 10000,
    1: 10000,
    2: 3650,
    3: 2800,
    8: 3281,
    9: 3231,
    10: 2731,
    11: 2781,
    12: 3331,
    13: 3281,
    14: 2531,
    15: 2581,
    16: 1460,
    17: 1420,
    18: 1120,
    19: 1200,
    20: 3650,
    21: 3550,
    22: 2800,
    23: 3000,
    24: 5000,
    25: 55536,
    26: 3400,
    27: 15,
    31: 4
  };
  @override
  Future<JbdFrame> exchange(List<int> request) async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    final reg = request[2];
    if (reg == 0xe1) {
      _fet = (~request[5]) & 3;
      return JbdFrame(reg, 0, const []);
    }
    if (reg == 0xfa) {
      final start = (request[4] << 8) | request[5], count = request[6];
      if (request[1] == 0x5a) {
        for (var i = 0; i < count; i++) {
          _parameters[start + i] =
              (request[7 + i * 2] << 8) | request[8 + i * 2];
        }
        return JbdFrame(reg, 0, [...JbdProtocol.bytes(start), count]);
      }
      return JbdFrame(reg, 0, [
        ...JbdProtocol.bytes(start),
        count,
        for (var i = 0; i < count; i++)
          ...JbdProtocol.bytes(_parameters[start + i] ?? 0)
      ]);
    }
    if (reg == 0 || reg == 1) return JbdFrame(reg, 0, const []);
    if (reg == 5) return JbdFrame(reg, 0, 'RONIC DEMO 12V 4S'.codeUnits);
    if (reg == 4) {
      return JbdFrame(reg, 0, [
        for (var i = 0; i < 4; i++)
          ...JbdProtocol.bytes(3290 + (i * 3 + _tick) % 12)
      ]);
    }
    _tick++;
    return JbdFrame(3, 0, [
      ...JbdProtocol.bytes(1328 + _tick % 5),
      ...JbdProtocol.bytes(_fet & 2 != 0 ? 65536 - 1230 - _tick % 20 : 0),
      ...JbdProtocol.bytes(7800),
      ...JbdProtocol.bytes(10000),
      ...JbdProtocol.bytes(146),
      ...JbdProtocol.bytes((2025 - 2000) * 512 + 5 * 32 + 18),
      0,
      0,
      0,
      0,
      0,
      0,
      0x21,
      78,
      _fet,
      4,
      2,
      ...JbdProtocol.bytes(2984 + _tick % 3),
      ...JbdProtocol.bytes(2991),
    ]);
  }

  @override
  Future<void> close() async {}
}
