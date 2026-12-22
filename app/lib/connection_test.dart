import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'branding.dart';
import 'bms_identification.dart';
import 'connection_options.dart';
import 'parameters.dart';
import 'protocol.dart';
import 'transport.dart';

class TestBatteryTarget {
  final String id, name;
  const TestBatteryTarget(this.id, this.name);
}

class ConnectionTestReport {
  final Map<String, dynamic> data;
  ConnectionTestReport._(this.data);
  factory ConnectionTestReport.create(
      TestBatteryTarget target, String version) {
    final now = DateTime.now().toUtc();
    return ConnectionTestReport._({
      'type': 'ronic.batteryConnectionTest',
      'schemaVersion': 1,
      'id': '${now.microsecondsSinceEpoch}',
      'application': '$appName $version',
      'started': now.toIso8601String(),
      'updated': now.toIso8601String(),
      'status': 'running',
      'device': {'id': target.id, 'name': target.name},
      'discovery': <String, dynamic>{},
      'attempts': <Map<String, dynamic>>[],
      'successfulConnection': null,
      'sample': null,
      'model': null,
      'parameters': {'status': 'notAttempted', 'raw': {}, 'decoded': []},
      'capabilities': <String, dynamic>{
        'telemetryRead': 'unverified',
        'parametersRead': 'unverified',
        'writeAccess': 'notTested',
      },
      'note': 'Test de citire cu protocoalele cunoscute de aplicație. '
          'O citire reușită nu confirmă dreptul de modificare. '
          'Nu se testează comenzi MOS, scrieri, parole sau registre necunoscute.',
    });
  }
  factory ConnectionTestReport.fromJson(Map<String, dynamic> data) {
    if (data['type'] != 'ronic.batteryConnectionTest' ||
        data['schemaVersion'] != 1 ||
        data['id'] is! String ||
        !RegExp(r'^\d{12,20}$').hasMatch(data['id']) ||
        data['device'] is! Map ||
        data['device']['id'] is! String ||
        data['device']['name'] is! String ||
        data['attempts'] is! List ||
        data['parameters'] is! Map ||
        data['parameters']['raw'] is! Map ||
        data['parameters']['decoded'] is! List ||
        (data['parameters']['decoded'] as List).any((p) => p is! Map) ||
        data['discovery'] is! Map ||
        data['capabilities'] is! Map ||
        data['status'] is! String ||
        data['started'] is! String ||
        DateTime.tryParse(data['started']) == null ||
        (data['attempts'] as List).any((a) => a is! Map)) {
      throw const FormatException('Raport de test invalid.');
    }
    // A process killed during a test must not look like a test still running.
    if (data['status'] == 'running') data['status'] = 'interrupted';
    return ConnectionTestReport._(data);
  }
  String get id => data['id'];
  TestBatteryTarget get target =>
      TestBatteryTarget(data['device']['id'], data['device']['name']);
  List get attempts => data['attempts'];
  BatteryConnectionOptions? get successfulOptions => sample == null
      ? null
      : BatteryConnectionOptions.fromJson(data['successfulConnection']);
  BatterySample? get sample {
    final raw = data['sample'];
    if (raw is! Map) return null;
    try {
      return BatterySample.fromJson(Map<String, dynamic>.from(raw));
    } catch (_) {
      return null;
    }
  }

  String get statusLabel => switch (data['status']) {
        'success' => 'Citire reușită',
        'running' => 'Test în curs',
        'cancelled' => 'Test oprit',
        'interrupted' => 'Test întrerupt',
        'unsupported' => 'Protocol nerecunoscut',
        _ => 'Fără citire validă',
      };
  List<Map<String, dynamic>> get decodedParameters =>
      (data['parameters']['decoded'] as List? ?? const [])
          .whereType<Map>()
          .map((v) => Map<String, dynamic>.from(v))
          .toList();
  BmsInspection get inspection => BmsInspection.fromReport(data);
  String encode() {
    final result = inspection;
    data['identification'] = result.identification;
    data['detectedOptions'] = result.options;
    return const JsonEncoder.withIndent('  ').convert(data);
  }
}

typedef ConnectionTestLinkFactory = BleTransport Function(
    String id, BatteryConnectionOptions? options, void Function(String) log);
typedef SaveConnectionTest = Future<void> Function(ConnectionTestReport report);

class ConnectionTestRunner extends ChangeNotifier {
  final ConnectionTestLinkFactory factory;
  final SaveConnectionTest save;
  final Duration budget;
  static const maxAttempts = 12;
  bool running = false, _cancelled = false, _disposed = false;
  String stage = '', storageError = '';
  ConnectionTestReport? report;
  BleTransport? _active;
  Future<void>? _operation;
  ConnectionTestRunner(
      {required this.save,
      ConnectionTestLinkFactory? factory,
      this.budget = const Duration(minutes: 2)})
      : factory = factory ??
            ((id, options, log) => BleTransport(BluetoothDevice.fromId(id), log,
                connectionOptions: options, readOnly: true));

