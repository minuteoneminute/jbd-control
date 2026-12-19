import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract class ServiceCredentialStore {
  Future<String?> read();
  Future<void> write(String value);
}

class SecureServiceCredentialStore implements ServiceCredentialStore {
  static const storage = FlutterSecureStorage(
      aOptions: AndroidOptions(encryptedSharedPreferences: true));
  @override
  Future<String?> read() => storage.read(key: 'ronic_service_v1');
  @override
  Future<void> write(String value) =>
      storage.write(key: 'ronic_service_v1', value: value);
}

Future<List<int>> _serviceVerifier(Map<String, String> input) async {
  final key =
      await Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: 210000, bits: 256)
          .deriveKey(
              secretKey: SecretKey(utf8.encode(input['password']!)),
              nonce: base64Decode(input['salt']!));
  return (await Hmac.sha256().calculateMac(
          utf8.encode('RONIC service credential v1'),
          secretKey: key))
      .bytes;
}

Future<String> _credentialRecord(String password) async {
  final random = Random.secure();
  final salt = base64Encode(List.generate(16, (_) => random.nextInt(256)));
  final verifier =
      await compute(_serviceVerifier, {'password': password, 'salt': salt});
  return jsonEncode(
      {'version': 1, 'salt': salt, 'verifier': base64Encode(verifier)});
}

class ServiceAccess extends ChangeNotifier {
  ServiceAccess({ServiceCredentialStore? store})
      : _store = store ?? SecureServiceCredentialStore();
  final ServiceCredentialStore _store;
  String? _record;
  Future<void>? _initializing;
  bool ready = false, working = false, _disposed = false;
  String error = '';
  DateTime? _until, _blockedUntil;
  int _failures = 0, _lockGeneration = 0;
  Timer? _timer;
  bool get configured => _record != null;
  bool get unlocked => _until?.isAfter(DateTime.now()) == true;
  void _update() {
    if (!_disposed) notifyListeners();
  }

  Future<void> initialize() async {
    if (ready) return;
    final pending = _initializing;
    if (pending != null) return pending;
    final work = _loadCredentials();
    _initializing = work;
    try {
      await work;
    } finally {
      _initializing = null;
    }
  }

  Future<void> _loadCredentials() async {
    try {
      var record = await _store.read();
      if (record == null) {
        record = await _credentialRecord('000000');
        await _store.write(record);
      }
      _record = record;
      error = '';
      ready = true;
    } catch (_) {
      error = 'Nu pot accesa stocarea securizată a parolei Service.';
    }
    _update();
  }

  void _unlock() {
    _failures = 0;
    _until = DateTime.now().add(const Duration(minutes: 15));
    _timer?.cancel();
    _timer = Timer(const Duration(minutes: 15), lock);
  }

  void lock() {
    _lockGeneration++;
    _until = null;
    _timer?.cancel();
    _update();
  }

  void requireUnlocked() {
    if (!unlocked) {
      throw StateError(
          'Deblochează modul Service pentru a modifica parametrii.');
    }
  }

  Future<void> authenticate(String password, {String? newPassword}) async {
    if (working) throw StateError('Verificarea parolei este în curs.');
    final generation = _lockGeneration;
    working = true;
    error = '';
    _update();
    try {
      if (!ready) await initialize();
      if (!ready) throw StateError(error);
      if (_blockedUntil?.isAfter(DateTime.now()) == true) {
        throw StateError('Prea multe încercări. Așteaptă 30 de secunde.');
      }
      final saved = jsonDecode(_record!) as Map<String, dynamic>;
      final actual = await compute(_serviceVerifier,
          {'password': password, 'salt': saved['salt'] as String});
      final matches =
          Mac(actual) == Mac(base64Decode(saved['verifier'] as String));
      if (!matches) {
        if (++_failures >= 5) {
          _blockedUntil = DateTime.now().add(const Duration(seconds: 30));
          _failures = 0;
        }
        throw StateError('Parolă Service incorectă.');
      }
      if (newPassword != null) {
        if (newPassword.length < 6 || newPassword.length > 128) {
          throw ArgumentError(
              'Parola trebuie să aibă între 6 și 128 de caractere.');
        }
        final record = await _credentialRecord(newPassword);
        await _store.write(record);
        _record = record;
      }
      if (_disposed || generation != _lockGeneration) {
        throw StateError(
            'Sesiunea Service a fost blocată. Deblochează din nou.');
      }
      _unlock();
    } on StateError {
      rethrow;
    } on ArgumentError {
      rethrow;
    } catch (_) {
      throw StateError('Nu pot verifica sau salva parola Service. Reîncearcă.');
    } finally {
      working = false;
      _update();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
