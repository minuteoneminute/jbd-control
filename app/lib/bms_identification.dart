import 'dart:convert';
import 'connection_options.dart';
import 'protocol.dart';

class IdentityAttribute {
  final String service, uuid, key, label;
  const IdentityAttribute(this.service, this.uuid, this.key, this.label);
}

// Bluetooth SIG Device Information + Generic Access. No arbitrary GATT reads.
const identityAttributes = [
  IdentityAttribute('1800', '2a00', 'deviceName', 'Nume Bluetooth'),
  IdentityAttribute('180a', '2a24', 'model', 'Model Bluetooth'),
  IdentityAttribute('180a', '2a26', 'firmware', 'Firmware Bluetooth'),
  IdentityAttribute('180a', '2a27', 'hardware', 'Hardware Bluetooth'),
  IdentityAttribute('180a', '2a28', 'software', 'Software Bluetooth'),
  IdentityAttribute('180a', '2a29', 'manufacturer', 'Producător Bluetooth'),
  IdentityAttribute('180a', '2a50', 'pnpId', 'Identificator produs Bluetooth'),
];

String identityValue(IdentityAttribute field, List<int> bytes) {
  if (field.key == 'pnpId') {
    if (bytes.length != 7 || ![1, 2].contains(bytes.first)) {
      throw const FormatException('Identificator PnP invalid.');
    }
    String word(int at) => (bytes[at] | (bytes[at + 1] << 8))
        .toRadixString(16)
        .padLeft(4, '0')
        .toUpperCase();
    final source = bytes.first == 1 ? 'Bluetooth SIG' : 'USB-IF';
    return '$source · vendor 0x${word(1)} · produs 0x${word(3)} · revizie 0x${word(5)}';
  }
  if (bytes.length > 512) {
    throw const FormatException('Text de identificare prea lung.');
  }
  final value =
      utf8.decode(bytes).replaceAll(RegExp(r'[\x00-\x1f\x7f]'), '').trim();
  return String.fromCharCodes(value.runes.take(120));
}

String shortIdentityUuid(Object? value) {
  final text = value?.toString().toLowerCase() ?? '';
  return RegExp(r'^0000([0-9a-f]{4})-0000-1000-8000-00805f9b34fb$')
          .firstMatch(text)
          ?.group(1) ??
      text;
}

/// Evidence from this report only. BLE module identity is never promoted to
/// BMS identity, and supported app commands are not proof of hardware features.
class BmsInspection {
  final Map<String, dynamic> identification;
  final List<Map<String, dynamic>> options;
  BmsInspection._(this.identification, this.options);

