import 'branding.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'platform_support.dart';

const updateRepository = 'minuteoneminute/jbd-control';
final updateManifestUri = Uri.parse(
    'https://github.com/$updateRepository/releases/latest/download/update.json');

class AppRelease {
  final String name, sha256Hex, notes;
  final int code, size;
  final Uri url;
  const AppRelease(
      {required this.name,
      required this.code,
      required this.size,
      required this.sha256Hex,
      required this.url,
      this.notes = ''});
  factory AppRelease.parse(Map<String, dynamic> value) {
    final name = value['versionName'],
        code = value['versionCode'],
        size = value['size'];
    final digest = value['sha256'];
    final url = Uri.tryParse(value['url'] is String ? value['url'] : '');
    if (name is! String ||
        !RegExp(r'^\d+\.\d+\.\d+$').hasMatch(name) ||
        code is! int ||
        code < 1 ||
        size is! int ||
        size < 1 ||
        size > 200 * 1024 * 1024 ||
        digest is! String ||
        !RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(digest) ||
        url == null ||
        url.scheme != 'https' ||
        url.host != 'github.com' ||
        url.userInfo.isNotEmpty ||
        url.port != 443 ||
        !url.path.startsWith('/$updateRepository/releases/download/') ||
        !url.path.endsWith('.apk')) {
      throw const FormatException('Manifestul de actualizare nu este valid.');
    }
    return AppRelease(
        name: name,
        code: code,
        size: size,
        sha256Hex: digest.toLowerCase(),
        url: url,
        notes: value['notes'] is String ? value['notes'] : '');
  }
}

// Every redirect stays on GitHub HTTPS infrastructure. Android independently
// verifies the package name, version and signing certificate before installation.
Future<HttpClientResponse> githubGet(HttpClient client, Uri uri) async {
  const hosts = {
    'github.com',
    'release-assets.githubusercontent.com',
    'objects.githubusercontent.com'
  };
  var current = uri;
  for (var redirects = 0; redirects < 6; redirects++) {
    if (current.scheme != 'https' ||
        !hosts.contains(current.host) ||
        current.userInfo.isNotEmpty ||
        current.port != 443) {
      throw const FormatException('Adresa de actualizare nu este autorizată.');
    }
    final request = await client.getUrl(current);
    request.followRedirects = false;
    request.headers
        .set(HttpHeaders.userAgentHeader, 'Ronic-Battery-Manager-Updater');
    final response = await request.close().timeout(const Duration(seconds: 20));
    if ([301, 302, 303, 307, 308].contains(response.statusCode)) {
      final location = response.headers.value(HttpHeaders.locationHeader);
      await response.drain<void>().timeout(const Duration(seconds: 10));
      if (location == null) {
        throw const HttpException('Redirecționare GitHub fără adresă.');
      }
      current = current.resolve(location);
      continue;
    }
    if (response.statusCode != 200) {
      await response.drain<void>().timeout(const Duration(seconds: 10));
      throw HttpException('GitHub a răspuns HTTP ${response.statusCode}.');
    }
    return response;
  }
  throw const HttpException('Prea multe redirecționări GitHub.');
}

class AppUpdater extends ChangeNotifier {
  AppUpdater(
      {Future<HttpClientResponse> Function(HttpClient, Uri)? fetch,
      Future<Directory> Function()? directory})
      : _fetch = fetch ?? githubGet,
        _directory = directory ??
            (() async =>
                Directory('${(await getTemporaryDirectory()).path}/updates'));
  final Future<HttpClientResponse> Function(HttpClient, Uri) _fetch;
  final Future<Directory> Function() _directory;
  static const channel = MethodChannel('ro.localbms/monitor');
  String installedName = '1.0.1', error = '', status = '';
  int installedCode = 2;
  bool automatic = true,
      checking = false,
      downloading = false,
      _disposed = false;
  double progress = 0;
  AppRelease? release;
  File? _readyFile;
  SharedPreferences? _prefs;
  HttpClient? _downloadClient;
  Timer? _checkTimer;
  bool get supported => PlatformSupport.apkUpdates;
  bool get available =>
      supported && release != null && release!.code > installedCode;
  bool get downloaded => _readyFile != null;
  void _update() {
    if (!_disposed) notifyListeners();
  }

  Future<void> initialize() async {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    try {
      final info = await channel.invokeMapMethod<String, dynamic>('appInfo');
      installedName = info?['name'] as String? ?? installedName;
      installedCode = (info?['code'] as num?)?.toInt() ?? installedCode;
      if (!supported) {
        automatic = false;
        _update();
        return;
      }
      _prefs = await SharedPreferences.getInstance();
      automatic = _prefs!.getBool('automaticUpdates') ?? true;
      final cached = _prefs!.getString('updateManifest');
      if (cached != null) {
        try {
          release =
              AppRelease.parse(jsonDecode(cached) as Map<String, dynamic>);
        } catch (_) {/* Ignore an obsolete local cache. */}
      }
      _update();
      _checkTimer = Timer.periodic(const Duration(hours: 8), (_) {
        if (automatic) unawaited(check());
      });
      if (automatic && !_disposed) await check();
    } catch (e) {
      error = 'Inițializarea actualizărilor a eșuat: $e';
      _update();
    }
  }

