import 'mppt_models.dart';

/// Transmission checksums, not authentication. No credentials or bypass.
int modbusCrc(List<int> bytes) {
  var crc = 0xffff;
  for (final byte in bytes) {
    crc ^= byte;
    for (var bit = 0; bit < 8; bit++) {
      crc = crc & 1 != 0 ? (crc >> 1) ^ 0xa001 : crc >> 1;
    }
  }
  return crc & 0xffff;
}

List<int> withModbusCrc(List<int> body) {
  final crc = modbusCrc(body);
  return [...body, crc & 255, crc >> 8];
}

int mpptWord(List<int> b, int i) => (b[i] << 8) | b[i + 1];
int signedWord(int value) => value >= 0x8000 ? value - 0x10000 : value;

class MpptProtocol {
  static const supportedOlysMpptTypes = {1, 2, 3, 7, 16};
  static const supportedOlysControllerTypes = {
    ...supportedOlysMpptTypes,
    5,
    17
  };
  static List<int> loadRequest(bool enabled, {int address = 1}) =>
      withModbusCrc([address, 5, 0, 0, enabled ? 255 : 0, 0]);
  static List<int> read(MpptFamily family) => switch (family) {
        MpptFamily.solarLife => withModbusCrc([0xfe, 4, 0x30, 0x30, 0, 0x29]),
        MpptFamily.chargePro => withModbusCrc([1, 3, 1, 1, 0, 19]),
        MpptFamily.chargerConnect => [0xff, 0xe2, 2, 0xe4],
      };
  static List<int> payload(List<int> frame, int function, int count,
      {Set<int> addresses = const {1}}) {
    if (frame.length != count + 5 ||
        !addresses.contains(frame[0]) ||
        frame[1] != function ||
        frame[2] != count ||
        modbusCrc(frame.sublist(0, frame.length - 2)) !=
            (frame[frame.length - 2] | frame.last << 8)) {
      throw const FormatException(
          'Răspuns MPPT: adresă, lungime sau CRC invalid.');
    }
    return frame.sublist(3, frame.length - 2);
  }

  static MpptSample decode(MpptFamily family, List<int> frame,
      {DateTime? time, int? olysDeviceType}) {
    final at = time ?? DateTime.now();
    final sample = switch (family) {
      MpptFamily.solarLife => _solar(frame, at),
      MpptFamily.chargePro => _helios(frame, at),
      MpptFamily.chargerConnect => _olys(frame, at, olysDeviceType),
    };
    sample.validate();
    return sample;
  }

  static MpptSample _solar(List<int> frame, DateTime time) {
    final b = payload(frame, 4, 82,
        addresses: {for (var id = 1; id <= 247; id++) id, 0xfe});
    int w(int register) => mpptWord(b, (register - 0x3030) * 2);
    double d(int r) => w(r) / 100;
    double wide(int r) => (w(r) | w(r + 1) << 16) / 100;
    final charge = w(0x3034), load = w(0x3035), battery = w(0x3033);
    return MpptSample(
        time: time,
        batteryVoltage: d(0x3046),
        chargeCurrent: signedWord(w(0x3047)) / 100,
        pvVoltage: d(0x304e),
        pvCurrent: d(0x304f),
        pvPower: wide(0x3050),
        loadVoltage: d(0x304a),
        loadCurrent: d(0x304b),
        loadPower: wide(0x304c),
        controllerTemperature: signedWord(w(0x3037)) / 100,
        batteryTemperature: signedWord(w(0x3036)) / 100,
        soc: w(0x3045).toDouble(),
        loadEnabled: load & 1 != 0,
        solarTodayWh: w(0x3052) * 10.0,
        solarTotalWh: wide(0x3053) * 1000,
        loadTodayWh: w(0x3055) * 10.0,
        loadTotalWh: wide(0x3056) * 1000,
        stage: charge & 1 == 0
            ? 'Fără încărcare'
            : [
                'Încărcare',
                'Menținere',
                'Boost',
                'Egalizare'
              ][(charge >> 2) & 3],
        alarms: [
          if (battery & 3 != 0) 'Protecție tensiune baterie (${battery & 3})',
          if (battery & 0x10 != 0) 'Temperatură baterie',
          if (charge & 2 != 0) 'Defecțiune încărcare',
          if (charge & 0x10 != 0) 'Temperatură controler',
          if (load & 2 != 0) 'Defecțiune consumatori',
          if (load & 0x800 != 0) 'Scurtcircuit consumatori'
        ],
        raw: {
          'deviceId': w(0x3030),
          'chargeStatus': charge,
          'loadStatus': load,
          'batteryStatus': battery
        });
  }

  static MpptSample _helios(List<int> frame, DateTime time) {
    final b = payload(frame, 3, 38);
    int w(int offset) => mpptWord(b, offset);
    int wide(int offset) => w(offset) << 16 | w(offset + 2);
    final flags = w(24);
    return MpptSample(
        time: time,
        batteryVoltage: w(2) / 10,
        chargeCurrent: w(4) / 100,
        pvPower: w(6).toDouble(),
        pvVoltage: w(16) / 10,
        controllerTemperature: b[8] == 255 ? null : b[8].toDouble(),
        batteryTemperature: b[9] == 255 ? null : b[9].toDouble(),
        loadVoltage: w(10) / 10,
        loadPower: w(12) / 10,
        loadCurrent: w(14) / 10,
        solarTodayWh: w(20).toDouble(),
        loadTodayWh: w(22).toDouble(),
        solarTotalWh: wide(30).toDouble(),
        loadTotalWh: wide(34).toDouble(),
        loadEnabled: flags & 0x8000 != 0,
        stage: flags & 2 != 0 ? 'MPPT' : 'Neconfirmată',
        raw: {'flags': flags});
  }

