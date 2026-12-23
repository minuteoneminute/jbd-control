import 'dart:math';
import 'protocol.dart';
import 'solar_configuration.dart';

enum MpptFamily { solarLife, chargerConnect, chargePro }

enum MpptBatteryPort {
  primary('Port principal'),
  auxiliary('Port secundar');

  final String label;
  const MpptBatteryPort(this.label);
}

/// Selected from the physical label, independently of BLE family identification.
enum MpptModel {
  b2b121230('RONIC B2B121230', MpptFamily.chargerConnect, hasLoadOutput: false),
  b2b1260('RONIC B2B1260', MpptFamily.chargerConnect, hasLoadOutput: false),
  win2075K('RONIC WIN2075-K', MpptFamily.solarLife),
  win40100K('RONIC WIN40100-K', MpptFamily.solarLife, hasLoadOutput: false),
  win60100K('RONIC WIN60100-K', MpptFamily.solarLife, hasLoadOutput: false),
  ms2420N('RONIC MS2420N', MpptFamily.chargePro),
  mppt5025Duo('RONIC MPPT5025A-DUO-BT', MpptFamily.chargerConnect),
  mppt5030Duo('RONIC MPPT5030-DUO', MpptFamily.chargerConnect);

  final String label;
  final MpptFamily family;
  // Null means the product evidence does not establish this capability.
  final bool? hasLoadOutput;
  const MpptModel(this.label, this.family, {this.hasLoadOutput});
}

MpptFamily? advertisedMpptFamily(String name, Iterable<String> services) {
  final lower = name.toLowerCase();
  final uuids =
      services.map((s) => s.toLowerCase().replaceAll('-', '')).toList();
  bool has(String short) => uuids.any((s) =>
      s == short ||
      s == '0000$short' ||
      s == '0000${short}00001000800000805f9b34fb');
  if (has('18f0') || lower.startsWith('bt10') || lower.contains('olys')) {
    return MpptFamily.chargerConnect;
  }
  if (lower.contains('pvcharge') ||
      lower.contains('chargepro') ||
      lower.contains('helios')) return MpptFamily.chargePro;
  if (lower.contains('solarlife') || lower.contains('lumiax')) {
    return MpptFamily.solarLife;
  }
  // FF00 and FFE0 are shared by other devices, including batteries.
  return null;
}

extension MpptFamilyInfo on MpptFamily {
  String get label => switch (this) {
        MpptFamily.solarLife => 'SolarLifeBT · Lumiax',
        MpptFamily.chargerConnect => 'ChargerConnect · OLYS',
        MpptFamily.chargePro => 'ChargePro · Helios',
      };
  String get service => switch (this) {
        MpptFamily.solarLife => 'ff00',
        MpptFamily.chargerConnect => '18f0',
        MpptFamily.chargePro => 'ffe0',
      };
  String get notify => switch (this) {
        MpptFamily.solarLife => 'ff01',
        MpptFamily.chargerConnect => '2af0',
        MpptFamily.chargePro => 'ffe1',
      };
  String get write => switch (this) {
        MpptFamily.solarLife => 'ff02',
        MpptFamily.chargerConnect => '2af1',
        MpptFamily.chargePro => 'ffe1',
      };
}

class SavedMppt {
  final String id, name;
  final MpptFamily family;
  final bool autoDetect;
  final String? batteryId;

