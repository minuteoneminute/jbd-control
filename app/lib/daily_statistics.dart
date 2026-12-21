import 'dart:math';
import 'protocol.dart';
import 'reading_schedule.dart';

/// Estimates from consecutive observations, never across an unobserved gap.
class DailyStatistics {
  final DateTime day;
  int samples = 0;
  double chargeWh = 0, dischargeWh = 0, chargeAh = 0, dischargeAh = 0;
  double coveredSeconds = 0;
  double? minVoltage, maxVoltage, minTemperature, maxTemperature;
  double? minCell, maxCell;
  DailyStatistics(this.day);

  void _observe(BatterySample s) {
    samples++;
    minVoltage = min(minVoltage ?? s.voltage, s.voltage);
    maxVoltage = max(maxVoltage ?? s.voltage, s.voltage);
    for (final t in s.temperatures.where((v) => v.isFinite)) {
      minTemperature = min(minTemperature ?? t, t);
      maxTemperature = max(maxTemperature ?? t, t);
    }
    for (final v in s.cells.where((v) => v.isFinite)) {
      minCell = min(minCell ?? v, v);
      maxCell = max(maxCell ?? v, v);
    }
  }

  static DateTime _day(DateTime t) => t.isUtc
      ? DateTime.utc(t.year, t.month, t.day)
      : DateTime(t.year, t.month, t.day);

  /// Input timestamps are converted to the phone's local day by the caller.
  /// Accommodates 180-second scheduled reads without bridging longer gaps.
  static List<DailyStatistics> calculate(Iterable<BatterySample> values,
      {Duration maxGap = ReadingSchedule.historyMaxGap}) {
    final ordered = <int, BatterySample>{
      for (final s in values)
        if (s.voltage.isFinite && s.current.isFinite)
          s.time.microsecondsSinceEpoch: s
    }.values.toList()
      ..sort((a, b) => a.time.compareTo(b.time));
    final days = <DateTime, DailyStatistics>{};
    DailyStatistics bucket(DateTime time) =>
        days.putIfAbsent(_day(time), () => DailyStatistics(_day(time)));
    for (final s in ordered) {
      bucket(s.time)._observe(s);
    }
    for (var i = 1; i < ordered.length; i++) {
      final a = ordered[i - 1], b = ordered[i];
      final micros = b.time.difference(a.time).inMicroseconds;
      if (micros <= 0 || micros > maxGap.inMicroseconds) continue;
      var start = a.time;
      while (start.isBefore(b.time)) {
        final midnight = start.isUtc
            ? DateTime.utc(start.year, start.month, start.day + 1)
            : DateTime(start.year, start.month, start.day + 1);
        final end = b.time.isBefore(midnight) ? b.time : midnight;
        final f0 = start.difference(a.time).inMicroseconds / micros;
        final f1 = end.difference(a.time).inMicroseconds / micros;
        double at(double x, double y, double f) => x + (y - x) * f;
        final seconds = end.difference(start).inMicroseconds / 1000000;
        final d = bucket(start);
        final wh = _areas(
            at(a.power, b.power, f0), at(a.power, b.power, f1), seconds / 3600);
        final ah = _areas(at(a.current, b.current, f0),
            at(a.current, b.current, f1), seconds / 3600);
        d.chargeWh += wh.$1;
        d.dischargeWh += wh.$2;
        d.chargeAh += ah.$1;
        d.dischargeAh += ah.$2;
        d.coveredSeconds += seconds;
        start = end;
      }
    }
    return days.values.toList()..sort((a, b) => b.day.compareTo(a.day));
  }

  // Integrate positive and negative lobes separately when the sign changes.
  static (double, double) _areas(double a, double b, double hours) {
    if (a >= 0 && b >= 0) return ((a + b) * hours / 2, 0);
    if (a <= 0 && b <= 0) return (0, -(a + b) * hours / 2);
    final fraction = a.abs() / (a.abs() + b.abs());
    final first = a.abs() * hours * fraction / 2;
    final second = b.abs() * hours * (1 - fraction) / 2;
    return a > 0 ? (first, second) : (second, first);
  }
}
