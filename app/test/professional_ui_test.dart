import 'package:jbd_companion/mppt_models.dart';
import 'package:jbd_companion/smart_manager.dart'
    show controllerConnectionLabel;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/alerts.dart';
import 'package:jbd_companion/app_feedback.dart';
import 'package:jbd_companion/appearance.dart';
import 'package:jbd_companion/branding.dart';
import 'package:jbd_companion/connection_view.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/main.dart';
import 'package:jbd_companion/mppt_controller.dart';
import 'package:jbd_companion/protocol.dart';
import 'controller_test.dart' show MemoryStore;
import 'mppt_controller_test.dart' show MemoryMpptStore, FakeMpptTransport;
import 'monitoring_test.dart' show reading;
import 'smart_manager_test.dart' show connectedBattery, rootTab;
import 'readability_ui_test.dart' show capture;

const rawCommandError =
    'Bad state: Starea recitită diferă de cerere. BMS poate menține o protecție activă.';

class RejectedCommandBattery extends BmsController {
  int writes = 0;
  RejectedCommandBattery()
      : super(store: MemoryStore(), automaticPolling: false) {
    ready = true;
    connected = true;
    selected = SavedBattery('B', 'Bateria mea');
    batteries.add(selected!);
    sample = reading(DateTime.now(), current: 0);
  }
  @override
  Future<void> setMos(bool charge, bool discharge) async {
    writes++;
    error = rawCommandError;
    await preferences();
    throw StateError(rawCommandError.replaceFirst('Bad state: ', ''));
  }
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader('Lato')
          ..addFont(rootBundle.load('assets/fonts/Lato-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Lato-Bold.ttf')))
        .load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues(
        {'automaticUpdates': false, 'ronicGuideSeenVersion': 1});
    FlutterSecureStorage.setMockInitialValues({});
    binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('flutter_blue_plus/methods'), (call) async => true);
  });
  tearDown(() {
    binding.platformDispatcher.clearAccessibilityFeaturesTestValue();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('flutter_blue_plus/methods'), null);
  });

  test('Controller status is stable during polling and consistent across views',
      () {
    final now = DateTime(2026, 12, 24);
    final session = MpptSession(
        const SavedMppt('M', 'Controler', MpptFamily.solarLife),
        (_) async => FakeMpptTransport(),
        MemoryMpptStore(),
        () => 10,
        clock: () => now);
    expect(controllerConnectionLabel(session), 'Deconectat');
    session.busy = true;
    expect(controllerConnectionLabel(session), 'Se conectează…');
    session.connected = true;
    expect(controllerConnectionLabel(session), 'Conectat · aștept citirea');
    session.sample =
        MpptSample(time: now, batteryVoltage: 13, chargeCurrent: 4);
    expect(controllerConnectionLabel(session), 'Conectat');
    session.busy = false;
    expect(controllerConnectionLabel(session), 'Conectat');
    session.connected = false;
    session.enabled = true;
    expect(controllerConnectionLabel(session), 'Reconectare…');
    session.enabled = false;
    expect(controllerConnectionLabel(session), 'Deconectat');
    session.dispose();
  });

  test('One device failure is deduplicated and acknowledgement is not repeated',
      () {
    final feedback = AppFeedback();
    final operation =
        AppProblem.operation('TimeoutException: read', source: 'B');
    const passive = AppProblem(
        source: 'B',
        detail: 'Citire nereușită: TimeoutException: read',
        summary: 'Citirea nu a reușit.',
        dismissible: true);
    const separate = AppProblem(
        source: 'M',
        detail: 'controller lost',
        summary: 'Controler deconectat.');
    feedback.report(operation);
    expect(feedback.visible([passive, separate]), hasLength(2));
    feedback.dismiss(operation);
    expect(feedback.visible([passive, separate]).single.source, 'M');
    feedback.visible([separate]); // A recovered condition re-arms the message.
    expect(feedback.visible([passive, separate]), hasLength(2));
    feedback
        .report(operation); // Explicit retry is allowed to show a new failure.
    expect(feedback.visible([passive]), hasLength(1));
    feedback.dispose();
  });

  test('User-facing errors preserve validation and hide exception prefixes',
      () {
    expect(isConnectionProblem(rawCommandError, connected: true), isFalse);
    expect(
        isConnectionProblem('Citire nereușită: TimeoutException',
            connected: true),
        isTrue);
    expect(friendlyBmsError(rawCommandError, connected: true),
        'Comanda nu a fost confirmată de baterie.');
    expect(validationMessage(ArgumentError('Introdu o valoare între 1 și 99.')),
        'Introdu o valoare între 1 și 99.');
    expect(validationMessage(StateError('Parolă Service incorectă.')),
        'Parolă Service incorectă.');
    expect(
        validationMessage(
            StateError(rawCommandError.replaceFirst('Bad state: ', ''))),
        'Comanda nu a fost confirmată de baterie.');
    expect(friendlyBmsError('FileSystemException: disk full', connected: false),
        'Datele nu au putut fi salvate pe telefon.');
  });

  test(
      'Displayed alerts use confirmed episodes, update values and clear on recovery',
      () {
    final engine = AlertEngine();
    const settings = AlertSettings(enabled: true);
    final time = DateTime(2026, 12, 24, 12);
    BatterySample value(int seconds, double temperature) =>
        BatterySample.fromJson({
          ...reading(time.add(Duration(seconds: seconds)), current: 1).toJson(),
          'temperatures': [temperature],
        });
    void observe(int seconds, double temperature) =>
        engine.evaluate(settings, time.add(Duration(seconds: seconds)),
            connected: true, sample: value(seconds, temperature));
    observe(0, 4);
    expect(engine.activeAlerts, isEmpty);
    observe(6, 3);
    expect(engine.activeAlerts.single.kind, 'lowTemperature');
    expect(engine.activeAlerts.single.message, contains('3.0 °C'));
    expect(() => engine.activeAlerts.clear(), throwsUnsupportedError);
    observe(16, 2);
    expect(engine.activeAlerts.single.message, contains('2.0 °C'));
    observe(26, 7);
    expect(engine.activeAlerts, isEmpty);
  });

  testWidgets(
      'Exports belong to History and diagnostics have a single direct home in Support',
      (t) async {
    final b = connectedBattery();
    final m = MpptController(store: MemoryMpptStore());
    await m.initialize();
    await t.pumpWidget(
        JbdApp(controller: b, mpptController: m, autoTutorial: false));
    await t.pumpAndSettle();
    await rootTab(t, 'Setări');
    expect(find.text('Rapoarte și export'), findsNothing);
    await t.tap(find.text('Asistență'));
    await t.pumpAndSettle();
    expect(find.text('Test conectare baterie'), findsOneWidget);
    expect(find.text('Trimite raportul bateriei'), findsOneWidget);
    expect(find.text('Diagnostic și date'), findsNothing);
    expect(find.byType(RonicLogo), findsWidgets);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await rootTab(t, 'Istoric');
    await t.tap(find.text('Rapoarte și export'));
    await t.pumpAndSettle();
    expect(find.text('Exportă istoricul CSV'), findsOneWidget);
    expect(find.text('Raport PDF RONIC'), findsOneWidget);
    expect(find.text('Trimite raportul bateriei'), findsNothing);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Rapoarte și export'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    b.dispose();
    m.dispose();
  });

  testWidgets(
      'Technical battery information is disclosed without unlocking Service',
      (t) async {
    final b = connectedBattery();
    final m = MpptController(store: MemoryMpptStore());
    await m.initialize();
    await t.pumpWidget(
        JbdApp(controller: b, mpptController: m, autoTutorial: false));
    await t.pumpAndSettle();
    await t.tap(find.text('Bateria mea'));
    await t.pumpAndSettle();
    expect(find.text('Firmware'), findsNothing);
    expect(find.text('MAC Bluetooth'), findsNothing);
    await t.scrollUntilVisible(find.text('Detalii tehnice'), 140,
        scrollable: find.byType(Scrollable).last);
    await Scrollable.ensureVisible(t.element(find.text('Detalii tehnice')),
        alignment: .5);
    await t.pumpAndSettle();
    await t.tap(find.text('Detalii tehnice'));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('Firmware'), 100,
        scrollable: find.byType(Scrollable).last);
    expect(find.text('MAC Bluetooth'), findsOneWidget);
    expect(find.text('Firmware'), findsOneWidget);
    expect(b.service.unlocked, isFalse);
    expect(find.text('Parola Service'), findsNothing);
    await t.tap(find.widgetWithText(ChoiceChip, 'Configurare'));
    await t.pumpAndSettle();
    expect(find.text('Redenumește bateria'), findsOneWidget);
    expect(find.text('Parametrii bateriei'), findsOneWidget);
    expect(find.text('Model'), findsNothing);
    expect(b.service.unlocked, isFalse);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    b.dispose();
    m.dispose();
  });

  testWidgets(
      'A rejected command shows one friendly message and never retries a write',
      (t) async {
    final b = RejectedCommandBattery();
    final m = MpptController(store: MemoryMpptStore());
    await m.initialize();
    await t.pumpWidget(
        JbdApp(controller: b, mpptController: m, autoTutorial: false));
    await t.pumpAndSettle();
    await t.tap(find.text('Bateria mea'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(ChoiceChip, 'Comenzi'));
    await t.pumpAndSettle();
    expect(find.text('MOS activ'), findsNothing);
    await t.tap(find.text('Oprește încărcarea'));
    await t.pumpAndSettle();
    await t.tap(find.text('Confirmă'));
    await t.pumpAndSettle();
    expect(b.writes, 1);
    expect(find.byType(AttentionPanel), findsOneWidget);
    expect(
        find.text('Comanda nu a fost confirmată de baterie.'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text(rawCommandError), findsNothing);
    expect(find.text('Reîncearcă'), findsNothing);
    await t.tap(find.text('Detalii'));
    await t.pumpAndSettle();
    expect(find.text(rawCommandError), findsNothing);
    await t.tap(find.text('Detalii tehnice'));
    await t.pumpAndSettle();
    expect(find.text(rawCommandError), findsOneWidget);
    await t.tap(find.text('Închide'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Închide mesajul'));
    await t.pumpAndSettle();
    expect(find.byType(AttentionPanel), findsNothing);
    expect(b.writes, 1);
    expect(b.sample!.chargingEnabled, isTrue);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    b.dispose();
    m.dispose();
  });

  testWidgets(
      'Battery protections have one attention area and normal status stays quiet',
      (t) async {
    final b = connectedBattery();
    final m = MpptController(store: MemoryMpptStore());
    await m.initialize();
    await t.pumpWidget(
        JbdApp(controller: b, mpptController: m, autoTutorial: false));
    await t.pumpAndSettle();
    expect(find.byType(AttentionPanel), findsNothing);
    expect(find.text('Fără alerte active'), findsNothing);
    b.sample = BatterySample.fromJson(
        {...b.sample!.toJson(), 'protections': 1 | (1 << 10)});
    await b.preferences();
    await t.pumpAndSettle();
    expect(find.byType(AttentionPanel), findsOneWidget);
    expect(find.text('Protecție activă: Supratensiune celulă'), findsOneWidget);
    await t.tap(find.text('Bateria mea'));
    await t.pumpAndSettle();
    expect(find.byType(AttentionPanel), findsOneWidget);
    expect(find.text('Supratensiune celulă\nScurtcircuit'), findsNothing);
    b.sample =
        BatterySample.fromJson({...b.sample!.toJson(), 'protections': 0});
    await b.preferences();
    await t.pumpAndSettle();
    expect(find.byType(AttentionPanel), findsNothing);
    expect(find.text('Fără alerte active'), findsNothing);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    b.dispose();
    m.dispose();
  });

  for (final brightness in Brightness.values) {
    testWidgets(
        'Single attention area fits a small phone at 200% in ${brightness.name}',
        (t) async {
      await t.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => t.binding.setSurfaceSize(null));
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final b = connectedBattery()..error = rawCommandError;
      final m = MpptController(store: MemoryMpptStore());
      await m.initialize();
      final appearance = AppearanceSettings(persistent: false)
        ..mode =
            brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light;
      final key = GlobalKey();
      await t.pumpWidget(RepaintBoundary(
          key: key,
          child: JbdApp(
              controller: b,
              mpptController: m,
              appearance: appearance,
              autoTutorial: false)));
      await t.pumpAndSettle();
      for (final tab in ['Sistem', 'Dispozitive', 'Istoric', 'Setări']) {
        await rootTab(t, tab);
        expect(find.byType(AttentionPanel), findsOneWidget);
        expect(find.byType(SnackBar), findsNothing);
        expect(t.takeException(), isNull, reason: tab);
      }
      await capture(t, key, 'professional_attention_${brightness.name}');
      await t.scrollUntilVisible(find.text('Detalii'), 60,
          scrollable: find.descendant(
              of: find.byKey(const Key('attention-scroll')),
              matching: find.byType(Scrollable)));
      await t.tap(find.text('Detalii'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.tap(find.text('Închide'));
      await t.pumpAndSettle();
      await t.pumpWidget(const SizedBox());
      b.dispose();
      m.dispose();
      appearance.dispose();
    });
  }
}
