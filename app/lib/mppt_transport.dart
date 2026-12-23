import 'dart:async';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'mppt_models.dart';
import 'mppt_protocol.dart';
import 'mppt_identification.dart';
import 'mppt_settings.dart';

abstract class MpptTransport {
  Future<MpptSample> read();
  Future<void> close();
  Map<String, Object?> get diagnostic;
}

abstract class MpptControlTransport implements MpptTransport {
  bool get canSwitchLoad;
  Future<void> switchLoad(bool enabled);
}

/// Optional connection events for transports whose link can disappear between reads.
abstract class MpptConnectionEvents implements MpptTransport {
  bool get isConnected;
  Stream<void> get disconnected;
}

abstract class IdentifiedMpptTransport implements MpptTransport {
  MpptFamily get family;
}

abstract class MpptSettingsTransport implements MpptTransport {
  bool get canReadSettings;
  Future<MpptSettings> readSettings();
}

class MpptRequestRejected implements Exception {
  final int code;
  const MpptRequestRejected(this.code);
  @override
  String toString() => 'Controlerul a refuzat citirea (cod $code).';
}

class MpptConnectionFailure implements Exception {
  final String message;
  final Map<String, Object?> diagnostic;
  const MpptConnectionFailure(this.message, this.diagnostic);
  @override
  String toString() => message;
}