  void _update([String? value]) {
    if (value != null) stage = value;
    if (!_disposed) notifyListeners();
  }

  void _checkCancelled() {
    if (_cancelled) throw const _ConnectionTestCancelled();
  }

  Future<void> _save() async {
    report!.data['updated'] = DateTime.now().toUtc().toIso8601String();
    try {
      await save(report!);
      storageError = '';
    } catch (e) {
      storageError =
          'Raportul nu s-a putut salva pe telefon: $e. Îl poți exporta după oprirea testului.';
    }
    _update();
  }

  Future<void> start(TestBatteryTarget target, String version,
      {bool includeParameters = true}) {
    if (running) throw StateError('Un test este deja în curs.');
    running = true;
    _cancelled = false;
    storageError = '';
    report = ConnectionTestReport.create(target, version);
    _update('Caut serviciile Bluetooth…');
    return _operation = _run(target, includeParameters: includeParameters);
  }

  Future<void> cancel() async {
    if (!running) return;
    _cancelled = true;
    _update('Opresc testul și păstrez raportul…');
    try {
      await _active?.close();
    } catch (_) {/* Recorded by the test. */}
    await _operation;
  }

  Future<void> _close() async {
    final transport = _active;
    _active = null;
    try {
      await transport?.close();
    } catch (_) {/* Already lost. */}
  }

  Future<void> _run(TestBatteryTarget target,
      {required bool includeParameters}) async {
    final clock = Stopwatch()..start();
    final discovery = report!.data['discovery'] as Map<String, dynamic>;
    final discoveryLogs = <String>[];
    try {
      await _save();
      _checkCancelled();
      List<BatteryConnectionOptions>? candidates;
      discovery['attempts'] = <Map<String, dynamic>>[];
      for (var number = 1; number <= 2; number++) {
        _checkCancelled();
        final details = <String, dynamic>{
          'number': number,
          'started': DateTime.now().toUtc().toIso8601String(),
        };
        discovery['attempts'].add(details);
        final link = factory(target.id, null, (v) {
          if (discoveryLogs.length < 80) discoveryLogs.add(v);
        });
        _active = link;
        _update('Caut serviciile Bluetooth… ($number/2)');
        try {
          await link.open(discoveryOnly: true);
          _checkCancelled();
          discovery['services'] = List.of(link.services);
          discovery['deviceInformation'] = await link.readDeviceInformation();
          _checkCancelled();
          discovery['status'] = 'received';
          details['status'] = 'received';
          candidates = link.readCandidates;
        } catch (e) {
          details['status'] = _cancelled ? 'cancelled' : 'failed';
          details['error'] = e.toString();
          _checkCancelled();
          if (number == 2 || clock.elapsed >= budget) rethrow;
        } finally {
          details['ended'] = DateTime.now().toUtc().toIso8601String();
          details['services'] = List.of(link.services);
          details['trace'] = List.of(link.trace);
          details['identityReads'] = List.of(link.identityReads);
          discovery['identityReads'] = List.of(link.identityReads);
          discovery['services'] = List.of(link.services);
          discovery['logs'] = discoveryLogs;
          await _close();
          await _save();
        }
        if (candidates != null) break;
      }
      _checkCancelled();
      discovery['candidates'] = candidates!.map((c) => c.toJson()).toList();
      if (candidates.isEmpty) {
        report!.data['status'] = 'unsupported';
        _update(
            'Profil Bluetooth necunoscut. Raportul păstrează serviciile găsite.');
        return;
      }
      for (var round = 1; round <= 2; round++) {
        for (final candidate in candidates) {
          _checkCancelled();
          if (report!.attempts.length >= maxAttempts ||
              clock.elapsed >= budget) {
            report!.data['stopReason'] = 'attemptOrTimeLimit';
            break;
          }
          final success = await _attempt(target, candidate, round,
              includeParameters: includeParameters);
          if (success) {
            report!.data['status'] = 'success';
            _update('Citire reușită. Raportul poate fi exportat.');
            return;
          }
        }
        if (report!.attempts.length >= maxAttempts || clock.elapsed >= budget) {
          break;
        }
      }
      report!.data['status'] = 'failed';
      _update(
          'Nu am obținut o citire validă. Exportă raportul pentru verificare.');
    } on _ConnectionTestCancelled {
      report!.data['status'] = 'cancelled';
      _update('Test oprit. Datele obținute au fost păstrate.');
    } catch (e) {
      report!.data['status'] = _cancelled ? 'cancelled' : 'failed';
      report!.data['error'] = e.toString();
      _update(_cancelled
          ? 'Test oprit. Raportul poate fi exportat.'
          : 'Conectarea nu a reușit. Raportul poate fi exportat.');
    } finally {
      await _close();
      report!.data['durationMs'] = clock.elapsedMilliseconds;
      await _save();
      running = false;
      _update();
    }
  }

