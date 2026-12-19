import 'parameters.dart';

class ServiceIntervention {
  final String id, device, model, firmware, reason, status, result;
  final DateTime started;
  final DateTime? finished, restoredSnapshotTime;
  final int? restoredSnapshotId;
  final Map<int, int> before, requested;
  final Map<int, int>? actual;
  String get statusLabel => switch (status) {
        'verified' => 'Confirmată prin recitire',
        'failed' => 'Nereușită',
        'uncertain' => 'Scriere neconfirmată',
        _ => 'Începută; rezultat neconfirmat'
      };
  String formatWord(int id, int? value) {
    if (value == null) return 'neconfirmat';
    final p = parameters.where((p) => p.id == id).firstOrNull;
    if (p == null) return '$value';
    return '${p.decode(value, largeUnits: (before[29] ?? 0) & 0x1000 != 0).toStringAsFixed(p.decimals)} ${p.unit}';
  }

  ServiceIntervention({
    required this.id,
    required this.device,
    required this.model,
    required this.firmware,
    required this.reason,
    required this.started,
    required Map<int, int> before,
    required Map<int, int> requested,
    this.status = 'pending',
    this.result = '',
    this.finished,
    this.restoredSnapshotId,
    this.restoredSnapshotTime,
    Map<int, int>? actual,
  })  : before = Map.unmodifiable(before),
        requested = Map.unmodifiable(requested),
        actual = actual == null ? null : Map.unmodifiable(actual);

  ServiceIntervention complete(String status, String result,
          {Map<int, int>? actual}) =>
      ServiceIntervention(
          id: id,
          device: device,
          model: model,
          firmware: firmware,
          reason: reason,
          started: started,
          before: before,
          requested: requested,
          restoredSnapshotId: restoredSnapshotId,
          restoredSnapshotTime: restoredSnapshotTime,
          status: status,
          result: result,
          finished: DateTime.now(),
          actual: actual);

  Map<String, Object?> toJson() => {
        'id': id,
        'device': device,
        'model': model,
        'firmware': firmware,
        'reason': reason,
        'started': started.toIso8601String(),
        'finished': finished?.toIso8601String(),
        'status': status,
        'result': result,
        'restoredSnapshotId': restoredSnapshotId,
        'restoredSnapshotTime': restoredSnapshotTime?.toIso8601String(),
        'before': before.map((k, v) => MapEntry('$k', v)),
        'requested': requested.map((k, v) => MapEntry('$k', v)),
        'actual': actual?.map((k, v) => MapEntry('$k', v)),
      };
  factory ServiceIntervention.fromJson(Map<String, dynamic> j) {
    Map<int, int> words(String key) => (j[key] as Map)
        .map((k, v) => MapEntry(int.parse(k as String), v as int));
    return ServiceIntervention(
        id: j['id'],
        device: j['device'],
        model: j['model'],
        firmware: j['firmware'],
        reason: j['reason'],
        started: DateTime.parse(j['started']),
        finished: j['finished'] == null ? null : DateTime.parse(j['finished']),
        before: words('before'),
        requested: words('requested'),
        actual: j['actual'] == null ? null : words('actual'),
        status: j['status'],
        result: j['result'],
        restoredSnapshotId: j['restoredSnapshotId'],
        restoredSnapshotTime: j['restoredSnapshotTime'] == null
            ? null
            : DateTime.parse(j['restoredSnapshotTime']));
  }
}
