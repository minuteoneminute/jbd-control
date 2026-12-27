import 'dart:convert';

// JBD General Protocol V4 / V12. This checksum detects transmission errors;
// it is not an authentication mechanism.
class JbdFrame {
  final int register;
  final int status;
  final List<int> data;
  const JbdFrame(this.register, this.status, this.data);
}

class JbdProtocol {
  static List<int> request(int register,
      {List<int> data = const [], bool write = false}) {
    if (register < 0 ||
        register > 255 ||
        data.length > 255 ||
        data.any((v) => v < 0 || v > 255)) {
      throw ArgumentError('Comandă JBD invalidă');
    }
    final sum =
        (-(register + data.length + data.fold<int>(0, (a, b) => a + b))) &
            0xffff;
    return [
      0xdd,
      write ? 0x5a : 0xa5,
      register,
      data.length,
      ...data,
      sum >> 8,
      sum & 255,
      0x77
    ];
  }

  static List<int> mos({required bool charge, required bool discharge}) =>
      request(0xe1,
          write: true, data: [0, (charge ? 0 : 1) | (discharge ? 0 : 2)]);
  static int word(List<int> d, int at) => (d[at] << 8) | d[at + 1];
  static List<int> bytes(int value) => [(value >> 8) & 255, value & 255];
  static List<int> parameterRead(int start, int count) =>
      request(0xfa, data: [...bytes(start), count]);

  static Map<int, int> parameters(JbdFrame f, int start, int count) {
    if (f.register != 0xfa ||
        f.status != 0 ||
        f.data.length != 3 + count * 2 ||
        word(f.data, 0) != start ||
        f.data[2] != count) {
      throw const FormatException(
          'Răspunsul parametrilor nu corespunde cererii V12.');
    }
    return {for (var i = 0; i < count; i++) start + i: word(f.data, 3 + i * 2)};
  }

  static BatterySample basic(List<int> d, {DateTime? time}) {
    if (d.length < 23 ||
        d[22] > 32 ||
        d.length < 23 + d[22] * 2 ||
        d[21] == 0 ||
        d[21] > 32 ||
        d[19] > 100) {
      throw const FormatException(
          'Informații JBD incomplete sau incompatibile.');
    }
    var signed = word(d, 2);
    if (signed >= 32768) signed -= 65536;
    final factor = d[20] & 0x80 != 0 ? 0.1 : 0.01;
    final date = word(d, 10);
    final year = 2000 + (date >> 9), month = (date >> 5) & 15, day = date & 31;
    final parsed = DateTime(year, month, day);
    return BatterySample(
      time: time ?? DateTime.now(),
      voltage: word(d, 0) / 100,
      current: signed * factor,
      remaining: word(d, 4) * factor,
      capacity: word(d, 6) * factor,
      cycles: word(d, 8),
      soc: d[19],
      balance: word(d, 12) | (word(d, 14) << 16),
      protections: word(d, 16),
      fet: d[20],
      cellCount: d[21],
      firmware: '${d[18] >> 4}.${d[18] & 15}',
      production: parsed.year == year &&
              parsed.month == month &&
              parsed.day == day
          ? '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}'
          : 'Necunoscută',
      temperatures: [
        for (var i = 0; i < d[22]; i++) (word(d, 23 + i * 2) - 2731) / 10
      ],
    );
  }

  static List<double> cells(List<int> d) {
    if (d.isEmpty || d.length.isOdd || d.length > 64) {
      throw const FormatException('Lista celulelor este invalidă.');
    }
    return [for (var i = 0; i < d.length; i += 2) word(d, i) / 1000];
  }
}

class FrameDecoder {
  final List<int> _buffer = [];
  int rejected = 0;
  void clear() => _buffer.clear();
  List<JbdFrame> add(List<int> chunk) {
    _buffer.addAll(chunk);
    final result = <JbdFrame>[];
    while (_buffer.isNotEmpty) {
      if (_buffer.first != 0xdd) {
        _buffer.removeAt(0);
        continue;
      }
      if (_buffer.length < 4) break;
      final length = _buffer[3] + 7;
      if (_buffer.length < length) break;
      final check =
          (-_buffer.sublist(2, length - 3).fold<int>(0, (a, b) => a + b)) &
              65535;
      if (_buffer[length - 1] != 0x77 ||
          JbdProtocol.word(_buffer, length - 3) != check) {
        rejected++;
        _buffer.removeAt(0);
        continue;
      }
      result.add(JbdFrame(_buffer[1], _buffer[2],
          List.unmodifiable(_buffer.sublist(4, length - 3))));
      _buffer.removeRange(0, length);
    }
    if (_buffer.length > 1024) {
      rejected++;
      _buffer.clear();
    }
    return result;
  }
}

