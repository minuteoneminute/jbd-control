import 'mppt_models.dart';
import 'mppt_protocol.dart';

class MpptSettingField {
  final String label, value;
  const MpptSettingField(this.label, this.value);
  Map<String, String> toJson() => {'label': label, 'value': value};
}

/// A point-in-time read, never a set of defaults or a write request.
class MpptSettings {
  final MpptFamily family;
  final DateTime time;
  final List<MpptSettingField> fields;
  final Map<String, int> registers;
  final String note;
  const MpptSettings(this.family, this.time, this.fields, this.registers,
      {this.note = ''});

  Map<String, Object?> toJson() => {
        'family': family.name,
        'time': time.toUtc().toIso8601String(),
        'fields': fields.map((f) => f.toJson()).toList(),
        'registers': registers,
        'note': note,
      };
}

class MpptSettingsProtocol {
  static bool supports(MpptFamily family) =>
      family != MpptFamily.chargerConnect;
  static int responseBytes(MpptFamily family) => switch (family) {
        MpptFamily.solarLife => 18,
        MpptFamily.chargePro => 34,
        MpptFamily.chargerConnect =>
          throw UnsupportedError('Parametri OLYS nedocumentați.'),
      };
  static List<int> request(MpptFamily family, {required int address}) {
    if (address < 1 || address > 247) {
      throw ArgumentError.value(address, 'address');
    }
    return switch (family) {
      MpptFamily.solarLife => withModbusCrc([address, 3, 0x90, 0x21, 0, 9]),
      MpptFamily.chargePro => withModbusCrc([address, 3, 2, 1, 0, 17]),
      MpptFamily.chargerConnect =>
        throw UnsupportedError('Parametri OLYS nedocumentați.'),
    };
  }

  static MpptSettings decode(MpptFamily family, List<int> frame,
      {required int address, DateTime? time}) {
    final b = MpptProtocol.payload(frame, 3, responseBytes(family),
        addresses: {address});
    final start = family == MpptFamily.solarLife ? 0x9021 : 0x0201;
    final words = [for (var i = 0; i < b.length; i += 2) mpptWord(b, i)];
    final raw = {
      for (var i = 0; i < words.length; i++)
        '0x${(start + i).toRadixString(16).padLeft(4, '0')}': words[i],
    };
    final at = time ?? DateTime.now();
    String volts(int word, int scale) =>
        '${(word / scale).toStringAsFixed(2)} V';
    if (family == MpptFamily.chargePro) {
      return MpptSettings(
          family,
          at,
          [
            MpptSettingField('Tensiune nominală sistem', '${words[1]} V'),
            for (var i = 0; i < 3; i++)
              MpptSettingField(
                  'Prag boost / egalizare ${i + 1}', volts(words[3 + i], 10)),
            for (var i = 0; i < 2; i++)
              MpptSettingField(
                  'Prag revenire ${i + 1}', volts(words[6 + i], 10)),
            MpptSettingField('Protecție la descărcare', volts(words[9], 10)),
          ],
          raw,
          note:
              'Pragurile sunt afișate în ordinea raportată. Rolul individual al pragurilor boost / egalizare depinde de firmware; cele trei valori nu sunt echivalate cu un singur prag.');
    }
    final type = words[0];
    const types = ['Litiu', 'Plumb-acid cu electrolit lichid', 'GEL', 'AGM'];
    const levels = [
      'Automat',
      '12 V',
      '24 V',
      '36 V',
      '48 V',
      '60 V',
      '110 V',
      '120 V',
      '220 V',
      '240 V'
    ];
    final fields = <MpptSettingField>[
      MpptSettingField('Tip baterie raportat',
          type < types.length ? types[type] : 'Necunoscut (cod $type)'),
      MpptSettingField(
          'Tensiune nominală configurată',
          words[6] < levels.length
              ? levels[words[6]]
              : 'Necunoscut (cod ${words[6]})'),
    ];
    if (type <= 3) {
      fields.add(MpptSettingField(
          'Protecție la descărcare',
          type != 0 && words[1] >= 1 && words[1] <= 5
              ? 'Nivel SoC ${words[1]} (fără procent raportat)'
              : volts(words[1], 100)));
      fields.add(
          MpptSettingField('Revenire după descărcare', volts(words[2], 100)));
      if (type == 0) {
        fields.addAll([
          MpptSettingField('Tensiune țintă litiu', volts(words[7], 100)),
          MpptSettingField('Reluare încărcare litiu', volts(words[8], 100)),
        ]);
      } else {
        fields.addAll([
          MpptSettingField('Boost', volts(words[3], 100)),
          if (type != 2) MpptSettingField('Egalizare', volts(words[4], 100)),
          MpptSettingField('Menținere (float)', volts(words[5], 100)),
        ]);
      }
    }
    return MpptSettings(family, at, fields, raw,
        note: type >= 1 && type <= 3
            ? 'Pentru plumb-acid, pragurile din protocol sunt valori de referință pentru un sistem de 12 V. Nu sunt prezentate ca tensiuni măsurate la borne.'
            : 'Tipul „Litiu” nu identifică singur chimia LiFePO₄. Valorile sunt parametri raportați, nu tensiuni măsurate.');
  }
}
