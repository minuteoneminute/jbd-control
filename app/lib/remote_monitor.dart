import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'fleet.dart';
import 'remote_api.dart';
import 'current_average.dart';
import 'platform_support.dart';

class RemoteSettings {
  final String endpoint, gateway, writerToken, viewerToken;
  final bool publish, view;
  const RemoteSettings(
      {this.endpoint = '',
      this.gateway = 'ronic-1',
      this.writerToken = '',
      this.viewerToken = '',
      this.publish = false,
      this.view = false});
  Map<String, Object> toJson() => {
        'endpoint': endpoint,
        'gateway': gateway,
        'writerToken': writerToken,
        'viewerToken': viewerToken,
        'publish': publish,
        'view': view
      };
  factory RemoteSettings.fromJson(Map<String, dynamic> j) => RemoteSettings(
      endpoint: j['endpoint'] ?? '',
      gateway: j['gateway'] ?? 'ronic-1',
      writerToken: j['writerToken'] ?? '',
      viewerToken: j['viewerToken'] ?? '',
      publish: j['publish'] == true,
      view: j['view'] == true);
  void validate() {
    if (publish || view) remoteEndpoint(endpoint);
    bool key(String value) =>
        value.length >= 32 &&
        value.length <= 512 &&
        !value.contains(RegExp(r'\s'));
    if (publish &&
        (!key(writerToken) ||
            !RegExp(r'^[A-Za-z0-9_-]{1,80}$').hasMatch(gateway))) {
      throw ArgumentError('Completează ID-ul gateway și cheia de publicare.');
    }
    if (view && !key(viewerToken)) {
      throw ArgumentError('Completează cheia de vizualizare.');
    }
  }
}

class RemoteMonitor extends ChangeNotifier {
  final FleetController fleet;
  final RemoteApi api;
  final FlutterSecureStorage storage;
  RemoteSettings settings = const RemoteSettings();
  List<RemoteBattery> batteries = [];
  final _currentWindows = <String, RecentCurrentWindow>{};
  String _batteryKey(RemoteBattery b) => '${b.gateway}\u0000${b.id}';
  CurrentAverage? currentAverageFor(RemoteBattery b) =>
      _currentWindows[_batteryKey(b)]?.value;
  DateTime? lastRead, lastPublished;
  String error = '';
  bool working = false, ready = false, _disposed = false;
  int _revision = 0;
  Timer? _timer;
  RemoteMonitor(this.fleet, {RemoteApi? api, FlutterSecureStorage? storage})
      : api = api ?? RemoteApi(),
        storage = storage ??
            const FlutterSecureStorage(
                aOptions: AndroidOptions(encryptedSharedPreferences: true));
  bool get recent =>
      lastRead != null &&
      DateTime.now().difference(lastRead!) < const Duration(seconds: 45);
  void _changed() {
    if (!_disposed) notifyListeners();
  }

  Future<void> initialize() async {
    try {
      final text = await storage.read(key: 'ronic_remote_v1');
      if (_disposed) return;
      if (text != null) {
        final next = RemoteSettings.fromJson(jsonDecode(text));
        next.validate();
        if (next.publish && !PlatformSupport.androidMonitoring) {
          throw UnsupportedError(
              'Publicarea ca gateway este disponibilă pe Android.');
        }
        settings = next;
      }
    } catch (_) {
      error =
          'Configurația conexiunii la distanță nu a putut fi citită. Este oprită.';
    }
    if (_disposed) return;
    ready = true;
    _timer =
        Timer.periodic(const Duration(seconds: 15), (_) => unawaited(sync()));
    _changed();
    await sync();
  }

  Future<void> save(RemoteSettings next) async {
    if (next.publish && !PlatformSupport.androidMonitoring) {
      throw UnsupportedError(
          'Publicarea ca gateway este disponibilă pe Android.');
    }
    next.validate();
    if (working) throw StateError('Așteaptă terminarea sincronizării.');
    await storage.write(
        key: 'ronic_remote_v1', value: jsonEncode(next.toJson()));
    _revision++;
    settings = next;
    batteries = [];
    _currentWindows.clear();
    lastRead = null;
    lastPublished = null;
    error = '';
    _changed();
    await sync();
  }

  Future<void> sync() async {
    if (working ||
        _disposed ||
        !ready ||
        (!settings.publish && !settings.view)) {
      return;
    }
    working = true;
    final revision = _revision;
    final config = settings;
    error = '';
    _changed();
    try {
      if (config.publish &&
          PlatformSupport.androidMonitoring &&
          fleet.initialized &&
          fleet.primary.ready) {
        final payload = <Map<String, Object?>>[
          for (final r in fleet.readings
              .where((r) => fleet.wanted.contains(r.battery.id)))
            if (!(fleet.primary.demo &&
                fleet.primary.selected?.id == r.battery.id))
              {
                'id': r.battery.id,
                'name': r.battery.name,
                'model': r.model,
                'connected': r.connected,
                'sample': r.sample == null
                    ? null
                    : {
                        ...r.sample!.toJson(),
                        'time': r.sample!.time.toUtc().toIso8601String()
                      }
              }
        ];
        await api.publish(
            config.endpoint, config.gateway, config.writerToken, payload);
        if (_disposed || revision != _revision) return;
        lastPublished = DateTime.now();
      }
      if (config.view) {
        final values = await api.read(config.endpoint, config.viewerToken);
        if (_disposed || revision != _revision) return;
        _currentWindows
            .removeWhere((key, _) => !values.any((b) => _batteryKey(b) == key));
        for (final b in values) {
          final window = _currentWindows.putIfAbsent(
              _batteryKey(b), RecentCurrentWindow.new);
          if (!b.connected ||
              !b.fresh ||
              !b.gatewayOnline ||
              b.sample == null) {
            window.clear();
          } else {
            window.add(b.sample!);
          }
        }
        batteries = values;
        lastRead = DateTime.now();
      }
    } catch (_) {
      _currentWindows.clear();
      if (!_disposed && revision == _revision) {
        error =
            'Sincronizarea nu a reușit. Verifică internetul, adresa serverului și cheia pentru rolul ales. Ultimele date pot fi neactuale.';
      }
    } finally {
      working = false;
      _changed();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _revision++;
    _timer?.cancel();
    super.dispose();
  }
}
