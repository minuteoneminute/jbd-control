import 'dart:math' as math;
import 'protocol.dart';
import 'mppt_models.dart';
import 'solar_configuration.dart';

/// One explicitly wired system. Every linked source must have a valid,
/// contemporaneous reading before its outputs can be combined.
class SystemSolarSource {
  final String id;
  final MpptSample sample;
  final bool fresh;
  final MpptBatteryPort? port;
  final ControllerKind kind;
  const SystemSolarSource(this.id, this.sample, this.fresh, this.port,
      {this.kind = ControllerKind.solar});
}

class SystemSnapshot {
  final bool simulated;
  final DateTime time;
  final double solarW, solarA, batteryW, batteryA;
  final int sourceCount;
  final bool closelyTimed, hasSolarInput, hasDcDc;
  const SystemSnapshot._(
      this.time,
      this.solarW,
      this.solarA,
      this.batteryW,
      this.batteryA,
      this.sourceCount,
      this.closelyTimed,
      this.hasSolarInput,
      this.hasDcDc)
      : simulated = false;

  /// Only the isolated demo creates this; real combining still rejects demo BMS.
  const SystemSnapshot.simulated(
      {required this.time,
      required this.solarW,
      required this.solarA,
      required this.batteryW,
      required this.batteryA,
      this.hasSolarInput = true,
      this.hasDcDc = false})
      : sourceCount = 1,
        closelyTimed = true,
        simulated = true;

  static SystemSnapshot? combine(
      {required BatterySample? battery,
      required bool batteryFresh,
      required bool demo,
      required List<SystemSolarSource> sources}) {
    if (battery == null ||
        sources.isEmpty ||
        sources.map((s) => s.id).toSet().length != sources.length) return null;
    var watts = 0.0, amps = 0.0;
    var time = battery.time;
    for (final source in sources) {
      final compared = EnergyComparison.compare(
          battery: battery,
          batteryFresh: batteryFresh,
          batteryDemo: demo,
          mppt: source.sample,
          mpptFresh: source.fresh,
          linked: true,
          port: source.port ?? MpptBatteryPort.primary,
          portConfirmed: source.port != null);
      if (compared == null || compared.voltageMismatch) return null;
      watts += compared.controllerOutputW;
      amps += (source.port == MpptBatteryPort.auxiliary
          ? source.sample.auxiliaryChargeCurrent
          : source.sample.chargeCurrent)!;
      if (source.sample.time.isBefore(time)) time = source.sample.time;
    }
    return SystemSnapshot._(
        time,
        watts,
        amps,
        battery.voltage * battery.current,
        battery.current,
        sources.length,
        sources.every((s) =>
            s.sample.time.difference(battery.time).abs() <=
            const Duration(seconds: 3)),
        sources.any((s) => s.kind.hasSolar),
        sources.any((s) => s.kind != ControllerKind.solar));
  }

  /// A positive residual is a minimum unmetered contribution, not charger identity.
  /// Use current at the same battery side, never PV input power.
  AdditionalInputEstimate? get additionalCandidate {
    if (!closelyTimed ||
        ![solarA, solarW, batteryA, batteryW].every((v) => v.isFinite) ||
        solarA < 0 ||
        batteryA <= 0 ||
        batteryW <= 0) return null;
    final difference = batteryA - solarA;
    final tolerance =
        math.max(1.0, math.max(batteryA.abs(), solarA.abs()) * .10);
    if (difference <= tolerance) return null;
    return AdditionalInputEstimate(
        difference, difference * batteryW / batteryA);
  }
}

class AdditionalInputEstimate {
  final double amps, watts;
  const AdditionalInputEstimate(this.amps, this.watts);
}

/// Estimates only observed connected intervals, never fills disconnection gaps.
/// No claim is made that net battery charging came exclusively from solar.
class SystemEnergySession {
  final String identity;
  DateTime? started;
  SystemSnapshot? _previous;
  DateTime? _resumeAfter;
  double solarWh = 0, batteryInWh = 0, batteryInAh = 0;
  Duration observed = Duration.zero;
  DateTime? _additionalSince;
  int _additionalReads = 0;
  AdditionalInputEstimate? additionalInput;

  void _clearAdditional() {
    _additionalSince = null;
    _additionalReads = 0;
    additionalInput = null;
  }

  SystemEnergySession(this.identity);

  void pause({DateTime? at}) {
    _previous = null;
    _clearAdditional();
    _resumeAfter = at ?? DateTime.now();
  }

  void add(SystemSnapshot value,
      {Duration maxGap = const Duration(seconds: 30)}) {
    if (_resumeAfter != null && value.time.isBefore(_resumeAfter!)) return;
    started ??= value.time;
    final candidate = value.additionalCandidate;
    if (candidate == null) _clearAdditional();
    final old = _previous;
    if (old != null && !value.time.isAfter(old.time)) return;
    _previous = value;
    if (candidate == null ||
        old != null && value.time.difference(old.time) > maxGap) {
      _clearAdditional();
    }
    if (candidate != null) {
      _additionalSince ??= value.time;
      _additionalReads++;
      if (_additionalReads >= 3 &&
          value.time.difference(_additionalSince!) >=
              const Duration(seconds: 6)) {
        additionalInput = candidate;
      }
    }
    if (old == null) return;
    final elapsed = value.time.difference(old.time);
    if (elapsed > maxGap) return;
    final hours = elapsed.inMicroseconds / Duration.microsecondsPerHour;
    solarWh += _positiveArea(old.solarW, value.solarW) * hours;
    batteryInWh += _positiveArea(old.batteryW, value.batteryW) * hours;
    batteryInAh += _positiveArea(old.batteryA, value.batteryA) * hours;
    observed += elapsed;
  }

  static double _positiveArea(double a, double b) {
    if (a >= 0 && b >= 0) return (a + b) / 2;
    if (a <= 0 && b <= 0) return 0;
    final positive = math.max(a, b);
    return positive * positive / (2 * (a - b).abs());
  }
}
