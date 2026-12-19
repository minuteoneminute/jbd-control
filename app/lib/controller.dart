import 'branding.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'parameters.dart';
import 'protocol.dart';
import 'storage.dart';
import 'transport.dart';
import 'service_access.dart';
import 'config_snapshot.dart';

class SavedBattery {
  final String id;
  String name;
  Chemistry chemistry;
  SavedBattery(this.id, this.name, {this.chemistry = Chemistry.unknown});
  Map<String, Object> toJson() =>
      {'id': id, 'name': name, 'chemistry': chemistry.index};
}

class BmsController extends ChangeNotifier {
  final HistoryStore store;
  BmsController(
      {HistoryStore? store,
      ServiceAccess? service,
      BmsTransport Function()? demoTransportFactory})
      : store = store ?? HistoryStore(),
        service = service ?? ServiceAccess(),
        _demoTransportFactory = demoTransportFactory ?? DemoTransport.new;
  final ServiceAccess service;
  final BmsTransport Function() _demoTransportFactory;
  static const _platform = MethodChannel('ro.localbms/monitor');
  SharedPreferences? _prefs;
  BmsTransport? _transport;
  StreamSubscription<BluetoothConnectionState>? _connection;
  Timer? _timer, _reconnect;
  final List<SavedBattery> batteries = [];
  SavedBattery? selected;
  BatterySample? sample;
  List<BatterySample> history = [];
  List<Map<String, Object?>> events = [];
  final List<String> diagnostics = [];
  Map<int, int> parameterValues = {};
  final Map<String, Map<String, Object?>> observedReads = {};
  List<Map<String, Object>> bluetoothServices = [];
  String bluetoothWriteMode = 'necunoscut';
  String reportCollection = 'Nu s-a solicitat o citire pentru raport.';
  bool mosWriteConfirmed = false, parameterWriteConfirmed = false;
  String state = 'Alege bateria', error = '', model = '';
  String storageError = '';
  String applicationVersion = '1.0.1';
  bool connected = false,
      connecting = false,
      busy = false,
      demo = false,
      scanning = false,
      autoReconnect = true,
      background = false,
      ready = false;
  int interval = 3,
      historyRevision = 0,
      _generation = 0,
      _retry = 0,
      _failures = 0;
  DateTime? _lastStored;
  String? _wantedId;
  bool _disposed = false, _opening = false;
  bool get fresh =>
      connected &&
      sample != null &&
      DateTime.now().difference(sample!.time).inSeconds < max(12, interval * 3);
  bool get canControl =>
      fresh && !busy && !connecting && sample!.fet & 0x40 == 0;
  Chemistry get chemistry => selected?.chemistry ?? Chemistry.unknown;
  void _update() {
    if (!_disposed) notifyListeners();
  }