  static bool olysValid(List<int> frame) {
    if (frame.length < 4 || frame[0] != 255) return false;
    final start = frame[1] == 0xe1 ? 1 : 2;
    return frame
                .sublist(start, frame.length - 1)
                .fold<int>(0, (a, b) => a + b) &
            255 ==
        frame.last;
  }

  static MpptSample _olys(List<int> frame, DateTime time, int? deviceType) {
    if (deviceType != null &&
        !supportedOlysControllerTypes.contains(deviceType)) {
      throw const FormatException('Tipul OLYS nu confirmă un profil MPPT.');
    }
    if (frame.length != 40 || frame[1] != 0xe2 || !olysValid(frame)) {
      throw const FormatException('Răspuns OLYS invalid.');
    }
    int w(int offset) => mpptWord(frame, offset);
    final flags = frame[21];
    final dual = deviceType == 7;
    final dcDc = deviceType == 5 || deviceType == 17;
    final loadApplicable = ![1, 5, 7, 16, 17].contains(deviceType);
    double total(int offset) =>
        ((frame[offset] << 16) | w(offset + 1)).toDouble();
    return MpptSample(
        time: time,
        batteryVoltage: w(4) / 100,
        chargeCurrent: w(2) / 10,
        pvPower: dcDc ? null : w(10).toDouble(),
        pvVoltage: dcDc ? null : w(12) / 10,
        loadVoltage: loadApplicable ? w(16) / 10 : null,
        loadCurrent: loadApplicable ? w(14) / 10 : null,
        loadPower: loadApplicable ? w(18).toDouble() : null,
        batteryChargeTotalWh: total(25),
        auxiliaryBatteryVoltage: dual ? w(8) / 100 : null,
        auxiliaryChargeCurrent: dual ? w(6) / 10 : null,
        auxiliaryChargeTotalWh: dual ? total(31) : null,
        stage: flags & 0x40 != 0 ? 'Încărcare' : 'Fără încărcare',
        alarms: [
          if (flags & 8 == 0) 'Temperatură controler',
          if (flags & 4 == 0) 'Supratensiune baterie',
          if (!dcDc && flags & 2 == 0) 'Supratensiune PV',
          if (flags & 1 == 0) 'Subtensiune baterie'
        ],
        raw: {
          'flags': flags,
          'deviceType': deviceType,
          if (dcDc && w(34) / 10 <= 200) 'starterVoltage': w(34) / 10,
          'reportedLoadVoltage': w(16) / 10,
          'reportedLoadCurrent': w(14) / 10,
          'reportedLoadPower': w(18),
        });
  }
}

/// A pending transaction owns this decoder; no bytes survive a timeout.
class MpptFrameDecoder {
  final MpptFamily family;
  final List<int> buffer = [];
  int rejected = 0;
  MpptFrameDecoder(this.family);
  List<List<int>> add(List<int> bytes,
      {int? function,
      int? count,
      int? command,
      bool echo = false,
      int? address}) {
    buffer.addAll(bytes);
    if (buffer.length > 1024) {
      buffer.clear();
      rejected++;
      return [];
    }
    final result = <List<int>>[];
    while (buffer.length >= 3) {
      final olys = family == MpptFamily.chargerConnect;
      final fn = function ?? (family == MpptFamily.solarLife ? 4 : 3);
      final size = count ?? (family == MpptFamily.solarLife ? 82 : 38);
      final cmd = command ?? 0xe2;
      final header = olys
          ? buffer[0] == 255 && buffer[1] == cmd
          : (address != null
                  ? buffer[0] == address
                  : family == MpptFamily.solarLife
                      ? (buffer[0] >= 1 && buffer[0] <= 247 || buffer[0] == 254)
                      : buffer[0] == 1) &&
              (buffer[1] == fn || buffer[1] == (fn | 0x80));
      if (!header) {
        buffer.removeAt(0);
        rejected++;
        continue;
      }
      final exception = !olys && buffer[1] == (fn | 0x80);
      if (!olys && !exception && !echo && buffer[2] != size) {
        buffer.removeAt(0);
        rejected++;
        continue;
      }
      final length = olys
          ? (cmd == 0xe1 ? 4 : 40)
          : exception
              ? 5
              : echo
                  ? 8
                  : size + 5;
      if (buffer.length < length) break;
      final candidate = buffer.sublist(0, length);
      final valid = olys
          ? MpptProtocol.olysValid(candidate)
          : modbusCrc(candidate.sublist(0, length - 2)) ==
              (candidate[length - 2] | candidate.last << 8);
      if (!valid) {
        buffer.removeAt(0);
        rejected++;
        continue;
      }
      buffer.removeRange(0, length);
      result.add(candidate);
    }
    return result;
  }
}
