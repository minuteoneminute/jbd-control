import 'dart:async';
import 'protocol.dart';

/// Read-only interoperability with the supplied bluetooth.BMS 1.0 app.
/// These are its two telemetry requests, not JBD commands. A captured 0x10 rest response has been validated; other variants/flows
/// still require hardware verification; no configuration, password or MOS commands are used.
class BmsMonitoringProtocol {
  static const name = 'bmsMonitoring';
  static List<int> request(int command) => switch (command) {
        0x10 => const [0x7f, 0x10, 0x02, 0x06, 0x10, 0x59],
        0x12 => const [0x7f, 0x10, 0x02, 0x06, 0x12, 0x57],
        _ => throw ArgumentError('Se permit numai cererile de monitorizare.'),
      };

  // Wire offsets exclude the optional six-byte BLE bridge prefix. The original
  // app uses offsets +6 and pads unprefixed 0x12 replies by six bytes.
  static BatterySample sample(List<int> frame, {DateTime? time}) {
    if (frame.length < 24 ||
        frame.length > 244 ||
        frame.first != 0x7f ||
        frame[3] != frame.length ||
        frame.fold<int>(0, (a, b) => a + b) & 255 != 0 ||
        ![0x10, 0x12].contains(frame[4])) {
      throw const FormatException('Cadru BMS Monitoring invalid.');
    }
    int word(int at) => frame[at] | (frame[at + 1] << 8);
    final count = frame[11];
    if (count < 1 || count > 32) {
      throw const FormatException('Număr de celule BMS Monitoring invalid.');
    }
    final sensorAt = 12 + count * 2 + (count + 7) ~/ 8;
    if (sensorAt >= frame.length - 8) {
      throw const FormatException('Celule sau temperaturi incomplete.');
    }
    final sensors = frame[sensorAt];
    if (sensors > 8 || sensorAt + 1 + sensors >= frame.length - 7) {
      throw const FormatException('Temperaturi BMS Monitoring incomplete.');
    }
    var tail = sensorAt + 1 + sensors;
    final mosTemperatures = <double>[];
    // 0x12 includes a second, separate bank of MOS temperatures. They must not
    // be presented as battery sensor temperatures (notably for cold alerts).
    if (frame[4] == 0x12) {
      final mosSensors = frame[tail++];
      if (mosSensors > 4 || tail + mosSensors >= frame.length - 7) {
        throw const FormatException('Temperaturi MOS incomplete.');
      }
      for (var i = 0; i < mosSensors; i++) {
        final raw = frame[tail + i];
        final value = raw > 127 ? raw - 256 : raw;
        if (value >= -60 && value <= 125) mosTemperatures.add(value.toDouble());
      }
      tail += mosSensors;
    }
    if (tail + 8 != frame.length) {
      throw const FormatException('Lungimea datelor BMS Monitoring diferă.');
    }
    final cells = [for (var i = 0; i < count; i++) word(12 + i * 2) / 1000];
    if (cells.any((v) => v > 6) || cells.every((v) => v == 0)) {
      throw const FormatException('Tensiuni de celulă neplauzibile.');
    }
    final remainingRaw = word(tail + 2), capacityRaw = word(tail + 4);
    final remaining = remainingRaw / 10, capacity = capacityRaw / 10;
    if (capacityRaw == 0 || remainingRaw > capacityRaw) {
      throw const FormatException('Capacități BMS Monitoring incompatibile.');
    }
    var current = word(9);
    if (current >= 32768) current -= 65536;
    final temperatures = <double>[];
    var invalidTemperature = false;
    for (var i = 0; i < sensors; i++) {
      final raw = frame[sensorAt + 1 + i];
      final value = raw > 127 ? raw - 256 : raw;
      if (value < -60 || value > 125) {
        invalidTemperature = true;
      } else {
        temperatures.add(value.toDouble());
      }
    }
    final a = frame[5], b = frame[6], t = frame[7];
    // Normalise the sign using the explicit charging/discharging status where
    // available. Do not equate the MOS permission bits with actual current flow.
    final flow = a & 0x11;
    final amps = current / 10;
    final signedAmps = flow == 1
        ? amps.abs()
        : flow == 0x10
            ? -amps.abs()
            : amps;
    var protections = 0;
    for (final (raw, mask, bit) in [
      (a, 0x02, 8),
      (a, 0x20, 9),
      (a, 0x40, 10),
      (b, 0x10, 0),
      (b, 0x20, 1),
      (b, 0x40, 2),
      (b, 0x80, 3),
      (t, 0x04, 4),
      (t, 0x10, 5),
      (t, 0x08, 6),
      (t, 0x20, 7),
    ]) {
      if (raw & mask != 0) protections |= 1 << bit;
    }
    final extra = <String>[
      if (b & 1 != 0) 'Circuit de măsurare celule întrerupt',
      if (b & 2 != 0 || invalidTemperature)
        'Senzor de temperatură indisponibil',
      if (t & 0x40 != 0) 'Diferență de temperatură prea mare la încărcare',
      if (t & 0x80 != 0) 'Diferență de temperatură prea mare la descărcare',
      if (a & 0x8c != 0 || b & 0x0c != 0 || t & 3 != 0)
        'Stare suplimentară BMS · vezi diagnosticul',
    ];
    final mos = frame[tail + 6];
    return BatterySample(
        time: time ?? DateTime.now(),
        voltage: cells.fold<double>(0, (a, b) => a + b),
        current: signedAmps,
        remaining: remaining,
        capacity: capacity,
        cycles: word(tail),
        soc: remainingRaw * 100 ~/ capacityRaw,
        balance: 0, // No verified balancing mapping in this app's decoder.
        protections: protections,
        fet: (mos & 0x40 != 0 ? 1 : 0) | (mos & 0x80 != 0 ? 2 : 0),
        cellCount: count,
        firmware: 'Neraportat',
        production: 'Necunoscută',
        temperatures: List.unmodifiable(temperatures),
        mosTemperatures: List.unmodifiable(mosTemperatures),
        cells: List.unmodifiable(cells),
        sourceProtocol: name,
        additionalAlarms: List.unmodifiable(extra));
  }
}

