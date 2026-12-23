enum ControllerKind {
  solar('MPPT'),
  dcDc('DC-DC'),
  hybrid('DC-DC + MPPT');

  final String label;
  const ControllerKind(this.label);
  bool get hasSolar => this != dcDc;
}

/// User-entered equipment data, never a source of live telemetry or BLE writes.
class MpptSpecifications {
  final String name;
  final double chargeAmps, systemVoltage;
  final double? maxPvVoltage, dcDcAmps;
  final ControllerKind kind;
  final double? maxPvWatts;
  const MpptSpecifications(
      {required this.name,
      required this.chargeAmps,
      this.maxPvVoltage,
      this.kind = ControllerKind.solar,
      this.dcDcAmps,
      this.systemVoltage = 12,
      this.maxPvWatts});

  void validate() {
    if (name.trim().isEmpty ||
        name.length > 80 ||
        [
          chargeAmps,
          if (maxPvVoltage != null) maxPvVoltage!,
          if (dcDcAmps != null) dcDcAmps!,
          systemVoltage,
          if (maxPvWatts != null) maxPvWatts!
        ].any((v) => !v.isFinite || v <= 0) ||
        chargeAmps > 1000 ||
        (kind.hasSolar && maxPvVoltage == null) ||
        (maxPvVoltage ?? 0) > 2000 ||
        (dcDcAmps ?? 0) > 1000 ||
        systemVoltage > 200 ||
        (maxPvWatts ?? 0) > 1000000) {
      throw const FormatException('Verifică parametrii controlerului.');
    }
  }

  Map<String, Object?> toJson() => {
        'name': name,
        'chargeAmps': chargeAmps,
        'maxPvVoltage': maxPvVoltage,
        'systemVoltage': systemVoltage,
        'kind': kind.name,
        'dcDcAmps': dcDcAmps,
        'maxPvWatts': maxPvWatts
      };
  factory MpptSpecifications.fromJson(Map<String, dynamic> j) {
    final value = MpptSpecifications(
        name: j['name'] as String,
        chargeAmps: (j['chargeAmps'] as num).toDouble(),
        maxPvVoltage: (j['maxPvVoltage'] as num?)?.toDouble(),
        kind: ControllerKind.values
                .where((k) => k.name == j['kind'])
                .firstOrNull ??
            ControllerKind.solar,
        dcDcAmps: (j['dcDcAmps'] as num?)?.toDouble(),
        systemVoltage: (j['systemVoltage'] as num).toDouble(),
        maxPvWatts: (j['maxPvWatts'] as num?)?.toDouble());
    value.validate();
    return value;
  }
}

/// Identical panels in equal series strings connected in parallel.
class SolarArray {
  final String name;
  final double panelWatts;
  final double? vmp, imp, voc, isc;
  final int series, parallel;
  const SolarArray(
      {required this.name,
      required this.panelWatts,
      this.vmp,
      this.imp,
      this.voc,
      this.isc,
      this.series = 1,
      this.parallel = 1});
  int get count => series * parallel;
  double get totalWatts => panelWatts * count;
  double? get totalVmp => vmp == null ? null : vmp! * series;
  double? get totalVoc => voc == null ? null : voc! * series;
  double? get totalImp => imp == null ? null : imp! * parallel;
  double? get totalIsc => isc == null ? null : isc! * parallel;
  String get summary => '$count ${count == 1 ? 'panou' : 'panouri'} · '
      '${totalWatts.toStringAsFixed(0)} Wp · ${series}S × ${parallel}P';
  void validate() {
    if (name.trim().isEmpty ||
        name.length > 80 ||
        !panelWatts.isFinite ||
        panelWatts <= 0 ||
        panelWatts > 5000 ||
        series < 1 ||
        series > 100 ||
        parallel < 1 ||
        parallel > 100 ||
        [vmp, imp, voc, isc]
            .whereType<double>()
            .any((v) => !v.isFinite || v <= 0 || v > 2000) ||
        (vmp != null && voc != null && vmp! >= voc!) ||
        (imp != null && isc != null && imp! > isc!)) {
      throw const FormatException(
          'Verifică valorile panoului: Voc trebuie să fie mai mare decât Vmp, iar Isc cel puțin egal cu Imp.');
    }
  }

  List<String> notices(MpptSpecifications? controller) => [
        if (controller != null &&
            controller.kind.hasSolar &&
            controller.maxPvVoltage != null &&
            totalVoc != null &&
            totalVoc! >= controller.maxPvVoltage!)
          'Voc total atinge sau depășește limita controlerului (${controller.maxPvVoltage!.toStringAsFixed(0)} V).',
        if (controller?.maxPvWatts != null &&
            totalWatts > controller!.maxPvWatts!)
          'Puterea instalată depășește valoarea declarată pentru acest controler la ${controller.systemVoltage.toStringAsFixed(0)} V.',
      ];
  Map<String, Object?> toJson() => {
        'name': name,
        'panelWatts': panelWatts,
        'vmp': vmp,
        'imp': imp,
        'voc': voc,
        'isc': isc,
        'series': series,
        'parallel': parallel
      };
  factory SolarArray.fromJson(Map<String, dynamic> j) {
    double? n(String k) => (j[k] as num?)?.toDouble();
    final value = SolarArray(
        name: j['name'] as String,
        panelWatts: n('panelWatts')!,
        vmp: n('vmp'),
        imp: n('imp'),
        voc: n('voc'),
        isc: n('isc'),
        series: j['series'] as int,
        parallel: j['parallel'] as int);
    value.validate();
    return value;
  }
}
