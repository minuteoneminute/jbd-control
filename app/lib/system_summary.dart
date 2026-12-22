import 'dart:math' as math;
import 'protocol.dart';
import 'mppt_models.dart';

/// One explicitly wired system. Every linked source must have a valid,
/// contemporaneous reading before its outputs can be combined.
class SystemSolarSource {
  final String id;
  final MpptSample sample;
  final bool fresh;
  final MpptBatteryPort? port;
  const SystemSolarSource(this.id, this.sample, this.fresh, this.port);
}

class SystemSnapshot {
  final bool simulated;
  final DateTime time;
  final double solarW, solarA, batteryW, batteryA;
  final int sourceCount;
  const SystemSnapshot._(this.time, this.solarW, this.solarA, this.batteryW,
      this.batteryA, this.sourceCount)
      : simulated = false;

  /// Only the isolated demo creates this; real combining still rejects demo BMS.
  const SystemSnapshot.simulated(
      {required this.time,
      required this.solarW,
      required this.solarA,
      required this.batteryW,
      required this.batteryA})
      : sourceCount = 1,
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
    return SystemSnapshot._(time, watts, amps,
        battery.voltage * battery.current, battery.current, sources.length);
  }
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
  SystemEnergySession(this.identity);

  void pause({DateTime? at}) {
    _previous = null;
    _resumeAfter = at ?? DateTime.now();
  }

  void add(SystemSnapshot value,
      {Duration maxGap = const Duration(seconds: 30)}) {
    if (_resumeAfter != null && value.time.isBefore(_resumeAfter!)) return;
    started ??= value.time;
    final old = _previous;
    if (old != null && !value.time.isAfter(old.time)) return;
    _previous = value;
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
