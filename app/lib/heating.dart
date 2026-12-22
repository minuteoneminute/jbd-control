import 'protocol.dart';

enum HeatingMode {
  automatic,
  present,
  absent;

  String get label => switch (this) {
        automatic => 'Automat',
        present => 'Cu încălzire',
        absent => 'Fără încălzire',
      };
}

enum HeatingState { active, inactive, unavailable }

/// Local display configuration. A zero flag alone does not establish support.
class HeatingProfile {
  final HeatingMode mode;
  final bool reportingObserved;
  const HeatingProfile(
      {this.mode = HeatingMode.automatic, this.reportingObserved = false});

  HeatingState? stateFor(BatterySample? sample) {
    if ((sample != null && sample.sourceProtocol != 'jbd') ||
        mode == HeatingMode.absent ||
        (mode == HeatingMode.automatic && !reportingObserved)) return null;
    if (!reportingObserved || sample == null) return HeatingState.unavailable;
    return sample.heatingActive ? HeatingState.active : HeatingState.inactive;
  }

  Map<String, Object> toJson() =>
      {'mode': mode.name, 'reportingObserved': reportingObserved};

  factory HeatingProfile.fromJson(Object? value) {
    if (value is! Map) return const HeatingProfile();
    return HeatingProfile(
        mode: HeatingMode.values
                .where((m) => m.name == value['mode'])
                .firstOrNull ??
            HeatingMode.automatic,
        reportingObserved: value['reportingObserved'] == true);
  }
}
