import 'dart:convert';

class ConfigSnapshot {
  final int id, cellCount, chemistry;
  final String device, model, kind;
  final DateTime time;
  final Map<int, int> values;
  ConfigSnapshot(
      {required this.id,
      required this.device,
      required this.model,
      required this.cellCount,
      required this.chemistry,
      required this.kind,
      required this.time,
      required Map<int, int> values})
      : values = Map.unmodifiable(values);
  Map<String, Object> toJson() => {
        'id': id,
        'device': device,
        'model': model,
        'cellCount': cellCount,
        'chemistry': chemistry,
        'kind': kind,
        'time': time.toIso8601String(),
        'values': values.map((k, v) => MapEntry(k.toString(), v)),
      };
  factory ConfigSnapshot.row(Map<String, Object?> row) => ConfigSnapshot(
        id: row['id'] as int,
        device: row['device'] as String,
        model: row['model'] as String,
        cellCount: row['cells'] as int,
        chemistry: row['chemistry'] as int,
        kind: row['kind'] as String,
        time: DateTime.fromMillisecondsSinceEpoch(row['time'] as int),
        values: (jsonDecode(row['data'] as String) as Map<String, dynamic>)
            .map((k, v) => MapEntry(int.parse(k), v as int)),
      );
}
