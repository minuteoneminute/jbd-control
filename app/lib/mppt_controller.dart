import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'mppt_models.dart';
import 'mppt_identification.dart';
import 'solar_configuration.dart';
import 'mppt_store.dart';
import 'mppt_transport.dart';
import 'reading_schedule.dart';
import 'mppt_settings.dart';

typedef MpptFactory = Future<MpptTransport> Function(SavedMppt device);

class MpptSession extends ChangeNotifier {
  SavedMppt device;
  final MpptFactory factory;
  final MpptStore store;
  final int Function() interval;
  final Future<void> Function()? onIdentified;
  MpptSample? sample;
  MpptSettings? settings;
  String settingsError = '';
  bool readingSettings = false;
  MpptTransport? _transport;
  StreamSubscription<void>? _disconnects;
  bool enabled = false, busy = false, connected = false, _disposed = false;
  String error = '', storageError = '', identityStorageError = '';
  Map<String, Object?> diagnostic = {};
  DateTime? _lastAttempt, _retryAt, _lastSaved;
  int _failures = 0;
  Future<void>? _operation;
  Future<void> _closing = Future.value();
  final DateTime Function() _now;
  MpptSession(this.device, this.factory, this.store, this.interval,
      {DateTime Function()? clock, this.onIdentified})
      : _now = clock ?? DateTime.now;

  Future<void> _confirmIdentity(MpptTransport transport) async {
    if (device.autoDetect) {
      if (transport is! IdentifiedMpptTransport) {
        throw StateError(
            'Transportul nu a confirmat familia MPPT. Alege manual profilul.');
      }
      if (device.model != null && device.model!.family != transport.family) {
        throw const FormatException(
            'Dispozitivul nu corespunde modelului ales. Verifică selecția.');
      }
      device = device.copy(family: transport.family, autoDetect: false);
      identityStorageError = 'Profilul identificat nu a fost încă salvat.';
    }
    if (identityStorageError.isNotEmpty) {
      try {
        await onIdentified?.call();
        identityStorageError = '';
      } catch (e) {
        identityStorageError =
            'Profil identificat, dar nesalvat pentru repornire: $e';
      }
    }
  }

  Future<void> _detachConnectionEvents() async {
    final subscription = _disconnects;
    _disconnects = null;
    await subscription?.cancel();
  }

  void _connectionLost(MpptTransport source) {
    if (_disposed || !identical(source, _transport)) return;
    connected = false;
    diagnostic = source.diagnostic;
    _transport = null;
    _retryAt = _now().add(const Duration(seconds: 10));
    if (enabled) error = 'MPPT deconectat. Reconectare automată în curs.';
    unawaited(_detachConnectionEvents());
    _closing = source.close().catchError((Object _) {});
    notifyListeners();
  }

  ControllerKind get kind =>
      device.specifications?.kind ??
      reportedControllerKind(diagnostic) ??
      ControllerKind.solar;

  bool get fresh =>
      connected &&
      sample != null &&
      !_now().difference(sample!.time).isNegative &&
      _now().difference(sample!.time) <= ReadingSchedule.freshness(interval());
  bool get canSwitchLoad =>
      !device.autoDetect &&
      !device.loadOutputAbsent &&
      fresh &&
      !busy &&
      sample?.loadEnabled != null &&
      _transport is MpptControlTransport &&
      (_transport as MpptControlTransport).canSwitchLoad;
  bool get canReadSettings =>
      !device.autoDetect &&
      fresh &&
      !busy &&
      _transport is MpptSettingsTransport &&
      (_transport as MpptSettingsTransport).canReadSettings;

  Future<void> readSettings() {
    if (!canReadSettings || !enabled || _disposed || _operation != null) {
      throw StateError(
          'Citirea parametrilor cere o conexiune MPPT și o citire recentă.');
    }
    return _operation = _readSettings().whenComplete(() => _operation = null);
  }