  Future<void> initialize() async {
    service.addListener(_update);
    try {
      _prefs = await SharedPreferences.getInstance();
      final saved = jsonDecode(_prefs!.getString('batteries') ?? '[]') as List;
      for (final item in saved) {
        batteries.add(SavedBattery(item['id'], item['name'],
            chemistry: Chemistry
                .values[(item['chemistry'] as int? ?? 0).clamp(0, 2)]));
      }
      autoReconnect = _prefs!.getBool('reconnect') ?? true;
      interval = (_prefs!.getInt('interval') ?? 3).clamp(2, 30);
      final last = _prefs!.getString('last');
      selected = batteries.where((b) => b.id == last).firstOrNull;
      await store.open();
      if (selected != null) await loadHistory();
    } catch (e) {
      error = 'Inițializare: $e';
      log(error);
    }
    ready = true;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (connected &&
          !busy &&
          !connecting &&
          (sample == null ||
              DateTime.now().difference(sample!.time).inSeconds >= interval)) {
        unawaited(poll());
      }
      _update();
    });
    _update();
  }

  void log(String message) {
    diagnostics.add('${DateTime.now().toIso8601String()} $message');
    if (diagnostics.length > 200) diagnostics.removeAt(0);
  }

  Future<void> _persist() async {
    await _prefs?.setString(
        'batteries',
        jsonEncode(batteries
            .where((b) => b.id != 'demo')
            .map((b) => b.toJson())
            .toList()));
    if (selected != null && !demo) {
      await _prefs?.setString('last', selected!.id);
    }
  }

  Future<void> loadHistory() async {
    final id = selected?.id;
    if (id == null) return;
    final data = await store.samples(id);
    final logs = await store.events(id);
    if (selected?.id != id) return;
    history = data;
    events = logs;
    if (!connected) sample = data.lastOrNull;
    _update();
  }

  Future<void> _event(String message) async {
    log(message);
    final id = selected?.id;
    if (id == null) return;
    try {
      await store.event(id, message);
      final data = await store.events(id);
      if (selected?.id == id) events = data;
    } catch (e) {
      log('Jurnal indisponibil: $e');
    }
  }

  Future<void> connect(String id, String name,
      {bool simulated = false, bool retry = false}) async {
    if (_opening || connecting || busy) return;
    _opening = true;
    await disconnect(manual: !retry);
    final generation = ++_generation;
    _wantedId = id;
    demo = simulated;
    selected = batteries.where((b) => b.id == id).firstOrNull ??
        SavedBattery(id, name,
            chemistry: simulated ? Chemistry.lifepo4 : Chemistry.unknown);
    sample = null;
    history = [];
    events = [];
    model = '';
    parameterValues = {};
    _resetReport();
    _lastStored = null;
    connecting = true;
    error = '';
    state = 'Se conectează…';
    _update();
    BmsTransport? transport;
    try {
      if (simulated) {
        transport = _demoTransportFactory();
      } else {
        if (!await FlutterBluePlus.isSupported) {
          throw StateError(
              'Bluetooth LE nu este disponibil pe acest dispozitiv.');
        }
        await FlutterBluePlus.stopScan();
        final device = BluetoothDevice.fromId(id);
        final ble = BleTransport(device, log);
        transport = ble;
        await ble.open();
      }
      if (generation != _generation) {
        await transport.close();
        return;
      }
      _transport = transport;
      _recordBluetooth(transport);
      // Verify an actual JBD reply before claiming a successful connection.
      JbdFrame basic;
      try {
        basic = await _read(transport, JbdProtocol.request(3));
      } on TimeoutException {
        if (transport is! BleTransport ||
            !transport.hasAlternativeWriteMode ||
            generation != _generation) rethrow;
        log('Prima citire nu a primit răspuns. Reconectare pentru modul de scriere GATT alternativ.');
        state = 'Încerc modul Bluetooth alternativ…';
        _update();
        final fallback =
            BleTransport(transport.device, log, preferResponse: true);
        transport = fallback;
        _transport = fallback;
        await fallback.open();
        _recordBluetooth(fallback);
        if (generation != _generation) {
          await fallback.close();
          return;
        }
        basic = await _read(fallback, JbdProtocol.request(3));
      }
      var first = JbdProtocol.basic(basic.data);
      final cells = await _read(transport, JbdProtocol.request(4));
      first = first.withCells(JbdProtocol.cells(cells.data));
      try {
        final identity = await _read(transport, JbdProtocol.request(5));
        model = ascii
            .decode(identity.data, allowInvalid: true)
            .replaceAll('\u0000', '')
            .trim();
      } catch (e) {
        log('Modelul nu a putut fi citit: $e');
      }
      if (generation != _generation) {
        await transport.close();
        return;
      }
      connected = true;
      connecting = false;
      _retry = 0;
      _failures = 0;
      state = simulated ? 'Demonstrație' : 'Conectat';
      if (!simulated && !batteries.any((b) => b.id == id)) {
        batteries.add(selected!);
      }
      await _accept(first);
      await _persist();
      await _event(
          'Conectat: ${selected!.name}; model: ${model.isEmpty ? 'necomunicat' : model}');
      if (transport is BleTransport) {
        _connection = transport.device.connectionState.listen((value) {
          if (value == BluetoothConnectionState.disconnected &&
              connected &&
              generation == _generation) {
            unawaited(_lost('Legătura Bluetooth s-a întrerupt.'));
          }
        });
      }
      if (background && !simulated && !await _background(true)) {
        background = false;
      }
    } catch (e) {
      try {
        await transport?.close();
      } catch (_) {/* Already disconnected. */}
      if (generation != _generation) return;
      _transport = null;
      connected = false;
      connecting = false;
      error = e is TimeoutException
          ? 'Conexiunea Bluetooth s-a realizat, dar nu am primit un răspuns JBD valid. Închide conexiunea din Xiaoxiang și exportă diagnosticul pentru verificare.'
          : e.toString();
      state = 'Conectare nereușită';
      await _event(error);
      if (retry) _scheduleReconnect();
    } finally {
      _opening = false;
    }
    _update();
  }

  Future<void> selectSaved(SavedBattery battery) async {
    await disconnect();
    selected = battery;
    demo = false;
    sample = null;
    history = [];
    events = [];
    model = '';
    parameterValues = {};
    _resetReport();
    await loadHistory();
    await _persist();
    _update();
  }

  Future<void> disconnect({bool manual = true}) async {
    _generation++;
    _reconnect?.cancel();
    _reconnect = null;
    if (manual) _wantedId = null;
    await _connection?.cancel();
    _connection = null;
    final transport = _transport;
    _transport = null;
    connected = false;
    connecting = false;
    try {
      await transport?.close();
    } catch (e) {
      log('Închidere Bluetooth: $e');
    }
    await _background(false);
    state = 'Deconectat';
    _update();
  }

  Future<void> _lost(String reason) async {
    await disconnect(manual: false);
    error = reason;
    await _event(reason);
    _scheduleReconnect();
    _update();
  }

  void _scheduleReconnect() {
    if (!autoReconnect || demo || _wantedId == null || _disposed) return;
    final id = _wantedId!, name = selected!.name;
    final seconds = min(30, 2 << min(_retry++, 4));
    state = 'Reconectare în $seconds s';
    _reconnect?.cancel();
    _reconnect = Timer(Duration(seconds: seconds),
        () => unawaited(connect(id, name, retry: true)));
  }

  Future<void> _accept(BatterySample value) async {
    final previous = sample;
    sample = value;
    if (previous != null && previous.protections != value.protections) {
      await _event(value.alarms.isEmpty
          ? 'Protecțiile s-au dezactivat.'
          : 'Protecții: ${value.alarms.join('; ')}');
    }
    if (_lastStored == null ||
        value.time.difference(_lastStored!).inSeconds >= 10) {
      _lastStored = value.time;
      history.add(value);
      if (history.length > 3000) history.removeAt(0);
      try {
        await store.add(selected!.id, value);
        storageError = '';
      } catch (e) {
        storageError =
            'Măsurătorile se citesc, dar istoricul nu s-a putut salva: $e';
        log(storageError);
      }
    }
  }

  Future<void> poll() async {
    if (!connected || busy || connecting || _transport == null) return;
    final generation = _generation;
    busy = true;
    try {
      final basic = await _read(_transport!, JbdProtocol.request(3));
      final cells = await _read(_transport!, JbdProtocol.request(4));
      final next = JbdProtocol.basic(basic.data)
          .withCells(JbdProtocol.cells(cells.data));
      if (generation == _generation) {
        await _accept(next);
        error = '';
        _failures = 0;
      }
    } catch (e) {
      if (generation == _generation) {
        error = 'Citire nereușită: $e';
        log(error);
        _failures++;
      }
    } finally {
      busy = false;
      _update();
    }
    if (_failures >= 3 && generation == _generation) {
      await _lost('BMS nu mai răspunde. Valorile afișate sunt ultima citire.');
    }
  }

  Future<T> action<T>(
      Future<T> Function(BmsTransport transport) operation) async {
    if (!canControl || _transport == null) {
      throw StateError('Așteaptă o conexiune activă și o citire recentă.');
    }
    busy = true;
    _update();
    try {
      return await operation(_transport!);
    } catch (e) {
      error = e.toString();
      await _event('Operație nereușită: $e');
      rethrow;
    } finally {
      busy = false;
      _update();
    }
  }

  Future<void> setMos(bool charge, bool discharge) => action((transport) async {
        final before = sample!;
        await _event(
            'Solicitare MOS: încărcare ${before.chargingEnabled} → $charge; descărcare ${before.dischargingEnabled} → $discharge');
        final ack = await transport
            .exchange(JbdProtocol.mos(charge: charge, discharge: discharge));
        if (ack.data.isNotEmpty) {
          throw const FormatException('Confirmare MOS incompatibilă.');
        }
        final freshBasic = await _read(transport, JbdProtocol.request(3));
        var actual = JbdProtocol.basic(freshBasic.data);
        final cells = await _read(transport, JbdProtocol.request(4));
        actual = actual.withCells(JbdProtocol.cells(cells.data));
        await _accept(actual);
        if (actual.chargingEnabled != charge ||
            actual.dischargingEnabled != discharge) {
          throw StateError(
              'Starea recitită diferă de cerere. BMS poate menține o protecție activă; vezi starea reală și alarmele.');
        }
        mosWriteConfirmed = true;
        await _event('Starea MOS a fost recitită și confirmată.');
      });
  Future<void> readParameters() => action((transport) async {
        final reply = await _read(transport, JbdProtocol.parameterRead(0, 32));
        final values = JbdProtocol.parameters(reply, 0, 32);
        if (values[31] != sample!.cellCount) {
          throw const FormatException(
              'Profilul V12 nu corespunde numărului de celule. Nu se permite scrierea.');
        }
        parameterValues = values;
        await _captureInitialConfig();
        await _event('Citiți 32 de parametri prin protocolul V12.');
      });
  Future<void> _captureInitialConfig() async {
    try {
      await store.saveConfig(selected!.id, model, sample!.cellCount,
          chemistry.index, parameterValues);
    } catch (e) {
      log('Copia inițială nu a putut fi salvată: $e');
    }
  }

  void _checkSnapshot(ConfigSnapshot snapshot) {
    if (snapshot.device != selected?.id ||
        model.isEmpty ||
        snapshot.model != model ||
        snapshot.cellCount != sample?.cellCount ||
        (snapshot.chemistry != 0 && snapshot.chemistry != chemistry.index) ||
        snapshot.values.length != 32 ||
        snapshot.values[31] != sample?.cellCount ||
        ((snapshot.values[29] ?? 0) & 0x1000 != 0) !=
            ((sample?.fet ?? 0) & 128 != 0)) {
      throw StateError(
          'Copia nu corespunde bateriei, modelului, chimiei sau unităților curente.');
    }
  }

  Map<int, int> restorationValues(ConfigSnapshot snapshot) {
    service.requireUnlocked();
    _checkSnapshot(snapshot);
    if (parameterValues.length != 32) {
      throw StateError('Recitește configurația curentă înainte de restaurare.');
    }
    return {
      ...parameterValues,
      for (final p in parameters) p.id: snapshot.values[p.id]!
    };
  }

  Future<void> saveParameters(Map<int, int> next,
          {ConfigSnapshot? restoreFrom}) =>
      action((transport) async {
        service.requireUnlocked();
        final generation = _generation;
        if (restoreFrom != null) {
          _checkSnapshot(restoreFrom);
          if (parameters.any((p) => next[p.id] != restoreFrom.values[p.id])) {
            throw StateError(
                'Valorile de restaurat au fost modificate. Încarcă din nou copia.');
          }
        }
        if (parameterValues.length != 32) {
          throw StateError('Recitește configurația BMS înainte de modificare.');
        }
        validateParameters(next, chemistry, sample!,
            preservedValues: restoreFrom?.values ?? parameterValues);
        final beforeReply =
            await _read(transport, JbdProtocol.parameterRead(0, 32));
        final before = JbdProtocol.parameters(beforeReply, 0, 32);
        if (before[31] != sample!.cellCount) {
          throw StateError('Profil V12 incompatibil.');
        }
        if (parameterValues.entries.any((e) => before[e.key] != e.value)) {
          parameterValues = before;
          throw StateError(
              'Setările BMS s-au schimbat. Recitește și revizuiește modificările.');
        }
        final changed =
            parameters.where((p) => next[p.id] != before[p.id]).toList();
        if (changed.isEmpty) return;
        await store.saveConfig(
            selected!.id, model, sample!.cellCount, chemistry.index, before,
            beforeWrite: true);
        service.requireUnlocked();
        if (generation != _generation) {
          throw StateError('Conexiunea s-a schimbat înainte de scriere.');
        }
        final audit = changed
            .map((p) => '${p.label}: ${before[p.id]} → ${next[p.id]} (raw)')
            .join('; ');
        await _event('Început modificări V12: $audit');
        var attemptedFactory = false;
        try {
          attemptedFactory = true;
          await transport.exchange(
              JbdProtocol.request(0, write: true, data: [0x56, 0x78]));
          for (final p in changed) {
            final ack = await transport.exchange(JbdProtocol.request(0xfa,
                write: true,
                data: [
                  ...JbdProtocol.bytes(p.id),
                  1,
                  ...JbdProtocol.bytes(next[p.id]!)
                ]));
            if (ack.data.length != 3 ||
                JbdProtocol.word(ack.data, 0) != p.id ||
                ack.data[2] != 1) {
              throw const FormatException(
                  'Confirmarea scrierii nu corespunde parametrului.');
            }
          }
        } catch (e) {
          parameterValues = {};
          await _event(
              'Scriere incompletă. Recitește configurația înainte de alte modificări.');
          rethrow;
        } finally {
          if (attemptedFactory) {
            try {
              final exit = await transport.exchange(
                  JbdProtocol.request(1, write: true, data: [0x28, 0x28]));
              if (exit.data.isNotEmpty) {
                throw const FormatException(
                    'Confirmare de ieșire din configurare incompatibilă.');
              }
            } catch (e) {
              parameterValues = {};
              await _event(
                  'Ieșirea din configurare nu a putut fi confirmată: $e');
              rethrow;
            }
          }
        }
        final afterReply =
            await _read(transport, JbdProtocol.parameterRead(0, 32));
        parameterValues = JbdProtocol.parameters(afterReply, 0, 32);
        if (changed.any((p) => parameterValues[p.id] != next[p.id])) {
          throw StateError(
              'Unele valori recitite diferă. Verifică setările reale înainte de utilizare.');
        }
        parameterWriteConfirmed = true;
        await _event('Modificări salvate și confirmate prin recitire: $audit');
      });
  Future<void> rename(String name) async {
    if (selected == null || name.trim().isEmpty) return;
    selected!.name = name.trim();
    await _persist();
    _update();
  }

  Future<void> setChemistry(Chemistry value) async {
    selected?.chemistry = value;
    await _persist();
    _update();
  }

  Future<void> preferences(
      {int? pollInterval, bool? reconnect, bool? keepBackground}) async {
    if (pollInterval != null) {
      interval = pollInterval;
      await _prefs?.setInt('interval', interval);
    }
    if (reconnect != null) {
      autoReconnect = reconnect;
      await _prefs?.setBool('reconnect', reconnect);
      if (!reconnect) _reconnect?.cancel();
    }
    if (keepBackground != null) {
      final success = await _background(keepBackground && connected && !demo);
      background = keepBackground && success;
    }
    _update();
  }

  Future<bool> _background(bool enable) async {
    if (!Platform.isAndroid) return true;
    try {
      await _platform.invokeMethod(
          enable ? 'start' : 'stop', {'name': selected?.name ?? 'Baterie'});
      return true;
    } catch (e) {
      if (enable) {
        background = false;
        error = 'Monitorizarea în fundal nu a pornit: $e';
        log(error);
      }
      return false;
    }
  }

  Future<void> clearHistory() async {
    if (selected == null) return;
    await store.clear(selected!.id);
    historyRevision++;
    history = [];
    events = [];
    _lastStored = null;
    _update();
  }

  Future<void> forget(SavedBattery battery) async {
    if (selected?.id == battery.id) {
      await disconnect();
      selected = null;
      sample = null;
      history = [];
      events = [];
    }
    batteries.removeWhere((b) => b.id == battery.id);
    await _persist();
    _update();
  }

  void _resetReport() {
    diagnostics.clear();
    observedReads.clear();
    bluetoothServices = [];
    bluetoothWriteMode = 'necunoscut';
    reportCollection = 'Nu s-a solicitat o citire pentru raport.';
    mosWriteConfirmed = false;
    parameterWriteConfirmed = false;
  }

  void _recordBluetooth(BmsTransport transport) {
    if (transport is BleTransport) {
      bluetoothServices = List.of(transport.services);
      bluetoothWriteMode = transport.withoutResponse
          ? 'writeWithoutResponse'
          : 'writeWithResponse';
    }
  }

  Future<JbdFrame> _read(BmsTransport transport, List<int> request) async {
    final generation = _generation;
    final key = '0x${request[2].toRadixString(16).padLeft(2, '0')}';
    try {
      final reply = await transport.exchange(request);
      if (generation != _generation) return reply;
      observedReads[key] = {
        'result': 'received',
        'time': DateTime.now().toIso8601String(),
        'status': reply.status,
        'length': reply.data.length,
        'dataHex':
            reply.data.map((v) => v.toRadixString(16).padLeft(2, '0')).join(),
      };
      return reply;
    } catch (e) {
      if (generation != _generation) rethrow;
      observedReads[key] = {
        'result': 'failed',
        'time': DateTime.now().toIso8601String(),
        'error': e.toString(),
      };
      rethrow;
    }
  }

  // Only documented reads already used by the app. No register sweep or writes.
  Future<void> collectBmsReport({bool includeParameters = false}) async {
    if (!connected || connecting || busy || _transport == null) {
      reportCollection =
          'Raport din ultimele date disponibile; fără citire nouă.';
      return;
    }
    final generation = _generation;
    final transport = _transport!;
    busy = true;
    reportCollection = 'Citire pentru raport în curs…';
    _update();
    try {
      final basic = await _read(transport, JbdProtocol.request(3));
      final cells = await _read(transport, JbdProtocol.request(4));
      if (generation != _generation) return;
      await _accept(JbdProtocol.basic(basic.data)
          .withCells(JbdProtocol.cells(cells.data)));
      if (generation != _generation) return;
      final identity = await _read(transport, JbdProtocol.request(5));
      if (generation != _generation) return;
      model = ascii
          .decode(identity.data, allowInvalid: true)
          .replaceAll('\u0000', '')
          .trim();
      if (includeParameters) {
        parameterValues = {};
        final reply = await _read(transport, JbdProtocol.parameterRead(0, 32));
        if (generation != _generation) return;
        final values = JbdProtocol.parameters(reply, 0, 32);
        if (values[31] != sample!.cellCount) {
          throw const FormatException(
              'Profil V12 diferit de numărul de celule.');
        }
        parameterValues = values;
        await _captureInitialConfig();
      }
      reportCollection =
          'Citire finalizată; nu s-au trimis comenzi de scriere.';
    } catch (e) {
      if (generation == _generation) {
        reportCollection = 'Raport parțial: $e';
        log(reportCollection);
        if (e is TimeoutException) {
          await _lost(
              'Citirea raportului a expirat. Raportul parțial poate fi trimis.');
        }
      }
    } finally {
      busy = false;
      _update();
    }
  }

  Future<String> report() async => const JsonEncoder.withIndent('  ').convert({
        'schemaVersion': 2,
        'application': '$appName $applicationVersion',
        'reportCollection': reportCollection,
        'platform': Platform.operatingSystem,
        'platformVersion': Platform.operatingSystemVersion,
        'connectionState': state,
        'connectionError': error,
        'storageError': storageError,
        'generated': DateTime.now().toIso8601String(),
        'device': selected?.toJson(),
        'model': model,
        'connected': connected,
        'sampleFresh': fresh,
        'demo': demo,
        'identity': {
          'modelReportedByBms': model.isEmpty ? null : model,
          'firmwareReported': sample?.firmware,
          'hardwareRevision': null,
          'hardwareRevisionNote':
              'Nefurnizată de citirile JBD standard folosite.',
          'productionDate': sample?.production,
          'cellCount': sample?.cellCount,
          'temperatureSensorCount': sample?.temperatures.length,
          'chemistrySelectedByUser': chemistry.name,
          'note':
              'Numele Bluetooth nu identifică sigur placa BMS. Datele demo sunt simulate.',
        },
        'bluetooth': {
          'services': bluetoothServices,
          'writeMode': bluetoothWriteMode
        },
        'observedReads': observedReads,
        'capabilities': {
          'basicRead': observedReads['0x03']?['result'] == 'received'
              ? 'observed'
              : 'unverified',
          'cellRead': observedReads['0x04']?['result'] == 'received'
              ? 'observed'
              : 'unverified',
          'modelRead': model.isNotEmpty ? 'observed' : 'unverified',
          'parametersV12Read':
              parameterValues.length == 32 ? 'validated' : 'unverified',
          'mosWrite': mosWriteConfirmed ? 'confirmedByReadback' : 'notTested',
          'parametersV12Write':
              parameterWriteConfirmed ? 'confirmedByReadback' : 'notTested',
          'note':
              'O citire reușită nu dovedește permisiunea de scriere. Raportul nu testează scrieri.',
        },
        'sample': sample?.toJson(),
        'parametersV12':
            parameterValues.map((k, v) => MapEntry(k.toString(), v)),
        'parametersDecoded': [
          for (final p in parameters)
            if (parameterValues.containsKey(p.id))
              {
                'id': p.id,
                'name': p.label,
                'unit': p.unit,
                'raw': parameterValues[p.id],
                'value': p.decode(parameterValues[p.id]!,
                    largeUnits: (sample?.fet ?? 0) & 128 != 0),
              }
        ],
        'events': events,
        'diagnostics': diagnostics,
      });
  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _reconnect?.cancel();
    service.removeListener(_update);
    service.dispose();
    unawaited(_connection?.cancel());
    unawaited(_transport?.close());
    unawaited(_background(false));
    unawaited(store.close());
    super.dispose();
  }
}
