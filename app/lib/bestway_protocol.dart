import 'dart:async';
import 'dart:convert';
import 'bms_monitoring_protocol.dart';
import 'protocol.dart';

/// Port of AWT/bestway_control_protocol.dart and its captured hardware layout.
/// Capabilities are evidence for this unit, never inferred from FFE0 or a name.
class BestwayProtocol {
  static const mac = 'FC:45:C3:86:8B:BD';
  static const model = 'BWBM-628-4S-150A-01K1611-A1';
  static const declaredCapacityAh = 200.0; // Owner declaration, not a reading.
  static bool knownUnit(String id) => id.toUpperCase() == mac;
  static List<int> frame(int command, [List<int> payload = const []]) {
    final bytes = [0x7f, 0x10, 2, 6 + payload.length, command, ...payload];
    return [...bytes, (-bytes.fold<int>(0, (a, b) => a + b)) & 255];
  }

  static List<int> mos({required bool charging, required bool enabled}) {
    final mask = charging ? 0x40 : 0x80;
    return frame(0x41, [mask, enabled ? 0 : mask]);
  }

  static const nameQuery = [0xe6, 0x62];
  static const restartBluetooth = [0xe9, 1, 1];
  static List<int> rename(String name) {
    if (!RegExp(r'^[A-Za-z0-9_-]{1,12}$').hasMatch(name)) {
      throw ArgumentError(
          'Folosește 1–12 caractere ASCII: litere, cifre, - sau _.');
    }
    return [0xe6, 0x61, ...ascii.encode(name)];
  }

  static String moduleName(List<int> bytes) {
    if (bytes.length < 2 || bytes.length > 13 || bytes.first != 0x62) {
      throw const FormatException('Răspuns de nume Bluetooth incompatibil.');
    }
    final name = ascii.decode(bytes.sublist(1));
    rename(name); // Same verified module character set and byte limit.
    return name;
  }

  static bool freshAdvertisement(
          {required String id,
          required String expected,
          required DateTime started,
          required String seenId,
          required String name,
          required DateTime seenAt}) =>
      id.toUpperCase() == seenId.toUpperCase() &&
      name == expected &&
      !seenAt.isBefore(started);
}

class BestwayIdentity {
  final String model, hardware, firmware;
  const BestwayIdentity(this.model, this.hardware, this.firmware);
  factory BestwayIdentity.parse(List<int> bytes) {
    if (bytes.length < 7 ||
        bytes[0] != 0x7f ||
        bytes[1] != 0x10 ||
        bytes[2] != 2 ||
        bytes[3] != bytes.length ||
        bytes[4] != 0x20 ||
        bytes.fold<int>(0, (a, b) => a + b) & 255 != 0) {
      throw const FormatException('Identificare Bestway invalidă.');
    }
    final text = ascii
        .decode(bytes.sublist(5, bytes.length - 1))
        .replaceAll('\u0000', ' ');
    final model =
        RegExp(r'^\s*(BWBM-[A-Za-z0-9-]+)(?:\s|$)').firstMatch(text)?.group(1);
    if (model == null) {
      throw const FormatException('Modelul Bestway nu este raportat.');
    }
    String version(String field) {
      final raw = RegExp('(?:$field):\\s*[vV]?([0-9.]+)', caseSensitive: false)
          .firstMatch(text)
          ?.group(1);
      if (raw == null) return 'Neraportat';
      return raw.length == 2 && !raw.contains('.')
          ? '${raw[0]}.${raw[1]}'
          : raw;
    }

    return BestwayIdentity(model, version('HW|H'), version('SW|FW|F'));
  }
  Map<String, Object> toJson() =>
      {'model': model, 'hardware': hardware, 'firmware': firmware};
}

class BestwayMosResult {
  final BatterySample before, after;
  const BestwayMosResult(this.before, this.after);
  bool confirmed(bool charging, bool enabled) =>
      (charging ? after.chargingEnabled : after.dischargingEnabled) ==
          enabled &&
      (charging
          ? after.dischargingEnabled == before.dischargingEnabled
          : after.chargingEnabled == before.chargingEnabled);
}

class BestwayChargingActive implements Exception {
  final BatterySample sample;
  const BestwayChargingActive(this.sample);
}