const protectionLabels = [
  'Supratensiune celulă',
  'Subtensiune celulă',
  'Supratensiune baterie',
  'Subtensiune baterie',
  'Temperatură prea mare la încărcare',
  'Temperatură prea mică la încărcare',
  'Temperatură prea mare la descărcare',
  'Temperatură prea mică la descărcare',
  'Supracurent la încărcare',
  'Supracurent la descărcare',
  'Scurtcircuit',
  'Eroare circuit de măsurare',
  'Blocare MOS prin software',
  'Protecție suplimentară (bit 13)',
  'Protecție necunoscută (bit 14)',
  'Protecție necunoscută (bit 15)',
];

class BatterySample {
  final DateTime time;
  final double voltage, current, remaining, capacity;
  final int cycles, soc, balance, protections, fet, cellCount;
  final List<double> temperatures, cells;
  final List<double> mosTemperatures;
  final String firmware, production;
  final String sourceProtocol;
  final List<String> additionalAlarms;
  const BatterySample(
      {required this.time,
      required this.voltage,
      required this.current,
      required this.remaining,
      required this.capacity,
      required this.cycles,
      required this.soc,
      required this.balance,
      required this.protections,
      required this.fet,
      required this.cellCount,
      required this.firmware,
      required this.production,
      required this.temperatures,
      this.cells = const [],
      this.mosTemperatures = const [],
      this.sourceProtocol = 'jbd',
      this.additionalAlarms = const []});
  double get power => voltage * current;
  bool get chargingEnabled => fet & 1 != 0;
  bool get dischargingEnabled => fet & 2 != 0;
  BatterySample withProtocol(String protocol, {String? firmware}) =>
      BatterySample(
          time: time,
          voltage: voltage,
          current: current,
          remaining: remaining,
          capacity: capacity,
          cycles: cycles,
          soc: soc,
          balance: balance,
          protections: protections,
          fet: fet,
          cellCount: cellCount,
          firmware: firmware ?? this.firmware,
          production: production,
          temperatures: temperatures,
          mosTemperatures: mosTemperatures,
          cells: cells,
          sourceProtocol: protocol,
          additionalAlarms: additionalAlarms);
  // JBD General Protocol V12, basic information: FET status bit 3.
  bool get heatingActive => sourceProtocol == 'jbd' && fet & 0x08 != 0;
  List<String> get alarms => [
        for (var i = 0; i < 16; i++)
          if (protections & (1 << i) != 0) protectionLabels[i],
        ...additionalAlarms,
      ];
  BatterySample withCells(List<double> values) {
    if (values.length != cellCount) {
      throw const FormatException(
          'Numărul celulelor diferă de informațiile BMS.');
    }
    return BatterySample(
        time: time,
        voltage: voltage,
        current: current,
        remaining: remaining,
        capacity: capacity,
        cycles: cycles,
        soc: soc,
        balance: balance,
        protections: protections,
        fet: fet,
        cellCount: cellCount,
        firmware: firmware,
        production: production,
        temperatures: temperatures,
        mosTemperatures: mosTemperatures,
        cells: List.unmodifiable(values),
        sourceProtocol: sourceProtocol,
        additionalAlarms: additionalAlarms);
  }

  Map<String, dynamic> toJson() => {
        'time': time.toUtc().toIso8601String(),
        'voltage': voltage,
        'current': current,
        'remaining': remaining,
        'capacity': capacity,
        'cycles': cycles,
        'soc': soc,
        'balance': balance,
        'protections': protections,
        'fet': fet,
        'cellCount': cellCount,
        'firmware': firmware,
        'production': production,
        'temperatures': temperatures,
        if (mosTemperatures.isNotEmpty) 'mosTemperatures': mosTemperatures,
        'cells': cells,
        if (sourceProtocol != 'jbd') 'sourceProtocol': sourceProtocol,
        if (additionalAlarms.isNotEmpty) 'additionalAlarms': additionalAlarms,
      };
  factory BatterySample.fromJson(Map<String, dynamic> j) => BatterySample(
      time: DateTime.parse(j['time']).toLocal(),
      voltage: (j['voltage'] as num).toDouble(),
      current: (j['current'] as num).toDouble(),
      remaining: (j['remaining'] as num).toDouble(),
      capacity: (j['capacity'] as num).toDouble(),
      cycles: j['cycles'],
      soc: j['soc'],
      balance: j['balance'],
      protections: j['protections'],
      fet: j['fet'],
      cellCount: j['cellCount'],
      firmware: j['firmware'],
      production: j['production'],
      temperatures: (j['temperatures'] as List)
          .map((v) => (v as num).toDouble())
          .toList(),
      cells: (j['cells'] as List).map((v) => (v as num).toDouble()).toList(),
      mosTemperatures: (j['mosTemperatures'] as List? ?? const [])
          .map((v) => (v as num).toDouble())
          .toList(),
      sourceProtocol: j['sourceProtocol'] as String? ?? 'jbd',
      additionalAlarms: (j['additionalAlarms'] as List? ?? const [])
          .map((v) => v as String)
          .toList());
  String encode() => jsonEncode(toJson());
}