  Future<void> setAutomatic(bool value) async {
    if (!supported) return;
    automatic = value;
    await _prefs?.setBool('automaticUpdates', value);
    _update();
    if (value) await check();
  }

  Future<void> check({bool force = false}) async {
    if (!supported) return;
    if (checking || downloading || _disposed) return;
    final last = _prefs?.getInt('updateLastCheck') ?? 0;
    if (!force &&
        DateTime.now().millisecondsSinceEpoch - last <
            const Duration(hours: 8).inMilliseconds) return;
    checking = true;
    error = '';
    status = 'Verific GitHub…';
    _update();
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final response = await _fetch(client, updateManifestUri);
      final bytes = <int>[];
      await for (final chunk in response.timeout(const Duration(seconds: 20))) {
        bytes.addAll(chunk);
        if (bytes.length > 64 * 1024) {
          throw const FormatException('Manifest prea mare.');
        }
      }
      final parsed = AppRelease.parse(
          jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>);
      if (_disposed) return;
      if (release?.code != parsed.code) {
        _readyFile = null;
        progress = 0;
      }
      release = parsed;
      await _prefs?.setString('updateManifest', utf8.decode(bytes));
      status = available
          ? 'Versiunea ${parsed.name} este disponibilă.'
          : 'Ai cea mai nouă versiune.';
      await _prefs?.setInt(
          'updateLastCheck', DateTime.now().millisecondsSinceEpoch);
    } catch (e) {
      if (!_disposed) {
        error = 'Nu am putut verifica actualizările: $e';
        status = '';
      }
    } finally {
      client.close(force: true);
      checking = false;
      _update();
    }
  }

  Future<void> download() async {
    if (!supported) return;
    final info = release;
    if (info == null || !available || downloading || _disposed) return;
    downloading = true;
    progress = 0;
    error = '';
    _readyFile = null;
    status = 'Descarc actualizarea…';
    _update();
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    _downloadClient = client;
    File? partial;
    IOSink? sink;
    try {
      final folder = await _directory();
      await folder.create(recursive: true);
      // Remove only updater-owned files inside the application cache directory.
      for (final entry in folder.listSync().whereType<File>()) {
        if (RegExp(r'^jbd-\d+\.apk(?:\.part)?$')
            .hasMatch(entry.uri.pathSegments.last)) await entry.delete();
      }
      final file = File('${folder.path}/jbd-${info.code}.apk');
      partial = File('${file.path}.part');
      final response = await _fetch(client, info.url);
      if (response.contentLength >= 0 && response.contentLength != info.size) {
        throw const FormatException('Dimensiunea APK-ului diferă de manifest.');
      }
      sink = partial.openWrite();
      var received = 0;
      await for (final chunk in response.timeout(const Duration(seconds: 30))) {
        received += chunk.length;
        if (received > info.size || _disposed) {
          throw const FormatException(
              'Descărcare întreruptă sau dimensiune invalidă.');
        }
        sink.add(chunk);
        progress = received / info.size;
        _update();
      }
      await sink.flush();
      await sink.close();
      sink = null;
      if (received != info.size) throw const FormatException('APK incomplet.');
      final digest = await sha256.bind(partial.openRead()).first;
      if (digest.toString() != info.sha256Hex) {
        throw const FormatException('Verificarea SHA-256 a APK-ului a eșuat.');
      }
      await partial.rename(file.path);
      partial = null;
      _readyFile = file;
      status = 'Descărcat și verificat. Poți instala actualizarea.';
    } catch (e) {
      if (!_disposed) error = 'Actualizarea nu s-a descărcat: $e';
    } finally {
      await sink?.close();
      if (partial != null && await partial.exists()) await partial.delete();
      client.close(force: true);
      _downloadClient = null;
      downloading = false;
      _update();
    }
  }

  void cancel() {
    _downloadClient?.close(force: true);
  }

  Future<String> install() async {
    if (!supported) {
      throw UnsupportedError(
          'Instalarea APK-urilor este disponibilă pe Android.');
    }
    final file = _readyFile;
    if (file == null || !await file.exists()) {
      throw StateError('Descarcă mai întâi actualizarea.');
    }
    final result = await channel
        .invokeMethod<String>('installUpdate', {'path': file.path});
    if (result == 'permission') {
      status =
          'Permite instalarea pentru $appName, apoi revino și apasă „Instalează”.';
      _update();
    }
    return result ?? '';
  }

  @override
  void dispose() {
    _disposed = true;
    _checkTimer?.cancel();
    _downloadClient?.close(force: true);
    super.dispose();
  }
}