/// Session-bound capabilities; reconstructed and checked on every connection.
class BestwayAdapter {
  final String id;
  final MonitoringExchange exchange;
  final Future<void> Function(List<int>) sendMos, writeModule;
  final Future<List<int>> Function(List<int>) queryModule;
  final bool Function() writable;
  final bool moduleAvailable;
  final Future<void> Function(Duration) wait;
  late final reader = BmsMonitoringReader(exchange, preferredVariant: 0x12);
  BestwayIdentity? identity;
  BatterySample? latest;
  String? bluetoothName;
  bool identityAttempted = false, nameAttempted = false;
  BestwayAdapter(
      {required this.id,
      required this.exchange,
      required this.sendMos,
      required this.writeModule,
      required this.queryModule,
      required this.writable,
      required this.moduleAvailable,
      Future<void> Function(Duration)? wait})
      : wait = wait ?? Future<void>.delayed;
  bool get verified =>
      BestwayProtocol.knownUnit(id) &&
      identity?.model == BestwayProtocol.model &&
      latest?.cellCount == 4;
  bool get canControl => verified && writable();
  bool get canRename => canControl && moduleAvailable && bluetoothName != null;
  Future<void> identify() async {
    identityAttempted = true;
    identity = null;
    identity = BestwayIdentity.parse(
        (await exchange(BestwayProtocol.frame(0x20))).bytes);
  }

  Future<BatterySample> read() async {
    final raw = await reader.read();
    latest = raw.withProtocol('bestway', firmware: identity?.firmware);
    return latest!;
  }

  Future<String> readName() async {
    nameAttempted = true;
    bluetoothName = null;
    if (!verified || !moduleAvailable) {
      throw StateError('Modulul Bluetooth Bestway nu este confirmat.');
    }
    final name = BestwayProtocol.moduleName(
        await queryModule(BestwayProtocol.nameQuery));
    bluetoothName = name;
    return name;
  }

  Future<BestwayMosResult> setMos(
      {required bool charging, required bool enabled}) async {
    if (!canControl) {
      throw StateError(
          'Comenzile Bestway nu sunt confirmate pentru această baterie.');
    }
    final before = await read();
    if (!canControl) throw StateError('Identitatea bateriei s-a schimbat.');
    if (!charging && !enabled && before.current > .1) {
      throw BestwayChargingActive(before);
    }
    await sendMos(BestwayProtocol.mos(charging: charging, enabled: enabled));
    await wait(const Duration(milliseconds: 600));
    final after = await read();
    return BestwayMosResult(
        before, after); // Caller records actual state even on mismatch.
  }

  Future<void> storeName(String name) async {
    final bytes = BestwayProtocol.rename(name); // Validate before any I/O.
    if (!canRename) {
      throw StateError(
          'Redenumirea Bluetooth nu este confirmată pentru această baterie.');
    }
    await readName();
    if (!canRename) throw StateError('Modulul Bluetooth nu a fost confirmat.');
    await writeModule(bytes);
    await wait(const Duration(milliseconds: 1500));
    if (await readName() != name) {
      throw StateError('Modulul nu a confirmat numele memorat.');
    }
  }

  Future<void> restartRadio() async {
    if (!canRename) throw StateError('Modul Bluetooth neconfirmat.');
    await writeModule(BestwayProtocol.restartBluetooth);
  }

  Map<String, Object?> get diagnostic => {
        ...reader.diagnostic,
        'protocol': 'bestway',
        'mode': canControl ? 'identityGatedMosControl' : 'readOnly',
        'modelReported': identity != null,
        'identity': identity?.toJson(),
        'verifiedUnit': verified,
        'mosControlSupported': canControl,
        'bluetoothRenameSupported': canRename,
        'bluetoothName': bluetoothName,
        'renameProtocol': 'legacy E661/E662; E90101',
        'capacitySource': 'configuredByBms',
        'socSource': 'remainingCapacityRatio',
        if (BestwayProtocol.knownUnit(id))
          'ownerDeclaredCapacityAh': BestwayProtocol.declaredCapacityAh,
        'measuredRealCapacityAh': null,
        'heatingStatusSupported': false,
        'balancingStatusSupported': false,
        'wifiSupported': false,
        'parametersWriteSupported': false,
        'firmwareWriteSupported': false,
      };
}
