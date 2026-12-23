import 'mppt_models.dart';
import 'solar_configuration.dart';

enum CatalogBluetooth {
  included('Bluetooth inclus'),
  optional('Modul Bluetooth necesar'),
  none('Configurare fără date live');

  final String label;
  const CatalogBluetooth(this.label);
}

/// Product specifications are independent of protocol support. Every live device
/// still has to pass the existing read-only Bluetooth identification.
class MpptCatalogEntry {
  final String id, name, sourcePath;
  final double amps;
  final double? maxPvV;
  final List<double> voltages;
  final Map<int, double> pvWatts;
  final CatalogBluetooth bluetooth;
  final MpptModel? model;
  final ControllerKind kind;
  final double? dcDcAmps;
  const MpptCatalogEntry(this.id, this.name, this.sourcePath, this.amps,
      this.maxPvV, this.voltages, this.pvWatts, this.bluetooth,
      {this.model, this.kind = ControllerKind.solar, this.dcDcAmps});
  String get source => 'https://www.ronicenergy.com/cumpara/$sourcePath';
  MpptSpecifications specifications(double voltage) => MpptSpecifications(
      name: name,
      kind: kind,
      dcDcAmps: dcDcAmps,
      chargeAmps: amps,
      maxPvVoltage: maxPvV,
      systemVoltage: voltage,
      maxPvWatts: pvWatts[voltage]);
  String get summary => kind == ControllerKind.dcDc
      ? '${amps.toStringAsFixed(0)} A · ${voltages.map((v) => v.toStringAsFixed(0)).join('/')} V · DC-DC'
      : '${amps.toStringAsFixed(0)} A · '
          '${maxPvV!.toStringAsFixed(0)} V solar · ${voltages.map((v) => v.toStringAsFixed(v % 1 == 0 ? 0 : 1)).join('/')} V';
}

