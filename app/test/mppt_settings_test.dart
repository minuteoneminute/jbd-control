import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_companion/mppt_controller.dart';
import 'package:jbd_companion/mppt_models.dart';
import 'package:jbd_companion/mppt_protocol.dart';
import 'package:jbd_companion/mppt_settings.dart';
import 'package:jbd_companion/mppt_transport.dart';
import 'mppt_controller_test.dart' show MemoryMpptStore, ObservedMpptTransport;
import 'mppt_protocol_test.dart' show fixture;

MpptSettings capturedSettings() => MpptSettingsProtocol.decode(
    MpptFamily.chargePro, fixture('chargepro_hqst_settings'),
    address: 1);

class SettingsFakeMpptTransport extends ObservedMpptTransport
    implements MpptSettingsTransport {
  int settingsReads = 0;
  Object? settingsFailure;
  Completer<MpptSettings>? settingsPending;
  MpptSettings? overrideSettings;
  @override
  bool get canReadSettings => true;
  @override
  Future<MpptSettings> readSettings() async {
    settingsReads++;
    if (settingsFailure != null) throw settingsFailure!;
    return settingsPending?.future ?? overrideSettings ?? capturedSettings();
  }
}

MpptSession settingsSession(SettingsFakeMpptTransport link,
        {MemoryMpptStore? store}) =>
    MpptSession(const SavedMppt('M', 'Roof', MpptFamily.chargePro),
        (_) async => link, store ?? MemoryMpptStore(), () => 10);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
      'Documented settings requests use only read function 03 and bounded register blocks',
      () {
    expect(MpptSettingsProtocol.request(MpptFamily.solarLife, address: 1),
        [0x01, 0x03, 0x90, 0x21, 0x00, 0x09, 0xf8, 0xc6]);
    expect(MpptSettingsProtocol.request(MpptFamily.chargePro, address: 1),
        [0x01, 0x03, 0x02, 0x01, 0x00, 0x11, 0xd5, 0xbe]);
    expect(
        () => MpptSettingsProtocol.request(MpptFamily.solarLife, address: 254),
        throwsArgumentError);
  });
  test(
      'Physical HQST settings capture matches independently published voltages',
      () {
    final settings = capturedSettings();
    final fields = {
      for (final field in settings.fields) field.label: field.value
    };
    expect(fields['Tensiune nominală sistem'], '12 V');
    expect(fields['Prag boost / egalizare 1'], '14.00 V');
    expect(fields['Prag boost / egalizare 3'], '14.00 V');
    expect(fields['Prag revenire 1'], '12.60 V');
    expect(fields['Protecție la descărcare'], '11.10 V');
    expect(settings.registers.length, 17);
    expect(settings.registers['0x0202'], 12);
    expect(settings.toJson()['family'], 'chargePro');
  });
  test(
      'SolarLife reference values are not multiplied into measured terminal voltages',
      () {
    final settings = MpptSettingsProtocol.decode(
        MpptFamily.solarLife, fixture('solarlife_synthetic_settings'),
        address: 1);
    final fields = {
      for (final field in settings.fields) field.label: field.value
    };
    expect(fields['Tip baterie raportat'], 'AGM');
    expect(fields['Tensiune nominală configurată'], '24 V');
    expect(fields['Boost'], '14.40 V');
    expect(fields['Egalizare'], '14.80 V');
    expect(fields.containsKey('Tensiune țintă litiu'), false);
    expect(settings.note, contains('referință'));
    final unknown = fixture('solarlife_synthetic_settings');
    unknown[4] = 9;
    final decoded = MpptSettingsProtocol.decode(MpptFamily.solarLife,
        withModbusCrc(unknown.sublist(0, unknown.length - 2)),
        address: 1);
    expect(decoded.fields.first.value, 'Necunoscut (cod 9)');
    expect(decoded.fields.length, 2);
    expect(decoded.registers['0x9024'], 1440);
  });
  test('SolarLife lithium and SoC modes keep their different meanings', () {
    final base = fixture('solarlife_synthetic_settings');
    List<int> frame(List<int> words) => withModbusCrc([
          1,
          3,
          18,
          for (final word in words) ...[word >> 8, word & 255]
        ]);
    final li = MpptSettingsProtocol.decode(MpptFamily.solarLife,
        frame([0, 1100, 1200, 1440, 1480, 1360, 0, 1420, 1360]),
        address: 1);
    expect(li.fields.any((f) => f.label == 'Boost'), false);
    expect(li.fields.first.value, 'Litiu');
    expect(li.fields.last.value, '13.60 V');
    base[6] = 3; // Non-lithium SoC level, not 0.03 V or 3%.
    base[5] = 0;
    final soc = MpptSettingsProtocol.decode(
        MpptFamily.solarLife, withModbusCrc(base.sublist(0, base.length - 2)),
        address: 1);
    expect(
        soc.fields
            .firstWhere((f) => f.label == 'Protecție la descărcare')
            .value,
        'Nivel SoC 3 (fără procent raportat)');
  });
  test(
      'Settings transactions reject corrupted, foreign and telemetry responses',
      () {
    final frame = fixture('chargepro_hqst_settings');
    expect(
        () => MpptSettingsProtocol.decode(MpptFamily.chargePro,
            [...frame.sublist(0, frame.length - 1), frame.last ^ 1],
            address: 1),
        throwsFormatException);
    expect(
        () => MpptSettingsProtocol.decode(MpptFamily.chargePro, frame,
            address: 2),
        throwsFormatException);
    expect(
        () => MpptSettingsProtocol.decode(
            MpptFamily.chargePro, fixture('chargepro_hqst_capture'),
            address: 1),
        throwsFormatException);
    expect(
        () =>
            MpptSettingsProtocol.request(MpptFamily.chargerConnect, address: 1),
        throwsUnsupportedError);
    for (final entry in {
      MpptFamily.chargePro: 'chargepro_hqst_settings',
      MpptFamily.solarLife: 'solarlife_synthetic_settings',
    }.entries) {
      final settings = fixture(entry.value);
      for (var split = 1; split < settings.length; split++) {
        final decoder = MpptFrameDecoder(entry.key);
        final count = MpptSettingsProtocol.responseBytes(entry.key);
        expect(
            decoder.add(settings.sublist(0, split),
                function: 3, count: count, address: 1),
            isEmpty);
        expect(
            decoder.add(settings.sublist(split),
                function: 3, count: count, address: 1),
            [settings]);
      }
      final decoder = MpptFrameDecoder(entry.key);
      final telemetry = fixture(entry.key == MpptFamily.chargePro
          ? 'chargepro_hqst_capture'
          : 'solarlife_physical_capture');
      expect(
          decoder.add([...telemetry, ...settings],
              function: 3,
              count: MpptSettingsProtocol.responseBytes(entry.key),
              address: 1),
          [settings]);
    }
  });
  test(
      'Settings are read only on request, without fabricating a telemetry/history update',
      () async {
    final link = SettingsFakeMpptTransport();
    final store = MemoryMpptStore();
    final session = settingsSession(link, store: store);
    await session.start();
    final telemetry = session.sample;
    expect(link.settingsReads, 0);
    await session.readSettings();
    expect(session.settings, isNotNull);
    expect(session.sample, same(telemetry));
    expect(store.rows['M']!.length, 1);
    await session.stop();
    expect(session.settings, isNotNull);
    expect(session.canReadSettings, false);
    session.dispose();
  });
  test(
      'A validated unsupported-register response preserves monitoring and the previous settings',
      () async {
    final link = SettingsFakeMpptTransport();
    final session = settingsSession(link);
    await session.start();
    await session.readSettings();
    final previous = session.settings;
    link.settingsFailure = const MpptRequestRejected(2);
    await expectLater(
        session.readSettings(), throwsA(isA<MpptRequestRejected>()));
    expect(session.settings, same(previous));
    expect(session.settingsError, contains('cod 2'));
    expect(session.fresh, true);
    expect(link.closed, false);
    await session.tick(force: true);
    expect(link.reads, 2);
    session.dispose();
    await Future<void>.delayed(Duration.zero);
  });
  test(
      'A settings timeout closes the uncertain link and never discards the last valid snapshot',
      () async {
    final first = SettingsFakeMpptTransport();
    final second = SettingsFakeMpptTransport();
    var connects = 0;
    final session = MpptSession(
        const SavedMppt('M', 'Roof', MpptFamily.chargePro),
        (_) async => connects++ == 0 ? first : second,
        MemoryMpptStore(),
        () => 10);
    await session.start();
    await session.readSettings();
    final previous = session.settings;
    first.settingsFailure = TimeoutException('no settings response');
    await expectLater(session.readSettings(), throwsA(isA<TimeoutException>()));
    expect(session.settings, same(previous));
    expect(session.sample, isNotNull);
    expect(session.fresh, false);
    expect(first.closed, true);
    await session.tick(force: true);
    expect(session.fresh, true);
    await session.readSettings();
    expect(session.settingsError, isEmpty);
    expect(second.settingsReads, 1);
    session.dispose();
    await Future<void>.delayed(Duration.zero);
  });
  test(
      'Settings share the telemetry queue; stopped or disconnected reads are never published',
      () async {
    for (final disconnect in [false, true]) {
      final link = SettingsFakeMpptTransport()
        ..settingsPending = Completer<MpptSettings>();
      final session = settingsSession(link);
      await session.start();
      final read = session.readSettings();
      await Future<void>.delayed(Duration.zero);
      final tick = session.tick(force: true);
      expect(link.reads, 1);
      if (disconnect) link.loseLink();
      final stop = session.stop();
      link.settingsPending!.complete(capturedSettings());
      await Future.wait([read, tick, stop]);
      expect(session.settings, isNull);
      expect(session.fresh, false);
      session.dispose();
    }
  });
}