  /// Null is an older/unconfirmed association. A dual-output source requires a choice.
  final MpptBatteryPort? batteryPort;
  final MpptModel? model;
  final String? catalogId;
  final MpptSpecifications? specifications;
  final SolarArray? panels;
  final bool manual;
  const SavedMppt(this.id, this.name, this.family,
      {this.batteryId,
      this.autoDetect = false,
      this.model,
      this.batteryPort,
      this.catalogId,
      this.specifications,
      this.panels,
      this.manual = false});
  bool get loadOutputAbsent =>
      !autoDetect && model?.family == family && model?.hasLoadOutput == false;
  String get profileLabel =>
      autoDetect ? 'Identificare automată' : family.label;
  SavedMppt copy(
          {String? name,
          String? batteryId,
          MpptBatteryPort? batteryPort,
          bool unlink = false,
          MpptFamily? family,
          bool? autoDetect,
          MpptModel? model,
          String? catalogId,
          MpptSpecifications? specifications,
          SolarArray? panels,
          bool clearModel = false,
          bool clearCatalog = false}) =>
      SavedMppt(id, name ?? this.name, family ?? this.family,
          batteryId: unlink ? null : batteryId ?? this.batteryId,
          batteryPort: unlink || (family != null && family != this.family)
              ? null
              : batteryPort ?? this.batteryPort,
          autoDetect: autoDetect ?? this.autoDetect,
          manual: manual,
          catalogId: clearCatalog ? null : catalogId ?? this.catalogId,
          specifications: specifications ?? this.specifications,
          panels: panels ?? this.panels,
          model: clearModel ||
                  (model ?? this.model)?.family != (family ?? this.family)
              ? null
              : model ?? this.model);
  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'family': family.name,
        'autoDetect': autoDetect,
        'batteryId': batteryId,
        'batteryPort': batteryPort?.name,
        'model': model?.name,
        'catalogId': catalogId,
        'specifications': specifications?.toJson(),
        'panels': panels?.toJson(),
        'manual': manual,
      };
  factory SavedMppt.fromJson(Map<String, dynamic> j) => SavedMppt(
      j['id'] as String,
      j['name'] as String,
      MpptFamily.values.byName(j['family'] as String),
      batteryId: j['batteryId'] as String?,
      manual: j['manual'] == true,
      catalogId: j['catalogId'] as String?,
      specifications: j['specifications'] == null
          ? null
          : MpptSpecifications.fromJson(
              (j['specifications'] as Map).cast<String, dynamic>()),
      panels: j['panels'] == null
          ? null
          : SolarArray.fromJson((j['panels'] as Map).cast<String, dynamic>()),
      batteryPort: MpptBatteryPort.values
          .where((port) => port.name == j['batteryPort'])
          .firstOrNull,
      model: MpptModel.values
          .where((m) => m.name == j['model'] && m.family.name == j['family'])
          .firstOrNull,
      autoDetect: j['autoDetect'] == true);
}

/// Null means unreported. MPPT current is controller output, never BMS net current.
class MpptSample {
  final DateTime time;
  final double batteryVoltage;
  final double? chargeCurrent, pvVoltage, pvCurrent, pvPower;
  final double? loadVoltage, loadCurrent, loadPower;
  final double? controllerTemperature, batteryTemperature, soc;
  final double? solarTodayWh, solarTotalWh, loadTodayWh, loadTotalWh;
  final double? batteryChargeTotalWh;
  final double? auxiliaryBatteryVoltage,
      auxiliaryChargeCurrent,
      auxiliaryChargeTotalWh;
  final bool? loadEnabled;
  final String stage;
  final List<String> alarms;
  final Map<String, Object?> raw;
  const MpptSample(
      {required this.time,
      required this.batteryVoltage,
      this.chargeCurrent,
      this.pvVoltage,
      this.pvCurrent,
      this.pvPower,
      this.loadVoltage,
      this.loadCurrent,
      this.loadPower,
      this.controllerTemperature,
      this.batteryTemperature,
      this.soc,
      this.solarTodayWh,
      this.solarTotalWh,
      this.loadTodayWh,
      this.loadTotalWh,
      this.batteryChargeTotalWh,
      this.auxiliaryBatteryVoltage,
      this.auxiliaryChargeCurrent,
      this.auxiliaryChargeTotalWh,
      this.loadEnabled,
      this.stage = 'Necomunicată',
      this.alarms = const [],
      this.raw = const {}});
  double? get outputPower =>
      chargeCurrent == null ? null : batteryVoltage * chargeCurrent!;
  bool get hasAuxiliaryOutput =>
      auxiliaryBatteryVoltage != null || auxiliaryChargeCurrent != null;
  bool get hasLoadTelemetry =>
      loadVoltage != null ||
      loadCurrent != null ||
      loadPower != null ||
      loadEnabled != null;
  double? get auxiliaryOutputPower =>
      auxiliaryBatteryVoltage == null || auxiliaryChargeCurrent == null
          ? null
          : auxiliaryBatteryVoltage! * auxiliaryChargeCurrent!;
  void validate() {
    if (!batteryVoltage.isFinite ||
        batteryVoltage <= 0 ||
        batteryVoltage > 200 ||
        (auxiliaryBatteryVoltage != null &&
            (!auxiliaryBatteryVoltage!.isFinite ||
                auxiliaryBatteryVoltage! < 0 ||
                auxiliaryBatteryVoltage! > 200)) ||
        (soc != null && (!soc!.isFinite || soc! < 0 || soc! > 100))) {
      throw const FormatException('Telemetrie MPPT invalidă.');
    }
  }