  Future<bool> _attempt(
      TestBatteryTarget target, BatteryConnectionOptions options, int round,
      {required bool includeParameters}) async {
    final logs = <String>[];
    final attempt = <String, dynamic>{
      'number': report!.attempts.length + 1,
      'round': round,
      'started': DateTime.now().toUtc().toIso8601String(),
      'options': options.toJson(),
      'status': 'running',
      'reads': <String, dynamic>{},
      'logs': logs,
    };
    report!.attempts.add(attempt);
    await _save();
    _checkCancelled();
    _update(
        'Încercarea ${attempt['number']}: ${options.label}, ${options.modeLabel}');
    final link = factory(target.id, options, (v) {
      if (logs.length < 80) logs.add(v);
    });
    _active = link;
    Future<JbdFrame> read(int register, {List<int>? request}) async {
      _checkCancelled();
      final key = '0x${register.toRadixString(16).padLeft(2, '0')}';
      try {
        final frame =
            await link.exchange(request ?? JbdProtocol.request(register));
        _checkCancelled();
        attempt['reads'][key] = {
          'status': 'received',
          'responseStatus': frame.status,
          'dataHex':
              frame.data.map((v) => v.toRadixString(16).padLeft(2, '0')).join()
        };
        return frame;
      } catch (e) {
        attempt['reads'][key] = {'status': 'failed', 'error': e.toString()};
        rethrow;
      }
    }

    try {
      await link.open();
      _checkCancelled();
      BatterySample sample;
      if (options.isJbd) {
        final basic = await read(3);
        final cells = await read(4);
        sample = JbdProtocol.basic(basic.data)
            .withCells(JbdProtocol.cells(cells.data));
      } else {
        sample = await link.readTelemetry();
        if (sample.sourceProtocol != 'bmsMonitoring') {
          throw const FormatException(
              'Telemetrie incompatibilă cu profilul încercat.');
        }
      }
      _checkCancelled();
      // Only a fully decoded sample can establish a successful candidate.
      report!.data['sample'] = sample.toJson();
      report!.data['successfulConnection'] = BatteryConnectionOptions(
              options.protocol,
              preferResponse: !link.withoutResponse)
          .toJson();
      attempt['actualWriteMode'] =
          link.withoutResponse ? 'withoutResponse' : 'withResponse';
      report!.data['capabilities']['telemetryRead'] = 'observed';
      report!.data['capabilities']['readableFields'] = [
        'voltage',
        'current',
        'remainingCapacity',
        'nominalCapacity',
        'soc',
        'cycleCount',
        'cellVoltages',
        'chargeMosState',
        'dischargeMosState',
        'protections',
        if (sample.temperatures.isNotEmpty) 'batteryTemperatures',
        if (options.isJbd) 'firmware',
      ];
      attempt['status'] = 'telemetryReceived';
      await _save();
      if (options.isJbd) {
        try {
          final identity = await read(5);
          report!.data['model'] = ascii
              .decode(identity.data, allowInvalid: true)
              .replaceAll(RegExp(r'[\x00-\x1f\x7f]'), '')
              .trim();
        } catch (e) {
          _checkCancelled();
          attempt['modelError'] = e.toString();
        }
        if (includeParameters) {
          _update('Citesc configurația JBD V12…');
          try {
            final frame =
                await read(0xfa, request: JbdProtocol.parameterRead(0, 32));
            final raw = JbdProtocol.parameters(frame, 0, 32);
            if (raw[31] != sample.cellCount) {
              throw const FormatException(
                  'Configurația V12 diferă de numărul de celule.');
            }
            report!.data['parameters'] = {
              'status': 'received',
              'raw': raw.map((k, v) => MapEntry(k.toString(), v)),
              'decoded': [
                for (final p in parameters)
                  {
                    'id': p.id,
                    'label': p.label,
                    'unit': p.unit,
                    'raw': raw[p.id],
                    'value':
                        p.decode(raw[p.id]!, largeUnits: sample.fet & 128 != 0),
                    'writeAccess': 'notTested',
                  }
              ],
            };
            report!.data['capabilities']['parametersRead'] = 'observed';
          } catch (e) {
            _checkCancelled();
            report!.data['parameters'] = {
              'status': 'failed',
              'error': e.toString(),
              'raw': {},
              'decoded': []
            };
          }
        } else {
          report!.data['parameters']['status'] = 'notRequested';
        }
      } else {
        report!.data['parameters']['status'] = 'unsupported';
      }
      _checkCancelled();
      attempt['status'] = 'success';
      return true;
    } catch (e) {
      attempt['status'] = _cancelled ? 'cancelled' : 'failed';
      attempt['error'] = e.toString();
      _checkCancelled();
      return false;
    } finally {
      attempt['ended'] = DateTime.now().toUtc().toIso8601String();
      attempt['services'] = List.of(link.services);
      attempt['trace'] = List.of(link.trace);
      if (link.monitoringOnly) {
        attempt['protocolDetails'] = link.telemetryDiagnostic;
      }
      await _close();
      await _save();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(cancel());
    super.dispose();
  }
}

class _ConnectionTestCancelled implements Exception {
  const _ConnectionTestCancelled();
}
