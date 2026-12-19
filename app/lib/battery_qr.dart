import 'dart:convert';

String? normalizeBatteryMac(String value) {
  final s = value.trim();
  if (!RegExp(
          r'^(?:[0-9a-f]{12}|(?:[0-9a-f]{2}:){5}[0-9a-f]{2}|(?:[0-9a-f]{2}-){5}[0-9a-f]{2})$',
          caseSensitive: false)
      .hasMatch(s)) return null;
  final hex = s.replaceAll(RegExp('[:-]'), '').toUpperCase();
  if (hex == '000000000000' || hex == 'FFFFFFFFFFFF') return null;
  return [for (var i = 0; i < 12; i += 2) hex.substring(i, i + 2)].join(':');
}

/// Extracts an address, never opens a URL or executes QR content.
String batteryMacFromQr(String input) {
  if (input.length > 4096) {
    throw const FormatException('Codul QR este prea lung.');
  }
  var text = input.trim();
  try {
    text = Uri.decodeComponent(text);
  } on FormatException {/* Treat as plain text. */}
  final found = <String>{};
  void add(String value) {
    final mac = normalizeBatteryMac(value);
    if (mac != null) found.add(mac);
  }

  bool addressKey(String key) => const {
        'mac',
        'macaddress',
        'blemac',
        'bluetoothmac',
        'devicemac',
        'address'
      }.contains(key.toLowerCase().replaceAll(RegExp('[_-]'), ''));
  add(text);
  final separated = RegExp(
      r'(?:^|[^0-9a-f])((?:[0-9a-f]{2}:){5}[0-9a-f]{2}|(?:[0-9a-f]{2}-){5}[0-9a-f]{2})(?=$|[^0-9a-f])',
      caseSensitive: false);
  for (final m in separated.allMatches(text)) {
    add(m.group(1)!);
  }
  try {
    final json = jsonDecode(text);
    if (json is Map) {
      for (final e in json.entries) {
        if (e.key is String &&
            addressKey(e.key as String) &&
            e.value is String) {
          add(e.value as String);
        }
      }
    }
  } on FormatException {/* Not JSON. */}
  final uri = Uri.tryParse(input.trim());
  if (uri != null) {
    for (final e in uri.queryParametersAll.entries) {
      if (addressKey(e.key)) {
        for (final v in e.value) {
          add(v);
        }
      }
    }
  }
  final keyed = RegExp(
      r'''(?:^|[^a-z0-9])(?:mac|macaddress|ble[_-]?mac|bluetooth[_-]?mac|device[_-]?mac|address)\s*[:=]\s*["']?([0-9a-f]{12})(?![0-9a-f])''',
      caseSensitive: false);
  for (final m in keyed.allMatches(text)) {
    add(m.group(1)!);
  }
  if (found.length > 1) {
    throw const FormatException(
        'Codul conține mai multe adrese MAC. Scanează eticheta unei singure baterii.');
  }
  if (found.isEmpty) {
    throw const FormatException(
        'Nu am găsit un MAC valid. Scanează codul bateriei sau introdu adresa manual.');
  }
  return found.single;
}
