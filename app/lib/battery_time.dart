import 'protocol.dart';

enum BatteryTimeState {
  available,
  inactive,
  stale,
  invalid,
  lowCurrent,
  tooLong
}

class BatteryTimeEstimate {
  final BatteryTimeState state;
  final Duration? duration;
  const BatteryTimeEstimate(this.state, [this.duration]);

  String get label {
    final value = duration;
    if (value == null) return '—';
    if (value == Duration.zero) return '0 min';
    if (value.inMinutes == 0) return '< 1 min';
    final minutes = (value.inSeconds / 60).ceil();
    final hours = minutes ~/ 60, rest = minutes % 60;
    return '≈ ${hours == 0 ? '' : '$hours h '}${rest == 0 ? '' : '$rest min'}'
        .trim();
  }

  String explanation({required bool charging}) => switch (state) {
        BatteryTimeState.available => 'La curentul actual',
        BatteryTimeState.inactive => charging
            ? 'Disponibil în timpul încărcării'
            : 'Disponibil în timpul descărcării',
        BatteryTimeState.stale => 'Necesită o citire recentă',
        BatteryTimeState.invalid => 'Capacitate sau curent indisponibil',
        BatteryTimeState.lowCurrent => 'Repaus sau curent prea mic',
        BatteryTimeState.tooLong => 'Peste 999 h; estimare imprecisă',
      };
}

class BatteryTimes {
  final BatteryTimeEstimate charging, discharging;
  const BatteryTimes(this.charging, this.discharging);

  factory BatteryTimes.calculate(BatterySample sample, {required bool fresh}) {
    BatteryTimes unavailable(BatteryTimeState state) =>
        BatteryTimes(BatteryTimeEstimate(state), BatteryTimeEstimate(state));
    if (!fresh) return unavailable(BatteryTimeState.stale);
    if (!sample.current.isFinite ||
        !sample.capacity.isFinite ||
        !sample.remaining.isFinite ||
        sample.capacity <= 0 ||
        sample.remaining < 0 ||
        sample.remaining > sample.capacity) {
      return unavailable(BatteryTimeState.invalid);
    }
    // The JBD current is positive while charging and negative while discharging.
    // Near zero, sensor resolution/noise makes an ETA misleading.
    if (sample.current.abs() <= .1) {
      return unavailable(BatteryTimeState.lowCurrent);
    }
    BatteryTimeEstimate estimate(double ampHours) {
      final hours = ampHours / sample.current.abs();
      if (!hours.isFinite || hours > 999) {
        return const BatteryTimeEstimate(BatteryTimeState.tooLong);
      }
      // Round to seconds so floating point noise at an exact minute does not
      // add a whole minute to the displayed ETA. Keep positive subsecond ETAs.
      final seconds = (hours * 3600).round();
      return BatteryTimeEstimate(BatteryTimeState.available,
          Duration(seconds: ampHours > 0 && seconds == 0 ? 1 : seconds));
    }

    const inactive = BatteryTimeEstimate(BatteryTimeState.inactive);
    return sample.current > 0
        ? BatteryTimes(estimate(sample.capacity - sample.remaining), inactive)
        : BatteryTimes(inactive, estimate(sample.remaining));
  }
}
