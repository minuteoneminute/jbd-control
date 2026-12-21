import 'dart:math';
import 'protocol.dart';

class CurrentAverage {
  final double current;
  final Duration coverage;
  final DateTime measuredAt;
  const CurrentAverage(this.current, this.coverage, this.measuredAt);
}

/// A separate window per live connection. Never mixes charging and discharging.
class RecentCurrentWindow {
  static const window = Duration(minutes: 1);
  final _samples = <BatterySample>[];
  void clear() => _samples.clear();

  void add(BatterySample value,
      {Duration maxGap = const Duration(seconds: 90)}) {
    if (!value.current.isFinite || value.current.abs() <= .1) {
      clear();
      return;
    }
    if (_samples.isNotEmpty) {
      final previous = _samples.last;
      if (value.time == previous.time) return;
      if (value.time.isBefore(previous.time) ||
          value.time.difference(previous.time) > maxGap ||
          value.current.sign != previous.current.sign) clear();
    }
    _samples.add(value);
    final cutoff = value.time.subtract(window);
    // Keep one point before the boundary to clip the first interval correctly.
    while (_samples.length > 2 && !_samples[1].time.isAfter(cutoff)) {
      _samples.removeAt(0);
    }
    // Also bound pathological input rates; normal BLE sampling is >= 10 s.
    if (_samples.length > 120) _samples.removeAt(0);
  }

  CurrentAverage? get value {
    if (_samples.isEmpty) return null;
    final latest = _samples.last;
    if (_samples.length == 1) {
      return CurrentAverage(latest.current, Duration.zero, latest.time);
    }
    final cutoff = latest.time.subtract(window).microsecondsSinceEpoch;
    var integral = 0.0, elapsed = 0;
    for (var i = 1; i < _samples.length; i++) {
      final a = _samples[i - 1], b = _samples[i];
      final at = a.time.microsecondsSinceEpoch;
      final bt = b.time.microsecondsSinceEpoch;
      final start = max(at, cutoff);
      if (bt <= start) continue;
      final fraction = (start - at) / (bt - at);
      final startCurrent = a.current + (b.current - a.current) * fraction;
      integral += (startCurrent + b.current) / 2 * (bt - start);
      elapsed += bt - start;
    }
    return CurrentAverage(elapsed == 0 ? latest.current : integral / elapsed,
        Duration(microseconds: elapsed), latest.time);
  }
}
