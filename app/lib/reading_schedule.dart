import 'dart:math';

abstract final class ReadingSchedule {
  static const intervals = [10, 30, 60, 180];
  static const defaultInterval = 10;

  // Old installations could save 2, 3 or 5 seconds. Never migrate to a
  // faster interval; retain supported values, including 60 and 180 seconds.
  static int migrate(int? saved) =>
      intervals.firstWhere((seconds) => seconds >= (saved ?? defaultInterval),
          orElse: () => intervals.last);

  static Duration freshness(int interval) =>
      Duration(seconds: min(210, max(12, interval * 3)));

  static Duration currentAverageGap(int interval) =>
      Duration(seconds: min(90, freshness(interval).inSeconds));

  // Allow the scheduled read plus a grace period before declaring it lost.
  static Duration connectionGrace(int interval) =>
      Duration(seconds: interval + max(5, interval ~/ 3));

  // Supports the longest scheduled interval with 30 seconds of tolerance.
  static const historyMaxGap = Duration(seconds: 210);
}