// Complete controller category reviewed on 2026-12-23. See docs/MPPT_CATALOG.md.
const mpptCatalog = <MpptCatalogEntry>[
  MpptCatalogEntry(
      'b2b121230',
      'RONIC B2B121230',
      'incarcator-dc-dc-12v%E2%80%9312v-30a-model-ronic-b2b121230-409',
      30,
      null,
      [12],
      {},
      CatalogBluetooth.optional,
      kind: ControllerKind.dcDc,
      dcDcAmps: 30,
      model: MpptModel.b2b121230),
  MpptCatalogEntry(
      'b2b1260',
      'RONIC B2B1260',
      'incarcator-dc-dc-12v%E2%80%9312v-60a-model-ronic-b2b1260-410',
      60,
      null,
      [12],
      {},
      CatalogBluetooth.optional,
      kind: ControllerKind.dcDc,
      dcDcAmps: 60,
      model: MpptModel.b2b1260),
  MpptCatalogEntry(
      'win2075',
      'RONIC WIN2075-K',
      'controler-regulator-incarcare-solara-ronic-win2075-k-bluetooth-inclus-464',
      20,
      75,
      [12, 24],
      {12: 260, 24: 520},
      CatalogBluetooth.included,
      model: MpptModel.win2075K),
  MpptCatalogEntry(
      'win40100',
      'RONIC WIN40100-K',
      'controler-regulator-incarcare-solara-ronic-win40100-k-bluetooth-inclus-595',
      40,
      95,
      [12, 24],
      {12: 520, 24: 1040},
      CatalogBluetooth.included,
      model: MpptModel.win40100K),
  MpptCatalogEntry(
      'win60100',
      'RONIC WIN60100-K',
      'controler-regulator-incarcare-solara-ronic-win60100-k-bluetooth-inclus-596',
      60,
      100,
      [12, 24],
      {12: 800, 24: 1600},
      CatalogBluetooth.included,
      model: MpptModel.win60100K),
  MpptCatalogEntry(
      'ms2420',
      'RONIC MS2420N',
      'controler-incarcare-solara-mppt-ms2420n-bluetooth-inclus-100v-20a-12-411',
      20,
      100,
      [12, 24],
      {12: 300, 24: 600},
      CatalogBluetooth.included,
      model: MpptModel.ms2420N),
  MpptCatalogEntry(
      'ms2440',
      'RONIC MS2440N',
      'controler-incarcare-solara-mppt-ronic-ms2440n-bluetooth-inclus-100v-412',
      40,
      100,
      [12, 24],
      {12: 600, 24: 1200},
      CatalogBluetooth.included),
  MpptCatalogEntry(
      '1050',
      'RONIC MPPT1050-BT',
      'controler-regulator-incarcare-solara-mppt1050-bt-bluetooth-inclus-45v-463',
      10,
      45,
      [12],
      {12: 130},
      CatalogBluetooth.included),
  MpptCatalogEntry(
      '5025',
      'RONIC MPPT5025A-DUO-BT',
      'controler-regulator-incarcare-solara-ronic-mppt5025a-duo-bt-399',
      25,
      50,
      [12],
      {12: 350},
      CatalogBluetooth.optional,
      model: MpptModel.mppt5025Duo),
  MpptCatalogEntry(
      '5030',
      'RONIC MPPT5030-DUO',
      'controler-regulator-incarcare-solara-ronic-mppt5030-duo-405',
      30,
      50,
      [12, 24],
      {12: 390, 24: 780},
      CatalogBluetooth.optional,
      model: MpptModel.mppt5030Duo),
  MpptCatalogEntry(
      'bs126030',
      'RONIC BS126030',
      'controler-regulator-incarcare-solara-mppt-incarcator-dc-dc-ronic-406',
      30,
      50,
      [12],
      {12: 430},
      CatalogBluetooth.optional,
      kind: ControllerKind.hybrid,
      dcDcAmps: 60),
  MpptCatalogEntry(
      'm2430',
      'RONIC M2430ND',
      'incarcator-dual-dc-dc-controler-regulator-incarcare-solara-mppt-414',
      30,
      60,
      [12, 24],
      {12: 450, 24: 900},
      CatalogBluetooth.included,
      kind: ControllerKind.hybrid,
      dcDcAmps: 30),
  MpptCatalogEntry(
      'bl912',
      'RONIC BL-912',
      'controler-regulator-incarcare-solara-mppt-bl-912-396',
      20,
      50,
      [12, 24],
      {12: 250, 24: 250},
      CatalogBluetooth.none),
  MpptCatalogEntry(
      'mpj20',
      'RONIC MPJ2024-20A',
      'controler-regulator-incarcare-solara-mppt-ronic-mpj2024-20a-397',
      20,
      100,
      [12, 24],
      {12: 260, 24: 520},
      CatalogBluetooth.none),
  MpptCatalogEntry(
      'mpj40',
      'RONIC MPJ2024-40A',
      'controler-regulator-incarcare-solara-mppt-ronic-mpj2024-40a-398',
      40,
      100,
      [12, 24],
      {12: 520, 24: 1040},
      CatalogBluetooth.none),
  MpptCatalogEntry(
      'rs40',
      'RONIC RS48L40',
      'controler-regulator-incarcare-solara-ronic-rs48l40-40a-12-24-36-48-51-423',
      40,
      150,
      [12, 24, 36, 48, 51.2],
      {12: 560, 24: 1120, 36: 1680, 48: 2240},
      CatalogBluetooth.none),
  MpptCatalogEntry(
      'rs60',
      'RONIC RS48L60',
      'controler-regulator-incarcare-solara-ronic-rs48l60-60a-12-24-36-48-51-424',
      60,
      150,
      [12, 24, 36, 48, 51.2],
      {12: 840, 24: 1680, 36: 2520, 48: 3360},
      CatalogBluetooth.none),
  MpptCatalogEntry(
      'rs80',
      'RONIC RS48L80',
      'controler-regulator-incarcare-solara-ronic-rs48l80-80a-12-24-36-48-51-425',
      80,
      150,
      [12, 24, 36, 48, 51.2],
      {12: 1120, 24: 2240, 36: 3360, 48: 4480},
      CatalogBluetooth.none),
];

// Legacy non-Bluetooth entries remain available for decoding saved profiles only.
Iterable<MpptCatalogEntry> get bluetoothMpptCatalog =>
    mpptCatalog.where((e) => e.bluetooth != CatalogBluetooth.none);

class MpptSetup {
  final MpptSpecifications specifications;
  final String? catalogId;
  final MpptModel? model;
  final bool manual;
  const MpptSetup(this.specifications,
      {this.catalogId, this.model, this.manual = false});
}
