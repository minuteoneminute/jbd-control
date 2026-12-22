import 'protocol.dart';

/// Summaries use validated observations only, never raw or failed responses.
Map<String, dynamic> summarizeObservations(List<Map<String, dynamic>> values) {
  final samples = <BatterySample>[];
  for (final value in values) {
    if (value['status'] != 'received' || value['sample'] is! Map) continue;
    samples.add(BatterySample.fromJson(
        Map<String, dynamic>.from(value['sample'] as Map)));
  }
  Map<String, num>? range(Iterable<num> values) {
    final list = values.where((v) => v.isFinite).toList()..sort();
    return list.isEmpty ? null : {'min': list.first, 'max': list.last};
  }

  final flows = <String, int>{'rest': 0, 'charging': 0, 'discharging': 0};
  for (final sample in samples) {
    flows[reportedFlow(sample)] = flows[reportedFlow(sample)]! + 1;
  }
  return {
    'received': samples.length,
    'failed': values.where((v) => v['status'] == 'failed').length,
    'reportedFlowCounts': flows,
    'missingFlowCoverage': [
      for (final flow in flows.entries)
        if (flow.value == 0) flow.key,
    ],
    'ranges': {
      'voltageV': range(samples.map((s) => s.voltage)),
      'currentA': range(samples.map((s) => s.current)),
      'socPercent': range(samples.map((s) => s.soc)),
      'remainingAh': range(samples.map((s) => s.remaining)),
      'capacityAh': range(samples.map((s) => s.capacity)),
      'batteryTemperatureC': range(samples.expand((s) => s.temperatures)),
      'cellsV': range(samples.expand((s) => s.cells)),
    },
    'cellCounts': samples.map((s) => s.cellCount).toSet().toList(),
    'batterySensorCounts':
        samples.map((s) => s.temperatures.length).toSet().toList(),
    'cellRangesV': [
      for (var index = 0;
          samples.isNotEmpty && index < samples.first.cells.length;
          index++)
        {
          'cell': index + 1,
          ...?range(samples
              .where((s) => s.cells.length > index)
              .map((s) => s.cells[index])),
        },
    ],
    'observedAlarms': samples.expand((s) => s.alarms).toSet().toList(),
    'chargeMosStates': samples.map((s) => s.chargingEnabled).toSet().toList(),
    'dischargeMosStates':
        samples.map((s) => s.dischargingEnabled).toSet().toList(),
    'heatingActiveObserved': samples.any((s) => s.heatingActive),
    'note':
        'Sensul curentului este cel raportat de protocol; nu este verificat '
            'cu un instrument extern. Lipsa unui regim în test nu dovedește o '
            'limitare a bateriei. Comenzile MOS și scrierile nu sunt testate.',
  };
}

String reportedFlow(BatterySample sample) => sample.current > 0.1
    ? 'charging'
    : sample.current < -0.1
        ? 'discharging'
        : 'rest';