  Map<String, Object?> toJson() => {
        'time': time.toUtc().toIso8601String(),
        'batteryVoltage': batteryVoltage,
        'chargeCurrent': chargeCurrent,
        'pvVoltage': pvVoltage,
        'pvCurrent': pvCurrent,
        'pvPower': pvPower,
        'loadVoltage': loadVoltage,
        'loadCurrent': loadCurrent,
        'loadPower': loadPower,
        'controllerTemperature': controllerTemperature,
        'batteryTemperature': batteryTemperature,
        'soc': soc,
        'solarTodayWh': solarTodayWh,
        'solarTotalWh': solarTotalWh,
        'loadTodayWh': loadTodayWh,
        'loadTotalWh': loadTotalWh,
        'batteryChargeTotalWh': batteryChargeTotalWh,
        'auxiliaryBatteryVoltage': auxiliaryBatteryVoltage,
        'auxiliaryChargeCurrent': auxiliaryChargeCurrent,
        'auxiliaryChargeTotalWh': auxiliaryChargeTotalWh,
        'loadEnabled': loadEnabled,
        'stage': stage,
        'alarms': alarms,
        'raw': raw,
      };
  factory MpptSample.fromJson(Map<String, dynamic> j) {
    double? n(String key) => (j[key] as num?)?.toDouble();
    return MpptSample(
        time: DateTime.parse(j['time'] as String),
        batteryVoltage: n('batteryVoltage')!,
        chargeCurrent: n('chargeCurrent'),
        pvVoltage: n('pvVoltage'),
        pvCurrent: n('pvCurrent'),
        pvPower: n('pvPower'),
        loadVoltage: n('loadVoltage'),
        loadCurrent: n('loadCurrent'),
        loadPower: n('loadPower'),
        controllerTemperature: n('controllerTemperature'),
        batteryTemperature: n('batteryTemperature'),
        soc: n('soc'),
        solarTodayWh: n('solarTodayWh'),
        solarTotalWh: n('solarTotalWh'),
        loadTodayWh: n('loadTodayWh'),
        loadTotalWh: n('loadTotalWh'),
        batteryChargeTotalWh: n('batteryChargeTotalWh'),
        auxiliaryBatteryVoltage: n('auxiliaryBatteryVoltage'),
        auxiliaryChargeCurrent: n('auxiliaryChargeCurrent'),
        auxiliaryChargeTotalWh: n('auxiliaryChargeTotalWh'),
        loadEnabled: j['loadEnabled'] as bool?,
        stage: j['stage'] as String,
        alarms: (j['alarms'] as List).cast<String>(),
        raw: (j['raw'] as Map).cast<String, Object?>());
  }
}

class EnergyComparison {
  final double voltageDifference, controllerOutputW, batteryNetW, otherBalanceW;
  final bool voltageMismatch;
  const EnergyComparison._(this.voltageDifference, this.controllerOutputW,
      this.batteryNetW, this.otherBalanceW, this.voltageMismatch);

  /// Requires user-confirmed wiring, real fresh sources, and contemporaneous reads.
  static EnergyComparison? compare(
      {required BatterySample? battery,
      required bool batteryFresh,
      required bool batteryDemo,
      required MpptSample? mppt,
      required bool mpptFresh,
      required bool linked,
      MpptBatteryPort port = MpptBatteryPort.primary,
      bool portConfirmed = false,
      DateTime? now}) {
    if (!linked ||
        battery == null ||
        mppt == null ||
        !batteryFresh ||
        !mpptFresh ||
        batteryDemo ||
        (mppt.hasAuxiliaryOutput && !portConfirmed)) return null;
    final voltage = port == MpptBatteryPort.primary
        ? mppt.batteryVoltage
        : mppt.auxiliaryBatteryVoltage;
    final current = port == MpptBatteryPort.primary
        ? mppt.chargeCurrent
        : mppt.auxiliaryChargeCurrent;
    if (voltage == null || voltage <= 0 || current == null) return null;
    final at = now ?? DateTime.now();
    if (at.difference(battery.time).isNegative ||
        at.difference(mppt.time).isNegative ||
        battery.time.difference(mppt.time).abs() >
            const Duration(seconds: 15)) {
      return null;
    }
    final delta = (battery.voltage - voltage).abs();
    final output = voltage * current;
    final net = battery.voltage * battery.current;
    return EnergyComparison._(delta, output, net, output - net,
        delta > max(0.5, battery.voltage * .03));
  }
}
