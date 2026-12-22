import 'dart:async';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'protocol.dart';
import 'bms_monitoring_protocol.dart';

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

class BleTransport implements BatteryTelemetryTransport {
  final BluetoothDevice device;
  final FrameDecoder decoder = FrameDecoder();
  BluetoothCharacteristic? _write;
  StreamSubscription<List<int>>? _values;
  Completer<JbdFrame>? _pending;
  int? _expected;
  final _monitoringDecoder = MonitoringFrameDecoder();
  Completer<MonitoringFrame>? _monitoringPending;
  int? _monitoringExpected;
  final _monitoringRx = <String>[];
  BleBatteryProfile? _profile;
  late final _monitoringReader = BmsMonitoringReader(_monitoringExchange);
  bool _closed = false;
  final void Function(String) log;
  final bool preferResponse;
  final List<Map<String, Object>> services = [];
  BleTransport(this.device, this.log, {this.preferResponse = false});
  @override
  bool get monitoringOnly => _profile == BleBatteryProfile.bmsMonitoring;
  @override
  Map<String, Object?> get telemetryDiagnostic => {
        if (monitoringOnly) ..._monitoringReader.diagnostic,
        'rejectedFrames': _monitoringDecoder.rejected,
        'recentRxHex': List.of(_monitoringRx),
      };
  @override
  Future<BatterySample> readTelemetry() async {
    if (!monitoringOnly) throw StateError('Driver de monitorizare inactiv.');
    try {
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

  Future<String> open() async {
    await device.connect(
        timeout: const Duration(seconds: 15), autoConnect: false, mtu: null);
    log('BLE conectat; fără cerere de mărire MTU.');
    final discovered = await device.discoverServices();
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
      }
    }
    log(description.toString());
    if (notify != null && _write != null) {
      _profile = BleBatteryProfile.jbd;
    } else if (legacyNotify != null && legacyWrite != null) {
      _profile = BleBatteryProfile.bmsMonitoring;
      notify = legacyNotify;
      _write = legacyWrite;
      log('Profil BLE FFE0 / FFE1; verific protocolul BMS Monitoring prin citire.');
    }
    if (notify == null || _write == null) {
      throw StateError(
          'Dispozitivul nu oferă un profil Bluetooth compatibil (JBD sau BMS Monitoring). Vezi diagnosticul.');
    }
    _values = notify.onValueReceived.listen((bytes) {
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
    log('Notificări active; scriere ${withoutResponse ? "fără răspuns GATT" : "cu răspuns GATT"}.');
    await Future<void>.delayed(const Duration(milliseconds: 350));
    return description.toString();
  }

  @override
  Future<JbdFrame> exchange(List<int> request) async {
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

  Future<MonitoringFrame> _monitoringExchange(List<int> request) async {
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
    16: 5840,
    17: 5680,
    18: 4480,
    19: 4800,
    20: 3650,
    21: 3550,
    22: 2800,
    23: 3000,
    24: 5000,
    25: 55536,
    26: 3400,
    27: 15,
    31: 16
  };
  @override
  Future<JbdFrame> exchange(List<int> request) async {
    await Future<void>.delayed(const Duration(milliseconds: 60));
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
    if (reg == 5) return JbdFrame(reg, 0, 'DEMO JBD 16S'.codeUnits);
    if (reg == 4) {
      return JbdFrame(reg, 0, [
        for (var i = 0; i < 16; i++)
          ...JbdProtocol.bytes(3290 + (i * 3 + _tick) % 12)
      ]);
    }
    _tick++;
    return JbdFrame(3, 0, [
      ...JbdProtocol.bytes(5270 + _tick % 5),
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
      16,
      2,
      ...JbdProtocol.bytes(2984 + _tick % 3),
      ...JbdProtocol.bytes(2991),
    ]);
  }

  @override
  Future<void> close() async {}
}
