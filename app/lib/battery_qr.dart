import 'dart:convert';

String _qrText(String input) {
  // Printers can include a C-string terminator or invisible formatting marks.
  // Normalize presentation only; never guess O/0 or change address bytes.
  final ascii = String.fromCharCodes(
      input.runes.map((c) => c >= 0xff01 && c <= 0xff5e ? c - 0xfee0 : c));
  return ascii
      .replaceAll(RegExp('[\u200b-\u200f\u202a-\u202e\u2060-\u206f\ufeff]'), '')
      .replaceAll(RegExp(r'^[\x00-\x20\x7f]+|[\x00-\x20\x7f]+$'), '')
      .trim();
}

String? normalizeBatteryMac(String value) {
  final s = _qrText(value)
      .replaceAll(RegExp('[\u2010-\u2013\u2212]'), '-')
      .replaceAll(RegExp(r'\s+'), '');
  if (!RegExp(
          r'^(?:[0-9a-f]{12}|(?:[0-9a-f]{2}:){5}[0-9a-f]{2}|(?:[0-9a-f]{2}-){5}[0-9a-f]{2})$',
          caseSensitive: false)
      .hasMatch(s)) return null;
  final hex = s.replaceAll(RegExp('[:-]'), '').toUpperCase();
  if (hex == '000000000000' || hex == 'FFFFFFFFFFFF') return null;
  return [for (var i = 0; i < 12; i += 2) hex.substring(i, i + 2)].join(':');
}

/// Extracts exact candidates without opening a URL or executing QR content.
/// An unrelated QR returns no candidates; multiple addresses remain ambiguous.
Set<String> batteryMacCandidatesFromQr(String input) {
  if (input.length > 4096) {
    throw const FormatException('Codul QR este prea lung.');
  }
  var text = _qrText(input);
  if (text.contains('%')) {
    try {
      text = _qrText(Uri.decodeComponent(text));
    } on FormatException {/* Treat as plain text. */} on ArgumentError {
      /* Invalid percent encoding is plain text too. */
    }
  }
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
    if (json is String) {
      add(json);
    } else if (json is Map) {
      for (final e in json.entries) {
        if (e.key is String &&
            addressKey(e.key as String) &&
            e.value is String) {
          add(e.value as String);
        }
      }
    }
  } on FormatException {/* Not JSON. */}
  try {
    final uri = Uri.tryParse(text);
    if (uri != null) {
      for (final e in uri.queryParametersAll.entries) {
        if (addressKey(e.key)) {
          for (final v in e.value) {
            add(v);
          }
        }
      }
    }
  } on FormatException {/* Not a valid query string. */} on ArgumentError {
    /* Not a valid encoded query string. */
  }
  final keyed = RegExp(
      r'''(?:^|[^a-z0-9])(?:mac|macaddress|ble[_-]?mac|bluetooth[_-]?mac|device[_-]?mac|address)\s*[:=]\s*["']?([0-9a-f]{12})(?![0-9a-f])''',
      caseSensitive: false);
  for (final m in keyed.allMatches(text)) {
    add(m.group(1)!);
  }
  return Set.unmodifiable(found);
}

String batteryMacFromQr(String input) {
  final found = batteryMacCandidatesFromQr(input);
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
