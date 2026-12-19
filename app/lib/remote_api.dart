import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'protocol.dart';

Uri remoteEndpoint(String text, {bool allowLocalTest = false}) {
  final uri = Uri.tryParse(text.trim());
  final local = allowLocalTest &&
      uri?.scheme == 'http' &&
      ['127.0.0.1', 'localhost', '::1'].contains(uri?.host);
  if (uri == null ||
      (!local && uri.scheme != 'https') ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      (uri.path.isNotEmpty && uri.path != '/')) {
    throw ArgumentError(
        'Introdu adresa HTTPS a serverului, fără cale sau cheie în adresă.');
  }
  return uri.replace(path: '/');
}

class RemoteBattery {
  final String gateway, id, name, model;
  final bool connected, fresh, gatewayOnline;
  final DateTime receivedAt;
  final BatterySample? sample;
  RemoteBattery.fromJson(Map<String, dynamic> j)
      : gateway = j['gateway'],
        id = j['id'],
        name = j['name'],
        model = j['model'],
        connected = j['connected'] == true,
        fresh = j['fresh'] == true,
        gatewayOnline = j['gatewayOnline'] == true,
        receivedAt = DateTime.parse(j['receivedAt']),
        sample = j['sample'] == null
            ? null
            : BatterySample.fromJson(Map<String, dynamic>.from(j['sample']));
}

class RemoteApi {
  final bool allowLocalTest;
  RemoteApi({this.allowLocalTest = false});

  Future<Map<String, dynamic>> _request(
      String endpoint, String path, String token,
      {Map<String, Object?>? body}) async {
    final base = remoteEndpoint(endpoint, allowLocalTest: allowLocalTest);
    if (token.length < 32 ||
        token.length > 512 ||
        token.contains(RegExp(r'\s'))) {
      throw ArgumentError('Cheie de acces invalidă.');
    }
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    final deadline =
        Timer(const Duration(seconds: 30), () => client.close(force: true));
    try {
      final request = await client
          .openUrl(body == null ? 'GET' : 'POST', base.resolve(path))
          .timeout(const Duration(seconds: 10));
      request.followRedirects = false;
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.add(utf8.encode(jsonEncode(body)));
      }
      final response =
          await request.close().timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        throw StateError(
            'Serverul a răspuns cu codul ${response.statusCode}. Verifică adresa și cheia pentru rolul ales.');
      }
      final bytes = <int>[];
      await for (final chunk in response.timeout(const Duration(seconds: 15))) {
        bytes.addAll(chunk);
        if (bytes.length > 262144) {
          throw const FormatException('Răspuns prea mare.');
        }
      }
      return Map<String, dynamic>.from(jsonDecode(utf8.decode(bytes)) as Map);
    } finally {
      deadline.cancel();
      client.close(force: true);
    }
  }

  Future<void> publish(String endpoint, String gateway, String token,
      List<Map<String, Object?>> batteries) async {
    if (!RegExp(r'^[A-Za-z0-9_-]{1,80}$').hasMatch(gateway)) {
      throw ArgumentError('ID gateway invalid.');
    }
    await _request(endpoint, '/api/v1/gateways/$gateway/batteries', token,
        body: {'batteries': batteries});
  }

  Future<List<RemoteBattery>> read(String endpoint, String token) async {
    final data = await _request(endpoint, '/api/v1/batteries', token);
    final items = data['batteries'] as List;
    if (items.length > 1024) {
      throw const FormatException('Prea multe baterii în răspuns.');
    }
    return items
        .map((j) => RemoteBattery.fromJson(Map<String, dynamic>.from(j)))
        .toList();
  }
}