class MonitoringFrame {
  final List<int> bytes;
  const MonitoringFrame(this.bytes);
  int get command => bytes[4];
}

/// Length-delimited BLE reassembly, including optional bridge prefixes, split
/// headers, coalesced frames and resynchronisation after corrupt notifications.
/// The additive checksum is a transmission check, not authentication.
class MonitoringFrameDecoder {
  final Set<int> commands;
  MonitoringFrameDecoder({this.commands = const {0, 0x10, 0x12}});
  final _buffer = <int>[];
  int rejected = 0;
  void clear() => _buffer.clear();
  List<MonitoringFrame> add(List<int> chunk) {
    _buffer.addAll(chunk);
    final result = <MonitoringFrame>[];
    var consumed = 0;
    int? incomplete;
    for (var at = 0; at < _buffer.length; at++) {
      if (_buffer[at] != 0x7f) continue;
      if (_buffer.length - at < 5) {
        incomplete ??= at;
        break;
      }
      final size = _buffer[at + 3], command = _buffer[at + 4];
      if (size < 6 || size > 244 || !commands.contains(command)) {
        rejected++;
        continue;
      }
      if (at + size > _buffer.length) {
        incomplete ??= at;
        continue;
      }
      final bytes = _buffer.sublist(at, at + size);
      if (bytes.fold<int>(0, (a, b) => a + b) & 255 != 0) {
        rejected++;
        continue;
      }
      result.add(MonitoringFrame(List.unmodifiable(bytes)));
      at += size - 1;
      consumed = at + 1;
      incomplete = null;
    }
    final keep = incomplete ?? _buffer.length;
    _buffer.removeRange(0, keep > consumed ? keep : consumed);
    if (_buffer.length > 244) {
      rejected++;
      clear();
    }
    return result;
  }
}

typedef MonitoringExchange = Future<MonitoringFrame> Function(
    List<int> request);

class BmsMonitoringReader {
  final MonitoringExchange exchange;
  final int? preferredVariant;
  int? _variant;
  List<int>? _lastFrame;
  BmsMonitoringReader(this.exchange, {this.preferredVariant}) {
    if (preferredVariant != null && ![0x10, 0x12].contains(preferredVariant)) {
      throw ArgumentError('Variantă de citire necunoscută.');
    }
  }
  Map<String, Object?> get diagnostic => {
        'protocol': BmsMonitoringProtocol.name,
        'mode': 'readOnly',
        'experimental': true,
        'voltageSource': 'cellSum',
        'socSource': 'remainingCapacityRatio',
        'currentDirectionSource': 'flowFlagsOrSignedCurrent',
        'variant': _variant == null ? null : '0x${_variant!.toRadixString(16)}',
        'lastFrameHex':
            _lastFrame?.map((v) => v.toRadixString(16).padLeft(2, '0')).join(),
        'modelReported': false,
        'balancingStatusSupported': false,
        'heatingStatusSupported': false,
      };
  Future<BatterySample> read() async {
    final chosen = _variant ?? preferredVariant;
    final commands = chosen == null ? [0x12, 0x10] : [chosen];
    for (final command in commands) {
      MonitoringFrame reply;
      try {
        reply = await exchange(BmsMonitoringProtocol.request(command));
      } on TimeoutException {
        if (commands.length > 1 && command == commands.first) continue;
        rethrow;
      }
      // The supplied app switches read variants when command 0 is returned.
      if (reply.command == 0 &&
          commands.length > 1 &&
          command == commands.first) {
        continue;
      }
      if (reply.command != command) {
        throw StateError('BMS nu acceptă cererea de monitorizare.');
      }
      final value = BmsMonitoringProtocol.sample(reply.bytes);
      _variant = command;
      _lastFrame = reply.bytes;
      return value;
    }
    throw StateError('BMS nu a furnizat o citire compatibilă.');
  }
}