  factory BmsInspection.fromReport(Map<String, dynamic> data) {
    final discovery = data['discovery'] as Map? ?? const {};
    final info = discovery['deviceInformation'] as Map? ?? const {};
    final sources = (discovery['identityReads'] as List? ?? const [])
        .whereType<Map>()
        .map((v) => Map<String, dynamic>.from(v))
        .toList();
    final services =
        (discovery['services'] as List? ?? const []).whereType<Map>();
    String? text(Object? value) =>
        value is String && value.trim().isNotEmpty ? value.trim() : null;
    Map<String, dynamic> field(String? value, String? source, String reason,
            {String status = 'unconfirmed'}) =>
        {
          'status': value == null ? status : 'reported',
          'value': value,
          'source': value == null ? null : source,
          'reason': value == null ? reason : 'Valoare furnizată de dispozitiv.',
        };
    final bluetooth = <String, dynamic>{};
    for (final attribute in identityAttributes) {
      final record =
          sources.where((s) => s['field'] == attribute.key).firstOrNull;
      final service = services
          .where((s) => shortIdentityUuid(s['uuid']) == attribute.service)
          .firstOrNull;
      final characteristic = (service?['characteristics'] as List? ?? const [])
          .whereType<Map>()
          .where((c) => shortIdentityUuid(c['uuid']) == attribute.uuid)
          .firstOrNull;
      final status = record?['status'] as String? ??
          (discovery['status'] != 'received'
              ? 'notChecked'
              : characteristic == null
                  ? 'notExposed'
                  : characteristic['read'] != true
                      ? 'notReadable'
                      : 'notChecked');
      final reason = switch (status) {
        'notExposed' => 'Dispozitivul nu expune acest câmp Bluetooth.',
        'notReadable' => 'Caracteristica Bluetooth nu permite citirea.',
        'empty' => 'Dispozitivul a răspuns fără o valoare de identificare.',
        'invalid' => 'Răspunsul nu are formatul de identificare așteptat.',
        'failed' => 'Citirea a eșuat; detaliile sunt păstrate în raport.',
        _ => 'Acest câmp nu a fost citit în raportul salvat.',
      };
      bluetooth[attribute.key] = field(text(info[attribute.key]),
          'GATT ${attribute.service}/${attribute.uuid}', reason,
          status: status);
    }
    BatterySample? sample;
    try {
      if (data['sample'] is Map) {
        sample =
            BatterySample.fromJson(Map<String, dynamic>.from(data['sample']));
      }
    } catch (_) {/* Invalid imported telemetry cannot confirm identity. */}
    final isJbd = sample?.sourceProtocol == 'jbd';
    final isBestway = sample?.sourceProtocol == 'bestway';
    final bestway = data['bestwayIdentity'] is Map
        ? data['bestwayIdentity'] as Map
        : const {};
    final profileSupport = sample == null
        ? 'unknown'
        : isJbd
            ? 'available'
            : 'notImplemented';
    final profile = sample == null
        ? null
        : BatteryConnectionOptions.fromJson(data['successfulConnection']);
    final model = isJbd
        ? text(data['model'])
        : isBestway
            ? text(bestway['model'])
            : null;
    final firmware = (isJbd || isBestway) && sample!.firmware != 'Neraportat'
        ? text(sample.firmware)
        : null;
    final unknown = sample == null
        ? 'Nu există o citire BMS validată în acest raport.'
        : isJbd
            ? 'BMS-ul nu a furnizat acest identificator prin citirile efectuate.'
            : 'Profilul de telemetrie ${profile?.label ?? sample.sourceProtocol} nu furnizează acest identificator; este necesară o comandă de identificare documentată pentru BMS.';
    final bms = {
      'model': field(model, isBestway ? 'Bestway 0x20' : 'JBD 0x05', unknown),
      'firmware':
          field(firmware, isBestway ? 'Bestway 0x20' : 'JBD 0x03', unknown),
      'manufacturer': field(null, null,
          'Protocolul de comunicare și numele Bluetooth nu confirmă producătorul plăcii BMS.'),
      'hardware': field(
          isBestway ? text(bestway['hardware']) : null,
          isBestway ? 'Bestway 0x20' : null,
          'Revizia hardware a plăcii BMS nu a fost furnizată prin citirile efectuate.'),
    };
    final identification = <String, dynamic>{
      'bms': bms,
      'bluetooth': bluetooth,
      'protocol': profile?.label,
      'bmsModelReported': model != null,
      'bmsFirmwareReported': firmware != null,
      'sources': sources,
      'note':
          'Identificatorii Bluetooth pot aparține modulului radio. Numele bateriei, varianta protocolului și versiunea aplicației nu sunt modelul sau firmware-ul BMS-ului.',
    };
    final config = data['parameters'] as Map? ?? const {};
    Map<String, dynamic> option(
            String id, String label, String status, String reason,
            {String appSupport = 'available'}) =>
        {
          'id': id,
          'label': label,
          'status': status,
          'reason': reason,
          'appSupport': appSupport,
        };
    final observed = sample == null ? 'unconfirmed' : 'observed';
    final options = [
      option(
          'telemetry',
          'Citirea stării bateriei',
          observed,
          sample == null
              ? 'Nu s-a obținut telemetrie validată.'
              : 'Tensiune, curent, procent, capacități și cicluri citite.'),
      option(
          'cells',
          'Tensiunile celulelor',
          observed,
          sample == null
              ? 'Numărul de celule nu este confirmat.'
              : '${sample.cellCount} celule raportate.'),
      option(
          'temperature',
          'Senzori temperatură baterie',
          sample != null && sample.temperatures.isNotEmpty
              ? 'observed'
              : 'unconfirmed',
          sample == null
              ? 'Nu există o citire validată.'
              : '${sample.temperatures.length} senzori cu valori raportate.'),
      option(
          'mosState',
          'Stări MOS încărcare / descărcare',
          observed,
          sample == null
              ? 'Stările nu sunt confirmate.'
              : 'Stările au fost citite; aceasta nu confirmă comenzile de comutare.'),
      option(
          'protections',
          'Starea protecțiilor',
          observed,
          sample == null
              ? 'Starea nu este confirmată.'
              : 'Alarmele curente sunt citite; pragurile protecțiilor sunt separate.'),
      option(
          'balancing',
          'Starea balansării',
          isJbd ? 'observed' : 'unconfirmed',
          isJbd
              ? 'Starea este furnizată prin telemetria JBD.'
              : 'Profilul citit nu oferă o decodare confirmată a balansării.',
          appSupport: profileSupport),
      option(
          'heating',
          'Raportarea încălzirii',
          sample?.heatingActive == true ? 'observed' : 'unconfirmed',
          sample?.heatingActive == true
              ? 'BMS-ul raportează încălzirea activă.'
              : 'Prezența încălzirii nu este confirmată de această citire.',
          appSupport: profileSupport),
      option(
          'configurationRead',
          'Citirea parametrilor de configurare',
          config['status'] == 'received' ? 'observed' : 'unconfirmed',
          config['status'] == 'received'
              ? 'Blocul de configurare a fost citit și validat.'
              : config['status'] == 'failed'
                  ? 'Citirea configurației a eșuat; motivul este păstrat în raport.'
                  : isJbd
                      ? 'Configurația nu a fost citită în acest test.'
                      : 'Nu există o citire de configurare implementată pentru profilul detectat.',
          appSupport: profileSupport),
      option('configurationWrite', 'Modificarea parametrilor', 'notTested',
          'Testul nu modifică parametrii bateriei.',
          appSupport: profileSupport),
      option('mosControl', 'Comenzi pornire / oprire MOS', 'notTested',
          'Testul nu comută încărcarea sau descărcarea.',
          appSupport: profileSupport),
    ];
    return BmsInspection._(identification, options);
  }
}