class BleMpptTransport
    implements
        MpptControlTransport,
        MpptConnectionEvents,
        IdentifiedMpptTransport,
        MpptSettingsTransport {
  final BluetoothDevice device;
  final MpptFamily? _requestedFamily;
  MpptFamily? _selectedFamily;
  @override
  MpptFamily get family =>
      _selectedFamily ??
      _requestedFamily ??
      (throw StateError('Profilul MPPT nu a fost identificat.'));
  MpptFrameDecoder? _decoder;
  BluetoothCharacteristic? _write;
  StreamSubscription<List<int>>? _rx;
  StreamSubscription<BluetoothConnectionState>? _connection;
  Completer<List<int>>? _pending;
  int? _command;
  int? _function, _responseAddress;
  int? _responseBytes;
  bool _echo = false;
  bool _closed = false;
  bool _reportedDisconnect = false;
  final _disconnections = StreamController<void>.broadcast(sync: true);
  int? deviceType;
  final List<Map<String, Object?>> _trace = [];
  final List<Map<String, Object?>> _services = [];
  BleMpptTransport(this.device, MpptFamily family) : _requestedFamily = family;
  BleMpptTransport.automatic(this.device) : _requestedFamily = null;
  @override
  bool get isConnected =>
      !_closed && !_reportedDisconnect && device.isConnected;
  @override
  Stream<void> get disconnected => _disconnections.stream;

  void _connectionLost(Object error) {
    if (_closed) return;
    final pending = _pending;
    if (pending != null && !pending.isCompleted) pending.completeError(error);
    if (!_reportedDisconnect) {
      _reportedDisconnect = true;
      _disconnections.add(null);
    }
  }

  Future<void> open() async {
    try {
      await device.connect(timeout: const Duration(seconds: 15), mtu: null);
      if (_closed) throw StateError('Conexiune MPPT închisă.');
      final services = await device.discoverServices();
      BluetoothCharacteristic? notify;
      for (final service in services) {
        _services.add({
          'uuid': service.uuid.toString(),
          'characteristics': [
            for (final c in service.characteristics)
              {
                'uuid': c.uuid.toString(),
                'read': c.properties.read,
                'write': c.properties.write,
                'writeWithoutResponse': c.properties.writeWithoutResponse,
                'notify': c.properties.notify,
                'indicate': c.properties.indicate
              }
          ]
        });
      }
      _selectedFamily = _requestedFamily ??
          selectMpptGattProfile([
            for (final s in services)
              MpptGattService(s.uuid.toString(), [
                for (final c in s.characteristics)
                  MpptGattCharacteristic(c.uuid.toString(),
                      canNotify: c.properties.notify || c.properties.indicate,
                      canWrite: c.properties.write ||
                          c.properties.writeWithoutResponse),
              ]),
          ]);
      _decoder = MpptFrameDecoder(family);
      for (final service in services) {
        if (service.uuid != Guid(family.service)) continue;
        for (final c in service.characteristics) {
          if (c.uuid == Guid(family.notify) &&
              (c.properties.notify || c.properties.indicate)) notify = c;
          if (c.uuid == Guid(family.write) &&
              (c.properties.write || c.properties.writeWithoutResponse)) {
            _write = c;
          }
        }
      }
      if (_closed) throw StateError('Conexiune MPPT închisă.');
      if (notify == null || _write == null) {
        throw StateError(
            'Dispozitivul nu oferă profilul Bluetooth ${family.label}.');
      }
      _rx = notify.onValueReceived.listen(_receive, onError: (Object error) {
        _connectionLost(error);
      });
      await notify.setNotifyValue(true);
      _connection = device.connectionState.listen((state) {
        if (state != BluetoothConnectionState.disconnected || _closed) return;
        _connectionLost(StateError('MPPT deconectat.'));
      });
      if (family == MpptFamily.chargerConnect) {
        final identity = await _exchange([255, 0xe1, 1, 0xe2], command: 0xe1);
        deviceType = identity[2];
        if (!MpptProtocol.supportedOlysControllerTypes.contains(deviceType)) {
          throw StateError(
              'OLYS a raportat tipul $deviceType; profilul MPPT nu este confirmat.');
        }
      }
    } catch (e) {
      final details = diagnostic;
      try {
        await close();
      } catch (_) {}
      throw MpptConnectionFailure('$e', details);
    }
  }

  void _capture(String direction, List<int> value) {
    _trace.add({
      'time': DateTime.now().toUtc().toIso8601String(),
      'direction': direction,
      'hex':
          value.take(256).map((b) => b.toRadixString(16).padLeft(2, '0')).join()
    });
    if (_trace.length > 40) _trace.removeAt(0);
  }

  void _receive(List<int> bytes) {
    final pending = _pending;
    if (_closed || pending == null || pending.isCompleted) return;
    _capture('rx', bytes);
    for (final frame in _decoder!.add(bytes,
        command: _command,
        function: _function,
        count: _responseBytes,
        echo: _echo,
        address: _responseAddress)) {
      if (pending.isCompleted) break;
      if (family != MpptFamily.chargerConnect && frame[1] & 0x80 != 0) {
        pending.completeError(MpptRequestRejected(frame[2]));
      } else {
        if (family != MpptFamily.chargerConnect) _responseAddress ??= frame[0];
        pending.complete(frame);
      }
    }
  }

  Future<List<int>> _exchange(List<int> request,
      {int? command, bool echo = false, int? responseBytes}) async {
    if (_closed || _write == null) throw StateError('MPPT neconectat.');
    if (_pending != null) {
      throw StateError('Există deja o cerere MPPT în curs.');
    }
    final pending = Completer<List<int>>();
    _pending = pending;
    _command = command;
    _function = request[1];
    _echo = echo;
    _responseBytes = responseBytes;
    _decoder!.buffer.clear();
    // Install the error handler before writing: disconnect can arrive during write.
    final response = pending.future.timeout(const Duration(seconds: 8));
    try {
      _capture('tx', request);
      unawaited(_write!
          .write(request,
              withoutResponse: _write!.properties.writeWithoutResponse)
          .catchError((Object error) {
        if (!pending.isCompleted) pending.completeError(error);
      }));
      return await response;
    } on MpptRequestRejected {
      // A validated exception is a complete response, not a delayed transaction.
      rethrow;
    } catch (_) {
      // Reopen after a failed transaction; a delayed reply must never satisfy the next read.
      await close();
      rethrow;
    } finally {
      _pending = null;
      _responseBytes = null;
      _decoder!.buffer.clear();
    }
  }

  @override
  Future<MpptSample> read() async =>
      MpptProtocol.decode(family, await _exchange(MpptProtocol.read(family)),
          olysDeviceType: deviceType);
  @override
  bool get canReadSettings =>
      MpptSettingsProtocol.supports(family) &&
      _responseAddress != null &&
      _responseAddress! >= 1 &&
      _responseAddress! <= 247;
  @override
  Future<MpptSettings> readSettings() async {
    final address = _responseAddress;
    if (!canReadSettings || address == null || address == 254) {
      throw StateError('Citirea parametrilor cere o adresă MPPT confirmată.');
    }
    final frame = await _exchange(
        MpptSettingsProtocol.request(family, address: address),
        responseBytes: MpptSettingsProtocol.responseBytes(family));
    return MpptSettingsProtocol.decode(family, frame, address: address);
  }

  @override
  bool get canSwitchLoad => family == MpptFamily.solarLife;
  @override
  Future<void> switchLoad(bool enabled) async {
    if (!canSwitchLoad || _responseAddress == null) {
      throw StateError(
          'Comanda consumatorilor nu este confirmată pentru acest profil.');
    }
    final request =
        MpptProtocol.loadRequest(enabled, address: _responseAddress!);
    final ack = await _exchange(request, echo: true);
    if (ack.length != request.length ||
        !List.generate(6, (i) => i).every((i) => ack[i] == request[i])) {
      await close();
      throw StateError('Confirmarea comenzii MPPT nu corespunde cererii.');
    }
  }

  @override
  Map<String, Object?> get diagnostic => {
        'family': (_selectedFamily ?? _requestedFamily)?.name,
        'selection': _requestedFamily == null ? 'gatt' : 'manual',
        'deviceType': deviceType,
        'services': _services,
        'rejectedFrames': _decoder?.rejected ?? 0,
        'trace': List.of(_trace)
      };
  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    final pending = _pending;
    if (pending != null && !pending.isCompleted) {
      pending.completeError(StateError('Conexiune MPPT închisă.'));
    }
    await _rx?.cancel();
    await _connection?.cancel();
    try {
      await device.disconnect();
    } finally {
      await _disconnections.close();
    }
  }
}