  Future<void> _readSettings() async {
    busy = true;
    readingSettings = true;
    settingsError = '';
    final transport = _transport! as MpptSettingsTransport;
    notifyListeners();
    try {
      final result = await transport.readSettings();
      if (!enabled || _disposed || !identical(_transport, transport)) return;
      if (result.family != device.family || result.time.isAfter(_now())) {
        throw const FormatException(
            'Răspunsul parametrilor nu corespunde sesiunii MPPT.');
      }
      settings = result;
      diagnostic = transport.diagnostic;
    } catch (e) {
      settingsError = 'Parametrii nu au putut fi citiți: $e';
      if (identical(_transport, transport)) {
        diagnostic = transport.diagnostic;
        if (e is! MpptRequestRejected) {
          connected = false;
          if (enabled) {
            error =
                'Conexiune MPPT întreruptă la citirea parametrilor. Reconectare automată în curs.';
          }
          _transport = null;
          await _detachConnectionEvents();
          try {
            await transport.close();
          } catch (_) {}
          _retryAt = _now().add(const Duration(seconds: 10));
        }
      }
      rethrow;
    } finally {
      readingSettings = false;
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> switchLoad(bool enabled) {
    if (!canSwitchLoad || !this.enabled || _disposed || _operation != null) {
      throw StateError('Comanda cere o conexiune MPPT și o citire recentă.');
    }
    return _operation =
        _switchLoad(enabled).whenComplete(() => _operation = null);
  }

  Future<void> _switchLoad(bool enabled) async {
    busy = true;
    notifyListeners();
    try {
      final transport = _transport! as MpptControlTransport;
      await transport.switchLoad(enabled);
      final actual = await transport.read();
      actual.validate();
      if (_disposed || !this.enabled) {
        throw StateError('Operația a fost întreruptă.');
      }
      sample = actual;
      diagnostic = transport.diagnostic;
      if (actual.loadEnabled != enabled) {
        throw StateError(
            'Comanda a fost trimisă, dar recitirea nu confirmă starea cerută.');
      }
      error = '';
    } catch (e) {
      error = '$e';
      connected = false;
      final transport = _transport;
      _transport = null;
      await _detachConnectionEvents();
      diagnostic = transport?.diagnostic ?? diagnostic;
      try {
        await transport?.close();
      } catch (_) {}
      _retryAt = _now().add(const Duration(seconds: 10));
      rethrow;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> start() async {
    if (_disposed) return;
    if (device.manual) {
      throw StateError('Acest controler este salvat fără conexiune live.');
    }
    enabled = true;
    _retryAt = null;
    _lastAttempt = null;
    await tick(force: true);
  }

  Future<void> tick({bool force = false}) =>
      _operation ??= _tick(force: force).whenComplete(() => _operation = null);
  Future<void> _tick({bool force = false}) async {
    if (device.manual) return;
    final now = _now();
    if (!enabled ||
        _disposed ||
        (!force &&
            (_retryAt != null
                ? now.isBefore(_retryAt!)
                : (_lastAttempt != null &&
                    now.difference(_lastAttempt!).inSeconds < interval())))) {
      return;
    }
    busy = true;
    _lastAttempt = now;
    notifyListeners();
    try {
      await _closing;
      if (!enabled || _disposed) return;
      if (_transport == null) {
        final transport = await factory(device);
        if (!enabled || _disposed) {
          await transport.close();
          return;
        }
        _transport = transport;
        if (transport is MpptConnectionEvents) {
          _disconnects =
              transport.disconnected.listen((_) => _connectionLost(transport));
          if (!transport.isConnected) {
            throw StateError('MPPT deconectat înainte de prima citire.');
          }
        }
      }
      final transport = _transport!;
      final reading = await transport.read();
      reading.validate();
      if (!enabled || _disposed || !identical(_transport, transport)) return;
      await _confirmIdentity(transport);
      if (!enabled || _disposed || !identical(_transport, transport)) return;
      diagnostic = transport.diagnostic;
      sample = reading;
      connected = true;
      error = '';
      _retryAt = null;
      _failures = 0;
      if (_lastSaved == null ||
          reading.time.difference(_lastSaved!).inSeconds >= 10) {
        try {
          await store.save(device.id, reading);
          _lastSaved = reading.time;
          storageError = '';
        } catch (e) {
          storageError = 'Istoricul MPPT nu s-a salvat: $e';
        }
      }
    } catch (e) {
      connected = false;
      error = '$e';
      diagnostic = e is MpptConnectionFailure
          ? e.diagnostic
          : _transport?.diagnostic ?? diagnostic;
      final failed = _transport;
      _transport = null;
      await _detachConnectionEvents();
      try {
        await failed?.close();
      } catch (_) {}
      _failures++;
      _retryAt =
          _now().add(Duration(seconds: min(120, 5 * (1 << min(_failures, 4)))));
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> stop() async {
    enabled = false;
    connected = false;
    // Await a running request before closing its transport.
    try {
      await _operation;
    } catch (_) {/* Failure is already recorded by the operation. */}
    await _closing;
    final transport = _transport;
    _transport = null;
    await _detachConnectionEvents();
    try {
      await transport?.close();
    } finally {
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(stop());
    super.dispose();
  }
}

class MpptController extends ChangeNotifier {
  final bool isolated;
  final bool automaticPolling;
  final MpptStore store;
  final MpptFactory factory;
  final List<MpptSession> sessions = [];
  SharedPreferences? _prefs;
  Timer? _timer;
  bool ready = false, _disposed = false;
  String error = '';
  int interval = 10;
  MpptController(
      {MpptStore? store,
      MpptFactory? factory,
      this.isolated = false,
      this.automaticPolling = true})
      : store = store ?? MpptStore(),
        factory = factory ?? (isolated ? _noDemoRadio : _bleFactory);
  static Future<MpptTransport> _noDemoRadio(SavedMppt device) async =>
      throw StateError('Modul demo cere un transport simulat.');
  static Future<MpptTransport> _bleFactory(SavedMppt saved) async {
    if (saved.manual) throw StateError('Controler fără conexiune live.');
    final link = saved.autoDetect
        ? BleMpptTransport.automatic(BluetoothDevice.fromId(saved.id))
        : BleMpptTransport(BluetoothDevice.fromId(saved.id), saved.family);
    await link.open();
    return link;
  }

  Future<void> initialize() async {
    try {
      if (!isolated) _prefs = await SharedPreferences.getInstance();
      if (_disposed) return;
      try {
        await store.open();
      } catch (e) {
        error = 'Istoricul MPPT nu este disponibil: $e';
      }
      if (_disposed) {
        await store.close();
        return;
      }
      for (final text
          in _prefs?.getStringList('ronicMpptDevices') ?? <String>[]) {
        try {
          final saved =
              SavedMppt.fromJson(jsonDecode(text) as Map<String, dynamic>);
          if (sessions.any((s) => s.device.id == saved.id)) continue;
          final session = _add(saved);
          final history = await store.history(saved.id, limit: 1);
          if (history.isNotEmpty) session.sample = history.last;
        } catch (e) {
          error = 'Un dispozitiv MPPT salvat nu s-a încărcat: $e';
        }
      }
      // Saved devices stay offline until explicitly connected; no surprise radio access.
      if (_disposed) {
        for (final session in sessions) {
          session.dispose();
        }
        await store.close();
        return;
      }
      if (automaticPolling) {
        _timer = Timer.periodic(const Duration(seconds: 1), (_) {
          for (final session in sessions) {
            unawaited(session.tick());
          }
          if (!_disposed) notifyListeners();
        });
      }
    } catch (e) {
      error = 'Stocarea MPPT nu este disponibilă: $e';
    }
    ready = true;
    if (!_disposed) notifyListeners();
  }

  MpptSession _add(SavedMppt device) {
    final session = MpptSession(device, factory, store, () => interval,
        onIdentified: _save);
    session.addListener(_changed);
    sessions.add(session);
    return session;
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _save() async {
    if (isolated) return;
    final prefs = _prefs;
    if (prefs == null ||
        !await prefs.setStringList('ronicMpptDevices',
            sessions.map((s) => jsonEncode(s.device.toJson())).toList())) {
      throw StateError('Dispozitivele MPPT nu s-au putut salva.');
    }
  }

  Future<MpptSession> add(SavedMppt device) async {
    final existing =
        sessions.where((s) => s.device.id == device.id).firstOrNull;
    if (existing != null) {
      if (device.autoDetect) {
        return existing; // Keep a previously confirmed profile.
      }
      if (existing.device.autoDetect) {
        await existing.stop();
        final previousSample = existing.sample;
        existing.sample = null;
        try {
          await update(existing,
              existing.device.copy(family: device.family, autoDetect: false));
        } catch (_) {
          existing.sample = previousSample;
          notifyListeners();
          rethrow;
        }
        existing.error = '';
        existing.identityStorageError = '';
        notifyListeners();
        return existing;
      }
      if (existing.device.family != device.family) {
        throw StateError(
            'Acest dispozitiv este deja salvat cu alt profil. Elimină-l înainte de schimbare.');
      }
      return existing;
    }
    final session = _add(device);
    try {
      await _save();
    } catch (_) {
      sessions.remove(session);
      session.dispose();
      rethrow;
    }
    notifyListeners();
    return session;
  }

  Future<void> update(MpptSession session, SavedMppt value) async {
    final before = session.device;
    session.device = value;
    try {
      await _save();
    } catch (_) {
      session.device = before;
      rethrow;
    }
    notifyListeners();
  }

  Future<void> remove(MpptSession session) async {
    await session.stop();
    final index = sessions.indexOf(session);
    sessions.remove(session);
    try {
      await _save();
    } catch (_) {
      sessions.insert(index, session);
      rethrow;
    }
    session.removeListener(_changed);
    session.dispose();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    final pending = [for (final session in sessions) session.stop()];
    for (final session in sessions) {
      session.removeListener(_changed);
      session.dispose();
    }
    unawaited(Future.wait(pending).then((_) => store.close()));
    super.dispose();
  }
}
