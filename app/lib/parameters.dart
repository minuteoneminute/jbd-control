import 'protocol.dart';

enum Chemistry { unknown, lifepo4, lithiumIon }

class Parameter {
  final int id;
  final String label, unit;
  final double scale, offset, min, max;
  final int decimals;
  const Parameter(this.id, this.label, this.unit,
      {this.scale = 1,
      this.offset = 0,
      this.min = 0,
      this.max = 65535,
      this.decimals = 0});
  double decode(int raw, {bool largeUnits = false}) =>
      (id == 25 && raw >= 32768 ? 65536 - raw : raw) *
          scale *
          (largeUnits && [0, 1, 24, 25].contains(id) ? 10 : 1) +
      offset;
  int encode(double value, {bool largeUnits = false}) {
    if (!value.isFinite || value < min || value > max) {
      throw ArgumentError(
          'Valoarea este în afara intervalului $min–$max $unit.');
    }
    final raw = ((value - offset) /
            (scale * (largeUnits && [0, 1, 24, 25].contains(id) ? 10 : 1)))
        .round();
    if (raw < 0 || raw > (id == 25 ? 32768 : 65535)) {
      throw ArgumentError('Valoarea nu poate fi reprezentată de acest BMS.');
    }
    return id == 25 ? (-raw & 65535) : raw;
  }
}

const parameters = [
  Parameter(0, 'Capacitate nominală', 'Ah',
      scale: .01, min: .1, max: 6553.5, decimals: 2),
  Parameter(8, 'Temperatură maximă încărcare', '°C',
      scale: .1, offset: -273.1, min: -40, max: 100, decimals: 1),
  Parameter(9, 'Revenire temperatură maximă încărcare', '°C',
      scale: .1, offset: -273.1, min: -40, max: 100, decimals: 1),
  Parameter(10, 'Temperatură minimă încărcare', '°C',
      scale: .1, offset: -273.1, min: -40, max: 100, decimals: 1),
  Parameter(11, 'Revenire temperatură minimă încărcare', '°C',
      scale: .1, offset: -273.1, min: -40, max: 100, decimals: 1),
  Parameter(12, 'Temperatură maximă descărcare', '°C',
      scale: .1, offset: -273.1, min: -40, max: 100, decimals: 1),
  Parameter(13, 'Revenire temperatură maximă descărcare', '°C',
      scale: .1, offset: -273.1, min: -40, max: 100, decimals: 1),
  Parameter(14, 'Temperatură minimă descărcare', '°C',
      scale: .1, offset: -273.1, min: -40, max: 100, decimals: 1),
  Parameter(15, 'Revenire temperatură minimă descărcare', '°C',
      scale: .1, offset: -273.1, min: -40, max: 100, decimals: 1),
  Parameter(16, 'Supratensiune baterie', 'V',
      scale: .01, min: 1, max: 300, decimals: 2),
  Parameter(17, 'Revenire supratensiune baterie', 'V',
      scale: .01, min: 1, max: 300, decimals: 2),
  Parameter(18, 'Subtensiune baterie', 'V',
      scale: .01, min: 1, max: 300, decimals: 2),
  Parameter(19, 'Revenire subtensiune baterie', 'V',
      scale: .01, min: 1, max: 300, decimals: 2),
  Parameter(20, 'Supratensiune celulă', 'V',
      scale: .001, min: 2, max: 4.3, decimals: 3),
  Parameter(21, 'Revenire supratensiune celulă', 'V',
      scale: .001, min: 2, max: 4.3, decimals: 3),
  Parameter(22, 'Subtensiune celulă', 'V',
      scale: .001, min: 1.5, max: 4.2, decimals: 3),
  Parameter(23, 'Revenire subtensiune celulă', 'V',
      scale: .001, min: 1.5, max: 4.2, decimals: 3),
  Parameter(24, 'Supracurent încărcare', 'A',
      scale: .01, min: .1, max: 2000, decimals: 2),
  Parameter(25, 'Supracurent descărcare', 'A',
      scale: .01, min: .1, max: 2000, decimals: 2),
  Parameter(26, 'Pornire balansare', 'V',
      scale: .001, min: 2, max: 4.3, decimals: 3),
  Parameter(27, 'Diferență pornire balansare', 'mV', min: 1, max: 1000),
];

void validateParameters(
    Map<int, int> values, Chemistry chemistry, BatterySample sample,
    {Map<int, int>? preservedValues}) {
  if (chemistry == Chemistry.unknown) {
    throw ArgumentError(
        'Selectează chimia bateriei din specificația producătorului.');
  }
  if (((values[29] ?? 0) & 0x1000 != 0) != (sample.fet & 128 != 0)) {
    throw ArgumentError(
        'Unitățile de curent/capacitate din configurație diferă de cele raportate în starea BMS.');
  }
  for (final p in parameters) {
    if (!values.containsKey(p.id)) {
      throw ArgumentError('Lipsește parametrul ${p.label}.');
    }
    final roundTrip = p.encode(
        p.decode(values[p.id]!, largeUnits: sample.fet & 128 != 0),
        largeUnits: sample.fet & 128 != 0);
    if (roundTrip != values[p.id]) {
      throw ArgumentError(
          'Reprezentarea parametrului ${p.label} nu corespunde profilului V12.');
    }
  }
  void less(int a, int b, String message) {
    if (values[a]! >= values[b]!) throw ArgumentError(message);
  }

  less(22, 23,
      'Revenirea din subtensiune trebuie să depășească pragul celulei.');
  less(23, 21, 'Pragurile celulei se suprapun.');
  less(
      21, 20, 'Revenirea din supratensiune trebuie să fie sub pragul celulei.');
  less(18, 19,
      'Revenirea din subtensiune trebuie să depășească pragul bateriei.');
  less(19, 17, 'Pragurile bateriei se suprapun.');
  less(17, 16,
      'Revenirea din supratensiune trebuie să fie sub pragul bateriei.');
  for (final group in [
    [10, 11, 9, 8],
    [14, 15, 13, 12]
  ]) {
    for (var i = 0; i < 3; i++) {
      less(group[i], group[i + 1],
          'Pragurile de temperatură și revenire se suprapun.');
    }
  }
  final maxMv = chemistry == Chemistry.lifepo4 ? 3650 : 4250;
  final minMv = chemistry == Chemistry.lifepo4 ? 2000 : 2500;
  bool outside(int id, bool invalid) =>
      invalid && values[id] != preservedValues?[id];
  if (outside(20, values[20]! > maxMv) ||
      outside(22, values[22]! < minMv) ||
      values[26]! > values[20]!) {
    throw ArgumentError(
        'Pragurile depășesc intervalul profilului selectat sau balansarea pornește peste supratensiune.');
  }
  if (outside(16, values[16]! > (maxMv * sample.cellCount / 10).round()) ||
      outside(18, values[18]! < (minMv * sample.cellCount / 10).round())) {
    throw ArgumentError(
        'Pragurile bateriei nu corespund numărului de celule și profilului selectat.');
  }
}
